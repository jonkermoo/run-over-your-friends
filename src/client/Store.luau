--!strict
-- The store (laid out in Shared.Ui.SheetSpec.store) and the "need more money" card (Shared.Ui.PopSpec), in the
-- Hud gui. The store has four side tabs over one well: DEALS (the Starter Pack banner while it is offered, kept in
-- step by client/StarterCard, and the best picks), MONEY (the cash packs), PASSES (the game passes) and FREE (the
-- group reward). Its sheet is rebuilt when the tab or what the player owns changes. Tapping BUY on a car you
-- can't afford (client/Garage) offers the smallest cash pack that covers the gap, or the Starter Pack while the
-- player is still near the start.

local GroupService = game:GetService("GroupService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Products = require(ReplicatedStorage.Shared.Config.Products)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Garage = require(script.Parent.Garage)
local Pad = require(script.Parent.Pad)
local Popups = require(script.Parent.Popups)
local StarterCard = require(script.Parent.StarterCard)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local money = Style.money

local Store = {}
Store.onOpen = nil :: (() -> ())? -- set by client/Hud: other sheets close

local TABS = { "DEALS", "MONEY", "PASSES", "FREE" }
local PASSES = {
	{ name = "Roadster", title = "ROADSTER", icon = "bolt", short = "Jet, air control" },
	{ name = "DoubleMoney", title = "2x MONEY", icon = "cash", short = "" },
	{ name = "VIP", title = "VIP", icon = "crown", short = "" },
}

local gui: ScreenGui
local modal: Style.Card? = nil
local isOpen = false
local tab = 1
local starter: StarterCard.StoreState? = nil
local build: () -> ()

-- "R$ 99": the configured price until Roblox's real one has been read
local robux: { [string]: number } = {}
local function robuxOf(product: Products.Product): string
	local text = "R$ " .. (robux[product.key] or product.robux)
	if product.id == 0 and RunService:IsStudio() then
		text ..= " (test)"
	end
	return text
end
for _, pack in Products.MoneyPacks do
	if pack.id ~= 0 then
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(pack.id, Enum.InfoType.Product)
			end)
			if ok and info and info.PriceInRobux then
				robux[pack.key] = info.PriceInRobux
				if isOpen then
					build()
				end
			end
		end)
	end
end

local function passText(name: string): string
	if name == "Roadster" then
		return Loc.text("PassRoadsterText", { money = money(Economy.RoadsterPassMoney) })
	elseif name == "VIP" then
		return Loc.text("PassVipText", { pct = math.floor((Economy.VipMoney - 1) * 100 + 0.5) })
	end
	return Loc.source("Double money from every hit.")
end

-- a pass's key: OWNED, or GET (a test toggle in Studio while the pass has no id)
local function passKey(name: string): (string, string)
	local test = RunService:IsStudio() and Economy.Passes[name] == 0
	if player:GetAttribute("Pass" .. name) == true then
		return Loc.source(if test then "OWNED (test)" else "OWNED"), "gy"
	end
	return Loc.source(if test then "TEST TOGGLE" else "GET"), "g"
end

local function groupLive(): boolean
	return Economy.GroupId ~= 0 or RunService:IsStudio() -- no group yet: nothing to offer outside Studio
end

local function shownTabs(): { number }
	local out = { 1, 2, 3 }
	if groupLive() then
		table.insert(out, 4)
	end
	return out
end

local function packCard(pack: Products.Product): SheetSpec.StoreCard
	return {
		id = pack.key,
		icon = "cash",
		name = Loc.source(string.upper(pack.title)),
		text = money(pack.money or 0),
		key = robuxOf(pack),
		style = "g",
		tag = if pack.tag then Style.upper(Loc.source(pack.tag)) else nil,
	}
end

local function groupParts(): (string, string, string)
	local claimed = player:GetAttribute("GroupClaimed") == true
	return Loc.text("GroupRewardText", { money = money(Economy.GroupReward) }),
		Loc.source(if claimed then "CLAIMED" else "CLAIM"),
		if claimed then "gy" else "o"
end

