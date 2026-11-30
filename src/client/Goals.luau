--!strict
-- The GOALS sheet (laid out in Shared.Ui.SheetSpec.goals): side tabs over one scrolling well of rows.
-- CHALLENGES (client/Challenges: today's and this week's, the chests waiting), GIFTS (client/GiftRows: the
-- play-time gifts), then the goal sets the server sends: SERVER (the shared goal), HOURLY and DAILY, each row
-- with its bar and a pin key (client/PinnedGoals shows pinned goals in the HUD). The sheet is rebuilt when a
-- row changes; the clocks tick in place.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local QuestConfig = require(ReplicatedStorage.Shared.Config.Quests)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Challenges = require(script.Parent.Challenges)
local GiftRows = require(script.Parent.GiftRows)
local Pad = require(script.Parent.Pad)
local PinnedGoals = require(script.Parent.PinnedGoals)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer

local Goals = {}

type GoalView = { text: string, target: number, reward: number, progress: number, done: boolean }
type SetView = { goals: { GoalView }, endsAt: number }

local TABS = { "Challenges", "Gifts", "Server", "Hourly", "Daily" }
local ICONS = { Server = "people", Hourly = "clock", Daily = "flag" }

local gui = Style.gui("Goals", 2) -- over the HUD

local state: { [string]: SetView } = {}
local serverSet: SetView? = nil -- from its own remote; kept when the player's sets arrive
local clockOffset = 0 -- server unix time minus local unix time
local open = false
local forGifts = false -- opened from the gift key: shows even before the tutorial's goals step
local fullUntil = 0 -- the header says "MAX 3 PINNED" until then, after a pin past the limit
local tab = 1
local modal: Style.Card? = nil
local builtKey = ""

