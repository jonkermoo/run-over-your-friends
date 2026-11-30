--!strict
-- Screen UI: the driving HUD (cash, menu keys, toasts, the speed, the controls card, the car card with its
-- meters and keys, the phone's touch buttons). Its pieces are kit trees from Shared.Ui.HudSpec, built with
-- Style. The garage and the store are built into the same gui by client/Garage and client/Store.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local CockpitConfig = require(ReplicatedStorage.Shared.Config.Cockpit)
local DriveHudConfig = require(ReplicatedStorage.Shared.Config.DriveHud)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local DriveHudRules = require(ReplicatedStorage.Shared.Rules.DriveHud)
local Earnings = require(ReplicatedStorage.Shared.Config.Earnings)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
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
local Store = require(script.Parent.Store)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui

local Hud = {}
Hud.onGoals = nil :: (() -> ())? -- set by the goals sheet; the GOALS key calls it
Hud.onMenu = nil :: (() -> ())? -- set by the goals sheet; called when the garage or store opens
Hud.onMap = nil :: (() -> ())? -- set by the city map; the MAP key calls it
Hud.mapOpen = nil :: (() -> boolean)? -- set by the city map; the MAP key is painted while it's open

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

-- toasts start under the event card when it shows (client/EventBanner's CardBottom); how many show is kept
-- in the Toasts attribute (a compact sign's card stands aside for them)
local function placeToasts()
	gui:SetAttribute("Toasts", #toasts)
	local banner = playerGui:FindFirstChild("EventBanner")
	local below = if banner then banner:GetAttribute("CardBottom") else nil
	local y =
		HudSpec.toastTop(TOUCH, Style.scale(), if typeof(below) == "number" then below else nil)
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

local function showToast(icon: string, text: string, amount: string?, hold: number)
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

-- a toast never lands on an open sheet or pop-up: it waits (the newest few) and shows when the screen is clear
local held: { { icon: string, text: string, amount: string?, hold: number } } = {}
local function pushToast(icon: string, text: string, amount: string?, hold: number)
	if not Style.covered(true) then
		showToast(icon, text, amount, hold)
		return
	end
	table.insert(held, { icon = icon, text = text, amount = amount, hold = hold })
	local most = if TOUCH then HudSpec.ToastMax.touch else HudSpec.ToastMax.desk
	while #held > most do
		table.remove(held, 1)
	end
end
task.spawn(function()
	while true do
		task.wait(HudSpec.ToastCheck)
		if #held > 0 and not Style.covered(true) then
			local list = held
			held = {}
			for _, t in list do
				showToast(t.icon, t.text, t.amount, t.hold)
			end
		end
	end
end)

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

-- Why the cash went up (Net Earned, Config/Earnings): a short yellow line by the cash, "+$250 GIFT", payments
-- from one source close together added up. One a toast already names shows only while that toast must wait (a
-- sheet or pop-up covers the screen), so nothing is said twice at once. Right of the cash on a computer (the
-- menu is under it), under it on a touch screen (the menu is beside it).
type Tag = { obj: GuiObject, refs: Style.Refs, source: string, amount: number, at: number }
local tags: { Tag } = {}

local function placeTags()
	for i, t in tags do
		local x, y = HudSpec.cashTagAt(TOUCH, #tags - i) -- the newest on top
		t.obj.Position = UDim2.fromOffset(x, y)
	end
end

local function tagText(t: Tag): string
	return `+{Style.money(t.amount)} {Loc.source(Earnings.Labels[t.source] or "")}`
end

local function cashTag(source: any, amount: any, toasted: any)
	if typeof(source) ~= "string" or typeof(amount) ~= "number" or not Earnings.Labels[source] then
		return
	end
	if toasted == true and not Style.covered(true) then
		return
	end
	local now = os.clock()
	for _, t in tags do
		if t.source == source and now - t.at < Earnings.MergeWithin then
			t.amount += amount
			t.at = now
			Style.setText(t.refs.Tag, tagText(t))
			return
		end
	end
	while #tags >= Earnings.Lines do
		table.remove(tags, 1).obj:Destroy()
	end
	local refs: Style.Refs = {}
	local t: Tag = { obj = nil :: any, refs = refs, source = source, amount = amount, at = now }
	t.obj = Style.build(
		groups.cash,
		Kit.text(0, 0, 360, 12, Style.upper(tagText(t)), { c = "y", raw = true, name = "Tag" }),
		refs
	)
	refs.Tag = refs.Tag or t.obj
	table.insert(tags, t)
	placeTags()
end

task.spawn(function()
	while true do
		task.wait(0.25)
		local now = os.clock()
		for i = #tags, 1, -1 do
			if now - tags[i].at > Earnings.Hold then
				table.remove(tags, i).obj:Destroy()
				placeTags()
			end
		end
	end
end)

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
		controls.returning = OnboardingRules.tutorialOver(
			player:GetAttribute("Tutorial"),
			player:GetAttribute("TutorialOffer"),
			Onboarding
		)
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

-- near the island's edge, heading out: which way the town is (Drive.state.edgeBearing, Config/EdgeGuide)
local edgeRefs: Style.Refs = {}
local edgeBox =
	Style.mount(gui, HudSpec.edgeHint(Style.upper(Loc.source("The crowds are this way"))), edgeRefs)
edgeBox.Visible = false
local edgeArrow = Style.image(edgeRefs.EdgeArrow :: Instance, Icons.Arrow, Style.colors.gold)
edgeArrow.AnchorPoint = Vector2.new(0.5, 0.5)
edgeArrow.Position = UDim2.fromScale(0.5, 0.5)
edgeArrow.Size = UDim2.fromScale(1, 1)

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
	-- the name goes in translated, so a key hint can sit right after it
	local b = groups.item({ id = id, icon = icon, label = Loc.source(label), key = key }, order)
	table.insert(tabs, b)
	return b
end
local garageButton =
	tab("Garage", "car", "Garage", 1, if TOUCH then nil else DriveHudConfig.GarageKey)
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

-- the garage and the store are their own modules (client/Garage, client/Store); a car out of reach gets the
-- store's "need more money" card
Garage.build(gui)
Store.build(gui)
Garage.onCantAfford = Store.offerFor

Popups.addBusy(function()
	local goalsGui = playerGui:FindFirstChild("Goals")
	local sheet = goalsGui and goalsGui:FindFirstChild("GoalsSheet") :: GuiObject?
	return Garage.isOpen()
		or Store.isOpen()
		or Store.upsellOpen()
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
-- a keyboard key opens and closes it too (Config/DriveHud GarageKey, shown beside GARAGE)
UserInputService.InputBegan:Connect(function(input, used)
	if not used and input.KeyCode == (Enum.KeyCode :: any)[DriveHudConfig.GarageKey] then
		if Garage.isOpen() then
			Garage.close()
		elseif not Style.covered(true) then
			Garage.open()
		end
	end
end)
-- open the garage with one car picked (the next-car panel in the HUD's right column)
function Hud.openCar(id: string)
	if Vehicles.ById[id] then
		Garage.open(id)
	end
end
storeButton.Activated:Connect(function()
	if Store.isOpen() then
		Store.close()
	else
		Store.open()
	end
end)
goalsButton.Activated:Connect(function()
	Garage.close()
	Store.close()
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
	Store.close()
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
Garage.onOpen = function()
	Store.close()
	if Hud.onMenu then
		Hud.onMenu()
	end
end
Store.onOpen = function()
	Garage.close()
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
			elseif Store.isOpen() then storeButton
			elseif sheet and sheet.Visible then goalsButton
			elseif Hud.mapOpen and Hud.mapOpen() then mapButton
			else nil
	)
	-- on a phone a card in the middle reaches the right column (the podium, the first goal's claim box)
	local covered = Style.covered(true)
	right.show(not Style.sheetOpen() and not (TOUCH and covered))
	-- a toast already up when a sheet or pop-up opens steps aside for it
	for _, t in toasts do
		t.obj.Visible = not covered
	end
	dash.Visible = s.driving
	local guide = playerGui:FindFirstChild("GuideKit")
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
		edgeBox.Visible = false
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
			keyRows = DriveHudRules.padRows({
				feature = car.feature,
				jingleOn = car.jingleOn,
				jet = car.jet,
				thruster = car.thruster,
				unstuckWait = car.unstuckWait,
				view = CockpitConfig.pads[1],
				tutorial = not OnboardingRules.tutorialOver(
					player:GetAttribute("Tutorial"),
					player:GetAttribute("TutorialOffer"),
					Onboarding
				),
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
	local bearing = s.edgeBearing
	edgeBox.Visible = bearing ~= nil and not hintBox.Visible
	if bearing then
		-- the arrow image points down: 180 degrees is straight ahead
		edgeArrow.Rotation = 180 + math.deg(bearing)
	end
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
	task.spawn(function()
		Net.waitFor("Earned").OnClientEvent:Connect(cashTag)
	end)
	-- the event card's height moves the toasts down (client/EventBanner)
	task.spawn(function()
		local banner = playerGui:WaitForChild("EventBanner")
		banner:GetAttributeChangedSignal("CardBottom"):Connect(placeToasts)
	end)
	player:GetAttributeChangedSignal("Money"):Connect(refreshMoney)
	player:GetAttributeChangedSignal("Friends"):Connect(refreshFriends)
	refreshFriends()
	local function tutorialStep()
		local step = (player:GetAttribute("Tutorial") or 0) :: number
		-- steps don't run in number order (Config/Onboarding Order)
		-- (a player who hasn't answered the tutorial offer isn't being guided: goals show)
		groups.show(
			"Goals",
			OnboardingRules.guidedPast(
				step,
				Onboarding.Steps.Goal,
				player:GetAttribute("TutorialOffer"),
				Onboarding
			)
		)
	end
	player:GetAttributeChangedSignal("Tutorial"):Connect(tutorialStep)
	player:GetAttributeChangedSignal("TutorialOffer"):Connect(tutorialStep)
	tutorialStep()
	Store.start()
	refreshMoney()
	-- first visit: the server puts you in the starter car (server/Onboarding); if that hasn't happened by now,
	-- open the garage so it's one click away
	task.spawn(function()
		while not player:GetAttribute("DataReady") do
			task.wait(0.2)
		end
		task.wait(Onboarding.GarageFallback)
		-- once, as soon as it applies (the offer card may still be up, then get a yes), for a while
		local untilAt = os.clock() + Onboarding.GarageFallbackFor
		while os.clock() < untilAt and not Drive.state.driving do
			if
				OnboardingRules.garageFallback(
					player:GetAttribute("Tutorial"),
					player:GetAttribute("TutorialOffer"),
					Drive.state.driving,
					Style.covered(true),
					Onboarding
				)
			then
				Garage.open()
				return
			end
			task.wait(0.5)
		end
	end)
end

return Hud