local function model(): SheetSpec.Store
	local tabs = {}
	for _, i in shownTabs() do
		table.insert(tabs, {
			label = Style.upper(Loc.source(TABS[i])),
			badge = if i == 1 and starter and starter.off then "1" else nil,
		})
	end
	local m: SheetSpec.Store = {
		cash = money((player:GetAttribute("Money") or 0) :: number),
		tabs = tabs,
		tab = table.find(shownTabs(), tab) or 1,
	}
	if tab == 1 then
		local st = starter
		if st then
			local items = {}
			for _, it in StarterCard.items() do
				table.insert(items, { icon = it.icon, color = it.color, label = it.label })
			end
			m.starter = {
				title = Loc.source(string.upper(Products.Starter.title)),
				line = Style.upper(st.line),
				items = items,
				off = if st.off then Style.upper(st.off) else nil,
				was = st.was,
				price = st.price,
				priceSize = Style.keySize(st.price, 210, { 24, 18, 12 }),
				timer = if st.timer then Style.upper(st.timer) else nil,
			}
		end
		-- the picks: the tagged cash pack, the Roadster pass and the group reward
		m.cards = {}
		local pick = Products.MoneyPacks[math.min(3, #Products.MoneyPacks)]
		table.insert(m.cards, packCard(pick))
		local key, style = passKey("Roadster")
		table.insert(m.cards, {
			id = "PassRoadster",
			icon = "bolt",
			name = Style.upper(Loc.source("Roadster pass")),
			text = Style.upper(Loc.source(PASSES[1].short)),
			key = Style.upper(key),
			style = style,
		})
		if groupLive() then
			local _, groupKey, groupStyle = groupParts()
			table.insert(m.cards, {
				id = "Group",
				icon = "people",
				name = Style.upper(Loc.source("Group reward")),
				text = Style.upper(Loc.text("MoneyFree", { money = money(Economy.GroupReward) })),
				key = Style.upper(groupKey),
				style = groupStyle,
			})
		end
	elseif tab == 2 then
		m.cards = {}
		for _, pack in Products.MoneyPacks do
			table.insert(m.cards, packCard(pack))
		end
	elseif tab == 3 then
		m.rows = {}
		for _, p in PASSES do
			local key, style = passKey(p.name)
			table.insert(m.rows, {
				id = "Pass" .. p.name,
				icon = p.icon,
				name = Style.upper(Loc.source(p.title)),
				text = Style.upper(passText(p.name)),
				key = Style.upper(key),
				style = style,
			})
		end
	else
		local text, key, style = groupParts()
		m.rows = {
			{
				id = "Group",
				icon = "people",
				name = Style.upper(Loc.source("Group reward")),
				text = Style.upper(text),
				key = Style.upper(key),
				style = style,
			},
		}
	end
	return m
end

local function claimGroup()
	if player:GetAttribute("GroupClaimed") == true then
		return
	end
	if Economy.GroupId ~= 0 then
		-- Roblox's own join prompt; the server checks membership either way
		pcall(function()
			(GroupService :: any):PromptJoinAsync(Economy.GroupId)
		end)
	end
	Net.waitFor("ClaimGroup"):FireServer()
end

function build()
	if modal then
		modal.destroy()
	end
	local m = Style.modal(gui, SheetSpec.store(model()), "Store")
	modal = m
	m.cover.ZIndex = 5
	m.cover.Visible = isOpen
	local refs = m.refs
	Style.setText(refs.Title, Loc.source("Store"))
	Style.onTap(refs.Close, Store.close)
	for at, i in shownTabs() do
		Style.onTap(refs["Tab" .. at], function()
			tab = i
			require(script.Parent.Track).viewed("Store", TABS[i])
			build()
		end)
	end
	if refs.StarterBuy then
		-- the deal's chip, old price and clock only while the deal runs
		local st = starter
		refs.StarterOff.Visible = st ~= nil and st.off ~= nil
		refs.StarterWas.Visible = st ~= nil and st.was ~= nil
		refs.StarterTimer.Visible = st ~= nil and st.timer ~= nil
		Style.onTap(refs.StarterBuy, function()
			Net.waitFor("BuyProduct"):FireServer(StarterCard.current().key)
		end)
	end
	for _, pack in Products.MoneyPacks do
		local key = refs["Buy" .. pack.key]
		if key then
			Style.onTap(key, function()
				Net.waitFor("BuyProduct"):FireServer(pack.key)
			end)
		end
	end
	for _, p in PASSES do
		local key = refs["BuyPass" .. p.name]
		if key then
			Style.onTap(key, function()
				Net.waitFor("BuyPass"):FireServer(p.name)
			end)
		end
	end
	if refs.BuyGroup then
		Style.onTap(refs.BuyGroup, claimGroup)
	end
	Pad.menu(m.cover, {
		first = function()
			return refs.StarterBuy or refs["Tab" .. (table.find(shownTabs(), tab) or 1)]
		end,
		close = Store.close,
		shoulders = function(dir: number)
			local shown = shownTabs()
			local at = math.clamp((table.find(shown, tab) or 1) + dir, 1, #shown)
			if shown[at] ~= tab then
				tab = shown[at]
				build()
				local now = modal
				if now and Pad.usingGamepad() then
					GuiService.SelectedObject = now.refs["Tab" .. at]
				end
			end
		end,
	})
end

function Store.isOpen(): boolean
	return isOpen
end

function Store.close()
	isOpen = false
	if modal then
		modal.cover.Visible = false
	end
end

function Store.open()
	if Store.onOpen then
		Store.onOpen()
	end
	isOpen = true
	tab = 1
	build()
	require(script.Parent.Track).opened("Store")
	require(script.Parent.Track).viewed("Store", TABS[tab])
end

function Store.refresh()
	if isOpen then
		build()
	end
end

---------------------------------------------------------------- the "need more money" card

local upsell: Style.Card? = nil

function Store.upsellOpen(): boolean
	return upsell ~= nil
end

function Store.closeUpsell()
	if upsell then
		upsell.destroy()
		upsell = nil
	end
end

-- tapping BUY on a car you can't afford: suggest the smallest pack that covers the gap
function Store.offerFor(stats: Vehicles.Vehicle)
	-- still near the start: the Starter Pack is the better buy than any cash pack (at the deal or full price)
	if StarterCard.eligible() then
		Store.closeUpsell()
		StarterCard.show()
		return
	end
	local cash = (player:GetAttribute("Money") or 0) :: number
	local price = Garage.priceOf(stats)
	local gap = price - cash
	local pick = Products.MoneyPacks[#Products.MoneyPacks]
	for _, pack in Products.MoneyPacks do
		if (pack.money or 0) >= gap then
			pick = pack
			break
		end
	end
	Store.closeUpsell()
	local m = Style.modal(
		gui,
		PopSpec.cantAfford({
			title = Style.upper(Loc.text("NeedMore", { money = money(gap) })),
			line = Style.upper(Loc.text("CostsHave", {
				car = Loc.source(stats.name),
				price = money(price),
				cash = money(cash),
			})),
			pack = Loc.source(string.upper(pick.title)),
			gives = Style.upper(Loc.text("PlusCash", { money = money(pick.money or 0) })),
			key = Style.upper(Loc.source("GET IT") .. " " .. robuxOf(pick)),
			no = Style.upper(Loc.source("KEEP DRIVING")),
		}),
		"Upsell"
	)
	upsell = m
	m.cover.ZIndex = 10
	m.cover.Visible = true
	m.refs.Main.Name = "UpsellBuy"
	Style.onTap(m.refs.Main, function()
		Store.closeUpsell()
		require(script.Parent.Track).offer("Upsell", "Pressed")
		Net.waitFor("BuyProduct"):FireServer(pick.key)
	end)
	Style.onTap(m.refs.Quiet, Store.closeUpsell)
	Style.onTap(m.refs.Close, Store.closeUpsell)
	-- gamepad: it starts on GET IT, and B is KEEP DRIVING
	Pad.menu(m.cover, {
		first = function()
			return m.refs.Main
		end,
		close = Store.closeUpsell,
	})
	require(script.Parent.Track).offer("Upsell", "Shown")
end

---------------------------------------------------------------- start

-- the Starter Pack ad waits until the player has had a proper go: Products.StarterOfferAfter seconds
-- of play, the tutorial done; then it queues behind the streak card (src/client/Popups). Once per session,
-- only for a player still near the start (client/StarterCard), and only until its discount window has run out.
local joinedAt = os.clock()
local starterOffered = false
local function maybeOfferStarter()
	if starterOffered then
		return
	end
	if not StarterCard.eligible() or StarterCard.dealState() == "over" then
		starterOffered = true
		return
	end
	if
		os.clock() - joinedAt < Products.StarterOfferAfter
		or not OnboardingRules.tutorialOver(
			player:GetAttribute("Tutorial"),
			player:GetAttribute("TutorialOffer"),
			Onboarding
		)
	then
		return
	end
	starterOffered = true
	Popups.want("Starter", 2, function()
		-- (it may be coming back minutes later: not once the deal has run out)
		if StarterCard.eligible() and StarterCard.dealState() ~= "over" then
			Store.closeUpsell()
			StarterCard.show()
		end
	end, StarterCard.hide, StarterCard.isOpen, nil, true)
end

function Store.build(hudGui: ScreenGui)
	gui = hudGui
	StarterCard.bindStore(function(state: StarterCard.StoreState?)
		local changed = (state == nil) ~= (starter == nil)
			or (
				state ~= nil
				and starter ~= nil
				and (state.price ~= starter.price or state.off ~= starter.off)
			)
		starter = state
		local m = modal
		if isOpen and tab == 1 and m then
			if changed then
				build()
			elseif state and state.timer and m.refs.StarterTimer then
				Style.setText(m.refs.StarterTimer, state.timer) -- the countdown ticks in place
			end
		end
	end)
	StarterCard.start(gui)
	build()
end

function Store.start()
	for _, attr in { "GroupClaimed", "Bought", "PassRoadster", "PassDoubleMoney", "PassVIP" } do
		player:GetAttributeChangedSignal(attr):Connect(Store.refresh)
	end
	player:GetAttributeChangedSignal("Owned"):Connect(function()
		Store.closeUpsell() -- bought it: the "need more money" card from an earlier try is out of date
	end)
	task.spawn(function()
		while not starterOffered do
			task.wait(2)
			maybeOfferStarter()
		end
	end)
end

return Store