local function fmt(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h, m, s = math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60
	if h > 0 then
		return string.format("%dh %02dm", h, m)
	end
	return string.format("%d:%02d", m, s)
end

local function shortNumber(n: number): string
	if n >= 10000 then
		return string.format("%.0fk", n / 1000)
	elseif n >= 1000 then
		return string.format("%.1fk", n / 1000)
	end
	return tostring(math.floor(n))
end

-- a goal set's clock: "NEW IN 12:40", or for the server goal how long it has left / until the next
local function clockOf(name: string, set: SetView): string
	local left = fmt(set.endsAt - (os.time() + clockOffset))
	local key = if name ~= "Server"
		then "GoalsNewIn"
		elseif not set.goals[1] or set.goals[1].done then "GoalsNextIn"
		else "GoalsEndsIn"
	return Style.upper(Loc.text(key, { time = left }))
end

-- a goal set's section: each goal with its bar; DONE, or a pin key while it can be pinned
local function setSection(name: string): SheetSpec.GoalSection?
	local set = state[name]
	if not set then
		return nil
	end
	local rows: { SheetSpec.GoalRow } = {}
	for i, g in set.goals do
		local row: SheetSpec.GoalRow = {
			id = name .. i,
			icon = if g.done then "check" else ICONS[name] or "flag",
			kind = if g.done then "own" else "p",
			text = Style.upper(Loc.goal(g, name == "Server")),
			value = math.clamp(g.progress / math.max(g.target, 1), 0, 1) * 100,
			label = `{shortNumber(g.progress)}/{shortNumber(g.target)}`,
		}
		if g.done then
			row.chip = Style.upper(Loc.source("DONE"))
		elseif PinnedGoals.colors[name] ~= nil then
			row.pin = if PinnedGoals.isPinned(name, i) then "o" else "b"
		else
			row.chip = "$" .. shortNumber(g.reward)
			row.chipStyle = "y"
		end
		table.insert(rows, row)
	end
	return {
		head = Style.upper(Loc.source(string.upper(name))),
		right = clockOf(name, set),
		rows = rows,
	}
end

-- skipped the tutorial: a row at the top of every tab to play it after all. Said no (the HUD's START
-- TUTORIAL key shows too): it restarts it; never answered the offer: it says yes to it. server/Onboarding
-- checks both.
local function tutorialAction(): string?
	if player:GetAttribute("TutorialTab") == true then
		return "Restart"
	elseif typeof(player:GetAttribute("TutorialOffer")) == "string" then
		return "Start"
	end
	return nil
end

local function tutorialSection(): SheetSpec.GoalSection?
	if not tutorialAction() then
		return nil
	end
	return {
		head = Style.upper(Loc.source("TUTORIAL")),
		rows = {
			{
				id = "Tutorial",
				icon = "flag",
				kind = "o",
				text = Style.upper(
					Loc.text("TutorialReplay", { pay = Style.money(Onboarding.FinishBonus) })
				),
				key = Style.upper(Loc.source("PLAY IT")),
				keyStyle = "g",
			},
		},
	}
end

local function tabSections(): ({ SheetSpec.GoalSection }, string?)
	if tab == 1 then
		return Challenges.sections(), nil
	elseif tab == 2 then
		-- first day: what coming back tomorrow pays (DailyService publishes it once today's reward is in)
		local pay = player:GetAttribute("TomorrowPays")
		local note = if typeof(pay) == "number"
			then Style.upper(
				Loc.text(
					"TomorrowPays",
					{ n = player:GetAttribute("TomorrowDay") or 2, pay = Style.money(pay) }
				)
			)
			else nil
		local gifts = GiftRows.section()
		return if gifts then { gifts } else {}, note
	end
	local sec = setSection(TABS[tab])
	return if sec then { sec } else {}, nil
end

local function sections(): ({ SheetSpec.GoalSection }, string?)
	local list, note = tabSections()
	local tut = tutorialSection()
	if tut then
		table.insert(list, 1, tut)
	end
	return list, note
end

local function model(): SheetSpec.Goals
	local done, total = 0, 0
	for _, set in state do
		for _, g in set.goals do
			total += 1
			done += if g.done then 1 else 0
		end
	end
	local chests = Challenges.chests()
	local tabs = {}
	for i, name in TABS do
		tabs[i] = {
			label = Style.upper(Loc.source(string.upper(name))),
			badge = if i == 1 and chests > 0
				then tostring(chests)
				elseif i == 2 and GiftRows.ready() then "!"
				else nil,
		}
	end
	local list, note = sections()
	return {
		sub = if os.clock() < fullUntil
			then Style.upper(Loc.text("MaxPinned", { n = QuestConfig.Pins.Max }))
			else Style.upper(Loc.text("GoalsDone", { done = done, total = total })),
		tabs = tabs,
		tab = tab,
		sections = list,
		note = note,
	}
end

-- everything the sheet shows except its clocks and gift timers
local function keyOf(): string
	local parts =
		{ tostring(tab), Challenges.key(), GiftRows.key(), tostring(os.clock() < fullUntil) }
	table.insert(parts, tostring(player:GetAttribute("TomorrowPays")))
	table.insert(parts, tostring(tutorialAction()))
	for _, name in { "Server", "Hourly", "Daily" } do
		local set = state[name]
		if set then
			for i, g in set.goals do
				table.insert(
					parts,
					`{name}:{g.text}:{g.done}:{shortNumber(g.progress)}:{PinnedGoals.isPinned(
						name,
						i
					)}`
				)
			end
		end
	end
	return table.concat(parts, "|")
end

local function scroller(m: Style.Card?): ScrollingFrame?
	local page = m and m.refs.Page
	return page and page:FindFirstChild("View") :: ScrollingFrame?
end

local function rebuild()
	builtKey = keyOf()
	-- a rebuild replaces every key: the scroll place and a gamepad selection carry over by name
	local old = scroller(modal)
	local at = if old then old.CanvasPosition else Vector2.zero
	local selected = GuiService.SelectedObject
	local keep = if selected
			and modal
			and selected:IsDescendantOf(modal.cover)
		then selected.Name
		else nil
	if modal then
		modal.destroy()
	end
	local data = model()
	local m = Style.modal(gui, SheetSpec.goals(data), "GoalsSheet")
	modal = m
	local refs = m.refs
	Style.setText(refs.Title, Loc.source("Goals"))
	for i, t in data.tabs do
		refs["Badge" .. i].Visible = t.badge ~= nil
		Style.onTap(refs["Tab" .. i], function()
			tab = i
			rebuild()
		end)
	end
	Style.onTap(refs.Close, Goals.close)
	for _, sec in data.sections do
		for _, r in sec.rows do
			if r.id == "Tutorial" then
				Style.onTap(refs.KeyTutorial, function()
					local action = tutorialAction()
					if action then
						Goals.close()
						Net.waitFor("TutorialOffer"):FireServer(action)
					end
				end)
			elseif r.id == "ClaimGift" then
				Style.onTap(refs.KeyClaimGift, function()
					Net.waitFor("ClaimGift"):FireServer()
				end)
			elseif r.id == "OpenDaily" or r.id == "OpenWeekly" then
				local key = refs["Key" .. r.id]
				key.Name = r.id
				Style.onTap(key, function()
					Challenges.open(if r.id == "OpenDaily" then "Daily" else "Weekly")
				end)
			elseif r.pin then
				local name, index = string.match(r.id, "^(%a+)(%d+)$")
				Style.onTap(refs["Pin" .. r.id], function()
					if PinnedGoals.toggle(name :: string, tonumber(index) :: number) == "full" then
						fullUntil = os.clock() + 2
						rebuild()
					end
				end)
			end
		end
	end
	local view = scroller(m)
	if view then
		view.CanvasPosition = at
	end
	-- gamepad: B closes; it starts on a chest's key, else the open tab
	Pad.menu(m.cover, {
		first = function()
			return m.cover:FindFirstChild("OpenDaily", true) :: GuiObject?
				or m.cover:FindFirstChild("OpenWeekly", true) :: GuiObject?
				or refs["Tab" .. tab]
		end,
		close = Goals.close,
	})
	if keep then
		local again = m.cover:FindFirstChild(keep, true)
		if again and again:IsA("GuiObject") then
			GuiService.SelectedObject = again
		end
	end
end

-- the clocks and the gift timers, in place
local function tick()
	local m = modal
	if not m then
		return
	end
	local list = sections()
	for n, sec in list do
		local right = m.refs["Right" .. n]
		if right and sec.right then
			Style.setText(right, sec.right)
		end
		for _, r in sec.rows do
			local chip = m.refs["Chip" .. r.id]
			if chip and r.chip then
				Style.setChip(chip, r.chip)
			end
		end
	end
end

function Goals.toggle()
	open = not open
	if not open then
		forGifts = false
	else
		Challenges.sheetOpened()
		if not forGifts then
			tab = 1
		end
		rebuild()
	end
	PinnedGoals.setSheetOpen(open)
end

function Goals.open()
	if not open then
		Goals.toggle()
	end
end

-- from the HUD's gift key: the sheet on its GIFTS tab, even early in the tutorial
function Goals.openGifts()
	forGifts = true
	tab = 2
	if open then
		rebuild()
	else
		Goals.toggle()
	end
end

function Goals.close()
	if open then
		Goals.toggle()
	end
end

GiftRows.changed = function()
	if open then
		rebuild()
	end
end

function Goals.start()
	Net.waitFor("Goals").OnClientEvent:Connect(function(newState, serverNow)
		if typeof(newState) == "table" then
			state = newState
			state.Server = serverSet
			if typeof(serverNow) == "number" then
				clockOffset = serverNow - os.time()
			end
			PinnedGoals.setGoals(newState)
		end
	end)
	Net.waitFor("ServerGoal").OnClientEvent:Connect(function(set, serverNow)
		serverSet = if typeof(set) == "table" and typeof(set.goals) == "table" then set else nil
		state.Server = serverSet
		if typeof(serverNow) == "number" then
			clockOffset = serverNow - os.time()
		end
		PinnedGoals.setServer(serverSet, if typeof(serverNow) == "number" then serverNow else nil)
	end)
	local last = 0
	RunService.RenderStepped:Connect(function()
		local m = modal
		local step = (player:GetAttribute("Tutorial") or 99) :: number
		if m then
			m.cover.Visible = open
				and player:GetAttribute("DataReady") == true
				and (forGifts or OnboardingRules.guidedPast(
					step,
					Onboarding.Steps.Goal,
					player:GetAttribute("TutorialOffer"),
					Onboarding
				))
				and (forGifts or next(state) ~= nil)
		end
		local now = os.clock()
		if not open or now - last < 0.5 then
			return
		end
		last = now
		-- a row changed (progress, a pin, a chest, a gift): redraw; else just the clocks
		if keyOf() ~= builtKey then
			rebuild()
		else
			tick()
		end
	end)
end

return Goals
