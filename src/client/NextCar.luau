--!strict
-- The next car to buy, the top of the HUD's right column (client/HudGroups): its name and picture, a bar toward
-- its price and how much is left, then a green BUY! once the cash covers it (a tap opens the garage on that car),
-- and a red "!" on the GARAGE key while it can be bought. Same pick as the garage's NEXT UP: the cheapest car
-- not owned that pays more a hit than every car owned (never the Sedan after the Taxi), never the Scooter or
-- Cart (a step down) or a pass car. (The tutorial's buy step picks the cheapest car from the Sedan up; a player
-- there owns only the starter, so it is the same car.)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DailyConfig = require(ReplicatedStorage.Shared.Config.Daily)
local DailyRules = require(ReplicatedStorage.Shared.Rules.Daily)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local GarageRules = require(ReplicatedStorage.Shared.Rules.Garage)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Hud = require(script.Parent.Hud)
local HudGroups = require(script.Parent.HudGroups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer

local NOT_FOR_CASH = { Roadster = true } -- the pass is the way to it
local FIRST_STEP_UP = (Vehicles.ById[Economy.RookieUntil] or { price = 0 }).price

local NextCar = {}

local function priceOf(id: string): number
	local v = Vehicles.ById[id]
	local sale = player:GetAttribute("CarOfDay")
	return DailyRules.price(
		id,
		v and v.price or 0,
		if typeof(sale) == "string" and sale ~= "" then sale else nil,
		DailyConfig.DiscountShare,
		DailyConfig.DiscountRound
	)
end

-- the garage's "about $N a hit" for a car: the next car must beat every owned one on it
local function payOf(id: string): number
	local v = Vehicles.ById[id]
	return GarageRules.hitPay(v.weight, v.topSpeed, Economy.GaragePaySpeedShare, Economy, v.pay)
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	for id in string.gmatch((player:GetAttribute("Owned") or "") :: string, "[^,]+") do
		set[id] = true
	end
	return set
end

function NextCar.start()
	local right = HudGroups.right
	local target: string? = nil
	local function refresh()
		target = GarageRules.buyNext(
			Vehicles.List,
			ownedSet(),
			priceOf,
			NOT_FOR_CASH,
			FIRST_STEP_UP,
			payOf
		)
		local v = if target then Vehicles.ById[target] else nil
		if not target or not v then
			right.set("next", nil)
			HudGroups.badge("Garage", nil)
			return
		end
		local cash = (player:GetAttribute("Money") or 0) :: number
		local price = priceOf(target)
		local ready = cash >= price
		local pct = math.floor(math.clamp(cash / math.max(price, 1), 0, 1) * 100)
		right.set("next", {
			name = Loc.source(v.name),
			color = Style.P.CarPics[target] or "#ffffff",
			value = pct,
			label = `{pct}%`,
			toGo = Loc.text("NextToGo", { money = Style.money(math.max(price - cash, 0)) }),
			ready = ready,
		})
		-- a red "!" on the GARAGE key while the next car can be bought
		HudGroups.badge("Garage", if ready then "!" else nil)
	end

	right.onTap("NextCar", function()
		if target then
			Hud.openCar(target)
		end
	end)
	for _, key in { "Money", "Owned", "CarOfDay" } do
		player:GetAttributeChangedSignal(key):Connect(refresh)
	end
	refresh()
end

return NextCar
