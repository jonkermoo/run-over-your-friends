--!strict
-- Server events on a schedule (Config/Events, Rules/Events): after each one a wait of 1-5 minutes, and the
-- longer the wait the bigger the next event (its tier). Low gravity, golden rush, a giant, a stampede, the
-- Cash Drop, Money Truck and Boss Truck (server/EventProps), and contests (Rules/Contest) that score smashing,
-- flinging, hits or jumps and pay the top 3 and everyone who took part (the Boss Truck splits a pot by damage).
-- Clients read the workspace attributes EventPhase ("quiet" | "warn" | "live"), EventKey and EventEndsAt
-- (server time) to draw the banner; Event holds the key only while one is live (NpcService reads it), and
-- EventSpot where it is happening (the finder's beacon and arrow, JOIN: server/TeleportService.toEvent).
-- Every event happens near players: the truck, crate and giant start near one, and the others get a spot
-- near one (a crowd gathered there, the nearest jump ramp, a downtown crossing). When it ends, everyone who
-- earned anything gets their end card (Net EventResult: place, payout lines, the next event). A new player
-- gets an easy event brought forward a few minutes in (Config/Events Starter).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.Events)
local Rules = require(ReplicatedStorage.Shared.Rules.Events)
local Contest = require(ReplicatedStorage.Shared.Rules.Contest)
local Net = require(ReplicatedStorage.Shared.Net)
local Roads = require(ReplicatedStorage.Shared.Rules.Roads)
local Analytics = require(script.Parent.Analytics)
local BuildingService = require(script.Parent.BuildingService)
local CrowdService = require(script.Parent.CrowdService)
local Data = require(script.Parent.Data)
local EventProps = require(script.Parent.EventProps)
local NpcService = require(script.Parent.NpcService)
local Passes = require(script.Parent.Passes)
local StuntService = require(script.Parent.StuntService)
local TrafficService = require(script.Parent.TrafficService)

local EventService = {}

local S = Config.Spot
local baseGravity = workspace.Gravity
local giantSpots: { Vector3 } = {} -- downtown crossings ("town" events)
local roadSpots: { Vector3 } = {} -- every road point (the giant, crowds)
local giant: Model? = nil
local random = Random.new()
-- the schedule (os.clock times): the next event and when it starts, or the live one and when it ends
local nextIndex = 1
local startAt = 0
local liveIndex: number? = nil
local liveEnds = 0
local lastIndex: number? = nil
local won = false -- the live event was won early (claimed, cracked, beaten)
local forced: number? = nil -- Studio: start this event now
local nextFor: Player? = nil -- the next event starts near this player (a new player's first)
-- the live event's own spot (a crowd, a ramp, a downtown crossing), and when its crowd gathers again
local spotAt: Vector3? = nil
local regatherAt = 0
local spotSentAt = 0
-- what each player earned in the live event, line by line (the end card)
local earned: { [Player]: { Rules.Line } } = {}
-- a new player's first event (Config/Events Starter)
local joinedAt: { [Player]: number } = {}
local starterDone: { [Player]: boolean } = {}

-- the contest running now, if any
type Running = { event: Config.Event, scores: Contest.Scores, names: { [number]: string } }
local running: Running? = nil
-- the last contest's standings, for the end card
type Final = {
	st: { Contest.Place },
	names: { [number]: string },
	unit: string,
}
local final: Final? = nil

function EventService.setGiantSpots(points: { Vector3 })
	giantSpots = points
end

function EventService.setRoadSpots(points: { Vector3 })
	roadSpots = points
end

-- the live contest's leader (user id), if one is running and someone has scored (the city map's crown)
function EventService.leader(): number?
	local c = running
	if not c then
		return nil
	end
	local st = Contest.standings(c.scores)
	return if st[1] then st[1].id else nil
end

-- where the live event is happening: the giant while it stands, a truck, the crate, or the spot it was given
function EventService.spot(): Vector3?
	if not liveIndex then
		return nil
	end
	local g = giant
	if g and g.Parent and not g:GetAttribute("Down") then
		return g:GetPivot().Position
	end
	return EventProps.spot() or spotAt
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function nearPlayers(npc: Model): number
	local best = math.huge
	for _, p in Players:GetPlayers() do
		local root = rootOf(p)
		if root then
			best = math.min(best, (root.Position - npc:GetPivot().Position).Magnitude)
		end
	end
	return best
end

local function indexOf(key: string): number?
	for i, e in Config.List do
		if e.key == key then
			return i
		end
	end
	return nil
end

