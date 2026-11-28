--!strict
-- The Starter Pack card (Config/Products, Rules/Offer): what's inside (the cars as pictures, the cash), what it's
-- worth and how that compares with the money packs, and the price. The first time it shows, the server starts
-- the player's discount window; while that runs the card sells the StarterDeal at the struck-through full
-- price's discount with a live countdown, and afterwards the full price. client/Hud decides when it shows (the
-- timed pop-up and the garage when a car is out of reach) and keeps the store row in step through here.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Offer = require(ReplicatedStorage.Shared.Rules.Offer)
local Products = require(ReplicatedStorage.Shared.Config.Products)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Pad = require(script.Parent.Pad)
local Popups = require(script.Parent.Popups)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Style = require(script.Parent.Style)
local Track = require(script.Parent.Track)

local StarterCard = {}

local player = Players.LocalPlayer
local FULL, DEAL = Products.Starter, Products.StarterDeal

local prices: { [string]: number } = {}
for _, v in Vehicles.List do
	prices[v.id] = v.price
end
local WORTH = Offer.worth(FULL, prices)
local UNTIL_PRICE = prices[Products.StarterUntil] or math.huge

-- the Robux price shown: the configured one until the product exists, then Roblox's own
local robuxShown: { [string]: number } = { [FULL.key] = FULL.robux, [DEAL.key] = DEAL.robux }
for _, product in { FULL, DEAL } do
	if product.id ~= 0 then
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(product.id, Enum.InfoType.Product)
			end)
			if ok and info and info.PriceInRobux then
				robuxShown[product.key] = info.PriceInRobux
			end
		end)
	end
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function dealEnds(): number
	return (player:GetAttribute("StarterDealEnds") or 0) :: number
end

function StarterCard.bought(): boolean
	return string.find(
		"," .. ((player:GetAttribute("Bought") or "") :: string) .. ",",
		"," .. FULL.key .. ",",
		1,
		true
	) ~= nil
end

-- not bought and still near the start (owns nothing as dear as Products.StarterUntil)
function StarterCard.eligible(): boolean
	if StarterCard.bought() then
		return false
	end
	local owned = string.split((player:GetAttribute("Owned") or "") :: string, ",")
	return Offer.eligible(owned, prices, UNTIL_PRICE)
end

function StarterCard.dealState(): string
	return Offer.dealState(dealEnds(), now())
end

-- the product on sale right now: the deal while its window runs, else the full price
function StarterCard.current(): Products.Product
	return if StarterCard.dealState() == "open" then DEAL else FULL
end

local function rs(product: Products.Product): string
	local text = "R$ " .. robuxShown[product.key]
	if product.id == 0 and RunService:IsStudio() then
		text ..= " (test)"
	end
	return text
end

---------------------------------------------------------------- the card

-- the pop-up (Shared.Ui.PopSpec.starter), built once into the gui handed to start
local modal: Style.Card? = nil
local onClose: (() -> ())? = nil

-- what the pack holds, as the pop-up's and the store banner's tiles
local function items(): { PopSpec.StarterItem }
	local out: { PopSpec.StarterItem } = {
		{
			icon = "coin",
			label = Style.money(FULL.money),
			value = Style.upper(Loc.source("Cash")),
		},
	}
	for _, id in FULL.vehicles or {} do
		local v = Vehicles.ById[id]
		if v then
			table.insert(out, {
				icon = "car",
				color = Style.P.CarPics[id] or "#ffffff",
				label = Style.upper(Loc.source(v.name)),
				value = Style.upper(Loc.text("WorthMoney", { money = Style.money(v.price) })),
			})
		end
	end
	return out
end
StarterCard.items = items

