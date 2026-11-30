--!strict
-- The event sign (top centre, Shared.Ui.HudSpec): blue with a clock and a countdown while quiet, orange and
-- blinking before an event starts, red with LIVE and the time left while it runs. A tap folds it to a small chip
-- and back (kept for the session). A big title flies in when an event starts. Under the sign, from its warning
-- on, the event card (Shared.Ui.HudSpec.eventCard): what to do, how far away it is (the EventSpot attribute),
-- JOIN (a free teleport near it, Net JoinEvent) and during a contest the leader and your own place (the Contest
-- remote, once a second).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Config = require(ReplicatedStorage.Shared.Config.Events)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Popups = require(script.Parent.Popups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local TOUCH = Style.touch()

local EventBanner = {}

local byKey: { [string]: Config.Event } = {}
for _, e in Config.List do
	byKey[e.key] = e
end

local gui = Style.gui("EventBanner", -1) -- under the HUD, so a sheet's dim covers the sign

type Standings = {
	key: string,
	top: { { name: string, score: number } },
	place: number,
	score: number,
	count: number,
}
local standings: Standings? = nil

local sting = Instance.new("Sound")
sting.SoundId = "rbxassetid://9125648149"
sting.Volume = 0.8
sting.Parent = gui

local function fmt(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local titleUntil = 0 -- the big title is on screen until then: queued cards (daily streak) wait for it
local function showTitle(event: Config.Event)
	sting:Play()
	local node = HudSpec.eventTitle(
		Style.upper(Loc.source(event.title)) .. "!",
		Style.upper(Loc.source(event.text)),
		TOUCH,
		(Style.screen())
	)
	local holder = Style.mount(gui, node)
	local scale = Instance.new("UIScale")
	scale.Scale = Callouts.SlamFrom
	scale.Parent = holder
	TweenService
		:Create(scale, TweenInfo.new(Callouts.SlamTime, Enum.EasingStyle.Back), { Scale = 1 })
		:Play()
	task.delay(Config.TitleSeconds, function()
		holder:Destroy()
	end)
end

-- waits its turn for the middle of the screen (Style.stage) behind a tutorial cheer or DEMOLISHED!
local function bigTitle(event: Config.Event)
	local wait = Style.stage(Config.TitleSeconds)
	titleUntil = os.clock() + wait + Config.TitleSeconds
	task.delay(wait, showTitle, event)
end

-- the sign is rebuilt when its shape changes (phase, name, folded, the time's length); the time ticks in place
local folded = false
local built: { obj: GuiObject?, shape: string, refs: Style.Refs } = { shape = "", refs = {} }

-- the event card: the rule, the way, JOIN, the standings
local card: {
	obj: GuiObject?,
	refs: Style.Refs,
	shape: string,
	bottom: number,
	liveKey: string?,
	liveAt: number,
} =
	{ refs = {}, shape = "", bottom = 0, liveAt = 0 }
local join = { asked = 0, answer = "", answerUntil = 0 }

local function clearCard()
	if card.obj then
		card.obj:Destroy()
	end
	card.obj, card.refs, card.shape, card.bottom = nil, {}, "", 0
	gui:SetAttribute("CardBottom", 0)
	gui:SetAttribute("RuleUp", false)
end

-- how far the live event is (studs, flat), if it has a spot
local function away(): number?
	local spot = workspace:GetAttribute("EventSpot")
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if typeof(spot) ~= "Vector3" or not root then
		return nil
	end
	return (Vector3.new(spot.X, 0, spot.Z) - root.Position * Vector3.new(1, 0, 1)).Magnitude
end

local function showCard(event: Config.Event, phase: string)
	if folded or phase == "quiet" then
		clearCard()
		return
	end
	local live = phase == "live"
	local d = if live then away() else nil
	local canJoin = live and d ~= nil and d > Config.Join.HideWithin
	local awayText = if not live
		then Loc.source("GET READY: IT STARTS SOON")
		elseif d then Loc.text("EventAway", { n = math.floor(d + 0.5) })
		else ""
	if os.clock() < join.answerUntil then
		awayText = join.answer
	end
	-- the contest lines: the leader, then you
	local c = event.contest
	local st = standings
	local leader, you = nil, nil
	if live and c then
		-- nothing until someone scores: the card stays small
		local lead = st and st.key == event.key and st.top[1]
		if lead and st then
			leader = Loc.text("ContestLeader", {
				place = Loc.ordinal(1),
				name = string.sub(lead.name, 1, 20),
				amount = Loc.amount(lead.score, c.unit),
			})
			if st.place > 0 then
				you = Loc.text("ContestYou", { place = Loc.ordinal(st.place), count = st.count })
			end
		end
	end
	local compact = HudSpec.signCompact(TOUCH, (Style.screen()))
	-- the rule for the countdown and the first seconds of the event, then the card folds to its slim row
	if live and card.liveKey ~= event.key then
		card.liveKey, card.liveAt = event.key, os.clock()
	elseif not live then
		card.liveKey = nil
	end
	local fresh = not live or os.clock() - card.liveAt < Config.Card.RuleSeconds
	local rule = if fresh then Style.upper(Loc.source(event.text)) else ""
	-- the pop-up queue (client/Popups) holds its cards while the rule shows
	gui:SetAttribute("RuleUp", rule ~= "")
	local shape = table.concat({
		event.key,
		rule,
		tostring(compact),
		tostring(canJoin),
		tostring(leader ~= nil),
		tostring(you ~= nil),
		Style.scale(),
		(Style.screen()),
	}, "|")
	local spec: HudSpec.Card = {
		rule = rule,
		away = Style.upper(awayText),
		join = if canJoin then Style.upper(Loc.source("JOIN")) else nil,
		leader = if leader then Style.upper(leader) else nil,
		you = if you then Style.upper(you) else nil,
	}
	if shape ~= card.shape then
		clearCard()
		card.shape = shape
		local w = Style.screen()
		local node, bottom = HudSpec.eventCard(
			spec,
			compact,
			Style.scale(),
			w,
			TOUCH,
			w * LayoutConfig.ThumbZoneWidth
		)
		card.obj = Style.mount(gui, node, card.refs)
		card.bottom = bottom
		-- the toasts go under it, unless they share its place (a compact sign)
		gui:SetAttribute("CardBottom", if HudSpec.cardShares(compact) then 0 else bottom)
		local key = card.refs.Join
		if key and key:IsA("GuiButton") then
			Style.onTap(key, function()
				if os.clock() - join.asked < Config.Join.Gap then
					return
				end
				join.asked = os.clock()
				join.answer, join.answerUntil =
					Style.upper(Loc.source("ON YOUR WAY...")), os.clock() + Config.Join.OnWay
				Net.waitFor("JoinEvent"):FireServer()
			end)
		end
	end
	-- sharing its place with the toasts: it stands aside while one shows (client/Hud's Toasts attribute)
	local hud = player.PlayerGui:FindFirstChild("Hud")
	local toasts = hud and hud:GetAttribute("Toasts")
	-- and an end card (client/EventEnd) has the screen while it shows
	local ending = player.PlayerGui:FindFirstChild("EventEnd")
	local ended = ending ~= nil and ending:FindFirstChild("EventEnd") ~= nil
	if card.obj then
		card.obj.Visible = not ended
			and not (HudSpec.cardShares(compact) and typeof(toasts) == "number" and toasts > 0)
	end
	Style.setText(card.refs.Away, spec.away)
	if leader then
		if card.refs.Leader then
			Style.setText(card.refs.Leader, spec.leader or "")
		end
		if card.refs.You then
			Style.setText(card.refs.You, spec.you or "")
		end
	end
end

local function hideSign()
	if built.obj then
		built.obj:Destroy()
		built.obj, built.shape = nil, ""
	end
	clearCard()
end

local lastPhase, lastKey = "", ""

local function update()
	local phase = workspace:GetAttribute("EventPhase")
	local key = workspace:GetAttribute("EventKey")
	local endsAt = workspace:GetAttribute("EventEndsAt")
	local event = if typeof(key) == "string" then byKey[key] else nil
	if typeof(phase) ~= "string" or typeof(endsAt) ~= "number" or not event then
		hideSign()
		return
	end
	-- a calm first screen: in a started tutorial the sign waits for its event step; a player who hasn't
	-- answered the offer sees it (Rules/Onboarding.guidedPast)
	local stepNow = (player:GetAttribute("Tutorial") or 0) :: number
	local offer = player:GetAttribute("TutorialOffer")
	if not OnboardingRules.guidedPast(stepNow, Onboarding.Steps.Event, offer, Onboarding) then
		hideSign()
		lastPhase, lastKey = phase, key :: string
		return
	end
	local left = endsAt - workspace:GetServerTimeNow()
	-- a player in the tutorial isn't interrupted by the big title (the sign still shows it); from the
	-- tutorial's event step, its last, the title plays
	local step = (player:GetAttribute("Tutorial") or 0) :: number
	local inTutorial =
		not OnboardingRules.guidedPast(step, Onboarding.Steps.Event, offer, Onboarding)
	if phase == "live" and (lastPhase ~= "live" or lastKey ~= key) and not inTutorial then
		bigTitle(event)
	end
	lastPhase, lastKey = phase, key :: string

	local time = if phase == "quiet"
		then Loc.text("EventIn", { time = fmt(left + Config.WarnSeconds) })
		elseif phase == "warn" then Loc.text("EventSoon", { time = fmt(left) })
		else fmt(left)
	local sign: HudSpec.Sign = {
		phase = phase,
		title = Style.upper(Loc.source(event.title)),
		time = Style.upper(time),
	}
	local w = Style.screen()
	local shape = table.concat(
		{ phase, sign.title, tostring(folded), tostring(#time), w, Style.scale() },
		"|"
	)
	if shape ~= built.shape then
		if built.obj then
			built.obj:Destroy()
		end
		built.shape = shape
		built.refs = {}
		local compact = HudSpec.signCompact(TOUCH, w)
		local node = if folded then HudSpec.signChip(sign, compact) else HudSpec.sign(sign, compact)
		local obj = Style.build(gui, node, built.refs)
		built.obj = obj
		Style.pin(obj, 0.5, 0, node.x, HudSpec.signTop(compact, Style.scale()));
		(obj :: TextButton).Activated:Connect(function()
			folded = not folded
		end)
	end
	local shown = if folded then string.match(sign.time, "[%d:]+$") or sign.time else sign.time
	Style.setText(built.refs.Time, shown)
	showCard(event, phase)
end

function EventBanner.start()
	Popups.addBusy(function()
		return os.clock() < titleUntil
	end)
	Net.waitFor("Contest").OnClientEvent:Connect(function(state: Standings)
		standings = state
	end)
	-- JOIN's answer (it shares the city map's teleport answer): a refusal shows on the card for a moment
	Net.waitFor("Teleport").OnClientEvent:Connect(function(ok: any)
		if os.clock() - join.asked < Config.Join.AnswerWithin then
			join.answer = if ok == true then "" else Style.upper(Loc.source("CAN'T JOIN RIGHT NOW"))
			join.answerUntil = if ok == true then 0 else os.clock() + Config.Join.Refused
		end
	end)
	RunService.RenderStepped:Connect(function()
		update()
	end)
end

return EventBanner
