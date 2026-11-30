--!strict
-- The daily streak card: once a UTC day, after the tutorial and once the player has stopped (src/client/Popups),
-- a pop-up (Shared.Ui.PopSpec.streak) shows the week (collected days grey with a check, today orange in white
-- brackets, the week's prize a tall tile with a chest) and a COLLECT key. The server pays. It shows once: COLLECT,
-- the X, Enter, B on a gamepad and driving off all collect.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Daily)
local Daily = require(ReplicatedStorage.Shared.Rules.Daily)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Pad = require(script.Parent.Pad)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local PopupRules = require(ReplicatedStorage.Shared.Rules.Popups)
local Popups = require(script.Parent.Popups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local money = Style.money

local Streak = {}

local TILES = 7
local gui = Style.gui("Streak", 5)

local state = { streak = 0, ready = false }

-- the week this day falls in: past the 7th it slides so today stays at the end
local function week(today: number): { PopSpec.StreakDay }
	local first = if today <= TILES then 1 else today - TILES + 1
	local days: { PopSpec.StreakDay } = {}
	for i = 1, TILES do
		local d = first + i - 1
		local pay = Daily.reward(d, Config.StreakRewards)
		local got, now = d < today, d == today
		table.insert(days, {
			name = Style.upper(
				if now then Loc.source("Today") else Loc.text("StreakDay", { n = d })
			),
			pay = money(pay),
			icon = if got
				then "check"
				elseif i == TILES then "chest"
				elseif pay < Config.CoinBelow then "coin"
				else "cash",
			style = if got then "gy" elseif now then "o" elseif i == TILES then "y" else "p",
		})
	end
	return days
end

local modal = Style.modal(
	gui,
	PopSpec.streak({
		title = Style.upper(Loc.source("Daily streak")),
		sub = "",
		days = week(1),
		prize = Style.upper(Loc.source("BIG PRIZE")),
		collect = "",
		collectSize = 24,
	}),
	"StreakCard"
)
local card = modal.cover
local refs = modal.refs
local collect = refs.Main :: GuiButton
collect.Name = "Collect"

local function draw()
	local today = math.max(state.streak, 1)
	Style.setText(
		refs.Sub,
		Loc.text("StreakSub", {
			n = today,
			money = money(Daily.reward(today + 1, Config.StreakRewards)),
		})
	)
	local word =
		Loc.text("CollectReward", { money = money(Daily.reward(today, Config.StreakRewards)) })
	Style.setKeyText(collect, word, Style.keySize(word, 384, { 24, 18, 12 }))
	local first = if today <= TILES then 1 else today - TILES + 1
	for i, d in week(today) do
		Style.setTile(refs["Day" .. i], d.style)
		Style.setText(refs["DayName" .. i], d.name)
		Style.setText(refs["DayPay" .. i], d.pay)
		Style.setIcon(
			refs["DayIcon" .. i] :: ImageLabel,
			d.icon,
			if d.icon == "check" then "ink" else nil
		)
		refs["Ring" .. i].Visible = first + i - 1 == today
	end
end

local function showCard()
	draw()
	modal.place()
	card.Visible = true
end

local function hideCard()
	card.Visible = false
end

local function isOpen(): boolean
	return card.Visible
end
-- Every way out collects: COLLECT, the X, Enter, B on a gamepad, and driving off (client/Popups drops the card
-- then). It is free money, and the card shows once: it must never come back at the next stop.
local function collectNow(exit: string)
	if not state.ready or not PopupRules.streakCollects(exit) then
		return
	end
	card.Visible = false
	state.ready = false
	Net.waitFor("ClaimDaily"):FireServer()
end
Style.onTap(refs.Close :: GuiButton, function()
	collectNow("close")
end)
Style.onTap(collect, function()
	collectNow("collect")
end)

local function update()
	if
		PopupRules.streakWanted(
			state.ready,
			OnboardingRules.tutorialOver(
				player:GetAttribute("Tutorial"),
				player:GetAttribute("TutorialOffer"),
				Onboarding
			)
		)
	then
		Popups.want("Streak", 1, showCard, hideCard, isOpen, function()
			collectNow("drop")
		end)
	else
		Popups.drop("Streak")
	end
end

Pad.menu(card, {
	first = function()
		return collect
	end,
	close = function()
		collectNow("pad")
	end,
})
-- Enter collects too (Esc belongs to Roblox's own menu and can't be taken)
card:GetPropertyChangedSignal("Visible"):Connect(function()
	if card.Visible then
		ContextActionService:BindAction("RoyfStreakCollect", function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				collectNow("enter")
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter)
	else
		ContextActionService:UnbindAction("RoyfStreakCollect")
	end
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
