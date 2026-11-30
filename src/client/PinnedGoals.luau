--!strict
-- Pinned goals: up to three rows in the HUD's right column under the next car (client/HudGroups), each with its
-- set's icon, the goal, and a bar with its count (a click unpins it on a computer). Pins are picked in the
-- goals sheet (Goals calls toggle); the server goal and one hourly goal are pinned for you until you change
-- them. A finished hourly/daily pin shows DONE for a moment, then moves to its set's next goal; the server
-- goal's card counts down to its end, then shows DONE (or a wait) and the time to the next server goal
-- (Rules/Pins). Pins last the session. Hidden during the tutorial and while the goals sheet is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Loc = require(ReplicatedStorage.Shared.Loc)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local QuestConfig = require(ReplicatedStorage.Shared.Config.Quests)
local ServerGoals = require(ReplicatedStorage.Shared.Config.ServerGoals)
local Pins = require(ReplicatedStorage.Shared.Rules.Pins)
local HudGroups = require(script.Parent.HudGroups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local C = Style.colors
local CFG = QuestConfig.Pins

local PinnedGoals = {}

type GoalView = { text: string, target: number, reward: number, progress: number, done: boolean }
type SetView = { goals: { GoalView }, endsAt: number }

PinnedGoals.colors = table.freeze({ Hourly = C.blue, Daily = C.red, Server = C.yellow })

local ICONS = table.freeze({ Hourly = "clock", Daily = "flag", Server = "people" })

local sets: { [string]: SetView } = {}
local serverSet: SetView? = nil -- the shared server goal (its own remote); no goals = between goals
local clockOffset = 0 -- server unix time minus local unix time
local pins: { Pins.Pin } = {}
local touched = false -- the player pinned or unpinned something: no more default pins
local doneAt: { [string]: number } = {} -- pin key -> when its goal was first seen finished
local sheetOpen = false
local changed = Instance.new("BindableEvent")
PinnedGoals.changed = changed.Event -- fires when the pins change (the sheet redraws its pin buttons)

local function keyOf(p: Pins.Pin): string
	return `{p.set}:{p.index}:{p.endsAt}`
end

local function keysOf(list: { Pins.Pin }): string
	local keys = {}
	for _, p in list do
		table.insert(keys, keyOf(p))
	end
	return table.concat(keys, ",")
end

-- a push-pin icon, tinted. Tint it with PinnedGoals.tintPin.
function PinnedGoals.pinIcon(parent: Instance, size: number, color: Color3): ImageLabel
	local icon = Style.icon(parent, "pin", size, color)
	icon.Name = "PinIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.ZIndex = 4
	return icon
end

function PinnedGoals.tintPin(icon: ImageLabel, color: Color3)
	icon.ImageColor3 = color
end

local function shortNumber(n: number): string
	if n >= 10000 then
		return string.format("%.0fk", n / 1000)
	elseif n >= 1000 then
		return string.format("%.1fk", n / 1000)
	end
	return tostring(math.floor(n))
end

---------------------------------------------------------------- rows

-- what a server pin shows while there's no goal (between one goal and the next)
local WAITING: GoalView = {
	text = "Next server goal soon",
	target = 1,
	progress = 0,
	reward = ServerGoals.Reward,
	done = false,
}

local function goalOf(p: Pins.Pin): GoalView?
	local s = sets[p.set]
	if s and #s.goals == 0 and Pins.Waits[p.set] then
		return WAITING
	end
	return s and s.goals[p.index]
end

local function fmt(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- the bar's label: the count, DONE with the reward, or the server goal's clock
local function labelOf(p: Pins.Pin, g: GoalView): string
	local s = sets[p.set]
	if p.set == "Server" and s then
		local left = fmt(s.endsAt - (os.time() + clockOffset))
		return if g.done or g == WAITING
			then Loc.text("PinnedServerNext", { time = left })
			else Loc.text("PinnedServer", { time = left })
	end
	return if g.done
		then Loc.text("PinnedDone", { n = shortNumber(g.reward) })
		else `{shortNumber(g.progress)}/{shortNumber(g.target)}`
end

-- hand the pinned goals to the right column; it redraws only when they change
local shownKey = ""
local shownPins: { Pins.Pin } = {}
local function show(visible: boolean)
	local list = {}
	local key = { tostring(visible) }
	shownPins = {}
	if visible then
		for _, p in pins do
			local g = goalOf(p)
			if g then
				local row = {
					icon = ICONS[p.set] or "flag",
					text = Loc.goal(g, p.set == "Server"),
					value = math.floor(math.clamp(g.progress / math.max(g.target, 1), 0, 1) * 100),
					label = labelOf(p, g),
					style = if g.done then "g" else "o",
				}
				table.insert(list, row)
				table.insert(shownPins, p)
				table.insert(key, `{row.text}:{row.value}:{row.label}:{row.style}`)
			end
		end
	end
	local joined = table.concat(key, "|")
	if joined ~= shownKey then
		shownKey = joined
		HudGroups.right.set("goals", list)
	end
end

---------------------------------------------------------------- pins

-- finished pins stay on DONE for a moment before they move on: until then the rules see them unfinished
local function settle()
	local now = os.clock()
	sets.Server = serverSet
	local view: Pins.Sets = {}
	for name, s in sets do
		local goals = {}
		for i, g in s.goals do
			local done = g.done
			if done then
				for _, p in pins do
					if p.set == name and p.index == i and p.endsAt == s.endsAt then
						local k = keyOf(p)
						doneAt[k] = doneAt[k] or now
						done = now - doneAt[k] >= CFG.FlashSeconds
					end
				end
			end
			goals[i] = { done = done }
		end
		view[name] = { goals = goals, endsAt = s.endsAt }
	end
	local before = keysOf(pins)
	pins = Pins.advance(pins, view)
	if not touched then
		-- the defaults: one hourly/daily goal whenever none is pinned, and the server goal on top
		local own = 0
		for _, p in pins do
			if p.set ~= "Server" then
				own += 1
			end
		end
		if own == 0 then
			for _, p in Pins.default(view, CFG.Default) do
				table.insert(pins, p)
			end
		end
		local s = view.Server
		if CFG.Server and s and not Pins.isPinned(pins, "Server", 1) and #pins < CFG.Max then
			table.insert(pins, 1, { set = "Server", index = 1, endsAt = s.endsAt })
		end
	end
	if keysOf(pins) ~= before then
		changed:Fire()
	end
end

function PinnedGoals.isPinned(set: string, index: number): boolean
	return Pins.isPinned(pins, set, index)
end

function PinnedGoals.count(): number
	return #pins
end

-- pins or unpins a goal; returns what happened ("pinned" | "unpinned" | "full")
function PinnedGoals.toggle(set: string, index: number): string
	local s = sets[set]
	if not s then
		return "full"
	end
	local what
	pins, what = Pins.toggle(pins, set, index, s.endsAt, CFG.Max)
	if what ~= "full" then
		touched = true
		changed:Fire()
	end
	return what
end

-- the shared server goal, whenever the server sends it (nil before the first one)
function PinnedGoals.setServer(set: SetView?, serverNow: number?)
	serverSet = set
	if serverNow then
		clockOffset = serverNow - os.time()
	end
	settle()
end

-- the player's goal sets, whenever the server sends them
function PinnedGoals.setGoals(newSets: { [string]: SetView })
	sets = {}
	for _, name in Pins.Order do
		local s = newSets[name]
		if typeof(s) == "table" then
			sets[name] = s
		end
	end
	settle()
end

function PinnedGoals.setSheetOpen(on: boolean)
	sheetOpen = on
end

function PinnedGoals.start()
	-- a click on a row unpins it (mouse players; touch players unpin in the goals sheet)
	if not UserInputService.TouchEnabled then
		for i = 1, CFG.Max do
			HudGroups.right.onTap("Goal" .. i, function()
				local p = shownPins[i]
				if p then
					PinnedGoals.toggle(p.set, p.index)
				end
			end)
			HudGroups.right.onHover(i, function(over: boolean)
				local icon = HudGroups.right.ref("GoalIcon" .. i)
				local p = shownPins[i]
				if icon and p then
					Style.setIcon(icon, if over then "x" else ICONS[p.set] or "flag", "w")
				end
			end)
		end
	end
	local last = 0
	RunService.RenderStepped:Connect(function()
		local visible = player:GetAttribute("DataReady") == true
			and OnboardingRules.tutorialOver(
				player:GetAttribute("Tutorial"),
				player:GetAttribute("TutorialOffer"),
				Onboarding
			)
			and not sheetOpen
		local now = os.clock()
		if now - last >= 0.25 then
			last = now
			if visible then
				settle()
			end
			show(visible)
		end
	end)
end

return PinnedGoals