-- a line on this player's end card
local function credit(player: Player, label: string, amount: number)
	if amount < 1 or not liveIndex then
		return
	end
	local lines = earned[player]
	if not lines then
		lines = {}
		earned[player] = lines
	end
	Rules.addLine(lines, label, math.floor(amount + 0.5))
end

---------------------------------------------------------------- where it happens

local function flatSpots(list: { Vector3 }): { Rules.Spot }
	local out = table.create(#list)
	for i, p in list do
		out[i] = { x = p.X, z = p.Z }
	end
	return out
end

-- the spot to start near: the player it was brought forward for, else a player picked at random
local function anchor(): Vector3?
	local who = nextFor
	local root = who and who.Parent and rootOf(who)
	if root then
		return root.Position
	end
	local list = {}
	for _, p in Players:GetPlayers() do
		local r = rootOf(p)
		if r then
			table.insert(list, r.Position)
		end
	end
	return if #list > 0 then list[random:NextInteger(1, #list)] else nil
end

-- points every RoadStep studs along every road (the traffic's road graph; y is filled in when one is
-- picked), made once: the map's spawn points are too few to land near anyone
local dense: { Vector3 }? = nil
local denseFlat: { Rules.Spot }? = nil
function EventService.roadPoints(): { Vector3 }
	if dense then
		return dense
	end
	local g = TrafficService.graph()
	if not g then
		return roadSpots
	end
	local out = {}
	for _, l in g.links do
		for d = S.RoadStep / 2, l.length, S.RoadStep do
			local x, z = Roads.lanePoint(g, l.id, d, 0)
			table.insert(out, Vector3.new(x, 0, z))
		end
	end
	dense = out
	denseFlat = flatSpots(out)
	return out
end

-- the same points as { x, z } (JOIN's landing spots)
function EventService.roadSpots(): { Rules.Spot }
	EventService.roadPoints()
	return denseFlat or flatSpots(roadSpots)
end

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include

-- the spot on the ground (the map's), else as it was
local function grounded(p: Vector3?): Vector3?
	local map = workspace:FindFirstChild("Map")
	if not (p and map) then
		return p
	end
	groundParams.FilterDescendantsInstances = { map }
	local hit = workspace:Raycast(Vector3.new(p.X, 400, p.Z), Vector3.new(0, -800, 0), groundParams)
	return if hit then hit.Position else p
end

-- of `list`, a point min-max studs from `at` (else the one nearest that band)
local function pickNear(list: { Vector3 }, at: Vector3, range: { number }): Vector3?
	local i = Rules.near(flatSpots(list), at.X, at.Z, range[1], range[2], random:NextNumber())
	return if i then list[i] else nil
end

-- the jump ramp nearest `at`, within RampFrom
local function nearestRamp(at: Vector3): Vector3?
	local best, bestD = nil, S.RampFrom
	for _, ramp in CollectionService:GetTagged("JumpRamp") do
		if ramp:IsA("BasePart") and ramp:IsDescendantOf(workspace) then
			local d = (ramp.Position - at).Magnitude
			if d < bestD then
				best, bestD = ramp.Position, d
			end
		end
	end
	return best
end

-- the spot an event without a thing of its own happens at
local function pickSpot(event: Config.Event, at: Vector3): Vector3?
	if event.where == "ramp" then
		local ramp = nearestRamp(at)
		if ramp then
			return ramp
		end
	end
	if (event.where == "ramp" or event.where == "town") and #giantSpots > 0 then
		local town = pickNear(giantSpots, at, S.TownFrom)
		if town and (town - at).Magnitude <= S.TownFrom[2] * S.TownSlack then
			return town
		end
	end
	return grounded(pickNear(EventService.roadPoints(), at, S.CrowdFrom))
end

-- a "crowd" event's people gather at its spot (again every Regather seconds while it runs)
local function gather(event: Config.Event)
	local at = spotAt
	if at and event.crowd then
		CrowdService.rally(
			at,
			event.crowd,
			S.CrowdRadius,
			S.CrowdStay,
			S.Regather,
			event.key == "GoldenRush"
		)
	end
	regatherAt = os.clock() + S.Regather
end

---------------------------------------------------------------- contests

-- a score for the running contest, if it counts this stat
local function score(player: Player, stat: string, amount: number)
	local c = running
	if not c or not c.event.contest or c.event.contest.stat ~= stat then
		return
	end
	if Contest.record(c.scores, player.UserId, c.event.contest.mode, amount, os.clock()) then
		c.names[player.UserId] = player.DisplayName
	end
end

local function topOf(
	st: { Contest.Place },
	names: { [number]: string }
): { { name: string, score: number } }
	local top = {}
	for i = 1, math.min(Config.ContestShown, #st) do
		table.insert(top, { name = names[st[i].id] or "?", score = st[i].score })
	end
	return top
end

-- each player's view: the top few, and their own place and score
local function sendStandings(c: Running)
	local st = Contest.standings(c.scores)
	local top = topOf(st, c.names)
	local placeOf = {}
	for _, p in st do
		placeOf[p.id] = p
	end
	for _, player in Players:GetPlayers() do
		local mine = placeOf[player.UserId]
		Net.remote("Contest"):FireClient(player, {
			key = c.event.key,
			top = top,
			place = if mine then mine.place else 0,
			score = if mine then mine.score else 0,
			count = #st,
		})
	end
end

local function beginContest(event: Config.Event)
	local c: Running = { event = event, scores = {}, names = {} }
	running = c
	task.spawn(function()
		while running == c do
			sendStandings(c)
			task.wait(Config.ContestSendSeconds)
		end
	end)
end

-- pay the contest (its lines go on each player's end card) and keep its standings for the card
local function finishContest()
	local c = running
	running = nil
	if not c or not c.event.contest then
		return
	end
	local st = Contest.standings(c.scores)
	local share = c.event.contest.pay == "share"
	local prizes: { [number]: number }
	if share then
		-- the Boss Truck: its pot split by damage, in full if it was beaten; money passes count
		local B = Config.BossTruck
		local pot = B.Pot * Config.PayScale * (if EventProps.beaten() then 1 else B.FailShare)
		prizes = Contest.shares(st, pot, B.MinShare * Config.PayScale)
	else
		prizes = Contest.prizes(
			st,
			Config.ContestPrizes,
			Config.ContestTakePart,
			Config.ContestFullField
		)
	end
	for _, p in st do
		local player = Players:GetPlayerByUserId(p.id)
		local pay = prizes[p.id]
		if not (player and pay) then
			continue
		end
		if share then
			pay = math.floor(pay * Passes.moneyMultiplier(player) + 0.5)
		end
		Data.addMoney(player, pay)
		Data.earned(player, "Event", pay, true) -- the end card says it
		Analytics.eventPaid(player, c.event.key, if share then "Share" else "Prize", pay)
		local label = if share
			then "DAMAGE SHARE"
			elseif p.place <= #Config.ContestPrizes then "PRIZE"
			else "FOR TAKING PART"
		credit(player, label, pay)
	end
	final = { st = st, names = c.names, unit = c.event.contest.unit }
end

---------------------------------------------------------------- the live event

-- the live event was beaten: it ends EndLinger seconds from now (the schedule plans the next from then)
local function beaten()
	if not won then
		won = true
		liveEnds = math.min(liveEnds, os.clock() + Config.EndLinger)
	end
end

local PROP_LABELS = { Hit = "TRUCK HITS", Jackpot = "JACKPOT", Crate = "CASH CRATE" }

local function begin(event: Config.Event, near: Vector3?)
	local key = event.key
	if event.contest then
		beginContest(event)
	end
	local at = near or anchor()
	if event.where ~= "prop" and event.where ~= "giant" and at then
		spotAt = pickSpot(event, at)
		gather(event)
	end
	if key == "LowGravity" then
		workspace.Gravity = baseGravity * Config.LowGravityScale
	elseif key == "GoldenRush" then
		-- the golden ones are near players, so there's something to chase straight away (and a golden crowd
		-- gathers at the spot, gather above)
		local list = NpcService.all()
		table.sort(list, function(a, b)
			return nearPlayers(a) < nearPlayers(b)
		end)
		for i = 1, math.min(Config.GoldenCount, #list) do
			NpcService.makeGolden(list[i])
		end
	elseif key == "Giant" then
		-- on a road near a player, so it can be reached in the time
		local spot = if at
			then grounded(pickNear(EventService.roadPoints(), at, S.GiantFrom))
			else nil
		spot = spot
			or (if #giantSpots > 0 then giantSpots[random:NextInteger(1, #giantSpots)] else nil)
		giant = NpcService.spawnGiant(spot or Vector3.zero)
	elseif key == "CashDrop" or key == "MoneyTruck" or key == "BossTruck" then
		EventProps.begin(key, {
			score = function(player, amount)
				score(player, "Damage", amount)
			end,
			won = function()
				beaten()
			end,
			paid = function(player, what, amount)
				Analytics.eventPaid(player, key, what, amount)
				credit(player, PROP_LABELS[what] or what, amount)
				-- the crate and the jackpot have their own toast; a truck hit is named by the cash
				Data.earned(
					player,
					if key == "CashDrop" then "CashDrop" else "Truck",
					amount,
					what ~= "Hit"
				)
			end,
		}, at)
	end
end

local function finish(key: string)
	if running and running.event.key == key then
		finishContest()
	end
	if key == "LowGravity" then
		workspace.Gravity = baseGravity
	elseif key == "GoldenRush" then
		NpcService.clearGolden()
	elseif key == "Giant" then
		-- an untoppled giant wanders off
		if giant and giant.Parent and not giant:GetAttribute("Down") then
			giant:Destroy()
		end
		giant = nil
	elseif key == "CashDrop" or key == "MoneyTruck" or key == "BossTruck" then
		EventProps.finish()
	end
end

-- Start the next event's countdown now (a server goal reward, the tutorial's event step); false when one is
-- already on its way or live. easy: make it one of the easy ones (Config/Events Starter Keys), near `near`.
function EventService.hurry(easy: boolean?, near: Player?): boolean
	local t = os.clock()
	if liveIndex or startAt - t <= Config.WarnSeconds then
		return false
	end
	if easy then
		local keys = Config.Starter.Keys
		local pick = indexOf(keys[random:NextInteger(1, #keys)])
		if pick and pick == lastIndex then
			pick = indexOf(keys[(table.find(keys, Config.List[pick].key) :: number) % #keys + 1])
		end
		nextIndex = pick or nextIndex
		nextFor = near
	end
	startAt = t + Config.WarnSeconds
	return true
end

-- the next event and its wait, after `last` (nil: a new server's first, FirstAfter from now)
local function plan(last: number?)
	local gap
	nextIndex, gap = Rules.pick(
		Config.List,
		Config.Tiers,
		last,
		random:NextNumber(),
		random:NextNumber(),
		random:NextNumber(),
		if last then nil else Config.FirstAfter
	)
	nextFor = nil
	startAt = os.clock() + gap
end

local function goLive(i: number)
	local event = Config.List[i]
	liveIndex = i
	won = false
	liveEnds = os.clock() + Rules.duration(event, Config.Tiers)
	spotAt, final = nil, nil
	table.clear(earned)
	workspace:SetAttribute("Event", event.key)
	-- everyone here a while has seen an event start: no first event brought forward for them
	for p, at in joinedAt do
		if os.clock() - at >= Config.WarnSeconds then
			starterDone[p] = true
		end
	end
	local who = nextFor
	local root = who and who.Parent and rootOf(who)
	-- a failing start mustn't stop the clock (the sign would sit on "SOON 0:00")
	local ok, err = pcall(begin, event, if root then root.Position else nil)
	if not ok then
		warn("[EventService] start", event.key, err)
	end
	-- a truck, crate or giant that couldn't be put down: end it now rather than run an empty event
	if (event.where == "prop" or event.where == "giant") and not EventService.spot() then
		warn("[EventService] nothing to show for", event.key)
		liveEnds = os.clock()
	end
end

type Pending = { event: Config.Event, cards: { [Player]: { [string]: any } } }

-- the end cards for everyone who earned something in it, sent once the next event is planned
local function results(event: Config.Event): Pending
	local f = final
	local placeOf = {}
	local top = {}
	if f then
		for _, p in f.st do
			placeOf[p.id] = p
		end
		top = topOf(f.st, f.names)
	end
	local cards = {}
	for _, player in Players:GetPlayers() do
		local lines = earned[player] or {}
		local mine = placeOf[player.UserId]
		if #lines == 0 and not mine then
			continue
		end
		cards[player] = {
			key = event.key,
			title = event.title,
			place = if mine then mine.place else 0,
			count = if f then #f.st else 0,
			score = if mine then mine.score else 0,
			unit = if f then f.unit else "",
			top = top,
			lines = lines,
			total = Rules.total(lines),
		}
	end
	return { event = event, cards = cards }
end

local function endLive(): Pending?
	local i = liveIndex
	if not i then
		return nil
	end
	local event = Config.List[i]
	local key = event.key
	local g = giant
	local toppled = key == "Giant" and g ~= nil and g:GetAttribute("Down") == true
	local ok, err = pcall(finish, key)
	if not ok then
		warn("[EventService] finish", key, err)
	end
	Analytics.eventEnded(key, if won or toppled then "Won" else "Time")
	local pending = results(event)
	liveIndex = nil
	lastIndex = i
	spotAt, final = nil, nil
	table.clear(earned)
	workspace:SetAttribute("Event", nil)
	return pending
end

local function sendResults(pending: Pending?)
	if not pending then
		return
	end
	local nextAt = workspace:GetServerTimeNow() + math.max(startAt - os.clock(), 0)
	for player, card in pending.cards do
		if player.Parent then
			card.nextKey = Config.List[nextIndex].key
			card.nextAt = nextAt
			Net.remote("EventResult"):FireClient(player, card)
		end
	end
end

-- a new player's first event, brought forward (Config/Events Starter)
local function checkStarter(t: number)
	if liveIndex or startAt - t <= Config.WarnSeconds then
		return
	end
	for player, at in joinedAt do
		local here = t - at
		if
			Rules.starterDue(
				Data.playSeconds(player),
				here,
				starterDone[player] == true,
				Config.Starter
			)
		then
			starterDone[player] = true
			EventService.hurry(true, player)
			return
		end
	end
end

local function tick()
	local t = os.clock()
	local f = forced
	local pending: Pending? = nil
	if f then
		forced = nil
		pending = endLive()
		nextIndex, startAt, nextFor = f, t, nil
	end
	-- a toppled giant ends its event (the topple bonus is paid as it falls, NpcService)
	local g = giant
	if liveIndex and Config.List[liveIndex].key == "Giant" and g and g:GetAttribute("Down") then
		beaten()
	end
	if liveIndex and t >= liveEnds then
		pending = endLive()
		plan(lastIndex)
	elseif not liveIndex and t >= startAt then
		goLive(nextIndex)
	end
	checkStarter(t)
	local live = liveIndex
	if live and t >= regatherAt and spotAt then
		gather(Config.List[live])
	end
	local phase, endsIn = "live", liveEnds - t
	if not live then
		local untilStart = startAt - t
		phase = if untilStart <= Config.WarnSeconds then "warn" else "quiet"
		endsIn = if phase == "warn" then untilStart else untilStart - Config.WarnSeconds
	end
	workspace:SetAttribute("EventPhase", phase)
	workspace:SetAttribute("EventKey", Config.List[live or nextIndex].key)
	workspace:SetAttribute("EventEndsAt", workspace:GetServerTimeNow() + math.max(endsIn, 0))
	if t >= spotSentAt or not live then
		spotSentAt = t + S.SendSeconds
		workspace:SetAttribute("EventSpot", EventService.spot())
	end
	sendResults(pending)
end

function EventService.start()
	-- made now, so screens can listen before the first event ends
	Net.remote("EventResult")
	Net.remote("Earned")
	Net.remote("Contest")
	EventProps.start()
	BuildingService.onBreak(function(player, count)
		score(player, "Breaks", count)
	end)
	NpcService.onKnock(function(player, _, pay)
		score(player, "Hits", 1)
		-- what the crowd events' hits paid goes on the end card
		local live = liveIndex
		if live and Config.List[live].where == "crowd" then
			credit(player, "HITS", pay)
		end
	end)
	NpcService.onGiantPay(function(player, what, pay)
		credit(player, if what == "Topple" then "TOPPLE BONUS" else "GIANT HITS", pay)
	end)
	NpcService.onLaunch(function(player, studs)
		if studs >= Config.ContestMinLaunch then
			score(player, "Launch", math.floor(studs + 0.5))
		end
	end)
	StuntService.onStunt(function(player, kind, amount)
		if kind == "Stunt" then
			score(player, "Stunt", amount)
			local live = liveIndex
			if live and Config.List[live].where == "ramp" then
				credit(player, "JUMPS", amount)
			end
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		joinedAt[p] = os.clock()
	end)
	for _, p in Players:GetPlayers() do
		joinedAt[p] = os.clock()
	end
	Players.PlayerRemoving:Connect(function(p)
		joinedAt[p] = nil
		starterDone[p] = nil
		earned[p] = nil
		if nextFor == p then
			nextFor = nil
		end
	end)
	plan(nil)
	if RunService:IsStudio() then
		-- testing: start the named event now (ending the live one)
		local attr = Config.StudioStartAttribute
		workspace:GetAttributeChangedSignal(attr):Connect(function()
			local key = workspace:GetAttribute(attr)
			for i, e in Config.List do
				if e.key == key then
					forced = i
					workspace:SetAttribute(attr, nil) -- so the same key can start it again
				end
			end
		end)
	end
	task.spawn(function()
		while true do
			local ok, err = pcall(tick)
			if not ok then
				warn("[EventService]", err)
			end
			task.wait(0.25)
		end
	end)
end

return EventService
