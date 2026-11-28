--!strict
-- The next car to buy, the first row of the HUD's right column: "Sedan 41%" with a bar, BUY! once the cash covers
-- it (a tap opens the garage on that car), and a red "!" on the GARAGE tile while it can be bought. Same pick as the
-- garage's NEXT UP and the tutorial: the cheapest car not owned, never the Scooter or Cart (a step down) or a pass
-- car.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local DailyConfig = require(ReplicatedStorage.Shared.Config.Daily)
local DailyRules = require(ReplicatedStorage.Shared.Rules.Daily)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local GarageRules = require(ReplicatedStorage.Shared.Rules.Garage)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Hud = require(script.Parent.Hud)
local Style = require(script.Parent.Style)

local C = Style.colors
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

local function ownedSet(): { [string]: boolean }
	local set = {}
	for id in string.gmatch((player:GetAttribute("Owned") or "") :: string, "[^,]+") do
		set[id] = true
	end
	return set
end

function NextCar.start()
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("Hud") :: ScreenGui

	-- a row in the HUD's right column (client/HudGroups): the car's icon, its name and how far along you are,
	-- and a green bar; BUY! once the cash covers it
	local right = hud:WaitForChild("RightGroup")
	local row = Style.tracker(right, "carGold", C.green)
	local bar = row.frame
	bar.Name = "NextCar"
	bar.LayoutOrder = 1
	bar.Visible = false
	local name, progress, fill = row.name, row.value, row.fill
	local buy = Style.pill(bar, "BUY!", C.green)
	buy.AnchorPoint = Vector2.new(1, 0)
	buy.Position = UDim2.fromScale(1, 0)
	buy.Visible = false

	-- a red "!" badge on the GARAGE tile while the next car can be bought
	local garageButton = hud:FindFirstChild("GarageButton", true) :: GuiObject?
	local dot = Style.badge(garageButton or bar, "!")
	dot.Name = "AffordDot"
	dot.Visible = false
	local pulse = Instance.new("UIScale")
	pulse.Parent = dot
	TweenService:Create(
		pulse,
		TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.15 }
	):Play()

	local target: string? = nil
	local function refresh()
		target =
			GarageRules.buyNext(Vehicles.List, ownedSet(), priceOf, NOT_FOR_CASH, FIRST_STEP_UP)
		local cash = (player:GetAttribute("Money") or 0) :: number
		local price = if target then priceOf(target) else 0
		local ready = target ~= nil and cash >= price
		bar.Visible = target ~= nil and not Style.sheetOpen()
		dot.Visible = ready
		if not target then
			return
		end
		local v = Vehicles.ById[target]
		name.Text = v and v.name or target
		progress.Text = `{math.floor(math.clamp(cash / math.max(price, 1), 0, 1) * 100)}%`
		progress.Visible = not ready
		buy.Visible = ready
		fill.Size = UDim2.fromScale(math.clamp(cash / math.max(price, 1), 0, 1), 1)
	end

	Style.onTap(bar, function()
		if target then
			Hud.openCar(target)
		end
	end)
	for _, key in { "Money", "Owned", "CarOfDay" } do
		player:GetAttributeChangedSignal(key):Connect(refresh)
	end
	-- sheets come and go without an attribute change: check a few times a second
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.3)
		end
	end)
end

return NextCar
