--!strict
-- The Roadster free trial on screen (Config/Trial, server/TrialService): the FREE TRIAL button beside GET PASS
-- on the garage's Roadster card and the end card (the countdown while the trial runs is on the car card in the
-- HUD's right column, client/Hud) ("Come back tomorrow
-- for another drive", the cash bar toward the car, the Roadster pass button). The server decides everything;
-- the button only shows what the attributes say (Tutorial, Owned, PassRoadster, TrialAt, TrialLeft, VehicleId).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cfg = require(ReplicatedStorage.Shared.Config.Trial)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Rules = require(ReplicatedStorage.Shared.Rules.Trial)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Pad = require(script.Parent.Pad)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Popups = require(script.Parent.Popups)
local Style = require(script.Parent.Style)
local Track = require(script.Parent.Track)

local Trial = {}

local player = Players.LocalPlayer
local PRICE = Vehicles.ById[Cfg.Car].price

local gui = Style.gui("Trial", 6) -- the end card sits over the HUD and the garage sheet

local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- "14h" / "35m" until the next trial
local function untilText(seconds: number): string
	if seconds >= 3600 then
		return `{math.ceil(seconds / 3600)}h`
	end
	return `{math.max(1, math.ceil(seconds / 60))}m`
end

local function owns(): boolean
	if player:GetAttribute("Pass" .. Cfg.Car) == true then
		return true
	end
	local owned = "," .. ((player:GetAttribute("Owned") or "") :: string) .. ","
	return string.find(owned, "," .. Cfg.Car .. ",", 1, true) ~= nil
end

-- The garage's FREE TRIAL key on the trial car (client/Garage draws it over its pass key): what it says now,
-- or nil when there is none to offer (the car is owned, the tutorial isn't done).
export type Offer = { text: string, style: string, ready: boolean }
local offered = false
function Trial.offer(vehicleId: string, onScreen: boolean): Offer?
	if vehicleId ~= Cfg.Car then
		return nil
	end
	-- after the tutorial, or for a player who never answered its offer (not being guided)
	local step = (player:GetAttribute("Tutorial") or 0) :: number
	local guidedPast = OnboardingRules.guidedPast(
		step,
		Onboarding.Steps.Done,
		player:GetAttribute("TutorialOffer"),
		Onboarding
	)
	if owns() or not guidedPast then
		return nil
	end
	local left = player:GetAttribute("TrialLeft")
	if typeof(left) == "number" then
		local driving = player:GetAttribute("VehicleId") == Cfg.Car
		return {
			text = if driving
				then Loc.source("DRIVING")
				else Loc.text("TrialResume", { time = clock(left) }),
			style = if driving then "gy" else "o",
			ready = not driving,
		}
	end
	local nextAt = Rules.nextAt((player:GetAttribute("TrialAt") or 0) :: number, Cfg)
	local remaining = nextAt - workspace:GetServerTimeNow()
	if remaining <= 0 then
		if not offered and onScreen then
			offered = true
			Net.waitFor("RoadsterTrial"):FireServer("Offered")
		end
		return { text = Loc.source("FREE TRIAL"), style = "o", ready = true }
	end
	return {
		text = Loc.text("TrialIn", { time = untilText(remaining) }),
		style = "gy",
		ready = false,
	}
end

-- start (or carry on) the trial drive
function Trial.drive()
	Net.waitFor("RoadsterTrial"):FireServer("Start")
end

-- the end pop-up (Shared.Ui.PopSpec.trialOver): the car, "come back tomorrow", a bar of cash toward the car,
-- then the pass and KEEP DRIVING
local passWord = Style.upper(Loc.source("GET ROADSTER PASS"))
local modal = Style.modal(
	gui,
	PopSpec.trialOver({
		title = Style.upper(Loc.source("TRIAL OVER!")),
		color = Style.P.CarPics[Cfg.Car] or "#ffffff",
		text = Style.upper(Loc.source("Come back tomorrow for another drive")),
		value = 0,
		label = "",
		pass = passWord,
		passSize = Style.keySize(passWord, 384, { 24, 18, 12 }),
		no = Style.upper(Loc.source("KEEP DRIVING")),
	}),
	"TrialOver"
)
local card = modal.cover
local passBtn = modal.refs.Main :: GuiButton
passBtn.Name = "TrialPass"
local noBtn = modal.refs.Quiet :: GuiButton
noBtn.Name = "TrialNo"
local shownLogged = false -- OfferPopup Shown once per trial, even if the card comes back after a drive
Style.onTap(passBtn, function()
	card.Visible = false
	Track.offer("Trial", "Pressed")
	Net.waitFor("BuyPass"):FireServer(Cfg.Car)
end)
Style.onTap(noBtn, function()
	card.Visible = false
end)
-- gamepad: it starts on the pass, and B is KEEP DRIVING
Pad.menu(card, {
	first = function()
		return passBtn
	end,
	close = function()
		card.Visible = false
	end,
})

Style.onTap(modal.refs.Close :: GuiButton, function()
	card.Visible = false
	Popups.snooze("TrialOver")
end)
local function endCard()
	-- (it may be coming back minutes later: not if the car was bought meanwhile)
	if owns() then
		return
	end
	local cash = (player:GetAttribute("Money") or 0) :: number
	Style.setBar(
		modal.refs.Bar,
		Rules.progress(cash, PRICE) * 100,
		Loc.text(
			"TrialBar",
			{ cash = Style.money(math.min(cash, PRICE)), price = Style.money(PRICE) }
		)
	)
	modal.place()
	card.Visible = true
	if not shownLogged then
		shownLogged = true
		Track.offer("Trial", "Shown")
	end
end

function Trial.start()
	Net.waitFor("TrialOver").OnClientEvent:Connect(function()
		-- through the queue of unasked-for cards (client/Popups): first in line, once the car has stopped
		shownLogged = false
		Popups.want("TrialOver", 0, endCard, function()
			card.Visible = false
		end, function()
			return card.Visible
		end, nil, true)
	end)
end

return Trial
