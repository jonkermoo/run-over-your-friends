--!strict
-- Screen UI: the driving HUD (cash, menu keys, toasts, the speed, the controls card, the car card with its
-- meters and keys, the phone's touch buttons), the garage (3D previews, stats, buy and spawn) and the store
-- (passes, group reward). The HUD pieces are kit trees from Shared.Ui.HudSpec, built with Style.

local GroupService = game:GetService("GroupService")
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local CockpitConfig = require(ReplicatedStorage.Shared.Config.Cockpit)
local DriveHudConfig = require(ReplicatedStorage.Shared.Config.DriveHud)
local DriveHudRules = require(ReplicatedStorage.Shared.Rules.DriveHud)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local LayoutRules = require(ReplicatedStorage.Shared.Rules.Layout)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Products = require(ReplicatedStorage.Shared.Config.Products)
local SocialConfig = require(ReplicatedStorage.Shared.Config.Social)
local SocialRules = require(ReplicatedStorage.Shared.Rules.Social)
local TrialConfig = require(ReplicatedStorage.Shared.Config.Trial)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Cockpit = require(script.Parent.Cockpit)
local Drive = require(script.Parent.Drive)
local Garage = require(script.Parent.Garage)
local HudGroups = require(script.Parent.HudGroups)
local Pad = require(script.Parent.Pad)
local Popups = require(script.Parent.Popups)
local StarterCard = require(script.Parent.StarterCard)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local Hud = {}
Hud.onGoals = nil :: (() -> ())? -- set by the goals sheet; the GOALS key calls it
Hud.onMenu = nil :: (() -> ())? -- set by the goals sheet; called when the garage or store opens
Hud.onMap = nil :: (() -> ())? -- set by the city map; the MAP key calls it
Hud.mapOpen = nil :: (() -> boolean)? -- set by the city map; the MAP key is painted while it's open
local C, F = Style.colors, Style.fonts
local money = Style.money

local gui = Style.gui("Hud", 0)
local TOUCH = HudGroups.touch()

---------------------------------------------------------------- money and toasts

-- the driving HUD's groups (client/HudGroups): cash and menu on the left, the right column's panels
local groups = HudGroups.build(gui)
local right = HudGroups.right

-- toasts: top centre under the event sign, the newest on top, a couple at once (Shared.Ui.HudSpec)
local toasts: { { obj: GuiObject, node: Kit.Node } } = {}
local TOAST_ICONS = { goal = "flag", big = "coin", social = "people", info = "boom" }
local TOAST_HOLD = { goal = 3, big = 2.4, social = 2.6, info = 2.4 }

local function placeToasts()
	local y = HudSpec.toastTop(TOUCH, Style.scale())
	for _, t in toasts do
		Style.pin(t.obj, 0.5, 0, t.node.x, y)
		y += t.node.h + (HudSpec.ToastPitch - 54)
	end
end
Style.onLayout(placeToasts)

local function dropToast(obj: GuiObject)
	for i, t in toasts do
		if t.obj == obj then
			table.remove(toasts, i)
			break
		end
	end
	obj:Destroy()
	placeToasts()
end

local function pushToast(icon: string, text: string, amount: string?, hold: number)
	local w = Style.screen()
	local node = HudSpec.toast(icon, Style.upper(text), amount, TOUCH, HudSpec.toastRoom(w))
	local obj = Style.build(gui, node)
	obj.ZIndex = 20
	local face = obj:FindFirstChild("Face") :: GuiObject?
	if face then
		face.Active = false -- a toast never takes a tap meant for the game
	end
	table.insert(toasts, 1, { obj = obj, node = node })
	local most = if TOUCH then HudSpec.ToastMax.touch else HudSpec.ToastMax.desk
	while #toasts > most do
		toasts[#toasts].obj:Destroy()
		table.remove(toasts)
	end
	placeToasts()
	-- it drops in from a little higher
	local pop = Instance.new("UIScale")
	pop.Scale = Style.P.OpenFrom
	pop.Parent = obj
	TweenService:Create(pop, TweenInfo.new(Style.P.OpenTime), { Scale = 1 }):Play()
	task.delay(hold, function()
		if obj.Parent then
			dropToast(obj)
		end
	end)
end

-- the money a hit just paid: yellow, mid-screen under the combo shout
local gain = Style.mount(gui, HudSpec.gain(TOUCH))
local gainShown = 0
local function showGain(text: string)
	gainShown += 1
	local mine = gainShown
	Style.setText(gain, text)
	gain.Visible = true
	task.delay(Callouts.GainSeconds, function()
		if gainShown == mine then
			gain.Visible = false
		end
	end)
end
gain.Visible = false

-- text: English (matched in the translation table) or a Loc.msg line from the server (src/shared/Loc)
local function popup(line: string | Loc.Msg, kind: string)
	local text = Loc.resolve(line)
	if kind == "goal" then
		text = `{Loc.text("GoalDone")}: {text}`
	elseif not TOAST_ICONS[kind] then
		showGain(text)
		return
	end
	pushToast(TOAST_ICONS[kind], text, nil, TOAST_HOLD[kind] or 2.4)
end

-- a toast when Roblox friends are in the server: everyone here earns more
local friendsShown = 0
local function refreshFriends()
	local n = (player:GetAttribute("Friends") or 0) :: number
	if n > 0 and n ~= friendsShown then
		local pct =
			SocialRules.friendPercent(n, SocialConfig.FriendBonusPer, SocialConfig.FriendBonusMax)
		pushToast(
			"people",
			Loc.text(if n == 1 then "FriendsHere1" else "FriendsHere", { n = n, pct = pct }),
			nil,
			3
		)
	end
	friendsShown = n
end

local cashCols = if TOUCH then HudSpec.CashCols.touch else HudSpec.CashCols.desk
local shownMoney = 0
-- coins flying up out of the cash on a big gain
local function sparkle()
	for i = 1, Callouts.CashSparks do
		local coin = Style.icon(groups.cash, if i % 2 == 0 then "coin" else "cash", 24)
		coin.AnchorPoint = Vector2.new(0.5, 0.5)
		coin.Position = UDim2.fromScale(0.3 + math.random() * 0.6, 0.6)
		coin.ZIndex = 30
		local fly = TweenService:Create(
			coin,
			TweenInfo.new(0.5 + math.random() * 0.3, Enum.EasingStyle.Quad),
			{
				Position = UDim2.new(
					coin.Position.X.Scale + (math.random() - 0.5) * 0.6,
					0,
					1.2 + math.random() * 0.6,
					0
				),
				ImageTransparency = 1,
			}
		)
		fly:Play()
		fly.Completed:Once(function()
			coin:Destroy()
		end)
	end
end

local countUp: RBXScriptConnection? = nil
local function refreshMoney()
	local target = (player:GetAttribute("Money") or 0) :: number
	local from = shownMoney
	shownMoney = target
	if target > from then
		-- every gain bumps the cash; a big one bumps harder, flashes white and throws coins
		local big = target - from >= Callouts.CashBigGain
		groups.cashScale.Scale = if big then 1.3 else 1.12
		TweenService:Create(
			groups.cashScale,
			TweenInfo.new(if big then 0.45 else 0.3, Enum.EasingStyle.Back),
			{ Scale = 1 }
		):Play()
		if big then
			Style.setTextColour(groups.cashText, "w")
			task.delay(0.3, Style.setTextColour, groups.cashText, "y")
			sparkle()
		end
	end
	if countUp then
		countUp:Disconnect() -- a new gain carries on from what's shown now
	end
	local t0 = os.clock()
	local seconds = if math.abs(target - from) >= Callouts.CashBigGain then 0.8 else 0.4
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local k = math.clamp((os.clock() - t0) / seconds, 0, 1)
		local eased = 1 - (1 - k) ^ 3
		Style.setText(groups.cashText, HudSpec.cashText(from + (target - from) * eased, cashCols))
		if k >= 1 then
			conn:Disconnect()
		end
	end)
	countUp = conn
end

---------------------------------------------------------------- speed, controls card, stuck hint

-- bottom centre: the speed in three digits over a row of segments, and an R chip while reversing
local speedRefs: Style.Refs = {}
local dash = Style.mount(gui, HudSpec.speed(TOUCH), speedRefs)
dash.Visible = false

-- The controls card, bottom left (keyboard and gamepad players): the keys every car has, three to a column. It
-- is open for your first drives (Config/DriveHud), then folds into a KEYS chip; K or a click opens and folds it.
-- A car's own keys (its feature, the jet, the thruster) are on its card in the right column.
local controls = {
	card = nil :: GuiObject?,
	refs = {} :: Style.Refs,
	shape = "",
	open = false,
	choice = nil :: boolean?,
	drives = 0,
	returning = nil :: boolean?,
}
local keysChip = Style.mount(gui, HudSpec.keysChip(DriveHudConfig.ToggleKey))
keysChip.Visible = false

local function toggleControls()
	controls.open = not controls.open
	controls.choice = controls.open
end

-- gamepad button pictures in a slot built for them
local function pictures(slot: Instance?, keys: { string })
	if not slot or slot:FindFirstChild("Picture") then
		return
	end
	for i, name in keys do
		local img = Instance.new("ImageLabel")
		img.Name = "Picture"
		img.BackgroundTransparency = 1
		img.Position = UDim2.fromOffset((i - 1) * (HudSpec.PadPicture + HudSpec.PadPictureGap), 0)
		img.Size = UDim2.fromOffset(HudSpec.PadPicture, HudSpec.PadPicture)
		img.Image = UserInputService:GetImageForKeyCode((Enum.KeyCode :: any)[name])
		img.Parent = slot
	end
end

-- a row's words: its translated label, or the unstuck countdown
local function rowLabel(r: { label: string, wait: number? }): string
	return Style.upper(
		if r.wait then Loc.text("UnstuckWait", { n = r.wait }) else Loc.source(r.label)
	)
end

-- rows: {key?, keys?, label, wait?} from Rules/DriveHud; rebuilt only when the keys or the labels' lengths change
local function showControls(rows: { any })
	local list: { HudSpec.ControlRow } = {}
	local sig = {}
	for _, r in rows do
		local label = rowLabel(r)
		table.insert(
			list,
			{ key = r.key, pictures = if r.keys then #r.keys else nil, label = label }
		)
		table.insert(sig, (r.key or table.concat(r.keys, "+")) .. #label)
	end
	local w = Style.screen()
	local shape = table.concat(sig, ",") .. w
	if shape ~= controls.shape then
		controls.shape = shape
		if controls.card then
			controls.card:Destroy()
		end
		controls.refs = {}
		local card =
			Style.mount(gui, HudSpec.controls(list, HudSpec.controlsRoom(w)), controls.refs)
		controls.card = card
		local fold = Instance.new("TextButton")
		fold.Name = "Fold"
		fold.Text = ""
		fold.BackgroundTransparency = 1
		fold.Size = UDim2.fromScale(1, 1)
		fold.ZIndex = 50
		fold.Parent = card
		fold.Activated:Connect(toggleControls)
		for i, r in rows do
			if r.keys then
				pictures(controls.refs["Pictures" .. i], r.keys)
			end
		end
	end
	for i, r in list do
		local label = controls.refs["Label" .. i]
		if label then
			Style.setText(label, r.label)
		end
	end
end

do
	local fold = Instance.new("TextButton")
	fold.Name = "Fold"
	fold.Text = ""
	fold.BackgroundTransparency = 1
	fold.Size = UDim2.fromScale(1, 1)
	fold.ZIndex = 50
	fold.Parent = keysChip
	fold.Activated:Connect(toggleControls)
	UserInputService.InputBegan:Connect(function(input, used)
		if
			not used
			and Drive.state.driving
			and input.KeyCode == (Enum.KeyCode :: any)[DriveHudConfig.ToggleKey]
		then
			toggleControls()
		end
	end)
end

-- open for the first drives each time you join; once you open or fold it yourself, that sticks
local function onDriveStart()
	controls.drives += 1
	if controls.returning == nil then
		controls.returning = player:GetAttribute("Tutorial") == Onboarding.Steps.Done
	end
	controls.open = if controls.choice ~= nil
		then controls.choice
		else DriveHudRules.startsOpen(
			controls.drives,
			controls.returning == true,
			DriveHudConfig
		)
end

-- over the speed: the one hint you need right now (stuck: press T, or D-pad left on a gamepad)
local hintRefs: Style.Refs = {}
local hintBox = Style.mount(
	gui,
	HudSpec.stuckHint("T", Style.upper(Loc.source("Stuck? Back on the road"))),
	hintRefs
)
hintBox.Visible = false
pictures(hintRefs.HintPicture, { "DPadLeft" })

---------------------------------------------------------------- the car card (right column)

-- The car you drive gets a card in the right column when it has something of its own to show: the Roadster
-- trial's clock, a jet or thruster meter, and (keyboard and gamepad) the keys only this car has.
local carShape = ""
local function clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function showCar(
	s: typeof(Drive.state),
	stats: Vehicles.Vehicle?,
	rows: { any },
	console: boolean
)
	if not s.driving or not stats then
		if carShape ~= "" then
			carShape = ""
			right.set("car", nil)
		end
		return
	end
	local hasJet = Vehicles.has(stats, "Jet")
	local hasThruster = Vehicles.has(stats, "Thruster")
	local left = player:GetAttribute("TrialLeft")
	local trial = typeof(left) == "number" and stats.id == TrialConfig.Car
	local meters = {}
	if hasJet then
		local pct = math.floor(s.boost + 0.5)
		table.insert(meters, { value = pct, label = Loc.text("JetMeter", { n = pct }) })
	elseif hasThruster then
		local pct = math.floor(s.thruster * 100 + 0.5)
		table.insert(
			meters,
			{ value = pct, label = Loc.text("BoostMeter", { n = pct }), style = "o" }
		)
	end
	local keys: { HudSpec.ControlRow } = {}
	if not TOUCH then
		for _, r in rows do
			table.insert(
				keys,
				{
					key = r.key,
					pictures = if r.keys then #r.keys else nil,
					label = rowLabel(r),
					names = r.keys,
				} :: any
			)
		end
	end
	if not trial and #meters == 0 and #keys == 0 then
		if carShape ~= "" then
			carShape = ""
			right.set("car", nil)
		end
		return
	end
	local line = if trial then Loc.text("TrialTimeLeft", { time = clock(left :: number) }) else nil
	local title = if trial
		then Loc.text("TrialTitle", { car = Loc.source(stats.name) })
		else Loc.source(stats.name)
	local hint = if TOUCH and hasJet then Loc.source("Hold FLY to rise") else nil
	local shape = table.concat({
		title,
		line or "",
		if meters[1] then meters[1].label else "",
		tostring(#keys),
		if keys[1] then keys[#keys].label else "",
		tostring(console),
	}, "|")
	if shape == carShape then
		return
	end
	carShape = shape
	right.set("car", { title = title, line = line, meters = meters, keys = keys, hint = hint })
	task.defer(function()
		for i, k in keys do
			local names = (k :: any).names
			if names then
				pictures(right.ref("CarPictures" .. i), names)
			end
		end
	end)
end

---------------------------------------------------------------- menu keys

-- the menu keys (client/HudGroups lays them out: a column under the cash on a computer, one row after it on a
-- touch screen): blue keys with a pixel icon each; the open one is white and flat
local tabs: { TextButton } = {}
local function tab(id: string, icon: string, label: string, order: number, key: string?): TextButton
	local b = groups.item({ id = id, icon = icon, label = label, key = key }, order)
	table.insert(tabs, b)
	return b
end
local garageButton = tab("Garage", "car", "Garage", 1)
local storeButton = tab("Store", "bag", "Store", 2)
local goalsButton = tab("Goals", "flag", "Goals", 3)
groups.show("Goals", false)
-- the full-screen city map (client/CityMap); M opens it too
local mapButton = tab("Map", "map", "Map", 4, if TOUCH then nil else "M")
-- invite friends (Config/Social): Roblox's invite prompt; a friend who joins from it pays you a bonus
local inviteButton = tab("Invite", "people", "Invite", 5)
groups.slot("SettingsSlot", 6) -- client/Settings draws its key here, in its own gui
-- gamepad: D-pad right puts the selection on the keys (client/Pad)
Pad.strip(gui:FindFirstChild("Menu") :: GuiObject, Enum.KeyCode.DPadRight, function()
	return garageButton
end)

-- the open sheet's key is white and flat
local markedTab: TextButton? = nil
local function markTab(active: TextButton?)
	if active == markedTab then
		return
	end
	markedTab = active
	for _, b in tabs do
		Style.setKey(b, if b == active then "w" else "b", b == active)
	end
end

-- the garage and the store share one sheet in the middle of the screen, never over the menu strip (the
-- strip's tabs switch between them): a big title, a dashed lane line, a yellow X, and a scrolling list
local TOP, BOTTOM = LayoutConfig.SheetTop, LayoutConfig.SheetBottom
local sheets: { Frame } = {}

local screenFit = gui:FindFirstChild("ScreenFit") :: UIScale?

-- centre the sheets on the screen's GUI area (layout px, so the drawn scale is undone first)
local function placeSheets()
	local h = gui.AbsoluteSize.Y / (if screenFit then screenFit.Scale else Style.scale())
	local y = LayoutRules.sheetCentre(h, Style.P.Sheet[2], TOP, BOTTOM)
	for _, p in sheets do
		p.Position = UDim2.new(0.5, 0, 0, y)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(placeSheets) -- after Style.fit has picked up the new scale
end)
if screenFit then
	screenFit:GetPropertyChangedSignal("Scale"):Connect(placeSheets)
end

-- the backdrop behind an open sheet
local sheetDim = Instance.new("Frame")
sheetDim.Name = "SheetDim"
sheetDim.BackgroundColor3 = C.ink
sheetDim.BackgroundTransparency = 0.5
sheetDim.BorderSizePixel = 0
sheetDim.Size = UDim2.fromScale(1, 1)
sheetDim.ZIndex = 4
sheetDim.Visible = false
sheetDim.Parent = gui

-- a menu sheet: a slate card (Style.P.Sheet) in the middle of the screen over a dimmed game
local function sheetFrame(_accent: Color3): Frame
	local p = Style.panel(gui)
	p.AnchorPoint = Vector2.new(0.5, 0.5)
	p.Size = UDim2.fromOffset(Style.P.Sheet[1], Style.P.Sheet[2])
	p.Visible = false
	p.ZIndex = 5
	table.insert(sheets, p)
	p:GetPropertyChangedSignal("Visible"):Connect(function()
		local any = false
		for _, q in sheets do
			any = any or q.Visible
		end
		sheetDim.Visible = any
	end)
	placeSheets()
	return p
end

-- the red X on a sheet's corner
local function closeButton(p: Frame, _y: number): TextButton
	local close = Style.closeX(p, function()
		p.Visible = false
	end)
	close.Name = "Close"
	return close
end

local function scroller(p: Frame, x: number, y: number): ScrollingFrame
	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(x, y)
	list.Size = UDim2.new(1, -(x + 16), 1, -(y + 12))
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = C.yellow
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = p
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 4)
	pad.PaddingLeft = UDim.new(0, 4)
	pad.PaddingBottom = UDim.new(0, 12)
	pad.Parent = list
	return list
end

-- the garage is its own module (client/Garage); a car out of reach gets the "need more money" card below
Garage.build(gui)
local preview = Garage.preview
local priceOf = Garage.priceOf
local refreshCards = Garage.refresh
local offerFor: ((Vehicles.Vehicle) -> ())? = nil -- set once the store exists

-- the store: a dark rail on the left lists its sections (DEALS, MONEY, PASSES, FREE: tap one to jump to it,
-- LB/RB on a gamepad), and the right side is one scrolling page: the Starter Pack banner, the money packs,
-- the game passes, and the group reward. The section in view names the page and lights its tab.
local RAIL = Style.P.Tab[1]
local store = sheetFrame(C.blue)
store.Name = "Store"
local rail = Instance.new("Frame")
rail.Name = "Rail"
rail.BackgroundTransparency = 1
rail.Position = UDim2.fromOffset(Style.P.SheetPad[2], Style.P.SheetPad[1])
rail.Size = UDim2.new(0, RAIL, 1, -(Style.P.SheetPad[1] + Style.P.SheetPad[3]))
rail.Parent = store
Style.cardTitle(store, "Store", "bag")
local pageTitle = Style.label(store, "", 36, F.display, C.text)
pageTitle.Visible = false -- the open tab names the page
pageTitle.Name = "PageTitle"
pageTitle.Position = UDim2.fromOffset(RAIL + 26, 16)
pageTitle.Size = UDim2.new(1, -(RAIL + 26 + 190), 0, 44)
pageTitle.TextXAlignment = Enum.TextXAlignment.Left
pageTitle.TextTruncate = Enum.TextTruncate.AtEnd
closeButton(store, 0)
local closeHint = Pad.chip(store, { Enum.KeyCode.ButtonB }, "close")
closeHint.AnchorPoint = Vector2.new(1, 0.5)
closeHint.Position = UDim2.new(1, -(Style.P.CloseSize + 6), 0, Style.P.CloseInset)
-- the page: one scrolling well right of the tabs
local storeWell = Style.well(store)
storeWell.Position =
	UDim2.fromOffset(Style.P.SheetPad[2] + RAIL + Style.P.SheetGap, Style.P.SheetPad[1])
storeWell.Size = UDim2.new(
	1,
	-(Style.P.SheetPad[2] * 2 + RAIL + Style.P.SheetGap),
	1,
	-(Style.P.SheetPad[1] + Style.P.SheetPad[3])
)
storeWell.ClipsDescendants = true
local storeList = scroller(storeWell :: any, 0, 0)
storeList.Size = UDim2.fromScale(1, 1)
storeList.ScrollBarImageColor3 = C.ink
storeList.ScrollBarImageTransparency = 0.75
do
	local pad = storeList:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingTop = UDim.new(0, Style.P.WellPad + 12)
	pad.PaddingLeft = UDim.new(0, Style.P.WellPad)
	pad.PaddingRight = UDim.new(0, Style.P.WellPad)
	pad.PaddingBottom = UDim.new(0, Style.P.WellFade)
end
storeList.Name = "Page"
local storeLayout = Instance.new("UIListLayout")
storeLayout.Padding = UDim.new(0, Style.P.CardGap)
storeLayout.SortOrder = Enum.SortOrder.LayoutOrder
storeLayout.Parent = storeList

-- a section heading: yellow words on a dashed lane line that runs to the right edge
local function sectionHead(order: number, text: string): Frame
	local h = Instance.new("Frame")
	h.BackgroundTransparency = 1
	h.Size = UDim2.new(1, -12, 0, 28)
	h.LayoutOrder = order
	h.Parent = storeList
	local l = Style.title(h, text, 20)
	l.AutomaticSize = Enum.AutomaticSize.X
	l.Size = UDim2.fromScale(0, 1)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.ZIndex = 2
	local pad = Instance.new("UIPadding")
	pad.PaddingRight = UDim.new(0, 12)
	pad.Parent = l
	return h
end

-- "R$ 99" (after prefix, if given): the configured price until the product exists, then Roblox's real one
local function robuxText(product: Products.Product, label: TextButton, prefix: string?)
	local before = prefix or ""
	label.AutoLocalize = false -- a price, its prefix already translated
	label.Text = before .. "R$ " .. product.robux
	if product.id ~= 0 then
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(product.id, Enum.InfoType.Product)
			end)
			if ok and info and info.PriceInRobux then
				label.Text = before .. "R$ " .. info.PriceInRobux
			end
		end)
	elseif RunService:IsStudio() then
		label.Text ..= " (test)"
	end
end

local function paint(parent: Instance, color: Color3, size: UDim2): Frame
	local s = Instance.new("Frame")
	s.BackgroundColor3 = color
	s.BorderSizePixel = 0
	s.Size = size
	s.Parent = parent
	return s
end

---------------- the Starter Pack banner: client/StarterCard keeps its text, prices and countdown in step

local hero = Instance.new("Frame")
hero.Parent = storeList
Style.surface(hero, C.amber, Style.P.CornerButton)
hero.Name = "StarterBanner"
hero.Size = UDim2.new(1, -12, 0, 222)
hero.LayoutOrder = 1
local heroTitle = Style.title(hero, Products.Starter.title, 32)
heroTitle.Position = UDim2.fromOffset(24, 26)
heroTitle.Size = UDim2.new(1, -300, 0, 48)
heroTitle.TextXAlignment = Enum.TextXAlignment.Left
heroTitle.TextScaled = true
local heroTitleSize = Instance.new("UITextSizeConstraint")
heroTitleSize.MaxTextSize = 32
heroTitleSize.Parent = heroTitle
local heroText = Style.title(hero, "", 18)
heroText.Position = UDim2.fromOffset(26, 76)
heroText.Size = UDim2.new(1, -300, 0, 20)
heroText.TextXAlignment = Enum.TextXAlignment.Left
heroText.TextTruncate = Enum.TextTruncate.AtEnd
-- what's inside: a picture of each car and the cash
local gets = Instance.new("Frame")
gets.BackgroundTransparency = 1
gets.Position = UDim2.fromOffset(24, 106)
gets.Size = UDim2.new(1, -230, 0, 96)
gets.Parent = hero
local getsList = Instance.new("UIListLayout")
getsList.FillDirection = Enum.FillDirection.Horizontal
getsList.Padding = UDim.new(0, 12)
getsList.SortOrder = Enum.SortOrder.LayoutOrder
getsList.Parent = gets
for i, id in Products.Starter.vehicles or {} do
	local stats = Vehicles.ById[id]
	local tile = Instance.new("Frame")
	tile.BackgroundColor3 = C.slateDeep
	tile.BorderSizePixel = 0
	tile.Size = UDim2.fromOffset(120, 96)
	Style.corner(tile, Style.P.CornerSmall)
	tile.LayoutOrder = i
	tile.Parent = gets
	Style.stroke(tile, C.ink, 2, 0)
	if stats then
		preview(tile, stats, true)
		local n = Style.label(tile, string.upper(stats.name), 15, F.display, C.text)
		n.AnchorPoint = Vector2.new(0, 1)
		n.Position = UDim2.new(0, 8, 1, -4)
		n.Size = UDim2.new(1, -16, 0, 18)
		n.TextXAlignment = Enum.TextXAlignment.Left
		n.ZIndex = 2
		Style.outline(n, 2)
	end
end
local cashTile = Instance.new("Frame")
cashTile.BackgroundColor3 = C.slateDeep
Style.corner(cashTile, Style.P.CornerSmall)
cashTile.BorderSizePixel = 0
cashTile.Size = UDim2.fromOffset(120, 96)
cashTile.LayoutOrder = 10
cashTile.Parent = gets
local cashAmount = Style.label(cashTile, money(Products.Starter.money), 28, F.display, C.money)
cashAmount.Position = UDim2.fromOffset(6, 24)
cashAmount.Size = UDim2.new(1, -12, 0, 32)
cashAmount.TextScaled = true
local cashAmountSize = Instance.new("UITextSizeConstraint")
cashAmountSize.MaxTextSize = 28
cashAmountSize.Parent = cashAmount
local cashIn = Style.label(cashTile, "IN GAME", 14, F.heavy, C.dim)
cashIn.Position = UDim2.fromOffset(0, 58)
cashIn.Size = UDim2.new(1, 0, 0, 18)
-- the price side: the deal's % off, the struck-through full price and the countdown, then BUY
local heroPrice = Instance.new("Frame")
heroPrice.BackgroundTransparency = 1
heroPrice.AnchorPoint = Vector2.new(1, 0)
heroPrice.Position = UDim2.new(1, -22, 0, 26)
heroPrice.Size = UDim2.fromOffset(190, 100)
heroPrice.Parent = hero
local heroOff = Style.pill(heroPrice, "", C.red)
heroOff.TextColor3 = C.text
heroOff.TextSize = 15
heroOff.Size = UDim2.fromOffset(0, 22)
heroOff.AnchorPoint = Vector2.new(1, 0)
heroOff.Position = UDim2.fromScale(1, 0)
local heroWas = Style.label(heroPrice, "", 24, F.display, C.dim)
heroWas.AnchorPoint = Vector2.new(1, 0)
heroWas.Position = UDim2.fromOffset(190, 30)
heroWas.Size = UDim2.fromOffset(0, 26)
heroWas.AutomaticSize = Enum.AutomaticSize.X
local strike = paint(heroWas, C.red, UDim2.new(1, 4, 0, 4))
strike.AnchorPoint = Vector2.new(0.5, 0.5)
strike.Position = UDim2.fromScale(0.5, 0.42)
local heroTimer = Style.label(heroPrice, "", 20, F.display, C.text)
heroTimer.BackgroundColor3 = C.red
heroTimer.BackgroundTransparency = 0
heroTimer.AnchorPoint = Vector2.new(1, 0)
heroTimer.Position = UDim2.fromOffset(190, 64)
heroTimer.Size = UDim2.fromOffset(0, 30)
heroTimer.AutomaticSize = Enum.AutomaticSize.X
do
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 10)
	pad.PaddingTop = UDim.new(0, 4)
	pad.Parent = heroTimer
end
local heroBuy = Style.button(hero, "", "green", 28)
heroBuy.Name = "Buy"
heroBuy.AnchorPoint = Vector2.new(1, 1)
heroBuy.Position = UDim2.new(1, -22, 1, -22)
heroBuy.Size = UDim2.fromOffset(190, 56)
heroBuy.Activated:Connect(function()
	Net.waitFor("BuyProduct"):FireServer(StarterCard.current().key)
end)
StarterCard.bindStore({
	row = hero,
	text = heroText,
	button = heroBuy,
	off = heroOff,
	was = heroWas,
	timer = heroTimer,
})
StarterCard.start(gui, preview)

---------------- money packs: a stack of bills that grows with the pack

-- where each bill of the drawing sits (px from the drawing's top-left), per pack in Products.MoneyPacks order
local BILLS = {
	{ { 17, 26 } },
	{ { 6, 30 }, { 26, 18 } },
	{ { 0, 34 }, { 30, 34 }, { 15, 14 } },
	{ { -6, 40 }, { 20, 40 }, { 46, 40 }, { 7, 20 }, { 33, 20 }, { 20, 0 } },
}
local function bill(parent: Instance, x: number, y: number)
	local b = paint(parent, C.green, UDim2.fromOffset(46, 22))
	b.Position = UDim2.fromOffset(x, y)
	Style.stroke(b, C.ink, 2, 0)
	local inner = Instance.new("UIStroke")
	inner.Color = C.billEdge
	inner.Thickness = 3
	inner.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	inner.LineJoinMode = Enum.LineJoinMode.Miter
	local face = paint(b, C.green, UDim2.new(1, -6, 1, -6))
	face.Position = UDim2.fromOffset(3, 3)
	inner.Parent = face
	local d = Style.label(b, "$", 16, F.display, C.billInk)
	d.Size = UDim2.fromScale(1, 1)
	d.ZIndex = 2
end

local moneyHead = sectionHead(2, "MONEY")
local packs = Instance.new("Frame")
packs.BackgroundTransparency = 1
packs.Size = UDim2.new(1, -12, 0, 200)
packs.LayoutOrder = 3
packs.Parent = storeList
local packGrid = Instance.new("UIGridLayout")
packGrid.CellSize = UDim2.new(0.25, -11, 1, 0)
packGrid.CellPadding = UDim2.fromOffset(14, 0)
packGrid.SortOrder = Enum.SortOrder.LayoutOrder
packGrid.Parent = packs
local firstPackBuy: TextButton? = nil
for i, pack in Products.MoneyPacks do
	local card = Instance.new("Frame")
	card.Parent = packs
	Style.surface(card, C.green, Style.P.CornerTile)
	card.LayoutOrder = i
	local drawing = Instance.new("Frame")
	drawing.BackgroundTransparency = 1
	drawing.AnchorPoint = Vector2.new(0.5, 0)
	drawing.Position = UDim2.new(0.5, 0, 0, 14)
	drawing.Size = UDim2.fromOffset(80, 62)
	drawing.Parent = card
	for _, at in BILLS[math.min(i, #BILLS)] do
		bill(drawing, at[1], at[2])
	end
	if pack.tag then
		local tag =
			Style.pill(card, pack.tag, if i == #Products.MoneyPacks then C.gold else C.orange)
		tag.TextSize = 14
		tag.Size = UDim2.fromOffset(0, 20)
		tag.AnchorPoint = Vector2.new(0.5, 0)
		tag.Position = UDim2.fromScale(0.5, 0)
		tag.ZIndex = 3
	end
	local amount = Style.title(card, money(pack.money), 28)
	amount.Position = UDim2.fromOffset(6, 78)
	amount.Size = UDim2.new(1, -12, 0, 36)
	amount.TextScaled = true
	local amountSize = Instance.new("UITextSizeConstraint")
	amountSize.MaxTextSize = 28
	amountSize.Parent = amount
	local name = Style.title(card, pack.title, 18)
	name.Position = UDim2.fromOffset(0, 114)
	name.Size = UDim2.new(1, 0, 0, 18)
	local buy = Style.button(card, "", "blue", 22)
	buy.Name = "Buy"
	buy.AnchorPoint = Vector2.new(0.5, 1)
	buy.Position = UDim2.new(0.5, 0, 1, -14)
	buy.Size = UDim2.new(1, -28, 0, 46)
	robuxText(pack, buy)
	buy.Activated:Connect(function()
		Net.waitFor("BuyProduct"):FireServer(pack.key)
	end)
	firstPackBuy = firstPackBuy or buy
end

---------------- game passes: one poster card each, in its own colour

local PASSES = {
	{
		name = "Roadster",
		title = "ROADSTER",
		icon = Icons.PassRoadster,
		accent = C.red,
		ink = C.text,
		text = Loc.text("PassRoadsterText", { money = money(Economy.RoadsterPassMoney) }),
	},
	{
		name = "DoubleMoney",
		title = "2x MONEY",
		icon = Icons.PassDoubleMoney,
		accent = C.money,
		ink = C.ink,
		text = "Double money from every hit.",
	},
	{
		name = "VIP",
		title = "VIP",
		icon = Icons.PassVIP,
		accent = C.gold,
		ink = C.ink,
		text = Loc.text("PassVipText", { pct = math.floor((Economy.VipMoney - 1) * 100 + 0.5) }),
	},
}
local passButtons: { [string]: TextButton } = {}
local passHead = sectionHead(4, "GAME PASSES")
local passRow = Instance.new("Frame")
passRow.BackgroundTransparency = 1
passRow.Size = UDim2.new(1, -12, 0, 226)
passRow.LayoutOrder = 5
passRow.Parent = storeList
local passGrid = Instance.new("UIGridLayout")
passGrid.CellSize = UDim2.new(1 / #PASSES, -10, 1, 0)
passGrid.CellPadding = UDim2.fromOffset(14, 0)
passGrid.SortOrder = Enum.SortOrder.LayoutOrder
passGrid.Parent = passRow
for i, p in PASSES do
	local card = Instance.new("Frame")
	card.Parent = passRow
	Style.surface(card, C.green, Style.P.CornerTile)
	card.LayoutOrder = i
	local band = paint(card, p.accent, UDim2.new(1, 0, 0, 56))
	band.BackgroundTransparency = 1
	-- the pass's picture at the band's right end; the title shrinks to fit beside it
	local pic = Style.image(band, p.icon)
	pic.Name = "Icon"
	pic.AnchorPoint = Vector2.new(1, 0.5)
	pic.Position = UDim2.new(1, -8, 0.5, 0)
	pic.Size = UDim2.fromOffset(64, 64)
	pic.ZIndex = 2
	local t = Style.title(band, p.title, 26)
	t.Position = UDim2.fromOffset(16, 6)
	t.Size = UDim2.new(1, -96, 1, -6)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextScaled = true
	local tSize = Instance.new("UITextSizeConstraint")
	tSize.MaxTextSize = 26
	tSize.Parent = t
	local d = Style.title(card, p.text, 16)
	d.Position = UDim2.fromOffset(16, 68)
	d.Size = UDim2.new(1, -32, 0, 86)
	d.TextWrapped = true
	d.TextXAlignment = Enum.TextXAlignment.Left
	d.TextYAlignment = Enum.TextYAlignment.Top
	local b = Style.button(card, "Get", "blue", 22)
	b.Name = "Buy"
	b.AnchorPoint = Vector2.new(0.5, 1)
	b.Position = UDim2.new(0.5, 0, 1, -14)
	b.Size = UDim2.new(1, -28, 0, 50)
	b.Activated:Connect(function()
		Net.waitFor("BuyPass"):FireServer(p.name)
	end)
	passButtons[p.name] = b
end

---------------- free: the group reward

local freeHead = sectionHead(6, "FREE")
local groupRow = Instance.new("Frame")
groupRow.Parent = storeList
Style.surface(groupRow, C.green, Style.P.CornerTile)
groupRow.Size = UDim2.new(1, -12, 0, 92)
groupRow.LayoutOrder = 7
do
	local t = Style.title(groupRow, "Group reward", 24)
	t.Position = UDim2.fromOffset(24, 12)
	t.Size = UDim2.new(1, -230, 0, 30)
	t.TextXAlignment = Enum.TextXAlignment.Left
	local d = Style.label(
		groupRow,
		Loc.text("GroupRewardText", { money = money(Economy.GroupReward) }),
		15,
		F.bold,
		C.dim
	)
	d.Position = UDim2.fromOffset(24, 46)
	d.Size = UDim2.new(1, -230, 0, 36)
	d.TextWrapped = true
	d.TextXAlignment = Enum.TextXAlignment.Left
	d.TextYAlignment = Enum.TextYAlignment.Top
end
local groupButton = Style.button(groupRow, "Claim", "blue", 22)
groupButton.Name = "Claim"
groupButton.AnchorPoint = Vector2.new(1, 0.5)
groupButton.Position = UDim2.new(1, -16, 0.5, 0)
groupButton.Size = UDim2.fromOffset(170, 50)
groupButton.Activated:Connect(function()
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
end)
---------------- the rail: one tab per section; the section in view is lit and names the page

type Section = {
	key: string,
	title: string,
	accent: Color3,
	anchor: GuiObject,
	first: GuiObject?,
	tab: TextButton?,
}
local SECTIONS: { Section } = {
	{ key = "DEALS", title = "TODAY'S DEALS", accent = C.red, anchor = hero, first = heroBuy },
	{ key = "MONEY", title = "MONEY", accent = C.money, anchor = moneyHead, first = firstPackBuy },
	{
		key = "PASSES",
		title = "GAME PASSES",
		accent = C.pink,
		anchor = passHead,
		first = passButtons[PASSES[1].name],
	},
	{ key = "FREE", title = "FREE STUFF", accent = C.blue, anchor = freeHead, first = groupButton },
}
local railTabs = Instance.new("Frame")
railTabs.BackgroundTransparency = 1
railTabs.Position = UDim2.fromOffset(0, 0)
railTabs.Size = UDim2.new(1, 0, 1, -40)
railTabs.Parent = rail
local railList = Instance.new("UIListLayout")
railList.Padding = UDim.new(0, Style.P.TabGap)
railList.SortOrder = Enum.SortOrder.LayoutOrder
railList.Parent = railTabs
local shownSection = 0

local function visibleSections(): { Section }
	local out = {}
	for _, s in SECTIONS do
		if s.anchor.Visible then
			table.insert(out, s)
		end
	end
	return out
end

local function markSection(s: Section)
	if store.Visible then
		require(script.Parent.Track).viewed("Store", s.key)
	end
	pageTitle.Text = s.title
	for _, other in SECTIONS do
		local t = other.tab
		if t then
			Style.setKind(t, if other == s then "green" else "steel")
			Style.select(t, other == s)
		end
	end
end

-- the section in view: the last one whose top is at or above the page's top (a little slack), or the last
-- one once the page is scrolled to its end
local function sectionInView()
	local shown = visibleSections()
	if #shown == 0 then
		return
	end
	local tops = {}
	for _, s in shown do
		table.insert(tops, s.anchor.AbsolutePosition.Y - storeList.AbsolutePosition.Y)
	end
	local atEnd = storeList.CanvasPosition.Y
		>= storeList.AbsoluteCanvasSize.Y - storeList.AbsoluteWindowSize.Y - 2
	local i = LayoutRules.sectionAt(tops, LayoutConfig.SectionSlack * Style.scale(), atEnd)
	shownSection = i
	markSection(shown[i])
end
storeList:GetPropertyChangedSignal("CanvasPosition"):Connect(sectionInView)

-- scroll so the section's top meets the page's top
local function jumpTo(s: Section)
	local delta = s.anchor.AbsolutePosition.Y - storeList.AbsolutePosition.Y
	local maxY = math.max(0, storeList.AbsoluteCanvasSize.Y - storeList.AbsoluteWindowSize.Y)
	local y = math.clamp(storeList.CanvasPosition.Y + delta, 0, maxY)
	TweenService:Create(storeList, TweenInfo.new(0.25, Enum.EasingStyle.Quad), {
		CanvasPosition = Vector2.new(0, y),
	}):Play()
	markSection(s)
end

for i, s in SECTIONS do
	local railTab = Style.button(
		railTabs,
		string.sub(s.key, 1, 1) .. string.lower(string.sub(s.key, 2)),
		"steel",
		Style.P.TabText
	)
	railTab.Name = s.key
	railTab.Size = UDim2.fromOffset(Style.P.Tab[1], Style.P.Tab[2])
	railTab.LayoutOrder = i
	s.tab = railTab
	railTab.Activated:Connect(function()
		jumpTo(s)
	end)
	-- a section that isn't offered (the pack bought, no group) loses its tab
	s.anchor:GetPropertyChangedSignal("Visible"):Connect(function()
		railTab.Visible = s.anchor.Visible
	end)
	railTab.Visible = s.anchor.Visible
end
local switchHint = Pad.chip(rail, { Enum.KeyCode.ButtonL1, Enum.KeyCode.ButtonR1 }, "switch")
switchHint.AnchorPoint = Vector2.new(0, 1)
switchHint.Position = UDim2.new(0, 20, 1, -16)

Pad.menu(store, {
	first = function()
		return if hero.Visible then heroBuy else firstPackBuy
	end,
	close = function()
		store.Visible = false
	end,
	shoulders = function(dir: number)
		local shown = visibleSections()
		local s = shown[math.clamp(shownSection + dir, 1, #shown)]
		if s then
			jumpTo(s)
			-- the selection follows to the section's first button
			if s.first and Pad.usingGamepad() then
				GuiService.SelectedObject = s.first
			end
		end
	end,
})

local function refreshStore()
	for name, b in passButtons do
		local test = RunService:IsStudio() and Economy.Passes[name] == 0
		if player:GetAttribute("Pass" .. name) == true then
			b.Text = if test then "OWNED (test)" else "OWNED"
			Style.setKind(b, "dark")
		else
			b.Text = if test then "TEST TOGGLE" else "GET"
			Style.setKind(b, "gold")
		end
	end
	local claimed = player:GetAttribute("GroupClaimed") == true
	groupButton.Text = if claimed then "CLAIMED" else "CLAIM"
	Style.setKind(groupButton, if claimed then "dark" else "green")
	-- no group yet: nothing to offer outside Studio
	local groupLive = Economy.GroupId ~= 0 or RunService:IsStudio()
	freeHead.Visible = groupLive
	groupRow.Visible = groupLive
	task.defer(sectionInView)
end
store:GetPropertyChangedSignal("Visible"):Connect(function()
	if store.Visible then
		storeList.CanvasPosition = Vector2.zero
		task.defer(sectionInView)
	end
end)

local function open(p: Frame)
	placeSheets()
	local scale = p:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = p
	scale.Scale = 0.85
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	p.Visible = true
end

---------------------------------------------------------------- offers

-- the "can't afford it" card, a poster like the Starter Pack's: how far you are from the car (its picture and a
-- bar), the smallest cash pack that covers the gap, GET IT and KEEP DRIVING
local OFFER_W, OFFER_H = 500, 410
local offer = Style.panel(gui)
offer.Name = "Upsell"
offer.AnchorPoint = Vector2.new(0.5, 0.5)
offer.Position = UDim2.fromScale(0.5, 0.5)
offer.Size = UDim2.fromOffset(OFFER_W, OFFER_H)
offer.ZIndex = 10
offer.Visible = false
Style.stroke(offer, C.yellow, 4, 0)
Style.setShadow(offer, C.pink)
Style.hazard(offer, OFFER_W, 14)
local offerTitle = Style.label(offer, "", 40, F.display, C.yellow)
offerTitle.Position = UDim2.fromOffset(0, 26)
offerTitle.Size = UDim2.new(1, 0, 0, 44)
Style.outline(offerTitle, 2)
-- the car you're saving for, and how far along you are
local offerPic = Instance.new("Frame")
offerPic.Name = "Picture"
offerPic.BackgroundColor3 = Color3.fromRGB(46, 46, 54)
offerPic.BorderSizePixel = 0
offerPic.ClipsDescendants = true
offerPic.Position = UDim2.fromOffset(24, 84)
offerPic.Size = UDim2.fromOffset(120, 70)
offerPic.Parent = offer
local offerCar = Style.label(offer, "", 20, F.display, C.text)
offerCar.Position = UDim2.fromOffset(158, 84)
offerCar.Size = UDim2.new(1, -182, 0, 24)
offerCar.TextXAlignment = Enum.TextXAlignment.Left
local offerBack, offerFill = Style.bar(offer, C.money)
offerBack.BackgroundTransparency = 0
offerBack.Position = UDim2.fromOffset(158, 112)
offerBack.Size = UDim2.new(1, -182, 0, 16)
Style.laneGaps(offerBack, C.ink)
local offerAmount = Style.label(offer, "", 14, F.bold, C.dim)
offerAmount.Position = UDim2.fromOffset(158, 132)
offerAmount.Size = UDim2.new(1, -182, 0, 18)
offerAmount.TextXAlignment = Enum.TextXAlignment.Left
-- the pack that covers it
local offerPack = Style.card(offer)
offerPack.Position = UDim2.fromOffset(24, 172)
offerPack.Size = UDim2.new(1, -48, 0, 76)
do
	local edge = Instance.new("Frame")
	edge.BackgroundColor3 = C.money
	edge.BorderSizePixel = 0
	edge.Size = UDim2.new(0, 8, 1, 0)
	edge.Parent = offerPack
	local packBill = Style.image(offerPack, Icons.Bill)
	packBill.AnchorPoint = Vector2.new(0, 0.5)
	packBill.Position = UDim2.new(0, 20, 0.5, 0)
	packBill.Size = UDim2.fromOffset(58, 58)
end
local offerPackName = Style.label(offerPack, "", 24, F.display, C.money)
offerPackName.Position = UDim2.fromOffset(90, 10)
offerPackName.Size = UDim2.new(1, -102, 0, 30)
offerPackName.TextXAlignment = Enum.TextXAlignment.Left
offerPackName.TextScaled = true
do
	local fit = Instance.new("UITextSizeConstraint")
	fit.MaxTextSize = 24
	fit.Parent = offerPackName
end
local offerText = Style.label(offerPack, "", 14, F.bold, C.dim)
offerText.Position = UDim2.fromOffset(90, 42)
offerText.Size = UDim2.new(1, -102, 0, 20)
offerText.TextXAlignment = Enum.TextXAlignment.Left
local offerBuy = Style.button(offer, "", "gold", 26)
offerBuy.Name = "UpsellBuy"
offerBuy.AnchorPoint = Vector2.new(0.5, 1)
offerBuy.Position = UDim2.new(0.5, 0, 1, -62)
offerBuy.Size = UDim2.fromOffset(320, 58)
local offerNo = Style.button(offer, "KEEP DRIVING", "dark", 16)
offerNo.Name = "UpsellNo"
offerNo.AnchorPoint = Vector2.new(0.5, 1)
offerNo.Position = UDim2.new(0.5, 0, 1, -14)
offerNo.Size = UDim2.fromOffset(200, 38)
local offerKey = ""
local offerIsUpsell = false -- the "can't afford it" card, which a successful buy closes
offerBuy.Activated:Connect(function()
	offer.Visible = false
	if offerIsUpsell then
		require(script.Parent.Track).offer("Upsell", "Pressed")
	end
	Net.waitFor("BuyProduct"):FireServer(offerKey)
end)
offerNo.Activated:Connect(function()
	offer.Visible = false
end)
Style.closeX(offer, function()
	offer.Visible = false
end)
-- gamepad: it starts on GET IT, and B is KEEP DRIVING
Pad.menu(offer, {
	first = function()
		return offerBuy
	end,
	close = function()
		offer.Visible = false
	end,
})

-- tapping BUY on a car you can't afford: suggest the smallest pack that covers the gap
offerFor = function(stats: Vehicles.Vehicle)
	-- still near the start: the Starter Pack is the better buy than any cash pack (at the deal or full price)
	if StarterCard.eligible() then
		offer.Visible = false
		StarterCard.show()
		return
	end
	local cash = (player:GetAttribute("Money") or 0) :: number
	local price = priceOf(stats)
	local gap = price - cash
	local pick = Products.MoneyPacks[#Products.MoneyPacks]
	for _, pack in Products.MoneyPacks do
		if pack.money >= gap then
			pick = pack
			break
		end
	end
	offerIsUpsell = true
	Loc.set(offerTitle, "NeedMore", { money = money(gap) })
	offerCar.Text = string.upper(stats.name)
	offerFill.Size = UDim2.fromScale(math.clamp(cash / math.max(price, 1), 0, 1), 1)
	offerAmount.Text = `{money(cash)} / {money(price)}`
	offerPic:ClearAllChildren()
	preview(offerPic, stats, true)
	Loc.set(
		offerPackName,
		"PackLine",
		{ pack = Loc.src(string.upper(pick.title)), money = money(pick.money) }
	)
	offerText.Text = "covers it now, or keep running people over"
	offerKey = pick.key
	robuxText(pick, offerBuy, Loc.source("GET IT") .. "  ·  ")
	local scale = offer:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = offer
	scale.Scale = 0.8
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	offer.Visible = true
	require(script.Parent.Track).offer("Upsell", "Shown")
end
Garage.onCantAfford = offerFor

-- the Starter Pack ad waits until the player has had a proper go: Products.StarterOfferAfter seconds
-- of play, the tutorial done; then it queues behind the streak card (src/client/Popups). Once per session,
-- only for a player still near the start (client/StarterCard), and only until its discount window has run out.
local joinedAt = os.clock()
local starterOffered = false
local function maybeOfferStarter()
	if starterOffered then
		return
	end
	local step = (player:GetAttribute("Tutorial") or 0) :: number
	if not StarterCard.eligible() or StarterCard.dealState() == "over" then
		starterOffered = true
		return
	end
	if os.clock() - joinedAt < Products.StarterOfferAfter or step < Onboarding.Steps.Done then
		return
	end
	starterOffered = true
	Popups.want("Starter", 2, function()
		if StarterCard.eligible() then
			offer.Visible = false
			StarterCard.show()
		end
	end, StarterCard.hide, StarterCard.isOpen)
end
Popups.addBusy(function()
	local goalsGui = playerGui:FindFirstChild("Goals")
	local sheet = goalsGui and goalsGui:FindFirstChild("GoalsSheet") :: GuiObject?
	return Garage.isOpen()
		or store.Visible
		or offer.Visible
		or StarterCard.isOpen()
		or (sheet ~= nil and sheet.Visible)
end)

garageButton.Activated:Connect(function()
	if Garage.isOpen() then
		Garage.close()
	else
		Garage.open()
	end
end)
-- open the garage with one car picked (the next-car panel in the HUD's right column)
function Hud.openCar(id: string)
	if Vehicles.ById[id] then
		Garage.open(id)
	end
end
storeButton.Activated:Connect(function()
	Garage.close()
	if store.Visible then
		store.Visible = false
	else
		refreshStore()
		require(script.Parent.Track).opened("Store")
		open(store)
	end
end)
goalsButton.Activated:Connect(function()
	Garage.close()
	store.Visible = false
	if Hud.onGoals then
		Hud.onGoals()
	end
end)
mapButton.Activated:Connect(function()
	if Hud.onMap then
		Hud.onMap()
	end
end)
-- the garage and the store close for the city map
function Hud.closeSheets()
	Garage.close()
	store.Visible = false
end
-- Roblox's own invite prompt, carrying who invited (SocialService pays the bonus when the friend joins)
local inviting = false
inviteButton.Activated:Connect(function()
	if inviting then
		return
	end
	inviting = true
	local ok, can = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	if ok and can then
		local options = Instance.new("ExperienceInviteOptions")
		options.PromptMessage = SocialConfig.InviteMessage
		options.LaunchData = `invite:{player.UserId}`
		pcall(function()
			SocialService:PromptGameInvite(player, options)
		end)
	else
		popup("Invites can't be sent from here right now", "info")
	end
	inviting = false
end)
store:GetPropertyChangedSignal("Visible"):Connect(function()
	if store.Visible and Hud.onMenu then
		Hud.onMenu()
	end
end)
Garage.onOpen = function()
	store.Visible = false
	if Hud.onMenu then
		Hud.onMenu()
	end
end

---------------------------------------------------------------- phone driving buttons

-- their own screen, so they stay up while the UI ON/OFF button hides the rest (client/HideUi)
local touchGui = Style.gui("HudTouch", 0)

-- Pixel keys fanned round Roblox's jump button (Shared.Ui.HudSpec TouchSpots): HONK, VIEW and STUCK? on the
-- inner arc, a car's feature and BOOST on the outer one; a jet car gets two arcs of smaller keys.
local touch = Instance.new("Frame")
touch.BackgroundTransparency = 1
touch.Size = UDim2.fromScale(1, 1)
touch.Name = "TouchRack"
touch.Visible = false
touch.Parent = touchGui

type TouchButton = {
	id: string,
	plain: GuiObject?,
	jet: GuiObject?,
	refs: { Style.Refs },
	shown: boolean,
}
local touchButtons: { [string]: TouchButton } = {}

local function holdButton(
	id: string,
	icon: string,
	label: string,
	style: string,
	down: () -> (),
	up: () -> (),
	flip: boolean?
): TouchButton
	local b: TouchButton = { id = id, refs = {}, shown = false }
	for _, layout in { "plain", "jet" } do
		local spots = (HudSpec.TouchSpots :: any)[layout]
		if spots[id] then
			local refs: Style.Refs = {}
			local node = HudSpec.touchKey(
				{ id = id, icon = icon, label = label, style = style, flip = flip },
				spots.size
			)
			local obj = Style.build(touch, node, refs)
			obj.Visible = false
			obj:SetAttribute("OffsetX", node.x)
			obj:SetAttribute("OffsetY", node.y);
			(b :: any)[layout] = obj
			table.insert(b.refs, refs)
			local key = refs.Key :: TextButton
			key.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					down()
				end
			end)
			key.InputEnded:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					up()
				end
			end)
		end
	end
	touchButtons[id] = b
	return b
end

local function touchLabel(b: TouchButton, text: string)
	for _, refs in b.refs do
		Style.setText(refs.Label, text)
	end
end

local function touchIcon(b: TouchButton, icon: string)
	for _, refs in b.refs do
		Style.setKeyIcon(refs.Key, icon)
	end
end

-- show the buttons a car needs, in the plain or the jet layout, round the jump button
local function placeTouch(jet: boolean)
	local jx, jy = HudGroups.jump(touchGui)
	local layout = if jet then "jet" else "plain"
	local spots = (HudSpec.TouchSpots :: any)[layout]
	for id, b in touchButtons do
		for _, name in { "plain", "jet" } do
			local obj = (b :: any)[name] :: GuiObject?
			if obj then
				local on = b.shown and name == layout
				obj.Visible = on
				if on then
					local spot = spots[id]
					obj.Position = UDim2.fromOffset(
						Kit.snap(jx + spot[1]) + (obj:GetAttribute("OffsetX") :: number),
						Kit.snap(jy + spot[2]) + (obj:GetAttribute("OffsetY") :: number)
					)
				end
			end
		end
	end
end

local FEATURE_ICONS = { ["TAXI!"] = "people", JINGLE = "music", WATER = "drop" }
local boostB = holdButton("Fly", "up", "FLY", "b", function()
	Drive.input.boost = true
end, function()
	Drive.input.boost = false
end)
local featureB = holdButton("Feature", "music", "HORN", "w", function()
	Drive.input.feature = true
end, function()
	Drive.input.feature = false
end)
local thrustB = holdButton("Boost", "bolt", "BOOST", "o", function()
	Drive.input.thrust = true
	Drive.thruster()
end, function()
	Drive.input.thrust = false
end)
local rollL = holdButton("RollL", "left", "ROLL L", "w", function()
	Drive.input.roll = -1
end, function()
	Drive.input.roll = 0
end)
-- first-person view: a tap toggles it
local viewB = holdButton("View", "eye", "VIEW", "b", function()
	Cockpit.toggle()
end, function() end)
local hornB = holdButton("Honk", "horn", "HONK", "y", function()
	Drive.horn()
end, function() end)
local rollR = holdButton("RollR", "left", "ROLL R", "w", function()
	Drive.input.roll = 1
end, function()
	Drive.input.roll = 0
end, true)
local unstuckB = holdButton("Stuck", "stuck", "STUCK?", "r", function()
	Drive.unstuck()
end, function() end)

---------------------------------------------------------------- per frame

local wasDriving = false
local touchControlsHidden = false
-- the labels of the rows every car has (Rules/DriveHud); the rest are the car's own and go on its card
local BASE_LABELS = {
	Drive = true,
	["Get out"] = true,
	View = true,
	Horn = true,
	Map = true,
	Menu = true,
	Steer = true,
	["Gas / reverse"] = true,
	["Skip step"] = true,
}
local function isBase(r: { label: string }): boolean
	return BASE_LABELS[r.label] == true or string.sub(r.label, 1, 7) == "Unstuck"
end

RunService.RenderStepped:Connect(function()
	local s = Drive.state
	-- the GOALS key is painted while the goals sheet is open
	local goalsGui = playerGui:FindFirstChild("Goals")
	local sheet = goalsGui and goalsGui:FindFirstChild("GoalsSheet") :: GuiObject?
	markTab(
		if Garage.isOpen()
			then garageButton
			elseif store.Visible then storeButton
			elseif sheet and sheet.Visible then goalsButton
			elseif Hud.mapOpen and Hud.mapOpen() then mapButton
			else nil
	)
	right.show(not Style.sheetOpen())
	dash.Visible = s.driving
	local guide = playerGui:FindFirstChild("Guide")
	local tipShown = guide ~= nil
		and (guide:FindFirstChild("Tip") :: GuiObject?) ~= nil
		and (guide:FindFirstChild("Tip") :: GuiObject).Visible
	local console = Pad.console()
	local keyboard = s.driving and not TOUCH and not console -- keys, not pads
	if s.driving and not wasDriving then
		onDriveStart()
	end
	wasDriving = s.driving
	local cardUser = s.driving and not TOUCH
	if controls.card then
		controls.card.Visible = cardUser and controls.open
	end
	keysChip.Visible = cardUser and not controls.open and not console
	-- hidden while the garage, store, goals or a card is open over the game
	local busy = Popups.busy()
	touch.Visible = s.driving and TOUCH and not busy
	-- Roblox's own thumbstick and jump arrow too: on a small phone the jump arrow sits over the garage
	-- sheet's corner and takes its taps. Set only when it changes, so nothing else's choice is fought.
	if TOUCH and busy ~= touchControlsHidden then
		touchControlsHidden = busy
		GuiService.TouchControlsEnabled = not busy
	end
	local stats = if s.driving then Vehicles.ById[s.vehicleId] else nil
	if not s.driving or not stats then
		hintBox.Visible = false
		showCar(s, nil, {}, console)
		right.setJet(false)
		return
	end
	local cart = Vehicles.has(stats, "Cart")
	Style.setText(speedRefs.Number, string.format("%03d", math.min(s.speedMph, 999)))
	Style.setSeg(
		speedRefs.Segments,
		math.floor(
			DriveHudConfig.SpeedSegments
					* s.speedMph
					/ (stats.topSpeed * DriveHudConfig.SpeedFull * (if cart then 10 else 1))
				+ 0.5
		)
	)
	speedRefs.Reverse.Visible = s.reverse
	local hasJet = Vehicles.has(stats, "Jet")
	local hasThruster = Vehicles.has(stats, "Thruster")
	local feature: string? = nil
	for f, text in DriveHudRules.Features do
		if Vehicles.has(stats, f :: any) then
			feature = text
		end
	end
	local wait = math.ceil(s.unstuckIn)
	local jingleOn = Drive.view.car ~= nil
		and Drive.view.car.PrimaryPart ~= nil
		and Drive.view.car.PrimaryPart:GetAttribute("JingleOn") == true
	local keyRows: { any } = {}
	if not TOUCH then
		local car = {
			feature = feature,
			jingleOn = jingleOn,
			jet = hasJet,
			thruster = hasThruster,
			unstuckWait = wait,
		}
		if console then
			local step = player:GetAttribute("Tutorial")
			keyRows = DriveHudRules.padRows({
				feature = car.feature,
				jingleOn = car.jingleOn,
				jet = car.jet,
				thruster = car.thruster,
				unstuckWait = car.unstuckWait,
				view = CockpitConfig.pads[1],
				tutorial = step ~= nil and step ~= Onboarding.Steps.Done,
			})
		else
			keyRows = DriveHudRules.rows(car)
		end
		local base, own = {}, {}
		for _, r in keyRows do
			table.insert(if isBase(r) then base else own, r)
		end
		showControls(base)
		keyRows = own
	end
	showCar(s, stats, keyRows, console)
	hintBox.Visible = (keyboard or console) and not tipShown and s.stuck and wait == 0
	hintRefs.HintKey.Visible = not console
	hintRefs.HintPicture.Visible = console
	if not touch.Visible then
		return
	end
	right.setJet(hasJet)
	if feature == "JINGLE" then
		touchLabel(featureB, if jingleOn then "JINGLE OFF" else "JINGLE ON")
	elseif feature then
		touchLabel(featureB, feature)
	end
	if feature and FEATURE_ICONS[feature] then
		touchIcon(featureB, FEATURE_ICONS[feature])
	end
	touchLabel(unstuckB, if wait > 0 then tostring(wait) else "STUCK?")
	touchLabel(viewB, if Cockpit.isOn() then "OUT" else "VIEW")
	boostB.shown = hasJet
	featureB.shown = feature ~= nil and not hasJet
	thrustB.shown = hasThruster
	viewB.shown = true
	rollL.shown = hasJet and s.airborne
	rollR.shown = hasJet and s.airborne
	-- a jet car's outer arc has one spot for HONK and STUCK?: STUCK? takes it while the car is stuck
	local stuckNow = s.stuck or wait > 0
	hornB.shown = not (hasJet and stuckNow)
	unstuckB.shown = not hasJet or stuckNow
	placeTouch(hasJet)
end)

function Hud.start()
	Net.waitFor("Popup").OnClientEvent:Connect(popup)
	player:GetAttributeChangedSignal("Money"):Connect(function()
		refreshMoney()
		refreshCards()
	end)
	player:GetAttributeChangedSignal("Owned"):Connect(function()
		refreshCards()
		-- bought it: the "need more money" card from an earlier try is out of date
		if offerIsUpsell then
			offer.Visible = false
		end
	end)
	player:GetAttributeChangedSignal("Friends"):Connect(refreshFriends)
	refreshFriends()
	player:GetAttributeChangedSignal("Paint"):Connect(refreshCards)
	player:GetAttributeChangedSignal("Paints"):Connect(refreshCards)
	player:GetAttributeChangedSignal("GroupClaimed"):Connect(refreshStore)
	player:GetAttributeChangedSignal("Bought"):Connect(refreshStore)
	local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
	local function tutorialStep()
		local step = (player:GetAttribute("Tutorial") or 0) :: number
		-- steps don't run in number order (Config/Onboarding Order)
		groups.show("Goals", OnboardingRules.reached(step, Onboarding.Steps.Goal, Onboarding))
	end
	player:GetAttributeChangedSignal("Tutorial"):Connect(tutorialStep)
	tutorialStep()
	task.spawn(function()
		while not starterOffered do
			task.wait(2)
			maybeOfferStarter()
		end
	end)
	for _, p in PASSES do
		player:GetAttributeChangedSignal("Pass" .. p.name):Connect(refreshStore)
	end
	refreshMoney()
	refreshCards()
	refreshStore()
	-- a new car of the day at UTC midnight
	player:GetAttributeChangedSignal("CarOfDay"):Connect(refreshCards)
	player:GetAttributeChangedSignal("VehicleId"):Connect(refreshCards)
	-- first visit: the server puts you in the starter car (server/Onboarding); if that hasn't happened by now,
	-- open the garage so it's one click away
	task.spawn(function()
		while not player:GetAttribute("DataReady") do
			task.wait(0.2)
		end
		task.wait(Onboarding.GarageFallback)
		if not Drive.state.driving and player:GetAttribute("Tutorial") == 1 then
			Garage.open()
		end
	end)
end

return Hud
