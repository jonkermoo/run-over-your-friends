--!strict
-- First-session guidance: the job card under the menu strip (spawn, run over 3, smash, garage tour, first goal,
-- event, buy; after that the pinned goals sit there, PinnedGoals), a big bouncing marker over the target with a
-- light column and an off-screen edge pointer, an arrow at the button to press, timed hints for stuck players,
-- the first goal's big CLAIM pop-up, the garage tour's box (one page at a time, Config/Onboarding TourPages),
-- one-time tips when you first drive a vehicle with a feature, and the confetti moment. All of it waits while the
-- tutorial offer is up (client/TutorialOffer).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local DailyConfig = require(ReplicatedStorage.Shared.Config.Daily)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local DailyRules = require(ReplicatedStorage.Shared.Rules.Daily)
local EventConfig = require(ReplicatedStorage.Shared.Config.Events)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local Rules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Clear = require(ReplicatedStorage.Shared.Rules.Clear)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Drive = require(script.Parent.Drive)
local Pad = require(script.Parent.Pad)
local Garage = require(script.Parent.Garage)
local HudGroups = require(script.Parent.HudGroups)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local Steps = Onboarding.Steps

local Guide = {}

local C, F = Style.colors, Style.fonts
local INK, GOLD, WHITE = C.ink, C.gold, C.text
local BOLD = F.display
local CONFETTI = { C.red, C.gold, C.green, C.blue, C.purple, C.orange }
local label = Style.label

local gui = Instance.new("ScreenGui")
gui.Name = "Guide"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = playerGui
Style.fit(gui)

---------------------------------------------------------------- goal card

-- The job card is drawn in the HUD's right column (client/HudGroups, Shared.Ui.HudSpec): its tag, the goal in
-- big words, a bar, the "what to do now" nudge under it and a SKIP key. These unseen pieces hold what it shows;
-- the tutorial's steps below fill them and syncJob hands them to the column.
local function unseen(class: string, name: string): any
	local o = Instance.new(class) :: any
	o.Name = name
	o.BackgroundTransparency = 1
	o.Size = UDim2.new()
	if class ~= "Frame" then
		o.Text = ""
		o.TextTransparency = 1
	end
	o.Parent = gui
	return o
end
local card: Frame = unseen("Frame", "JobCard")
card.Visible = false
local CARD_TOP, HINT_TOP = 0, 0
local tag: TextLabel = unseen("TextLabel", "Tag")
tag.Text = "TUTORIAL"
local goalText: TextLabel = unseen("TextLabel", "Goal")
-- appears a little after a new step starts: no event on, no money yet, a car that can't jump
local skip: TextButton = unseen("TextButton", "SkipStep")
skip.Visible = false
local barFill: Frame = unseen("Frame", "Fill")
local hintText: TextLabel = unseen("TextLabel", "Hint")
hintText.Visible = false

-- the step just done, held on the card for Onboarding.DoneHold seconds before the next one shows
local doneMoment = { untilAt = 0, title = "", text = "" }

local shownJob = ""
local function syncJob()
	if os.clock() < doneMoment.untilAt then
		local held = "DONE|" .. doneMoment.title .. "|" .. doneMoment.text
		if held ~= shownJob then
			shownJob = held
			HudGroups.right.set("job", {
				title = doneMoment.title,
				text = doneMoment.text,
				value = 100,
				label = Style.upper(Loc.source("DONE!")),
				done = true,
			})
		end
		return
	end
	local key = ""
	local hint = if hintText.Visible then hintText.Text else ""
	local value = math.floor(math.clamp(barFill.Size.X.Scale, 0, 1) * 100 + 0.5)
	if card.Visible then
		key = table.concat(
			{ tag.Text, goalText.Text, tostring(value), hint, tostring(skip.Visible) },
			"|"
		)
	end
	if key == shownJob then
		return
	end
	shownJob = key
	HudGroups.right.set(
		"job",
		if card.Visible
			then {
				title = tag.Text,
				text = goalText.Text,
				value = value,
				label = `{value}%`,
				reward = hint,
				skip = skip.Visible,
			}
			else nil
	)
end

---------------------------------------------------------------- first goal's CLAIM pop-up

-- shown the moment the first goal is done (player attribute "TutorialClaim"); the bar runs down to the
-- server's own claim (Config/Onboarding ClaimAutoAfter), so leaving it alone claims it too. That is also the
-- gamepad's way: selecting the button would take A away from driving mid-run
local claimWord = Loc.text("ClaimReward", { n = Onboarding.Rewards[Steps.Goal] })
-- the guide's kit pieces (the claim box, the tip): layout px from the whole screen
local claimGui = Style.gui("GuideKit", 7)
local claimModal = Style.modal(
	claimGui,
	PopSpec.claim({
		title = Style.upper(Loc.source("FIRST GOAL DONE!")),
		sub = "",
		key = Style.upper(claimWord),
		keySize = Style.keySize(claimWord, 384, { 24, 18, 12 }),
	}),
	"FirstGoalClaim",
	false
)
local claimBox = claimModal.cover
local claimButton = claimModal.refs.Main :: GuiButton
claimButton.Name = "TutorialClaim"
-- when it showed (0: not showing) and whether this one was pressed
local claimState = { shownAt = 0, sent = false }

---------------------------------------------------------------- the garage tour's box

