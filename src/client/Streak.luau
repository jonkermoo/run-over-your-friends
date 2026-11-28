--!strict
-- The daily streak card: once a UTC day, after the tutorial and once the player has stopped (src/client/Popups),
-- a card in the middle shows the week (collected days grey-green with a check, today amber with a white ring, the
-- week's prize a tall tile with a chest) and a Collect button. The server pays. On a gamepad it
-- starts on COLLECT and B puts it away for later.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.Daily)
local Daily = require(ReplicatedStorage.Shared.Rules.Daily)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local Pad = require(script.Parent.Pad)
local Popups = require(script.Parent.Popups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local C, F = Style.colors, Style.fonts
local money = Style.money

local Streak = {}

-- round 10's pop-up: a slate card, "Daily streak" across its top edge, a line, then the week in a well (days 1-6 in
-- a 3 x 2 grid, day 7 a tall big-prize tile), and a green Collect button. Done days are grey-green with a check,
-- coming days blue, today amber with a white ring.
local K = table.freeze({
	W = 760,
	Pad = 28,
	Top = 44,
	Gap = 20,
	Line = 26,
	WellPad = 16,
	DayH = 116,
	DayGap = 12,
	PrizeW = 200,
	DayIcon = 52,
	PrizeIcon = 96,
	TodayScale = 1.07,
})
local TILES = 7
local WELL_H = K.WellPad * 2 + K.DayH * 2 + K.DayGap
local H = K.Top + K.Line + K.Gap + WELL_H + K.Gap + Style.P.MainButton[2] + K.Pad

local gui = Instance.new("ScreenGui")
gui.Name = "Streak"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui
Style.fit(gui)

local dim = Instance.new("Frame")
dim.Name = "Dim"
dim.BackgroundColor3 = C.ink
dim.BackgroundTransparency = 0.5
dim.BorderSizePixel = 0
dim.Size = UDim2.fromScale(1, 1)
dim.Visible = false
dim.Parent = gui

local card = Style.panel(gui)
card.Name = "StreakCard"
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.Position = UDim2.fromScale(0.5, 0.54)
card.Size = UDim2.fromOffset(K.W, H)
card.Visible = false
card:GetPropertyChangedSignal("Visible"):Connect(function()
	dim.Visible = card.Visible
end)
local scale = Instance.new("UIScale")
scale.Parent = card
Style.cardTitle(card, "Daily streak", "gift")

local sub = Style.label(card, "", 20, F.medium, C.text)
sub.AutoLocalize = false
sub.TextXAlignment = Enum.TextXAlignment.Left
sub.Position = UDim2.fromOffset(K.Pad, K.Top)
sub.Size = UDim2.new(1, -K.Pad * 2, 0, K.Line)

local well = Style.well(card)
well.Position = UDim2.fromOffset(K.Pad, K.Top + K.Line + K.Gap)
well.Size = UDim2.new(1, -K.Pad * 2, 0, WELL_H)

type Tile = {
	frame: Frame,
	day: TextLabel,
	icon: ImageLabel,
	pay: TextLabel,
	prize: boolean,
	grow: UIScale,
}
local tiles: { Tile } = {}
local dayW = (K.W - K.Pad * 2 - K.WellPad * 2 - K.PrizeW - K.DayGap * 3) / 3
for i = 1, TILES do
	local prize = i == TILES
	local f = Instance.new("Frame")
	f.Name = "Day" .. i
	f.Parent = well
	if prize then
		f.Position = UDim2.fromOffset(K.WellPad + 3 * (dayW + K.DayGap), K.WellPad)
		f.Size = UDim2.fromOffset(K.PrizeW, K.DayH * 2 + K.DayGap)
	else
		local col, rowN = (i - 1) % 3, (i - 1) // 3
		f.Position = UDim2.fromOffset(
			K.WellPad + col * (dayW + K.DayGap),
			K.WellPad + rowN * (K.DayH + K.DayGap)
		)
		f.Size = UDim2.fromOffset(dayW, K.DayH)
	end
	Style.surface(f, C.blue, Style.P.CornerTile)
	local grow = Instance.new("UIScale")
	grow.Parent = f
	-- the words and icon stack in an inner frame (a layout in the tile would stack its chevron pattern too)
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.BackgroundTransparency = 1
	body.Size = UDim2.fromScale(1, 1)
	body.ZIndex = f.ZIndex + 1
	body.Parent = f
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, if prize then 6 else 2)
	list.Parent = body
	local day = Style.title(body, "", 18)
	day.AutoLocalize = false
	day.LayoutOrder = 1
	day.Size = UDim2.new(1, 0, 0, 22)
	local icon = Style.icon(body, "bill", if prize then K.PrizeIcon else K.DayIcon)
	icon.LayoutOrder = 2
	icon.ZIndex = f.ZIndex + 2
	local pay = Style.title(body, "", if prize then 28 else 20)
	pay.AutoLocalize = false
	pay.LayoutOrder = 3
	pay.Size = UDim2.new(1, 0, 0, if prize then 32 else 24)
	table.insert(
		tiles,
		{ frame = f, day = day, icon = icon, pay = pay, prize = prize, grow = grow }
	)
