--!strict
-- The event sign (top centre, Shared.Ui.HudSpec): blue with a clock and a countdown while quiet, orange and
-- blinking before an event starts, red with LIVE and the time left while it runs. A tap folds it to a small chip
-- and back (kept for the session). A big title flies in when an event starts. During a contest two lines under
-- the sign show the leader and your own place (the Contest remote, once a second; computers only).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Config = require(ReplicatedStorage.Shared.Config.Events)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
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
local lines: { obj: { GuiObject }, refs: Style.Refs, shape: string } =
	{ obj = {}, refs = {}, shape = "" }

local function clearLines()
	for _, o in lines.obj do
		o:Destroy()
	end
	lines.obj, lines.refs, lines.shape = {}, {}, ""
end

local function hideSign()
	if built.obj then
		built.obj:Destroy()
		built.obj, built.shape = nil, ""
	end
	clearLines()
end

-- the contest lines: the leader, then you
local function showStandings(event: Config.Event, live: boolean)
	local c = event.contest
	local s = standings
	local compact = HudSpec.signCompact(TOUCH, (Style.screen()))
	if compact or folded or not live or not c or not s or s.key ~= event.key then
		clearLines()
		return
	end
	local lead = s.top[1]
	local leader, you
	if lead then
		leader = Loc.text("ContestLeader", {
			place = Loc.ordinal(1),
			name = string.sub(lead.name, 1, 20),
			amount = Loc.amount(lead.score, c.unit),
		})
		you = if s.place > 0
			then Loc.text("ContestYou", { place = Loc.ordinal(s.place), count = s.count })
			else Loc.source("YOU: NOT SCORED YET")
	else
		leader, you = Loc.source("NO SCORES YET: BE THE FIRST!"), ""
	end
	local shape = tostring(Style.scale())
	if lines.shape ~= shape then
		clearLines()
		lines.shape = shape
		for _, n in HudSpec.standings(leader, you, Style.scale()) do
			table.insert(lines.obj, Style.mount(gui, n, lines.refs))
		end
	end
	Style.setText(lines.refs.Leader, leader)
	Style.setText(lines.refs.You, you)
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
	-- a calm first screen: the sign waits for the tutorial's event step (Rules/Onboarding.shows)
	local stepNow = (player:GetAttribute("Tutorial") or 0) :: number
	if not OnboardingRules.shows("events", 0, 0, stepNow, Onboarding.FirstScreen, Onboarding) then
		hideSign()
		lastPhase, lastKey = phase, key :: string
		return
	end
	local left = endsAt - workspace:GetServerTimeNow()
	-- a player in the tutorial isn't interrupted by the big title (the sign still shows it); from the
	-- tutorial's event step, its last, the title plays
	local step = (player:GetAttribute("Tutorial") or 0) :: number
	local inTutorial = not OnboardingRules.reached(step, Onboarding.Steps.Event, Onboarding)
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
	showStandings(event, phase == "live")
end

function EventBanner.start()
	Popups.addBusy(function()
		return os.clock() < titleUntil
	end)
	Net.waitFor("Contest").OnClientEvent:Connect(function(state: Standings)
		standings = state
	end)
	RunService.RenderStepped:Connect(function()
		update()
	end)
end

return EventBanner
