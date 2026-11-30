--!strict
-- Daily and weekly challenges on the client (server/ChallengeService, Config/Challenges):
-- - their section at the top of the GOALS sheet: today's three with a countdown to the new ones, this week's one,
--   and the chests waiting to be opened, each with an OPEN button (Goals.luau reads Challenges.sections);
-- - the chest pop-up: the chest shakes, flashes and shows what it held;
-- - on join, a card saying today's challenges are new (or that chests are waiting), through the Popups queue,
--   and a mark on the GOALS tab until the sheet is opened (or while chests wait).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Cfg = require(ReplicatedStorage.Shared.Config.Challenges)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local PaintConfig = require(ReplicatedStorage.Shared.Config.Paints)
local Rules = require(ReplicatedStorage.Shared.Rules.Challenges)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local HudGroups = require(script.Parent.HudGroups)
local Pad = require(script.Parent.Pad)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Popups = require(script.Parent.Popups)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer

local Challenges = {}

type View = {
	id: string,
	kind: string,
	text: string,
	target: number,
	car: string?,
	progress: number,
	done: boolean,
}
type State = {
	daily: { View },
	dailyEnds: number,
	weekly: { View },
	weeklyEnds: number,
	chests: { Daily: number, Weekly: number },
	day: number,
}

local state: State? = nil
local clockOffset = 0
local changed = Instance.new("BindableEvent")
Challenges.changed = changed.Event -- the section's rows or chests changed: the sheet rebuilds
Challenges.onOpenGoals = nil :: (() -> ())? -- set by init: opens the GOALS sheet

-- the rows built in the sheet, updated in place while only progress moves
local seen = { sheet = false, nudged = false }