-- over the bottom left of the garage sheet (the car page's picture), one page at a time: a title, a line, the
-- next car's money bar on the last page, and NEXT / DONE (gamepad Y)
local tourRefs: Style.Refs = {}
local tourBox = Style.build(
	gui,
	PopSpec.tour({ step = "", title = "", text = "", next = Style.upper(Loc.source("NEXT")) }),
	tourRefs
)
tourBox.AnchorPoint = Vector2.new(0, 1)
tourBox.ZIndex = 20
tourBox.Visible = false
local tourNext = tourRefs.TourNext :: GuiButton
-- which page (Config/Onboarding TourPages), whose car page it shows, and which pages were reported
local TOUR = Onboarding.TourPages
local tour = { page = 1, car = Vehicles.Starter, sent = {} :: { [string]: boolean } }

local function tourSend(page: string)
	if not tour.sent[page] then
		tour.sent[page] = true
		Net.waitFor("TutorialTour"):FireServer(page)
	end
end

---------------------------------------------------------------- markers

local Z_ARROW = 30 -- arrows sit above the sheets they point into

-- the block arrow pointing down (Config/Icons.Arrow, white so it takes the target's colour), centred on
-- `centre` in a square box `size` px wide; it turns about its middle
local function blockArrow(parent: Instance, centre: UDim2, size: number, z: number): ImageLabel
	local img = Style.image(parent, Icons.Arrow)
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = centre
	img.Size = UDim2.fromOffset(size, size)
	img.ZIndex = z
	return img
end

-- moved to the target every frame: the marker hangs from it
local anchor = Instance.new("Part")
anchor.Name = "GuideAnchor"
anchor.Anchored = true
anchor.CanCollide = false
anchor.CanQuery = false
anchor.CanTouch = false
anchor.CastShadow = false
anchor.Transparency = 1
anchor.Size = Vector3.one

-- the column of light over a far target (a ramp, a building)
local beacon = Instance.new("Part")
beacon.Name = "GuideBeacon"
beacon.Shape = Enum.PartType.Cylinder
beacon.Anchored = true
beacon.CanCollide = false
beacon.CanQuery = false
beacon.CanTouch = false
beacon.CastShadow = false
beacon.Material = Enum.Material.Neon
beacon.Size = Vector3.new(Onboarding.BeaconHeight, Onboarding.BeaconWidth, Onboarding.BeaconWidth)

-- the big arrow in the world: a fixed size on screen at any distance, its lower edge on the target
local arrow = Instance.new("BillboardGui")
arrow.Name = "GuideArrow"
arrow.Size = UDim2.fromOffset(190, 220)
arrow.SizeOffset = Vector2.new(0, 0.5)
arrow.AlwaysOnTop = true
arrow.LightInfluence = 0
arrow.MaxDistance = math.huge
arrow.Enabled = false
arrow.ResetOnSpawn = false
arrow.Adornee = anchor
arrow.Parent = playerGui -- a BillboardGui inside a ScreenGui never draws
local arrowHolder = Instance.new("Frame")
arrowHolder.BackgroundTransparency = 1
arrowHolder.AnchorPoint = Vector2.new(0.5, 1)
arrowHolder.Size = UDim2.fromOffset(170, 190)
arrowHolder.Position = UDim2.fromScale(0.5, 1)
arrowHolder.Parent = arrow
local arrowScale = Instance.new("UIScale")
arrowScale.Parent = arrowHolder
-- its tip at the holder's bottom, under the words
local arrowImage = blockArrow(arrowHolder, UDim2.new(0.5, 0, 1, -64), 150, 1)
local arrowText = label(arrowHolder, "", 38, BOLD, WHITE)
arrowText.Size = UDim2.new(1, 0, 0, 46)
Style.outline(arrowText, 3)

-- the same arrow pinned to the edge of the screen when the target is out of view, with how far it is
local edge = Instance.new("Frame")
edge.Name = "EdgePointer"
edge.BackgroundTransparency = 1
edge.AnchorPoint = Vector2.new(0.5, 0.5)
edge.Size = UDim2.fromOffset(150, 150)
edge.Visible = false
edge.ZIndex = Z_ARROW
edge.Parent = gui
local edgeTurn = Instance.new("Frame")
edgeTurn.BackgroundTransparency = 1
edgeTurn.AnchorPoint = Vector2.new(0.5, 0.5)
edgeTurn.Position = UDim2.fromScale(0.5, 0.5)
edgeTurn.Size = UDim2.fromScale(1, 1)
edgeTurn.ZIndex = Z_ARROW
edgeTurn.Parent = edge
local edgeImage = blockArrow(edgeTurn, UDim2.new(0.5, 0, 0.5, 16), 116, Z_ARROW)
local edgeScale = Instance.new("UIScale")
edgeScale.Scale = Callouts.EdgeScale
edgeScale.Parent = edgeTurn
local edgeText = label(edge, "", Callouts.EdgeTextSize, BOLD, WHITE)
edgeText.AnchorPoint = Vector2.new(0.5, 0.5)
edgeText.Position = UDim2.fromScale(0.5, 0.5)
edgeText.Size = UDim2.fromOffset(170, 24)
edgeText.ZIndex = Z_ARROW + 1
Style.outline(edgeText, 2)

-- the arrow at a button or sign to press
local press = Instance.new("Frame")
press.Name = "PressArrow"
press.BackgroundTransparency = 1
press.AnchorPoint = Vector2.new(0.5, 0.5)
press.Size = UDim2.fromOffset(90, 80)
press.Visible = false
press.ZIndex = Z_ARROW
press.Parent = gui
blockArrow(press, UDim2.fromScale(0.5, 0.5), 78, Z_ARROW).ImageColor3 = GOLD
local pressScale = Instance.new("UIScale")
pressScale.Parent = press

---------------------------------------------------------------- tips and celebrations

-- tips share the hint line above the speedometer (the Hud hides its key hint while a tip shows):
-- an asphalt strip with a yellow edge line and a yellow TIP tag
local tipRefs: Style.Refs = {}
local tipNode = PopSpec.tip({ tag = Style.upper(Loc.source("TIP")), text = "" }, Style.touch())
local tipBox = Style.build(claimGui, tipNode, tipRefs)
Style.pin(tipBox, 0.5, 1, -tipNode.w / 2, PopSpec.TipY)
tipBox.Visible = false
local tipToken = 0

-- a line in the player's language: English text (matched in the table) or a Loc.msg (src/shared/Loc)
local function say(l: TextLabel, text: string | Loc.Msg)
	l.AutoLocalize = false
	l.Text = Loc.resolve(text)
end

local function showTip(text: string)
	tipToken += 1
	local mine = tipToken
	Style.setText(tipRefs.Text, Loc.resolve(text))
	tipBox.Visible = true
	task.delay(Callouts.TipHold, function()
		if tipToken == mine then
			tipBox.Visible = false
		end
	end)
end

local cheer = Instance.new("Sound")
cheer.SoundId = "rbxasset://sounds/electronicpingshort.wav"
cheer.Volume = 0.8
cheer.Parent = gui

-- confetti from the top of the screen: ink-edged squares in the kit's colours
local function confetti()
	for _ = 1, Callouts.Confetti do
		local side = 3 * math.random(2, 4)
		local c = Instance.new("Frame")
		c.BorderSizePixel = 0
		c.BackgroundColor3 = INK
		c.Size = UDim2.fromOffset(side + 6, side + 6)
		c.Position = UDim2.new(math.random(), 0, 0, -20)
		c.ZIndex = 40
		c.Parent = gui
		local face = Instance.new("Frame")
		face.BorderSizePixel = 0
		face.BackgroundColor3 = CONFETTI[math.random(1, #CONFETTI)]
		face.Position = UDim2.fromOffset(3, 3)
		face.Size = UDim2.fromOffset(side, side)
		face.ZIndex = 40
		face.Parent = c
		local fall = TweenService:Create(
			c,
			TweenInfo.new(math.random(18, 32) / 10, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = UDim2.fromScale(c.Position.X.Scale + (math.random() - 0.5) * 0.3, 1.1) }
		)
		fall:Play()
		fall.Completed:Once(function()
			c:Destroy()
		end)
	end
end
Guide.confetti = confetti -- client/NewRide's moment

-- a cheer (Shared.Ui.PopSpec.cheer): big orange words popping in under the event sign, a line on an ink strip
local function showCelebrate(title: string | Loc.Msg, subtitle: string | Loc.Msg, plain: boolean?)
	-- never over an open sheet or pop-up: a step's banner is dropped, a cheer waits for the screen to clear
	if Style.covered(true) then
		if plain then
			return
		end
		local waited = 0
		while Style.covered(true) and waited < Callouts.CheerWait do
			waited += task.wait(Callouts.CheerPoll)
		end
		if Style.covered(true) then
			return
		end
	end
	cheer:Play()
	local words = Style.upper(Loc.resolve(title))
	local touch = Style.touch()
	local sizes = if touch then Callouts.CheerSizesTouch else Callouts.CheerSizes
	local size = sizes[#sizes]
	for _, try in sizes do
		if Kit.len(words) * try <= PopSpec.cheerWidth(touch) then
			size = try
			break
		end
	end
	local node = PopSpec.cheer({
		title = words,
		sub = Style.upper(Loc.resolve(subtitle)),
		size = size,
	}, touch)
	local holder = Style.build(gui, node)
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position =
		UDim2.new(0.5, 0, 0, if touch then Callouts.CheerTopTouch else Callouts.CheerTop)
	local scale = Instance.new("UIScale")
	scale.Scale = Callouts.SlamFrom
	scale.Parent = holder
	TweenService
		:Create(scale, TweenInfo.new(Callouts.SlamTime, Enum.EasingStyle.Back), { Scale = 1 })
		:Play()
	if not plain then
		confetti()
	end
	task.delay(Callouts.CheerHold, function()
		holder:Destroy()
	end)
end

-- waits its turn for the middle of the screen (Style.stage) so two moments never land at once
-- title, subtitle: English text or Loc.msg lines (the server sends either)
local function celebrate(title: string | Loc.Msg, subtitle: string | Loc.Msg)
	task.delay(Style.stage(Callouts.CheerHold), showCelebrate, title, subtitle)
end
Guide.celebrate = celebrate -- client/NewRide's cheer after the turntable

---------------------------------------------------------------- state

-- The person the HIT arrow points at: the nearest one standing within Onboarding.HitRange that the car can see
-- (a ray to them hits nothing of the map, so never someone inside a building or behind a wall). Looked for a
-- few times a second, not every frame.
local hitTarget = { at = 0, part = nil :: BasePart? }

-- nobody to hit for a moment: ask for a crowd ahead (at most one ask per Gap; the server checks it too)
local crowdAsk = { since = 0, seen = -math.huge, last = -math.huge }
local function askCrowd()
	local now = os.clock()
	if now - crowdAsk.seen > 1 then
		crowdAsk.since = now -- a new stretch with nobody in sight
	end
	crowdAsk.seen = now
	local H = Onboarding.HitCrowd
	if now - crowdAsk.since >= H.After and now - crowdAsk.last >= H.Gap then
		crowdAsk.last = now
		Net.waitFor("TutorialCrowd"):FireServer()
	end
end
local function nearestPedestrian(from: Vector3): BasePart?
	local now = os.clock()
	local kept = hitTarget.part
	if now - hitTarget.at < Onboarding.HitLookEvery and (kept == nil or kept.Parent ~= nil) then
		return kept
	end
	hitTarget.at = now
	hitTarget.part = nil
	local npcs = workspace:FindFirstChild("Npcs")
	if not npcs then
		return nil
	end
	local roots: { BasePart } = {}
	local distances: { number } = {}
	for _, npc in npcs:GetChildren() do
		local root = npc:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and not npc:GetAttribute("Down") then
			table.insert(roots, root)
			table.insert(distances, (root.Position - from).Magnitude)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local skipped: { Instance } = { npcs }
	local vehicles = workspace:FindFirstChild("Vehicles")
	if vehicles then
		table.insert(skipped, vehicles)
	end
	if player.Character then
		table.insert(skipped, player.Character)
	end
	params.FilterDescendantsInstances = skipped
	local eye = from + Vector3.new(0, Onboarding.HitEyeHeight, 0)
	local pick = Rules.hitTarget(distances, Onboarding.HitRange, Onboarding.HitLookMost, function(i)
		return workspace:Raycast(eye, roots[i].Position - eye, params) == nil
	end)
	hitTarget.part = if pick then roots[pick] else nil
	return hitTarget.part
end

-- the building nearest the player: its centre and roof line, measured once
type Spot = { centre: Vector3, top: number }
-- measured again every few seconds: buildings stream in and out round the player
local spots: { Spot }? = nil
local spotsAt = -math.huge
local function buildingSpots(): { Spot }
	if spots and os.clock() - spotsAt < 5 then
		return spots
	end
	spotsAt = os.clock()
	local found = {}
	local map = workspace:FindFirstChild("Map")
	local folder = map and map:FindFirstChild("Buildings")
	if folder then
		for _, b in folder:GetChildren() do
			if b:IsA("Model") then
				local cf, size = b:GetBoundingBox()
				if size.Y >= Onboarding.SmashMinHeight then
					table.insert(found, { centre = cf.Position, top = cf.Position.Y + size.Y / 2 })
				end
			end
		end
		spots = found
	end
	return found
end

local function nearestBuilding(from: Vector3, current: Spot?): Spot?
	local best, bestD = nil, math.huge
	for _, s in buildingSpots() do
		local d = (s.centre - from).Magnitude
		if s == current then
			d *= 0.7
		end
		if d < bestD then
			best, bestD = s, d
		end
	end
	return best
end

-- the first real step up: the cheapest car you don't own yet that costs at least the rookie-pay car (the
-- Sedan), at the price the garage shows. The Scooter and the Cart are cheaper but slower and weaker than the
-- free Hatchback, so they'd make a poor first buy; buying one still finishes the step.
local FIRST_BUY_MIN = (Vehicles.ById[Economy.RookieUntil] or { price = 0 }).price
local function cheapestCar(): (Vehicles.Vehicle?, number)
	local owned = "," .. ((player:GetAttribute("Owned") or "") :: string) .. ","
	local today = player:GetAttribute("CarOfDay")
	local best, bestPrice = nil, math.huge
	for _, v in Vehicles.List do
		if
			v.price >= math.max(FIRST_BUY_MIN, 1)
			and not string.find(owned, "," .. v.id .. ",", 1, true)
		then
			local price = DailyRules.price(
				v.id,
				v.price,
				if typeof(today) == "string" and today ~= "" then today else nil,
				DailyConfig.DiscountShare,
				DailyConfig.DiscountRound
			)
			if price < bestPrice then
				best, bestPrice = v, price
			end
		end
	end
	return best, bestPrice
end

local function eventOf(key: unknown): EventConfig.Event?
	for _, e in EventConfig.List do
		if e.key == key then
			return e
		end
	end
	return nil
end

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local stepStarted = os.clock()
local stepEntered = os.clock()
local eventWaitFrom: number? = nil -- seconds to the next event when the event step's wait first showed
local lastStep = -1
local lastCount = 0
local tipsShown: { [string]: boolean } = {}
local lastVehicle = ""
local buildingTarget: Spot? = nil
local scrolled = false -- the buy arrow's card was brought into view this time the garage opened

type Target = {
	at: Vector3, -- where the marker's tip goes
	text: string,
	color: Color3,
	beacon: Vector3?, -- ground point of the light column
}

-- the marker, the column and the edge pointer for this frame's target (nil hides them)
local function showTarget(target: Target?, root: BasePart?)
	local cam = workspace.CurrentCamera
	if not (target and root and cam) then
		arrow.Enabled = false
		edge.Visible = false
		beacon.Parent = nil
		anchor.Parent = nil
		return
	end
	local t = os.clock()
	anchor.Position = target.at
	anchor.Parent = workspace
	arrow.Enabled = true
	arrowImage.ImageColor3 = target.color
	arrowText.Text = target.text
	arrowHolder.Position = UDim2.new(0.5, 0, 1, (-14 + math.sin(t * 6) * 14) * Callouts.ArrowScale)
	arrowScale.Scale = Callouts.ArrowScale
		* math.clamp(cam.ViewportSize.Y / 720, 0.6, 1)
		* (1 + 0.06 * math.sin(t * 6))
	if target.beacon then
		beacon.Color = target.color
		beacon.CFrame = CFrame.new(target.beacon + Vector3.new(0, Onboarding.BeaconHeight / 2, 0))
			* CFrame.Angles(0, 0, math.pi / 2)
		-- thin it out once you're on top of it
		local near = (target.beacon - root.Position).Magnitude < Onboarding.BeaconNear
		beacon.Transparency = if near then 0.85 else 0.45 + 0.1 * math.sin(t * 4)
		beacon.Parent = workspace
	else
		beacon.Parent = nil
	end
	local p = cam:WorldToScreenPoint(target.at)
	local k = Style.scale()
	local size = gui.AbsoluteSize / k
	local e = Rules.edgePoint(p.X / k, p.Y / k, p.Z, size.X, size.Y, Onboarding.EdgeMargins)
	edge.Visible = not e.onScreen
	if edge.Visible then
		-- off the controls card and the speedometer, sliding along the edge it's on
		-- (the HUD's boxes are measured from the screen's top; this gui starts under Roblox's top bar)
		local keep = Style.keepClear()
		local o = gui.AbsolutePosition
		for _, r in keep do
			r.x, r.y, r.w, r.h = (r.x - o.X) / k, (r.y - o.Y) / k, r.w / k, r.h / k
		end
		local box = Onboarding.EdgeBox
		local ex, ey = Clear.slide(e.x, e.y, box, box, keep, size.X, size.Y, Onboarding.ClearGap)
		edge.Position = UDim2.fromOffset(ex, ey)
		edgeTurn.Rotation = e.angle
		-- the label sits on the screen side of the arrow, clear of its tip
		local away = math.rad(e.angle + 90)
		local gap = Callouts.EdgeTextGap
		edgeText.Position = UDim2.new(0.5, -math.cos(away) * gap, 0.5, -math.sin(away) * gap)
		edgeImage.ImageColor3 = target.color
		local metres = (target.at - root.Position).Magnitude / Vehicles.StudsPerMetre
		say(
			edgeText,
			Loc.msg("EdgeDistance", { text = Loc.src(target.text), m = math.floor(metres) })
		)
	end
end

-- the arrow at a button; under it when the button is in the top half of the screen, over it otherwise
-- fromSide: point in from the right (a button in a list row, whose text sits above and left of it)
local function showPress(target: GuiObject?, fromSide: (boolean | string)?)
	if not (target and target.Visible and target.AbsoluteSize.X > 0) then
		press.Visible = false
		return
	end
	local k = Style.scale()
	local at, s = target.AbsolutePosition / k, target.AbsoluteSize / k
	local under = at.Y + s.Y / 2 < gui.AbsoluteSize.Y / k / 2
	local bob = math.sin(os.clock() * 7) * 9
	press.Visible = true
	pressScale.Scale = 1
	if fromSide == "row" then
		-- a tile in a grid: a small arrow in the gap at its right edge, so the next tile's words stay readable
		pressScale.Scale = Callouts.RowArrowScale
		press.Rotation = 90
		press.Position = UDim2.fromOffset(
			at.X + s.X + Callouts.RowArrowOut + bob * Callouts.RowArrowScale,
			at.Y + s.Y / 2
		)
		return
	end
	if fromSide == "left" then
		press.Rotation = -90 -- pointing right, at the button's left edge
		press.Position = UDim2.fromOffset(at.X - 46 - bob, at.Y + s.Y / 2)
		return
	end
	if fromSide and at.X + s.X + 92 < gui.AbsoluteSize.X / k then
		press.Rotation = 90 -- the down arrow turned to point left, at the button's right edge
		press.Position = UDim2.fromOffset(at.X + s.X + 46 + bob, at.Y + s.Y / 2)
		return
	end
	press.Rotation = if under then 180 else 0
	press.Position =
		UDim2.fromOffset(at.X + s.X / 2, if under then at.Y + s.Y + 46 + bob else at.Y - 46 - bob)
end

-- a ScrollingFrame scrolls so a card button further down its list is on screen
local function bringIntoView(button: GuiObject)
	local list = button:FindFirstAncestorOfClass("ScrollingFrame")
	if not list then
		return
	end
	local over = button.AbsolutePosition.Y
		+ button.AbsoluteSize.Y
		- (list.AbsolutePosition.Y + list.AbsoluteSize.Y)
	if over > 0 then
		list.CanvasPosition += Vector2.new(0, over / Style.scale() + 40)
	end
end

local function glow(target: GuiObject?, on: boolean)
	if not target then
		return
	end
	local s = target:FindFirstChild("GuideGlow") :: UIStroke?
	if on and not s then
		s = Instance.new("UIStroke")
		s.Name = "GuideGlow"
		s.Color = GOLD
		s.Thickness = 3
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = target
	end
	if s then
		s.Enabled = on
		s.Transparency = 0.5 + 0.5 * math.sin(os.clock() * 6)
	end
end

local function vehicleTips(id: string)
	local v = Vehicles.ById[id]
	if not v or tipsShown[id] then
		return
	end
	tipsShown[id] = true
	local touch = UserInputService.TouchEnabled
	local text: string? = nil
	if Pad.console() then
		-- client/Drive's gamepad keys: B boost, X thruster, Y feature, LB/RB roll
		if Vehicles.has(v, "Jet") then
			text =
				"Hold B to jet upward; let go and you drop. Pull the stick back to jet backwards, hold LB/RB to roll, hold X for the rear jet."
		elseif Vehicles.has(v, "Thruster") then
			text = "Press X for a thruster burst."
		elseif Vehicles.has(v, "Taxi") then
			text = "Press Y to yell TAXI! Someone will come running..."
		elseif Vehicles.has(v, "Jingle") then
			text = "Press Y to turn the jingle on or off. While it plays, everyone wants ice cream."
		elseif Vehicles.has(v, "Cannon") then
			text = "Hold Y to blast people off their feet. It sprays where the camera looks."
		end
	elseif Vehicles.has(v, "Jet") then
		text = if touch
			then "Hold FLY to jet upward; let go and you drop. Steer as normal; hold ROLL L/R to roll, hold BOOST for the rear jet."
			else "Hold SHIFT to jet upward; let go and you drop. A/D steer, S jets backwards, hold Q/E to roll, hold R for the rear jet."
	elseif Vehicles.has(v, "Thruster") then
		text = if touch then "Tap BOOST for a thruster burst." else "Press R for a thruster burst."
	elseif Vehicles.has(v, "Taxi") then
		text = if touch
			then "Tap HORN to yell TAXI! Someone will come running..."
			else "Press G to yell TAXI! Someone will come running..."
	elseif Vehicles.has(v, "Jingle") then
		text = if touch
			then "Tap JINGLE to turn the tune on or off. While it plays, everyone wants ice cream."
			else "Press G to turn the jingle on or off. While it plays, everyone wants ice cream."
	elseif Vehicles.has(v, "Cannon") then
		text = if touch
			then "Hold WATER to blast people off their feet. It sprays where the camera looks."
			else "Aim with the mouse, hold the left button (or G) to blast people off their feet."
	end
	if text then
		showTip(text)
	end
end

local function update()
	local hud = playerGui:FindFirstChild("Hud")
	-- (on a touch screen the menu row may be folded: then its fold key stands in for both)
	local garageButton =
		HudGroups.reach(hud and hud:FindFirstChild("GarageButton", true) :: GuiObject?)
	local goalsButton =
		HudGroups.reach(hud and hud:FindFirstChild("GoalsButton", true) :: GuiObject?)
	local garage = hud and hud:FindFirstChild("Garage") :: GuiObject?
	local store = hud and hud:FindFirstChild("Store") :: GuiObject?
	local goalsGui = playerGui:FindFirstChild("Goals")
	local sheet = goalsGui and goalsGui:FindFirstChild("GoalsSheet") :: GuiObject?
	local garageOpen = garage ~= nil and garage.Visible
	local sheetOpen = sheet ~= nil and sheet.Visible
	local stepValue = (player:GetAttribute("Tutorial") or Steps.Done) :: number
	tourBox.Visible = false
	if not player:GetAttribute("DataReady") or player:GetAttribute("TutorialOffer") ~= nil then
		-- the offer card is up: nothing of the tutorial shows yet, and the step's banner waits for the answer
		card.Visible = false
		hintText.Visible = false
		showTarget(nil, nil)
		showPress(nil)
		return
	end
	if stepValue ~= lastStep then
		-- the step just done stays on the card a moment, with a check mark, before the next one
		local doneN, doneTotal = Rules.stepNumber(lastStep, Onboarding)
		local hold = 0
		if lastStep ~= 0 and doneN and stepValue ~= lastStep then
			hold = if stepValue == Steps.Done then Onboarding.CompleteHold else Onboarding.DoneHold
			doneMoment.untilAt = os.clock() + hold
			doneMoment.title =
				Loc.text("GuideStepTag", { n = tostring(doneN), total = tostring(doneTotal) })
			doneMoment.text = if stepValue == Steps.Done
				then Style.upper(Loc.source("TUTORIAL COMPLETE!"))
				else Loc.text("GuideStepDone", { n = tostring(doneN) })
			if stepValue == Steps.Done then
				confetti()
			end
		end
		lastStep = stepValue
		-- you're in the tutorial: the card's tag counts the steps, and each step opens with a banner
		local n, total = Rules.stepNumber(stepValue, Onboarding)
		say(
			tag,
			if n
				then Loc.msg("GuideStepTag", { n = tostring(n), total = tostring(total) })
				else "TUTORIAL"
		)
		local title = Onboarding.StepTitles[stepValue]
		-- (the garage tour's box carries its own step chip)
		if n and title and stepValue ~= Steps.Garage then
			task.delay(
				hold + Style.stage(Callouts.CheerHold),
				showCelebrate,
				Loc.msg("GuideStepBanner", { n = tostring(n), total = tostring(total) }),
				title,
				true
			)
		end
		stepStarted = os.clock()
		stepEntered = stepStarted
		-- the tour always opens on your own car: the one you're driving, else the starter
		tour.page, tour.sent = 1, {}
		local id = Drive.state.vehicleId
		tour.car = if Drive.state.driving
				and id ~= ""
				and Vehicles.ById[id]
			then id
			else Vehicles.Starter
	end
	local count = (player:GetAttribute("TutorialCount") or 0) :: number
	if count ~= lastCount then
		lastCount = count
		stepStarted = os.clock()
	end
	local stuck = os.clock() - stepStarted > Onboarding.HintAfter
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local touch = UserInputService.TouchEnabled
	local driving = Drive.state.driving

	card.Visible = true
	hintText.Visible = false
	local target: Target? = nil
	local pressTarget: GuiObject? = nil
	local pressFromSide: boolean | string = false
	local glowGarage = false
	local glowCard: string? = nil
	skip.Visible = Rules.canSkip(stepValue, Onboarding)
		and os.clock() - stepEntered > Onboarding.SkipAfter

	-- the steps played from the car: without one, back to the garage
	local function needCar(): boolean
		if driving then
			return false
		end
		glowGarage = true
		pressTarget = garageButton
		say(hintText, "Spawn your car from the GARAGE")
		hintText.Visible = true
		return true
	end

	if stepValue == Steps.Spawn then
		say(goalText, "Spawn your Hatchback from the GARAGE")
		barFill.Size = UDim2.fromScale(0, 1)
		glowGarage = true
		glowCard = Vehicles.Starter
		if not garageOpen then
			pressTarget = garageButton
		end
		if stuck then
			say(
				hintText,
				if Pad.console()
					then "Press D-pad right, pick GARAGE with A, then SPAWN"
					else "Tap GARAGE at the top left, then SPAWN"
			)
			hintText.Visible = true
		end
	elseif stepValue == Steps.Hits then
		say(goalText, Loc.msg("GuideHits", { goal = Onboarding.HitsGoal, n = count }))
		barFill.Size = UDim2.fromScale(math.clamp(count / Onboarding.HitsGoal, 0, 1), 1)
		local ped = root and nearestPedestrian(root.Position)
		local nobody = false
		if ped then
			target = { at = ped.Position + Vector3.new(0, 5, 0), text = "HIT!", color = C.red }
		else
			nobody = driving
		end
		if not driving then
			glowGarage = true
			say(hintText, "Spawn your car from the GARAGE")
			hintText.Visible = stuck
		elseif nobody then
			-- nobody in sight: the arrow never points through a wall, so say where people are, and ask for a
			-- few to gather on the road ahead (server/Onboarding, Config/Onboarding HitCrowd)
			say(hintText, "Drive along the road: people walk on the pavements")
			hintText.Visible = true
			askCrowd()
		elseif stuck or count == 0 then
			-- you start in the car: how to drive shows from the start until the first hit
			say(
				hintText,
				if Pad.console()
					then "Hold RT to drive, steer with the left stick. Aim for the arrow!"
					elseif touch then "Use the thumbstick to drive at the arrow"
					else "Hold W to drive, A/D to steer. Aim for the arrow!"
			)
			hintText.Visible = true
		end
	elseif stepValue == Steps.Smash then
		say(
			goalText,
			Loc.msg(
				"GuideSmash",
				{ n = math.min(count, Onboarding.SmashGoal), goal = Onboarding.SmashGoal }
			)
		)
		barFill.Size = UDim2.fromScale(math.clamp(count / Onboarding.SmashGoal, 0, 1), 1)
		if root then
			buildingTarget = nearestBuilding(root.Position, buildingTarget)
			local b = buildingTarget
			if b then
				target = {
					at = Vector3.new(b.centre.X, b.top + 4, b.centre.Z),
					text = "SMASH",
					color = C.pink,
					beacon = Vector3.new(b.centre.X, b.centre.Y, b.centre.Z),
				}
			end
		end
		if not needCar() and stuck then
			say(hintText, "Hit the walls at full speed")
			hintText.Visible = true
		end
	elseif stepValue == Steps.Garage then
		local page = TOUR[tour.page] or "Done"
		say(goalText, "Look around your GARAGE")
		barFill.Size = UDim2.fromScale(math.clamp((tour.page - 1) / (#TOUR - 1), 0, 1), 1)
		tourSend(page)
		-- the garage shows the picked car on its left: that is "your car's page" for the tour
		local onPage = garageOpen and Garage.tuning()
		local onCar = garageOpen and Garage.chosen() == tour.car
		-- a car's tile in the list; from a car's TUNE page, BACK first
		local function toRow(id: string): GuiObject?
			if onPage then
				return Garage.back()
			end
			if Garage.chosen() == id then
				return nil -- already picked
			end
			local row = Garage.row(id)
			if row and not scrolled then
				scrolled = true
				bringIntoView(row)
			end
			pressFromSide = if row ~= nil then "row" else false
			return row
		end
		-- the box goes in the sheet's bottom corner away from what the page talks about
		local boxRight = false
		local function boxSay(title: string | Loc.Msg, line: string | Loc.Msg, button: string)
			tourBox.Visible = true
			local n, total = Rules.stepNumber(stepValue, Onboarding)
			Style.setChip(
				tourRefs.Step :: GuiObject,
				Loc.text("GuideStepTag", { n = tostring(n or 0), total = tostring(total) })
			)
			Style.setText(tourRefs.Title, Loc.resolve(title))
			Style.setText(tourRefs.Text, Loc.resolve(line))
			Style.setKeyText(tourNext, Loc.resolve(button))
			tourRefs.Bar.Visible = false
		end
		if not garageOpen then
			glowGarage = true
			pressTarget = garageButton
		elseif page == "Open" then
			tour.page += 1
		elseif page == "Car" then
			if onCar then
				boxSay(
					"THIS IS YOUR CAR",
					"Upgrades and paint make every hit pay more. Next: the car you are saving for.",
					"NEXT"
				)
				-- your car is on the sheet's left: the box sits over the list
				boxRight = true
				pressTarget = tourNext
				pressFromSide = "left"
			else
				pressTarget = toRow(tour.car)
			end
		elseif page == "NextCar" then
			local car, price = cheapestCar()
			local cash = (player:GetAttribute("Money") or 0) :: number
			if car then
				pressTarget = toRow(car.id)
				boxSay(
					Loc.msg("TourNextCar", { car = string.upper(car.name) }),
					Loc.msg(if cash >= price then "TourNextCarBuy" else "TourNextCarSave", {
						cash = Style.money(cash),
						price = Style.money(price),
					}),
					"DONE"
				)
				tourRefs.Bar.Visible = true
				Style.setBar(tourRefs.Bar, math.clamp(cash / math.max(price, 1), 0, 1) * 100)
			else
				boxSay("YOUR GARAGE", "Every car you buy waits for you here.", "DONE")
				pressTarget = tourNext
				pressFromSide = "left"
			end
		end
		local sheetCard = Garage.card()
		if tourBox.Visible and sheetCard then
			local k = Style.scale()
			local o = gui.AbsolutePosition
			local at, size = (sheetCard.AbsolutePosition - o) / k, sheetCard.AbsoluteSize / k
			local x = if boxRight
				then at.X + size.X - PopSpec.TourGap - PopSpec.TourW
				else at.X + PopSpec.TourGap
			tourBox.Position = UDim2.fromOffset(x, at.Y + size.Y - PopSpec.TourGap)
		end
		-- in the garage the job card would sit on the sheet's BACK button; the tour box carries the step
		if garageOpen then
			card.Visible = false
		end
	elseif stepValue == Steps.Goal then
		local n = math.min(count, Onboarding.GoalHits)
		say(goalText, Loc.msg("GuideFirstGoal", { goal = Onboarding.GoalHits, n = n }))
		barFill.Size = UDim2.fromScale(n / Onboarding.GoalHits, 1)
		local ped = n < Onboarding.GoalHits and root and nearestPedestrian(root.Position)
		local nobody = false
		if ped then
			target = { at = ped.Position + Vector3.new(0, 5, 0), text = "HIT!", color = C.red }
		else
			nobody = driving
		end
		local onFoot = needCar() -- (its hint says to get the car back)
		if onFoot then
			hintText.Visible = true
		elseif nobody and n < Onboarding.GoalHits then
			say(hintText, "Drive along the road: people walk on the pavements")
			hintText.Visible = true
		elseif stuck then
			say(hintText, "Run over people to finish your first goal")
			hintText.Visible = true
		end
	elseif stepValue == Steps.Buy then
		local car, price = cheapestCar()
		local cash = (player:GetAttribute("Money") or 0) :: number
		if not car then
			say(goalText, "Buy a new ride from the GARAGE")
			barFill.Size = UDim2.fromScale(0, 1)
		elseif cash >= price then
			say(goalText, Loc.msg("GuideBuyNext", { car = car.name, price = Style.money(price) }))
			barFill.Size = UDim2.fromScale(1, 1)
		else
			say(
				goalText,
				Loc.msg(
					"GuideSaveUp",
					{ car = car.name, cash = Style.money(cash), price = Style.money(price) }
				)
			)
			barFill.Size = UDim2.fromScale(math.clamp(cash / price, 0, 1), 1)
			say(hintText, "Keep hitting people for cash, or SKIP this for now")
			hintText.Visible = stuck
		end
		if car and cash >= price then
			if garageOpen then
				glowCard = car.id
			else
				glowGarage = true
				pressTarget = garageButton
			end
		end
	elseif stepValue == Steps.Event then
		local phase = workspace:GetAttribute("EventPhase")
		local event = eventOf(workspace:GetAttribute("EventKey"))
		local endsAt = workspace:GetAttribute("EventEndsAt")
		local left = if typeof(endsAt) == "number" then endsAt - workspace:GetServerTimeNow() else 0
		if phase ~= "quiet" then
			eventWaitFrom = nil
		end
		if phase == "live" and event then
			say(goalText, Loc.msg("GuideEventLive", { event = Loc.src(event.title) }))
			barFill.Size = UDim2.fromScale(1, 1)
		elseif phase == "warn" and event then
			say(
				goalText,
				Loc.msg("GuideEventSoon", { event = Loc.src(event.title), time = clock(left) })
			)
			barFill.Size = UDim2.fromScale(1 - math.clamp(left / EventConfig.WarnSeconds, 0, 1), 1)
		else
			say(
				goalText,
				Loc.msg("GuideEventNext", { time = clock(left + EventConfig.WarnSeconds) })
			)
			-- the bar fills as the event's own clock runs down, from what was left when it first showed
			local toStart = left + EventConfig.WarnSeconds
			eventWaitFrom = math.max(eventWaitFrom or toStart, toStart, 1)
			barFill.Size = UDim2.fromScale(math.clamp(1 - toStart / eventWaitFrom, 0, 1), 1)
		end
		local signs = playerGui:FindFirstChild("EventBanner")
		local sign = signs and signs:FindFirstChild("Sign") :: GuiObject?
		local chip = signs and signs:FindFirstChild("EventChip") :: GuiObject?
		pressTarget = if chip and chip.Visible then chip else sign
	else
		-- the tutorial is over: the pinned goals take this spot
		card.Visible = false
	end

	-- the first goal's CLAIM pop-up: in from small when it shows, its bar running down to the auto-claim
	local claimReady = stepValue == Steps.Goal and player:GetAttribute("TutorialClaim") == true
	if not claimReady then
		claimState.shownAt, claimState.sent = 0, false
	elseif claimState.shownAt == 0 then
		claimState.shownAt = os.clock()
		Style.setText(claimModal.refs.Sub, Loc.text("FirstGoalSub", { goal = Onboarding.GoalHits }))
		claimModal.place()
		cheer:Play()
	end
	claimBox.Visible = claimReady and not claimState.sent
	if claimBox.Visible then
		local left = 1 - (os.clock() - claimState.shownAt) / Onboarding.ClaimAutoAfter
		Style.setBar(claimModal.refs.Bar, math.clamp(left, 0, 1) * 100)
		target = nil
		pressTarget = claimButton
		pressFromSide = true -- from above it would sit on the pop-up's title
	end

	-- sheets cover the card's corner and the world markers would only clutter them
	local storeOpen = store ~= nil and store.Visible
	if sheetOpen then
		card.Visible = false
	end
	if garageOpen or storeOpen or sheetOpen then
		target = nil
	end
	-- the nudge sits where the garage/store sheet opens: keep it out of the way while one is open
	if garageOpen or storeOpen then
		hintText.Visible = false
	end
	glow(garageButton, glowGarage and not garageOpen)
	if garage then
		if not garageOpen then
			scrolled = false
		end
		-- the car the step is about: glow its key once it is picked, else point at its tile (or BACK from a
		-- TUNE page)
		if glowCard ~= nil then
			local picked = garageOpen and Garage.chosen() == glowCard and not Garage.tuning()
			local action = Garage.action()
			glow(action, picked)
			if garageOpen and (stepValue == Steps.Buy or stepValue == Steps.Spawn) then
				local row = if picked
					then nil
					elseif Garage.tuning() then Garage.back()
					else Garage.row(glowCard)
				local at = row or action
				if at then
					if not scrolled then
						scrolled = true
						bringIntoView(at)
					end
					pressTarget = at
					-- a small arrow at the key's or tile's side: from above it would cover the car's stats
					pressFromSide = "row"
				end
			end
		else
			glow(Garage.action(), false)
		end
	end
	-- a card over the screen (the Starter Pack, the "need more money" card) has the player's attention: no
	-- arrow on top of it
	local upsell = hud and hud:FindFirstChild("Upsell") :: GuiObject?
	local starter = hud and hud:FindFirstChild("StarterCard") :: GuiObject?
	if (upsell and upsell.Visible) or (starter and starter.Visible) then
		pressTarget = nil
	end
	showTarget(target, root)
	showPress(pressTarget, pressFromSide)
	-- an arrow under a menu tab lands on the card: the card (and its hint) step down out of its way
	local drop = if press.Visible
			and (pressTarget == garageButton or pressTarget == goalsButton)
		then Onboarding.TabArrowDrop
		else 0
	card.Position = UDim2.fromOffset(14, CARD_TOP + drop)
	hintText.Position = UDim2.fromOffset(18, HINT_TOP + drop)

	local id = Drive.state.vehicleId
	if Drive.state.driving and id ~= lastVehicle then
		lastVehicle = id
		vehicleTips(id)
	elseif not Drive.state.driving then
		lastVehicle = ""
	end
end

function Guide.start()
	RunService.RenderStepped:Connect(syncJob)
	Net.waitFor("Celebrate").OnClientEvent:Connect(celebrate)
	Style.onTap(claimButton, function()
		claimState.sent = true
		claimBox.Visible = false
		Net.waitFor("TutorialClaim"):FireServer()
	end)
	local function skipStep()
		skip.Visible = false
		stepEntered = os.clock()
		Net.waitFor("TutorialSkip"):FireServer(player:GetAttribute("Tutorial"))
	end
	Style.onTap(skip, skipStep)
	HudGroups.right.onTap("SkipStep", skipStep)
	-- the garage tour: NEXT goes to the next page, DONE (the last) ends the step
	local function tourOn()
		if not tourBox.Visible then
			return
		end
		tour.page += 1
		if TOUR[tour.page] == "Done" then
			tourSend("Done")
		end
	end
	Style.onTap(tourNext, tourOn)
	Pad.press(tourNext, Enum.KeyCode.ButtonY, tourOn)
	Pad.press(skip, Enum.KeyCode.DPadDown, skipStep) -- gamepad: D-pad down while SKIP shows
	RunService.RenderStepped:Connect(update)
end

return Guide