-- lay the pop-up out for what's on sale now
local function refresh()
	local m = modal
	if not m then
		return
	end
	local refs = m.refs
	local product = StarterCard.current()
	local deal = product == DEAL
	Style.setText(refs.Worth, Loc.text("WorthMoney", { money = Style.money(WORTH) }))
	refs.Timer.Visible = deal
	refs.Was.Visible = deal
	refs.Off.Visible = deal
	if deal then
		Style.setText(refs.Timer, Loc.text("DealEnds", { time = Offer.clock(dealEnds() - now()) }))
		Style.setText(refs.Was, "R$" .. robuxShown[FULL.key])
		Style.setChip(refs.Off, `-{Offer.percentOff(robuxShown[FULL.key], robuxShown[DEAL.key])}%`)
	end
	local price = rs(product)
	Style.setKeyText(refs.Main, price, Style.keySize(price, 258, { 24, 18, 12 }))
end

function StarterCard.isOpen(): boolean
	return modal ~= nil and modal.cover.Visible
end

function StarterCard.hide()
	local m = modal
	if m and m.cover.Visible then
		m.cover.Visible = false
		if onClose then
			onClose()
		end
	end
end

-- show the card (nothing if bought); the first showing starts the discount window on the server
function StarterCard.show(closed: (() -> ())?)
	local m = modal
	if not m or StarterCard.bought() then
		return
	end
	onClose = closed
	if StarterCard.dealState() == "fresh" then
		Net.waitFor("StarterDealSeen"):FireServer()
	end
	refresh()
	m.place()
	m.cover.Visible = true
	Track.offer("Starter", "Shown")
end

-- The store's banner follows the deal too: the store hands over a function that is told what to show
-- (nil once the pack is bought).
export type StoreState = {
	line: string,
	off: string?,
	was: string?,
	timer: string?,
	price: string,
}
local storeShow: ((StoreState?) -> ())? = nil
function StarterCard.bindStore(show: (StoreState?) -> ())
	storeShow = show
end

local function refreshStore()
	if not storeShow then
		return
	end
	if StarterCard.bought() then
		storeShow(nil)
		return
	end
	local product = StarterCard.current()
	local deal = product == DEAL
	storeShow({
		line = Loc.text("StarterWorthLine", { money = Style.money(WORTH) }),
		off = if deal
			then Loc.text(
				"OffToday",
				{ pct = Offer.percentOff(robuxShown[FULL.key], robuxShown[DEAL.key]) }
			)
			else nil,
		was = if deal then "R$" .. robuxShown[FULL.key] else nil,
		timer = if deal
			then Loc.text("EventEnds", { time = Offer.clock(dealEnds() - now()) })
			else nil,
		price = rs(product),
	})
end

function StarterCard.start(gui: ScreenGui)
	local m = Style.modal(
		gui,
		PopSpec.starter({
			title = Loc.source(string.upper(FULL.title)),
			note = Style.upper(Loc.source("One time only, once per account.")),
			items = items(),
			worth = "",
			timer = "",
			was = "",
			off = "-50%",
			price = rs(FULL),
			priceSize = 18,
			no = Style.upper(Loc.source("NO THANKS")),
		}),
		"StarterCard"
	)
	modal = m
	m.cover.ZIndex = 20
	local refs = m.refs
	refs.Main.Name = "StarterBuy"
	-- X: away for now; the unasked-for card (client/Popups "Starter") comes back later
	Style.onTap(refs.Close, function()
		StarterCard.hide()
		Popups.snooze("Starter")
	end)
	Style.onTap(refs.Main, function()
		local product = StarterCard.current()
		Track.offer("Starter", "Pressed")
		StarterCard.hide()
		Net.waitFor("BuyProduct"):FireServer(product.key)
	end)
	Style.onTap(refs.Quiet, StarterCard.hide)
	-- gamepad: it starts on the price, and B is NO THANKS
	Pad.menu(m.cover, {
		first = function()
			return refs.Main
		end,
		close = StarterCard.hide,
	})
	for _, name in { "Bought", "StarterDealEnds", "Owned" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if StarterCard.bought() then
				StarterCard.hide()
			end
			refreshStore()
			if StarterCard.isOpen() then
				refresh()
			end
		end)
	end
	refreshStore()
	-- the countdowns tick; when the deal runs out the card and the banner fall back to the full price
	task.spawn(function()
		while true do
			task.wait(1)
			if StarterCard.isOpen() then
				refresh()
			end
			refreshStore()
		end
	end)
end

return StarterCard
