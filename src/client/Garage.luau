--!strict
-- The garage (laid out in Shared.Ui.SheetSpec), two sheets in the Hud gui:
-- - the list: the picked car on the left (its 3D picture, name, blurb, three stat rows and its keys: BUY, or
--   DRIVE beside TUNE, or a pass car's FREE TRIAL over GET PASS) and every car as a tile in a scrolling well
--   (owned green, affordable pale, the one to save for orange, the rest grey with a lock; a red chip on the car
--   of the day). A tap on a tile picks it.
-- - a car's page (TUNE, for cars you own): < > through your cars, DRIVE, and four tabs over one well: STATS,
--   UPGRADES (mastery and what each level opens; fit, store or buy), PAINT (swatches for every car) and DECALS.
--   The picture wears the car's upgrades, paint and decal. It is rebuilt when the car or tab changes.
-- Reads the player's Owned, VehicleId, Money, Paint, Paints, Mastery, Upgrades, Decals and CarOfDay attributes;
-- asks the server through SpawnVehicle, BuyVehicle, BuyPass, BuyUpgrade, SetUpgrade, SetDecal, SetPaint, BuyPaint.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CockpitConfig = require(ReplicatedStorage.Shared.Config.Cockpit)
local DailyConfig = require(ReplicatedStorage.Shared.Config.Daily)
local DailyRules = require(ReplicatedStorage.Shared.Rules.Daily)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local GarageRules = require(ReplicatedStorage.Shared.Rules.Garage)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Look = require(ReplicatedStorage.Shared.Config.Look)
local Net = require(ReplicatedStorage.Shared.Net)
local PaintConfig = require(ReplicatedStorage.Shared.Config.Paints)
local PaintRules = require(ReplicatedStorage.Shared.Rules.Paints)
local Sheen = require(ReplicatedStorage.Shared.Rules.Sheen)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local SmashConfig = require(ReplicatedStorage.Shared.Config.Smash)
local UpgradeConfig = require(ReplicatedStorage.Shared.Config.Upgrades)
local UpgradeRules = require(ReplicatedStorage.Shared.Rules.Upgrades)
local VehicleParts = require(ReplicatedStorage.Shared.VehicleParts)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Pad = require(script.Parent.Pad)
local Style = require(script.Parent.Style)
local Trial = require(script.Parent.Trial)

local player = Players.LocalPlayer
local money = Style.money

local Garage = {}
Garage.onCantAfford = nil :: ((Vehicles.Vehicle) -> ())? -- set by client/Hud: offer the pack that covers a car
Garage.onOpen = nil :: (() -> ())? -- set by client/Hud: another sheet closes

local NOT_FOR_CASH = { Roadster = true } -- never NEXT UP: the pass is the way to it
-- never NEXT UP under the rookie-pay car's price (the Sedan): the Scooter and Cart are a step down
local FIRST_STEP_UP = (Vehicles.ById[Economy.RookieUntil] or { price = 0 }).price
-- the garage's "about $N a hit" for a car (base stats, no upgrades)
local function payOf(id: string): number
	local v = Vehicles.ById[id]
	return GarageRules.hitPay(v.weight, v.topSpeed, Economy.GaragePaySpeedShare, Economy, v.pay)
end
local NOTE_CHARS = 19 -- characters the car card's note line shows before it cuts off (seen in Studio at hd_720)
local SEND_AFTER = 0.5 -- seconds of no tapping before a tried-on paint is sent
local TABS = { "Stats", "Upgrades", "Paint", "Decals" }

---------------------------------------------------------------- what the player has

local function json(name: string): { [string]: any }
	local raw = player:GetAttribute(name)
	if typeof(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, out = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok and typeof(out) == "table" then out else {}
end

local function ownedSet(): ({ [string]: boolean }, number)
	local set, count = {}, 0
	for id in string.gmatch((player:GetAttribute("Owned") or "") :: string, "[^,]+") do
		set[id] = true
		count += 1
	end
	return set, count
end

local function owns(id: string): boolean
	return (ownedSet())[id] == true
end

local function cashNow(): number
	return (player:GetAttribute("Money") or 0) :: number
end

-- your car of the day (Config/Daily) is cheaper: the server picks it from the cars you don't own and
-- publishes it, so the garage shows the price the server charges
local function onSaleToday(): string?
	local id = player:GetAttribute("CarOfDay")
	return if typeof(id) == "string" and id ~= "" then id else nil
end

function Garage.priceOf(stats: Vehicles.Vehicle): number
	return DailyRules.price(
		stats.id,
		stats.price,
		onSaleToday(),
		DailyConfig.DiscountShare,
		DailyConfig.DiscountRound
	)
end

local function isVip(): boolean
	return player:GetAttribute("PassVIP") == true
end

local function paintsBought(): { [string]: boolean }
	local out = {}
	for id in string.gmatch((player:GetAttribute("Paints") or "") :: string, "[^,]+") do
		out[id] = true
	end
	return PaintRules.withVip(out, isVip())
end

local function savedPaint(vehicleId: string): string
	return PaintRules.shown(
		PaintRules.decode((player:GetAttribute("Paint") or "") :: string)[vehicleId],
		isVip()
	) or PaintConfig.FactoryId
end

-- the share of each stat a car fills
local function shares(s: Vehicles.Vehicle): { [string]: number }
	return {
		Speed = math.clamp(s.topSpeed / 250, 0.05, 1),
		Accel = math.clamp(s.launch / 15, 0.05, 1),
		Handling = math.clamp(s.grip / 22, 0.05, 1),
		Weight = math.clamp(math.log10(s.weight / 50) / math.log10(20000 / 50), 0.05, 1),
	}
end

local function upgradesOn(id: string): { number }
	return UpgradeRules.onList((json("Upgrades")[id] or {}) :: { [string]: boolean })
end

---------------------------------------------------------------- 3D pictures

-- the template holds its moving parts as modelled: the steering wheel or handlebars stand upright and the marker
-- parts (pivots, hand grips) are still in it; lean the steering about its pivot as VehicleBuilder's weld does and
-- drop the markers, so the picture shows the vehicle as it drives
local MARKERS =
	{ SteerPivot = true, GripL = true, GripR = true, StickLPivot = true, StickRPivot = true }
local function posePreview(m: Model, stats: Vehicles.Vehicle)
	local steer = m:FindFirstChild("Steer")
	local mark = m:FindFirstChild("SteerPivot")
	if steer and steer:IsA("BasePart") then
		local pivot = if mark and mark:IsA("BasePart") then mark.Position else steer.Position
		local turn = m:GetPivot().Rotation
		local tilt = math.rad(stats.steerTilt or CockpitConfig.steerTilt)
		steer.CFrame = CFrame.new(pivot)
			* turn
			* CFrame.Angles(-tilt, 0, 0)
			* turn:Inverse()
			* CFrame.new(-pivot)
			* steer.CFrame
	end
	for _, part in m:GetChildren() do
		if MARKERS[part.Name] then
			part:Destroy()
		end
	end
end

-- A 3D picture of the vehicle filling its parent, no background. full keeps every piece of the template (the
-- garage then shows and hides the owner's upgrades on it); otherwise the car is shown stock.
function Garage.preview(
	parent: Instance,
	stats: Vehicles.Vehicle,
	_bare: boolean?,
	full: boolean?
): Model?
	local vf = Instance.new("ViewportFrame")
	vf.Size = UDim2.fromScale(1, 1)
	vf.BackgroundTransparency = 1 -- no UIGradient here: it would tint the 3D model
	vf.Ambient = Color3.fromRGB(175, 175, 190)
	vf.LightColor = Color3.new(1, 1, 1)
	vf.LightDirection = Vector3.new(-1, -2, -1)
	vf.Parent = parent
	local models = ReplicatedStorage:WaitForChild("VehicleModels")
	local template = models:FindFirstChild(stats.id) :: Model?
	if not template then
		return nil
	end
	local m = template:Clone()
	if not full then
		VehicleParts.fit(m, {})
	end
	posePreview(m, stats)
	m.Parent = vf
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.CFrame = CFrame.lookAt(
		cf.Position + Vector3.new(-0.75, 0.45, -0.75).Unit * size.Magnitude * 1.5,
		cf.Position
	)
	cam.Parent = vf
	vf.CurrentCamera = cam
	return m
end

-- show or hide a picture's parts for these upgrades (a template copy keeps every piece) and print its decal
local function dress(model: Model, vehicleId: string, on: { number }, decalId: string?)
	local names = {}
	for _, p in model:GetChildren() do
		table.insert(names, p.Name)
	end
	local sets = UpgradeRules.wheelSets(names, on)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			if p:GetAttribute("BaseT") == nil then
				p:SetAttribute("BaseT", p.Transparency)
			end
			p.Transparency = if UpgradeRules.part(p.Name, on, sets) == "drop"
				then 1
				else p:GetAttribute("BaseT") :: number
		end
	end
	VehicleParts.decal(model, vehicleId, decalId)
end

-- paint a picture's painted parts
local function paintModel(model: Model, vehicleId: string, paintId: string)
	local rgb = PaintRules.colour(vehicleId, paintId)
	if not rgb then
		return
	end
	for _, part in VehicleParts.paintParts(model) do
		part.Color = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
		if part:GetAttribute("BaseMaterial") == nil then
			part:SetAttribute("BaseMaterial", part.Material.Name)
		end
		local name = PaintRules.material(paintId) or part:GetAttribute("BaseMaterial") :: string
		local ok, m = pcall(function()
			return (Enum.Material :: any)[name]
		end)
		if ok and m then
			part.Material = m
			part.Reflectance = Sheen.paintReflectance(m.Name, Look.Cars)
		end
	end
end

-- the car as its owner has it (upgrades, paint, decal), or stock for a car not owned, in a Picture slot
local function picture(slot: Instance, stats: Vehicles.Vehicle, paintId: string?): Model?
	slot:ClearAllChildren()
	local mine = owns(stats.id)
	local m = Garage.preview(slot, stats, true, mine)
	if m and mine then
		dress(m, stats.id, upgradesOn(stats.id), json("Decals")[stats.id])
		paintModel(m, stats.id, paintId or savedPaint(stats.id))
	end
	return m
end

---------------------------------------------------------------- the list

local gui: ScreenGui
local list: Style.Card
local chosenId = Vehicles.Starter -- the car shown on the left
local shownPicture = "" -- what the list's picture was built for
local page: { modal: Style.Card, model: Model?, id: string, tab: number }? = nil
local tab = 1
local triedPaint: string? = nil -- a colour tried on in the PAINT tab, not yet the car's own
local paintToken = 0
local buildPage: () -> ()
local refreshList: () -> ()

local function carModel(v: Vehicles.Vehicle): SheetSpec.GarageCar
	return {
		id = v.id,
		name = Style.upper(Loc.source(v.name)),
		color = Style.P.CarPics[v.id] or "#ffffff",
		kind = "gy",
		line = "",
	}
end

local function spawn(id: string)
	Net.waitFor("SpawnVehicle"):FireServer(id)
	Garage.close()
end

-- a dear car (more than Economy.BuyConfirmShare of your cash) asks once more: the first press turns the key
-- into SURE?, a second press within BuyConfirmSeconds buys. Not in the tutorial, whose buy step is the point.
local confirm = { id = "", untilAt = 0 }
local function needsConfirm(price: number, cash: number): boolean
	return OnboardingRules.tutorialOver(
		player:GetAttribute("Tutorial"),
		player:GetAttribute("TutorialOffer"),
		Onboarding
	) and price > cash * Economy.BuyConfirmShare
end

-- BUY (or the pass, or the offer for a car out of reach) on the picked car
local function buy(stats: Vehicles.Vehicle)
	local cash, price = cashNow(), Garage.priceOf(stats)
	if
		not owns(stats.id)
		and cash >= price
		and needsConfirm(price, cash)
		and not (confirm.id == stats.id and os.clock() < confirm.untilAt)
	then
		confirm.id, confirm.untilAt = stats.id, os.clock() + Economy.BuyConfirmSeconds
		Garage.refresh()
		task.delay(Economy.BuyConfirmSeconds, Garage.refresh)
		return
	end
	confirm.id = ""
	if owns(stats.id) then
		spawn(stats.id)
	elseif stats.id == "Roadster" and cash < price then
		Net.waitFor("BuyPass"):FireServer("Roadster")
	elseif cash < price and Garage.onCantAfford then
		Garage.onCantAfford(stats) -- not enough yet: offer the pack that covers it
	else
		Net.waitFor("BuyVehicle"):FireServer(stats.id)
	end
end

local function choose(id: string)
	if id ~= chosenId then
		chosenId = id
		refreshList()
	end
	-- client/Track is required where it's used (it requires this module's users)
	require(script.Parent.Track).viewed("Garage", id)
end

function refreshList()
	if not list then
		return
	end
	local refs = list.refs
	local owned, count = ownedSet()
	local cash = cashNow()
	local driving = player:GetAttribute("VehicleId")
	local save = GarageRules.nextUp(Vehicles.List, owned, cash, function(id)
		return Garage.priceOf(Vehicles.ById[id])
	end, NOT_FOR_CASH, FIRST_STEP_UP, payOf)
	local pct = `-{math.floor(DailyConfig.DiscountShare * 100 + 0.5)}%`
	Style.setText(refs.Sub, Loc.text("GarageCars", { n = count, of = #Vehicles.List }))
	for i, v in Vehicles.List do
		local price = Garage.priceOf(v)
		local mine = owned[v.id] == true
		local onSale = not mine and price < v.price
		local kind, line, locked = "own", "", false
		if mine then
			line = Loc.source(if driving == v.id then "DRIVING" else "OWNED")
		else
			line = if price == 0 then Loc.source("Free") else money(price)
			if cash >= price then
				kind = "p"
			elseif v.id == "Roadster" or v.id == save then
				kind = "o" -- the Roadster: its cash price, and a pass on its page
			else
				kind, locked = "gy", true
			end
		end
		Style.setTile(refs[v.id], kind)
		Style.setText(refs[v.id .. "Line"], line)
		Style.setTextColour(refs[v.id .. "Line"], if locked then "dim" else "ink")
		refs[v.id .. "Lock"].Visible = locked and not onSale
		refs[v.id .. "Sale"].Visible = onSale
		if onSale then
			Style.setChip(refs[v.id .. "Sale"], pct)
		end
		if v.id == chosenId then
			local x, y = SheetSpec.garageSlot(i)
			refs.Pick.Position = UDim2.fromOffset(x - 6, y - 6)
		end
	end

	-- the picked car
	local stats = Vehicles.ById[chosenId]
	local mine = owned[chosenId] == true
	local price = Garage.priceOf(stats)
	local level = UpgradeRules.level((json("Mastery")[chosenId] or 0) :: number)
	Style.setText(refs.CarName, Loc.source(stats.name))
	Style.setText(refs.Blurb, Loc.source(stats.blurb))
	local chip = refs.Chip
	chip.Visible = true
	if mine then
		Style.setChip(chip, Loc.text("MasteryNeed", { n = level }), "y")
	elseif price < stats.price then
		Style.setChip(chip, Loc.text("SaleToday", { pct = pct }), "r")
	elseif chosenId == save then
		Style.setChip(chip, Loc.source("NEXT UP"), "o")
	else
		chip.Visible = false
	end
	local now = shares(if mine then UpgradeRules.stats(stats, upgradesOn(chosenId)) else stats)
	for i, name in { "Speed", "Weight", "Handling" } do
		Style.setSeg(refs["Stat" .. i], math.floor(now[name] * SheetSpec.StatSegments + 0.5))
	end
	-- a car you don't own: its pay a hit against the best-paying car you own ("$25 A HIT, +$5 VS TAXI"), so a
	-- step up reads as one
	local pay = payOf(chosenId)
	local bestId, bestPay = GarageRules.bestOwned(Vehicles.List, owned, payOf)
	local note
	if mine then
		note = Loc.text("AboutPerHit", { money = money(pay) })
	elseif bestId then
		local diff = pay - bestPay
		local args = {
			money = money(pay),
			diff = (if diff >= 0 then "+" else "-") .. money(math.abs(diff)),
			car = Style.upper(Loc.source(Vehicles.ById[bestId].name)),
		}
		-- the longest wording that fits the note's line (the pixel font is one design px a character wide)
		for _, key in { "PayVsOwned", "PayDiffVsOwned", "PayDiff" } do
			note = Loc.text(key, args)
			if (utf8.len(note) or #note) <= NOTE_CHARS then
				break
			end
		end
	else
		note = Loc.text("YouHave", { money = money(cash) })
	end
	Style.setText(refs.Note, note)

	-- its keys
	local offer = if mine then nil else Trial.offer(chosenId, list.cover.Visible)
	-- the Roadster out of reach: its cash price (grey until you have it) over the pass, both on show
	local passCar = not mine and chosenId == "Roadster" and cash < price
	local twoKeys = offer ~= nil or passCar
	refs.KeyDrive.Visible = mine
	refs.KeyTune.Visible = mine
	refs.KeyWide.Visible = not mine and not twoKeys
	refs.KeyTop.Visible = twoKeys
	refs.KeyBottom.Visible = twoKeys
	local buyText, buyStyle
	if chosenId == "Roadster" and cash < price then
		-- a pass car: the pass is the way in
		buyText, buyStyle = Loc.source("Get pass"), "o"
	else
		buyText = if price == 0
			then Loc.source("Free")
			else Loc.text("BuyPrice", { price = money(price) })
		buyStyle = if cash >= price then "g" else "gy"
		if confirm.id == chosenId and os.clock() < confirm.untilAt then
			buyText, buyStyle = Loc.text("BuySure", { price = money(price) }), "o"
		end
	end
	if mine then
		local inIt = driving == chosenId
		Style.setKey(refs.KeyDrive, if inIt then "gy" else "g", inIt)
		local words = Loc.source(if inIt then "Driving" else "Drive")
		Style.setKeyText(refs.KeyDrive, words, Style.keySize(Style.upper(words), 174, { 18, 12 }))
		Style.setKeyText(refs.KeyTune, Loc.source("TUNE"))
	elseif offer then
		Style.setKey(refs.KeyTop, offer.style, not offer.ready)
		Style.setKeyText(refs.KeyTop, offer.text)
		Style.setKey(refs.KeyBottom, buyStyle, false)
		Style.setKeyText(refs.KeyBottom, buyText)
	elseif passCar then
		Style.setKey(refs.KeyTop, "gy", true)
		Style.setKeyText(refs.KeyTop, Loc.text("BuyPrice", { price = money(price) }))
		Style.setKey(refs.KeyBottom, buyStyle, false)
		Style.setKeyText(refs.KeyBottom, buyText)
	else
		Style.setKey(refs.KeyWide, buyStyle, false)
		Style.setKeyText(
			refs.KeyWide,
			buyText,
			Style.keySize(Style.upper(buyText), 270, { 18, 12 })
		)
	end
	for _, name in { "KeyWide", "KeyDrive", "KeyBottom" } do
		refs[name]:SetAttribute("VehicleId", chosenId) -- client/Guide points at the picked car's key
	end

	-- the picture: rebuilt when the car, or what it wears, changes
	local wears = table.concat({
		chosenId,
		tostring(mine),
		tostring(player:GetAttribute("Upgrades")),
		tostring(player:GetAttribute("Decals")),
		tostring(player:GetAttribute("Paint")),
	}, "|")
	if wears ~= shownPicture and list.cover.Visible then
		shownPicture = wears
		picture(refs.Picture, stats)
	end
end

---------------------------------------------------------------- a car's page

local function closePage()
	if page then
		page.modal.destroy()
		page = nil
		triedPaint = nil
	end
end

-- the cars you own, in garage order
local function ownedList(): { string }
	local owned = ownedSet()
	local out = {}
	for _, v in Vehicles.List do
		if owned[v.id] then
			table.insert(out, v.id)
		end
	end
	return out
end

local function hexOf(rgb: { number }?): string
	local c = rgb or { 128, 128, 128 }
	return "#" .. Color3.fromRGB(c[1], c[2], c[3]):ToHex()
end

-- the PAINT tab's line and key for the colour picked
local function paintWords(vehicleId: string, paintId: string): (string, string?, string)
	local p = PaintConfig.ById[paintId]
	local name = Loc.upper(Loc.source(p.name))
	if PaintRules.isOpen(paintsBought(), paintId) then
		return if paintId == savedPaint(vehicleId)
			then Loc.text("PaintOn", { paint = name })
			else name,
			nil,
			"o"
	elseif p.vip then
		return Loc.text("PaintVip", { paint = name }), Loc.source("GET VIP"), "o"
	elseif p.chest then
		return Loc.text("PaintChest", { paint = name }), nil, "o"
	end
	return Loc.text("PaintBuy", { paint = name, price = money(p.price) }),
		Loc.text("BuyPrice", { price = money(p.price) }),
		if cashNow() >= p.price then "o" else "gy"
end

local function pageModel(id: string): SheetSpec.CarPage
	local stats = Vehicles.ById[id]
	local points = (json("Mastery")[id] or 0) :: number
	local level, into, span = UpgradeRules.progress(points)
	local cars = ownedList()
	local tabs = {}
	for i, name in TABS do
		tabs[i] = Style.upper(Loc.source(name))
	end
	local m: SheetSpec.CarPage = {
		name = Style.upper(Loc.source(stats.name)),
		sub = Style.upper(Loc.text("MasteryNeed", { n = level })),
		blurb = Style.upper(Loc.source(stats.blurb)),
		nav = Style.upper(Loc.text("OwnedNav", { n = table.find(cars, id) or 1, of = #cars })),
		tabs = tabs,
		tab = tab,
	}
	local cash = cashNow()
	if tab == 1 then
		local now = shares(UpgradeRules.stats(stats, upgradesOn(id)))
		m.stats = {}
		for _, name in { "Speed", "Accel", "Handling", "Weight" } do
			table.insert(
				m.stats,
				{ label = Style.upper(Loc.source(name)), on = math.floor(now[name] * 20 + 0.5) }
			)
		end
		local pay = GarageRules.hitPay(
			stats.weight,
			stats.topSpeed,
			Economy.GaragePaySpeedShare,
			Economy,
			stats.pay
		)
		local topples =
			GarageRules.topples(stats.weight, stats.topSpeed, SmashConfig, stats.maxBreak)
		m.lines = {
			{ text = Style.upper(Loc.text("AboutPerHit", { money = money(pay) })), c = "y" },
			{
				text = Style.upper(
					Loc.source(if topples then "TOPPLES BUILDINGS" else "SMASHES HOLES")
				),
				c = if topples then "o" else "p",
			},
		}
	elseif tab == 2 then
		m.mastery = Style.upper(
			if level >= UpgradeConfig.MaxLevel
				then Loc.text("Mastered")
				else Loc.text("MasteryLine", { n = level, have = into, need = span })
		)
		m.masteryValue = if level >= UpgradeConfig.MaxLevel
			then 100
			elseif span > 0 then into / span * 100
			else 0
		m.upgrades = {}
		local saved = (json("Upgrades")[id] or {}) :: { [string]: boolean }
		for n, up in UpgradeConfig.ByVehicle[id] or {} do
			local open = UpgradeRules.upgradeOpen(level, n)
			local bought = saved[tostring(n)]
			local state, key = "lock", ""
			local text = Loc.source(up.text)
			if not open then
				text = Loc.text("MasteryFirst", { n = UpgradeConfig.UpgradeLevel[n] })
			elseif bought == nil then
				local price = UpgradeRules.price(id, stats.price, n)
				state = if cash >= price then "buy" else "poor"
				key = Loc.text("FitPrice", { price = money(price) })
			else
				state = if bought then "fitted" else "stored"
				key = Loc.source(if bought then "FITTED" else "STORED")
			end
			table.insert(m.upgrades, {
				level = tostring(UpgradeConfig.UpgradeLevel[n] or n),
				name = Style.upper(Loc.source(up.name)),
				text = Style.upper(text),
				state = state,
				key = Style.upper(key),
			})
		end
	elseif tab == 3 then
		local have = paintsBought()
		local selected = triedPaint or savedPaint(id)
		m.paintNote = Style.upper(Loc.source("Paints work on every car."))
		m.swatches = {}
		for _, p in PaintConfig.List do
			table.insert(m.swatches, {
				id = p.id,
				color = hexOf(PaintRules.colour(id, p.id)),
				locked = not PaintRules.isOpen(have, p.id),
			})
		end
		local line, key = paintWords(id, selected)
		m.paintLine = Style.upper(line)
		m.paintKey = Style.upper(key or "")
	else
		m.decals = {}
		local all = { { id = "None", level = 0, name = "None" } }
		for _, d in UpgradeConfig.Decals do
			table.insert(all, d :: any)
		end
		for _, d in all do
			local name = if d.id == "Signature"
				then UpgradeConfig.Signature[id] or d.name
				else d.name
			table.insert(m.decals, {
				id = d.id,
				name = Style.upper(Loc.source(name)),
				need = if d.level > level
					then Style.upper(Loc.text("MasteryNeed", { n = d.level }))
					else nil,
			})
		end
	end
	return m
end

-- move the PAINT tab's brackets, line and key to the colour picked, and show it on the picture
local function showPaint(id: string)
	local p = page
	if not p or tab ~= 3 then
		return
	end
	local refs = p.modal.refs
	local selected = triedPaint or savedPaint(id)
	for i, paint in PaintConfig.List do
		if paint.id == selected then
			local x, y = SheetSpec.paintSlot(i)
			refs.Pick.Position = UDim2.fromOffset(x - 6, y - 6)
		end
	end
	local line, key, style = paintWords(id, selected)
	Style.setText(refs.PaintLine, line)
	refs.PaintKey.Visible = key ~= nil
	if key then
		Style.setKey(refs.PaintKey, style, false)
		Style.setKeyText(refs.PaintKey, key)
	end
	if p.model then
		paintModel(p.model, id, selected)
	end
end

function buildPage()
	local id = chosenId
	local stats = Vehicles.ById[id]
	if page then
		page.modal.destroy()
	end
	local modal = Style.modal(gui, SheetSpec.carPage(pageModel(id)), "GarageCar", false)
	local refs = modal.refs
	modal.cover.ZIndex = 6
	modal.cover.Visible = true
	local shown = picture(refs.Picture, stats, triedPaint)
	page = { modal = modal, model = shown, id = id, tab = tab }
	refs.Chip.Visible = false

	Style.onTap(refs.Close, Garage.close)
	Style.onTap(refs.Back, function()
		closePage()
		refreshList()
	end)
	local cars = ownedList()
	local function step(dir: number)
		local at = table.find(cars, id) or 1
		triedPaint = nil
		choose(cars[(at - 1 + dir) % #cars + 1])
		buildPage()
	end
	refs.Prev.Visible = #cars > 1
	refs.Next.Visible = #cars > 1
	Style.onTap(refs.Prev, function()
		step(-1)
	end)
	Style.onTap(refs.Next, function()
		step(1)
	end)
	local inIt = player:GetAttribute("VehicleId") == id
	Style.setKey(refs.Action, if inIt then "gy" else "g", inIt)
	Style.setKeyText(refs.Action, Loc.source(if inIt then "Driving" else "Drive"))
	refs.Action:SetAttribute("VehicleId", id)
	Style.onTap(refs.Action, function()
		spawn(id)
	end)
	for i in TABS do
		Style.onTap(refs["Tab" .. i], function()
			if i ~= 3 then
				triedPaint = nil -- a colour tried on and not bought comes off when you leave PAINT
			end
			tab = i
			buildPage()
		end)
	end
	modal.card:SetAttribute("Tab", TABS[tab]) -- the open tab, for client/Guide's garage tour

	if tab == 2 then
		local level = UpgradeRules.level((json("Mastery")[id] or 0) :: number)
		for n in UpgradeConfig.ByVehicle[id] or {} do
			local key = refs["Up" .. n]
			if key then
				Style.onTap(key, function()
					local set = json("Upgrades")[id]
					local bought = set and set[tostring(n)]
					if not UpgradeRules.upgradeOpen(level, n) then
						return
					elseif bought == nil then
						Net.waitFor("BuyUpgrade"):FireServer(id, n)
					else
						Net.waitFor("SetUpgrade"):FireServer(id, n, not bought)
					end
				end)
			end
		end
	elseif tab == 3 then
		for _, p in PaintConfig.List do
			Style.onTap(refs["Paint" .. p.id], function()
				triedPaint = p.id
				showPaint(id)
				paintToken += 1
				local token = paintToken
				if PaintRules.isOpen(paintsBought(), p.id) and p.id ~= savedPaint(id) then
					task.delay(SEND_AFTER, function()
						if token == paintToken then
							Net.waitFor("SetPaint"):FireServer(id, p.id)
						end
					end)
				end
			end)
		end
		Style.onTap(refs.PaintKey, function()
			local selected = triedPaint or savedPaint(id)
			local p = PaintConfig.ById[selected]
			if not p or PaintRules.isOpen(paintsBought(), selected) then
				return
			elseif p.vip then
				Net.waitFor("BuyPass"):FireServer("VIP")
			elseif not p.chest then
				Net.waitFor("BuyPaint"):FireServer(selected)
			end
		end)
		showPaint(id)
	elseif tab == 4 then
		local level = UpgradeRules.level((json("Mastery")[id] or 0) :: number)
		local decal = (json("Decals")[id] or "None") :: string
		local rgb = PaintRules.colour(id, savedPaint(id))
		local n = 0
		for _, d in { { id = "None", level = 0 }, table.unpack(UpgradeConfig.Decals :: { any }) } do
			n += 1
			local open = d.level <= level
			-- a strip of the decal's art on the car's paint colour
			local art = Instance.new("ImageLabel")
			art.BorderSizePixel = 0
			art.Size = UDim2.fromScale(1, 1)
			art.ScaleType = Enum.ScaleType.Stretch
			art.ImageRectOffset = Vector2.new(0, 0)
			art.ImageRectSize = Vector2.new(1024, 341)
			local image = if d.id == "None" then 0 else UpgradeRules.image(id, d.id)
			art.Image = if image ~= 0 then `rbxassetid://{image}` else ""
			art.BackgroundColor3 = if rgb
				then Color3.fromRGB(rgb[1], rgb[2], rgb[3])
				else Style.colors.grey
			art.ImageTransparency = if open then 0 else 0.6
			art.BackgroundTransparency = if open then 0 else 0.6
			art.Parent = refs["Art" .. d.id]
			if d.id == decal then
				local x, y = SheetSpec.decalSlot(n)
				refs.Pick.Position = UDim2.fromOffset(x - 6, y - 6)
			end
			Style.onTap(refs["Decal" .. d.id], function()
				if open then
					Net.waitFor("SetDecal"):FireServer(id, d.id)
				end
			end)
		end
	end

	Pad.menu(modal.cover, {
		first = function()
			return refs.Action
		end,
		close = function()
			closePage()
			refreshList()
			GuiService.SelectedObject = list.refs[chosenId]
		end,
		shoulders = function(dir: number)
			if #cars > 1 then
				step(dir)
			end
		end,
	})
end

---------------------------------------------------------------- open and close

function Garage.isOpen(): boolean
	return list ~= nil and list.cover.Visible
end

function Garage.close()
	closePage()
	if list then
		list.cover.Visible = false
	end
end

-- open on the list, or straight on one car (picked; on its page when it is yours and tune is asked for)
function Garage.open(id: string?)
	if id and Vehicles.ById[id] then
		chosenId = id
	end
	closePage()
	if Garage.onOpen then
		Garage.onOpen()
	end
	list.place()
	list.cover.Visible = true
	refreshList()
	local pop = list.card:FindFirstChild("Open") :: UIScale?
	if not pop then
		pop = Instance.new("UIScale")
		assert(pop, "scale")
		pop.Name = "Open"
		pop.Parent = list.card
	end
	assert(pop, "scale")
	pop.Scale = Style.P.OpenFrom
	TweenService:Create(pop, TweenInfo.new(Style.P.OpenTime), { Scale = 1 }):Play()
	require(script.Parent.Track).opened("Garage")
	require(script.Parent.Track).viewed("Garage", chosenId)
end

function Garage.refresh()
	if not Garage.isOpen() then
		return
	end
	refreshList()
	if page then
		if not owns(page.id) then
			closePage()
		else
			buildPage()
		end
	end
end

---------------------------------------------------------------- for client/Guide

-- the picked car, a car's tile, the picked car's main key (BUY / DRIVE) and the car page's BACK key
function Garage.chosen(): string
	return chosenId
end

function Garage.tuning(): boolean
	return page ~= nil
end

function Garage.row(id: string): GuiObject?
	return if list then list.refs[id] else nil
end

function Garage.action(): GuiObject?
	if page then
		return page.modal.refs.Action
	elseif not list then
		return nil
	end
	for _, name in { "KeyDrive", "KeyWide", "KeyBottom" } do
		if list.refs[name].Visible then
			return list.refs[name]
		end
	end
	return nil
end

function Garage.back(): GuiObject?
	return if page then page.modal.refs.Back else nil
end

-- the sheet's card (the tour box sits on its bottom left)
function Garage.card(): GuiObject?
	return if list then list.card else nil
end

---------------------------------------------------------------- build

function Garage.build(hudGui: ScreenGui)
	gui = hudGui
	local cars = {}
	for _, v in Vehicles.List do
		table.insert(cars, carModel(v))
	end
	local stats = {}
	for _, name in { "Speed", "Weight", "Grip" } do
		table.insert(stats, { label = Style.upper(Loc.source(name)), on = 0 })
	end
	list = Style.modal(
		gui,
		SheetSpec.garage({
			count = "",
			cars = cars,
			name = "",
			blurb = "",
			stats = stats,
			note = "",
		}),
		"Garage"
	)
	list.cover.ZIndex = 5
	local refs = list.refs
	Style.setText(refs.Title, Loc.source("Garage"))
	Style.onTap(refs.Close, Garage.close)
	for _, v in Vehicles.List do
		local tile = refs[v.id] :: TextButton
		-- a tap picks the car; on a gamepad, moving onto a tile picks it and A goes to its key
		tile.Activated:Connect(function()
			choose(v.id)
			if Pad.usingGamepad() then
				GuiService.SelectedObject = Garage.action()
			end
		end)
		tile.SelectionGained:Connect(function()
			choose(v.id)
		end)
	end
	Style.onTap(refs.KeyWide, function()
		buy(Vehicles.ById[chosenId])
	end)
	Style.onTap(refs.KeyBottom, function()
		buy(Vehicles.ById[chosenId])
	end)
	Style.onTap(refs.KeyTop, function()
		local offer = Trial.offer(chosenId, true)
		if offer and offer.ready then
			Trial.drive()
			Garage.close()
		end
	end)
	Style.onTap(refs.KeyDrive, function()
		spawn(chosenId)
	end)
	Style.onTap(refs.KeyTune, function()
		tab = 1
		buildPage()
	end)
	Pad.menu(list.cover, {
		first = function()
			return refs[chosenId]
		end,
		close = Garage.close,
	})

	for _, attr in
		{
			"Money",
			"Owned",
			"Paint",
			"Paints",
			"Mastery",
			"Upgrades",
			"Decals",
			"CarOfDay",
			"VehicleId",
			"PassVIP",
		}
	do
		player:GetAttributeChangedSignal(attr):Connect(function()
			-- a paint just bought or VIP just got: the colour tried on becomes the car's
			local p = page
			if (attr == "Paints" or attr == "PassVIP") and p and triedPaint then
				if
					triedPaint ~= savedPaint(p.id) and PaintRules.isOpen(paintsBought(), triedPaint)
				then
					Net.waitFor("SetPaint"):FireServer(p.id, triedPaint)
				end
			end
			Garage.refresh()
		end)
	end
	-- the trial key counts down, and the trial offer is reported once it is on screen
	task.spawn(function()
		while true do
			task.wait(1)
			if Garage.isOpen() and not page and chosenId == "Roadster" then
				refreshList()
			end
		end
	end)
end

return Garage
