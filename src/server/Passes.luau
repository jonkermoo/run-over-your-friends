--!strict
-- Game passes. Ownership shows as player attributes Pass<Name> (true/false).
-- Pass ids live in Config/Economy; while an id is 0 (not created yet) the shop toggles it in Studio only.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Net = require(ReplicatedStorage.Shared.Net)
local PassMoney = require(ReplicatedStorage.Shared.Rules.PassMoney)
local StudioConfig = require(ReplicatedStorage.Shared.Config.Studio)
local StudioRules = require(ReplicatedStorage.Shared.Rules.Studio)
local Analytics = require(script.Parent.Analytics)
local Data = require(script.Parent.Data)
local RateLimit = require(script.Parent.RateLimit)
local TrialService = require(script.Parent.TrialService)

local Passes = {}

function Passes.has(player: Player, name: string): boolean
	return player:GetAttribute("Pass" .. name) == true
end

-- hit cash times this: 2x Money and VIP multiply (Config/Economy)
function Passes.moneyMultiplier(player: Player): number
	return PassMoney.multiplier(
		Passes.has(player, "DoubleMoney"),
		Passes.has(player, "VIP"),
		Economy
	)
end

-- the Roadster pass gives the car and a one-time Economy.RoadsterPassMoney; bought: just paid for (not a rejoin)
local function grant(player: Player, name: string, bought: boolean?)
	player:SetAttribute("Pass" .. name, true)
	if bought and name == "VIP" then
		local bonus = math.floor((Economy.VipMoney - 1) * 100 + 0.5)
		Net.remote("Popup")
			:FireClient(player, `You're VIP! Gold tag, +{bonus}% cash, VIP Gold paint`, "big")
	end
	if name == "Roadster" then
		local profile = Data.get(player)
		if profile then
			local isNew = not profile.owned.Roadster
			profile.owned.Roadster = true
			if isNew then
				Analytics.carOwned(player, "Roadster", profile.owned, Data.playSeconds(player))
				TrialService.bought(player)
			end
			if not profile.roadsterPassPaid then
				profile.roadsterPassPaid = true
				profile.money += Economy.RoadsterPassMoney
				Data.earned(player, "Pass", Economy.RoadsterPassMoney, true)
				Analytics.source(
					player,
					Economy.RoadsterPassMoney,
					Enum.AnalyticsEconomyTransactionType.IAP,
					"RoadsterPass"
				)
				Net.remote("Popup")
					:FireClient(player, `+${Economy.RoadsterPassMoney}  Roadster unlocked!`, "big")
			end
			Data.changed(player)
		end
	end
end

local function check(player: Player)
	while player.Parent and not player:GetAttribute("DataReady") do
		task.wait(0.2)
	end
	-- a fresh-profile Studio test (Config/Studio) joins with no passes, whatever the tester's account owns
	local fresh = not StudioRules.grantsOwned(RunService:IsStudio(), StudioConfig)
	for name, id in Economy.Passes do
		local owns = false
		if id ~= 0 and not fresh then
			local ok, result = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
			end)
			owns = ok and result == true
		end
		if owns then
			grant(player, name)
		else
			player:SetAttribute("Pass" .. name, false)
		end
	end
end

function Passes.start()
	Players.PlayerAdded:Connect(check)
	for _, p in Players:GetPlayers() do
		task.spawn(check, p)
	end
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, bought)
		for name, id in Economy.Passes do
			if id == passId then
				Analytics.promptDone(player, "Pass:" .. name, bought == true)
				if bought then
					grant(player, name, true)
				end
			end
		end
	end)
	Net.remote("BuyPass").OnServerEvent:Connect(function(player, name)
		if
			typeof(name) ~= "string"
			or Economy.Passes[name] == nil
			or not RateLimit.allow(player, "pass", 1)
		then
			return
		end
		local id = Economy.Passes[name]
		if id ~= 0 then
			Analytics.prompted(player, "Pass:" .. name)
			MarketplaceService:PromptGamePassPurchase(player, id)
		elseif StudioRules.passToggle(RunService:IsStudio(), StudioConfig) then
			-- test toggle until the pass exists (not on a fresh-profile test: a tap on GET PASS must not hand a
			-- "new player" the car and its money)
			if Passes.has(player, name) then
				player:SetAttribute("Pass" .. name, false)
			else
				Analytics.prompted(player, "Pass:" .. name)
				grant(player, name)
				Analytics.promptDone(player, "Pass:" .. name, true)
			end
		else
			Net.remote("Popup"):FireClient(player, "Coming soon", "info")
		end
	end)
end

return Passes