end

local collect = Style.button(card, "Collect", "green", Style.P.MainText)
collect.Name = "Collect"
collect.AnchorPoint = Vector2.new(0.5, 1)
collect.Position = UDim2.new(0.5, 0, 1, -K.Pad)
collect.Size = UDim2.fromOffset(Style.P.MainButton[1], Style.P.MainButton[2])
local collectHint = Pad.chip(card, { Enum.KeyCode.ButtonA }, "collect")
collectHint.AnchorPoint = Vector2.new(1, 0.5)
collectHint.Position = UDim2.new(1, -K.Pad, 1, -K.Pad - Style.P.MainButton[2] / 2)

local state = { streak = 0, ready = false }

local function draw()
	local today = math.max(state.streak, 1)
	local reward = Daily.reward(today, Config.StreakRewards)
	Loc.set(sub, "StreakSub", {
		n = today,
		money = money(Daily.reward(today + 1, Config.StreakRewards)),
	})
	Loc.set(collect, "CollectReward", { money = money(reward) })
	-- the grid shows the week this day falls in; past the 7th it slides so today stays at the end
	local first = if today <= TILES then 1 else today - TILES + 1
	for i, t in tiles do
		local d = first + i - 1
		local pay = Daily.reward(d, Config.StreakRewards)
		local got, now = d < today, d == today
		t.day.Text = if now then Loc.source("Today") else Loc.text("StreakDay", { n = d })
		t.pay.Text = money(pay)
		Style.setIcon(
			t.icon,
			if got
				then "check"
				elseif t.prize then "chest"
				elseif pay < Config.CoinBelow then "coin"
				else "bill"
		)
		Style.surface(
			t.frame,
			if now then C.amber elseif got then C.done else C.blue,
			Style.P.CornerTile
		)
		Style.select(t.frame, now)
		t.grow.Scale = if now then K.TodayScale else 1
		t.frame.ZIndex = if now then 3 else 1
	end
end

local function fit()
	local cam = workspace.CurrentCamera
	local view = (if cam then cam.ViewportSize else Vector2.new(1280, 720)) / Style.scale()
	scale.Scale = math.min(1, (view.X - 32) / K.W, (view.Y - 72) / H)
end

local function showCard()
	draw()
	fit()
	local target = scale.Scale
	scale.Scale = target * Style.P.OpenFrom
	TweenService
		:Create(scale, TweenInfo.new(Style.P.OpenTime, Enum.EasingStyle.Back), { Scale = target })
		:Play()
	card.Visible = true
end

local function hideCard()
	card.Visible = false
end

local function isOpen(): boolean
	return card.Visible
end
Style.closeX(card, function()
	Popups.snooze("Streak")
end)

local function update()
	local step = (player:GetAttribute("Tutorial") or 0) :: number
	if state.ready and step >= Onboarding.Steps.Done then
		Popups.want("Streak", 1, showCard, hideCard, isOpen)
	else
		Popups.drop("Streak")
	end
end

Pad.menu(card, {
	first = function()
		return collect
	end,
	close = function()
		hideCard()
	end,
})

collect.Activated:Connect(function()
	card.Visible = false
	state.ready = false
	Net.waitFor("ClaimDaily"):FireServer()
end)

function Streak.start()
	Net.waitFor("Daily").OnClientEvent:Connect(function(s)
		if typeof(s) == "table" and typeof(s.streak) == "number" then
			state = { streak = s.streak, ready = s.ready == true }
			update()
		end
	end)
	player:GetAttributeChangedSignal("Tutorial"):Connect(update)
end

return Streak