local function fmt(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local d, h, m =
		math.floor(seconds / 86400), math.floor(seconds / 3600) % 24, math.floor(seconds / 60) % 60
	if d > 0 then
		return string.format("%dd %dh", d, h)
	elseif h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%d:%02d", m, seconds % 60)
end

local function number(n: number): string
	if n ~= math.floor(n) then
		return string.format("%.1f", n)
	elseif n >= 1000 then
		return string.format("%.1fk", n / 1000)
	end
	return tostring(n)
end

-- each template's Lines.csv key: its own line, or Challenge_<id>
local lineKeys: { [string]: string } = {}
for _, slot in Cfg.Daily.Slots do
	for _, t in slot do
		lineKeys[t.id] = t.line or ("Challenge_" .. t.id)
	end
end
for _, t in Cfg.Weekly do
	lineKeys[t.id] = t.line or ("Challenge_" .. t.id)
end

-- a challenge's line in the player's language, with its target and car
local function line(v: View): string
	local key = lineKeys[v.id]
	if not key then
		return v.text
	end
	local car = if v.car and Vehicles.ById[v.car] then Vehicles.ById[v.car].name else ""
	local out = Loc.text(key, { n = tostring(v.target), car = car })
	return if out == key then v.text else out
end

---------------- the GOALS sheet's section

function Challenges.shape(): string
	local s = state
	if not s then
		return "none"
	end
	local parts = { tostring(s.day), tostring(s.chests.Daily), tostring(s.chests.Weekly) }
	for _, list in { s.daily, s.weekly } do
		for _, v in list do
			table.insert(parts, `{v.id}:{v.target}:{v.done}`)
		end
	end
	return table.concat(parts, "|")
end

-- chests waiting to be opened
function Challenges.chests(): number
	local s = state
	return if s then s.chests.Daily + s.chests.Weekly else 0
end

local function challengeRow(v: View, prize: string): SheetSpec.GoalRow
	local row: SheetSpec.GoalRow = {
		id = v.id,
		icon = if v.done then "check" else "flag",
		kind = if v.done then "own" else "p",
		text = Style.upper(line(v)),
	}
	if v.done then
		row.chip = Style.upper(Loc.source("DONE"))
	else
		row.value = math.clamp(v.progress / math.max(v.target, 1), 0, 1) * 100
		row.label = `{number(v.progress)}/{number(v.target)}`
		row.prize = prize
	end
	return row
end

local function chestRow(set: "Daily" | "Weekly", count: number): SheetSpec.GoalRow
	local holds = if set == "Daily"
		then Loc.text(
			"ChestDailyHolds",
			{ pct = tostring(math.floor(Rules.odds("Daily", Cfg).paint * 100 + 0.5)) }
		)
		else Loc.text(
			"ChestWeeklyHolds",
			{ n = Style.money(Cfg.Chests.Weekly.Cash[1].amount) }
		)
	local name = Loc.source(if set == "Daily" then "DAILY CHEST" else "WEEKLY CHEST")
	return {
		id = "Open" .. set,
		icon = "chest",
		kind = "o",
		text = Style.upper(`{name} x{count}: {holds}`),
		key = Style.upper(Loc.source("Open chest")),
		keyStyle = "o",
	}
end

local function untilText(ends: number): string
	return fmt(ends - (os.time() + clockOffset))
end

-- The CHALLENGES tab's sections (Shared.Ui.SheetSpec.goals): today's challenges and this week's, each with its
-- bar and the chest it gives, then the chests waiting (their keys' ids are "OpenDaily" and "OpenWeekly").
function Challenges.sections(): { SheetSpec.GoalSection }
	local s = state
	if not s then
		return {}
	end
	local today: SheetSpec.GoalSection = {
		head = Style.upper(Loc.source("CHALLENGES")),
		right = Style.upper(Loc.text("GoalsNewIn", { time = untilText(s.dailyEnds) })),
		rows = {},
	}
	if s.chests.Daily > 0 then
		table.insert(today.rows, chestRow("Daily", s.chests.Daily))
	end
	for _, v in s.daily do
		table.insert(today.rows, challengeRow(v, "chest"))
	end
	local week: SheetSpec.GoalSection = {
		head = Style.upper(Loc.source("THIS WEEK")),
		right = Style.upper(Loc.text("GoalsEndsIn", { time = untilText(s.weeklyEnds) })),
		rows = {},
	}
	if s.chests.Weekly > 0 then
		table.insert(week.rows, chestRow("Weekly", s.chests.Weekly))
	end
	for _, v in s.weekly do
		table.insert(week.rows, challengeRow(v, "chest"))
	end
	return { today, week }
end

-- everything the rows show except the clocks: the sheet rebuilds when it changes
function Challenges.key(): string
	local s = state
	if not s then
		return "none"
	end
	local parts = { Challenges.shape() }
	for _, list in { s.daily, s.weekly } do
		for _, v in list do
			table.insert(parts, number(v.progress))
		end
	end
	return table.concat(parts, "|")
end

function Challenges.sheetOpened()
	seen.sheet = true
end

---------------- the chest card

-- the pop-up (Shared.Ui.PopSpec.chest): the chest shakes on its stage until the server says what was inside,
-- then a flash, and the prize in its place (a paint's colour or cash), its name, a line and NICE!
local gui = Style.gui("ChestCard", 7)
local TITLES = { Daily = "DAILY CHEST", Weekly = "WEEKLY CHEST" }
local chestModal = Style.modal(
	gui,
	PopSpec.chest({
		title = Style.upper(Loc.source(TITLES.Weekly)),
		big = "",
		small = "",
		nice = Style.upper(Loc.source("NICE!")),
	}),
	"ChestCard"
)
local card = chestModal.cover
local chestRefs = chestModal.refs
local stage = chestRefs.Stage
local STAGE = PopSpec.ChestStage
local nice = chestRefs.Main :: GuiButton
nice.Name = "Nice"
-- the chest (12 art px at 12 layout px each), turning about its middle while it shakes
local chest = Style.icon(stage, "chest", STAGE - 24)
chest.AnchorPoint = Vector2.new(0.5, 0.5)
chest.Position = UDim2.fromOffset(STAGE / 2, STAGE / 2)
local swatch =
	Style.build(stage, Kit.box(0, 0, STAGE, STAGE, "#ffffff", { step = 2, shine = true }))
local cashIcon = Style.icon(stage, "cash", STAGE - 24)
cashIcon.Position = UDim2.fromOffset(12, 12)
local flash = Instance.new("Frame")
flash.Name = "Flash"
flash.AnchorPoint = Vector2.new(0.5, 0.5)
flash.Position = UDim2.fromScale(0.5, 0.5)
flash.BackgroundColor3 = Style.colors.yellow
flash.BorderSizePixel = 0
flash.Visible = false
flash.ZIndex = 5
flash.Parent = stage

local opening = { set = "", token = 0, startedAt = 0, shown = false }

local function resetChest()
	chest.Visible = true
	chest.Rotation = 0
	swatch.Visible = false
	cashIcon.Visible = false
	flash.Visible = false
	chestRefs.Star1.Visible = false
	chestRefs.Star2.Visible = false
	chestRefs.Big.Visible = false
	chestRefs.Small.Visible = false
	nice.Visible = false
	opening.shown = false
end

local function closeCard()
	card.Visible = false
	opening.token += 1
end
Style.onTap(nice, closeCard)
Pad.menu(card, {
	first = function()
		return nice
	end,
	close = closeCard,
})

-- open a chest of `set`: the card comes up shaking until the server says what was inside
function Challenges.open(set: "Daily" | "Weekly")
	local s = state
	if not s or s.chests[set] <= 0 or card.Visible then
		return
	end
	opening.set = set
	opening.token += 1
	opening.startedAt = os.clock()
	local token = opening.token
	resetChest()
	Style.setText(chestRefs.Title, Loc.source(TITLES[set]))
	chestModal.place()
	card.Visible = true
	Net.waitFor("OpenChest"):FireServer(set)
	-- shake while waiting
	task.spawn(function()
		local t = 0
		while opening.token == token and not opening.shown and t < Cfg.ChestCard.GiveUp do
			t += task.wait()
			chest.Rotation = math.sin(t * Cfg.ChestCard.ShakeSpeed)
				* math.min(t * Cfg.ChestCard.ShakeGrow, Cfg.ChestCard.ShakeMax)
		end
		chest.Rotation = 0
		if opening.token == token and not opening.shown then
			closeCard() -- no answer: nothing was opened
		end
	end)
end

local function reveal(set: string, cash: number, paintId: string)
	if not card.Visible or set ~= opening.set then
		return
	end
	local token = opening.token
	-- shake a moment at least, so the burst lands
	local wait = Cfg.ChestCard.MinShake - (os.clock() - opening.startedAt)
	if wait > 0 then
		task.wait(wait)
	end
	if opening.token ~= token then
		return
	end
	flash.Visible = true
	flash.Size = UDim2.fromOffset(24, 24)
	flash.BackgroundTransparency = 0
	TweenService:Create(
		flash,
		TweenInfo.new(Cfg.ChestCard.Flash),
		{ Size = UDim2.fromOffset(STAGE, STAGE), BackgroundTransparency = 1 }
	):Play()
	task.wait(Cfg.ChestCard.Flash)
	if opening.token ~= token then
		return
	end
	opening.shown = true
	chest.Visible = false
	local paint = PaintConfig.ById[paintId]
	cashIcon.Visible = paint == nil
	swatch.Visible = paint ~= nil
	if paint then
		local rgb = paint.rgb or { 255, 255, 255 }
		Style.setBox(swatch, Color3.fromRGB(rgb[1], rgb[2], rgb[3]))
		Style.setText(chestRefs.Big, Loc.source(paint.name))
		Style.setTextColour(chestRefs.Big, "w")
		Style.setText(
			chestRefs.Small,
			if cash > 0
				then Loc.text("ChestPaintAndCash", { n = Style.money(cash) })
				else Loc.source("New paint! Put it on any car in the GARAGE")
		)
	else
		Style.setText(chestRefs.Big, "+" .. Style.money(cash))
		Style.setTextColour(chestRefs.Big, "y")
		Style.setText(chestRefs.Small, "")
	end
	chestRefs.Big.Visible = true
	chestRefs.Small.Visible = true
	chestRefs.Star1.Visible = true
	chestRefs.Star2.Visible = true
	nice.Visible = true
end

---------------- the join card and the GOALS tab mark

-- the pop-up (Shared.Ui.PopSpec.nudge): today's challenges as rows, GOALS and LATER
local NUDGE_ROWS = 3
local ngui = Style.gui("ChallengeNudge", 5)
local nudgeRows = table.create(NUDGE_ROWS, "")
local nudgeModal = Style.modal(
	ngui,
	PopSpec.nudge({
		title = Style.upper(Loc.source("DAILY CHALLENGES")),
		sub = "",
		rows = nudgeRows,
		go = Style.upper(Loc.source("GOALS")),
		later = Style.upper(Loc.source("LATER")),
	}),
	"NudgeCard"
)
local nudge = nudgeModal.cover
local nudgeRefs = nudgeModal.refs
local nGo = nudgeRefs.Main :: GuiButton
nGo.Name = "NudgeGoals"
local nLater = nudgeRefs.Quiet :: GuiButton
nLater.Name = "NudgeLater"
Style.onTap(nudgeRefs.Close :: GuiButton, function()
	nudge.Visible = false
	Popups.snooze("Challenges")
end)
Style.onTap(nGo, function()
	nudge.Visible = false
	if Challenges.onOpenGoals then
		Challenges.onOpenGoals()
	end
end)
Style.onTap(nLater, function()
	nudge.Visible = false
end)
Pad.menu(nudge, {
	first = function()
		return nGo
	end,
	close = function()
		nudge.Visible = false
	end,
})

local function fresh(s: State): boolean
	for _, v in s.daily do
		if v.done or v.progress > 0 then
			return false
		end
	end
	return true
end

local function waiting(s: State): number
	return s.chests.Daily + s.chests.Weekly
end

-- once a session, after the tutorial: today's challenges are untouched, or chests wait
local function maybeNudge()
	local s = state
	if
		seen.nudged
		or not s
		or not OnboardingRules.tutorialOver(
			player:GetAttribute("Tutorial"),
			player:GetAttribute("TutorialOffer"),
			Onboarding
		)
	then
		return
	end
	local chests = waiting(s)
	if not fresh(s) and chests == 0 then
		return
	end
	seen.nudged = true
	Popups.want("Challenges", 3, function()
		-- the words as things stand when it opens: chests first, else today's challenges
		local now = state or s
		local count = waiting(now)
		Style.setText(
			nudgeRefs.Sub,
			if count > 0
				then Loc.text("ChestsWaiting", { n = tostring(count) })
				else Loc.text("ChallengesNew", { n = tostring(#now.daily) })
		)
		for i = 1, NUDGE_ROWS do
			local v = now.daily[i]
			nudgeRefs["RowTile" .. i].Visible = v ~= nil
			if v then
				Style.setText(nudgeRefs["Row" .. i], line(v))
			end
		end
		nudgeModal.place()
		nudge.Visible = true
	end, function()
		nudge.Visible = false
	end, function()
		return nudge.Visible
	end)
end

-- a mark on the GOALS tab: chests wait, or today's challenges are new and the sheet wasn't opened yet
local function updateMark()
	local s = state
	HudGroups.badge(
		"Goals",
		if s ~= nil and (waiting(s) > 0 or (fresh(s) and not seen.sheet)) then "!" else nil
	)
end

function Challenges.start()
	Net.waitFor("Challenges").OnClientEvent:Connect(function(newState, serverNow)
		if typeof(newState) ~= "table" or typeof(newState.daily) ~= "table" then
			return
		end
		local before = Challenges.shape()
		local s = newState :: State
		if state and state.day ~= s.day then
			seen.sheet = false -- a new day: new challenges to see
		end
		state = s
		if typeof(serverNow) == "number" then
			clockOffset = serverNow - os.time()
		end
		-- the sheet redraws when the rows changed; it reads progress itself (Challenges.key)
		if Challenges.shape() ~= before then
			changed:Fire()
		end
		maybeNudge()
		updateMark()
	end)
	Net.waitFor("ChestPrize").OnClientEvent:Connect(function(set, cash, paint)
		if typeof(set) == "string" and typeof(cash) == "number" and typeof(paint) == "string" then
			task.spawn(reveal, set, cash, paint)
		end
	end)
	player:GetAttributeChangedSignal("Tutorial"):Connect(maybeNudge)
	local last = 0
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - last < 0.5 then
			return
		end
		last = now
		updateMark()
	end)
end

return Challenges
