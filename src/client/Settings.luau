--!strict
-- The SETTINGS tile (a gear tile in the HUD menu's sixth slot) and its panel
-- (Config/Settings): Music on/off (client/Music, saved), Show UI on/off (client/HideUi; U still toggles it)
-- and who can ride in my car (Config/Riders, saved with SetRideMode; the server enforces it). The tile stays
-- up while the UI is hidden. Tap or click it, or press the gamepad's View button; X, the tile again or B
-- closes it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Cfg = require(ReplicatedStorage.Shared.Config.Settings)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local LayoutRules = require(ReplicatedStorage.Shared.Rules.Layout)
local Net = require(ReplicatedStorage.Shared.Net)
local RiderRules = require(ReplicatedStorage.Shared.Rules.Riders)
local RidersConfig = require(ReplicatedStorage.Shared.Config.Riders)
local HideUi = require(script.Parent.HideUi)
local Music = require(script.Parent.Music)
local Pad = require(script.Parent.Pad)
local Style = require(script.Parent.Style)

local Settings = {}

local C, F = Style.colors, Style.fonts
local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Settings"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6 -- over the HUD and its sheets
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Style.fit(gui)

---------------------------------------------------------------- the key

-- the gear key in the HUD menu's sixth slot (client/HudGroups leaves it empty); it lives in this gui so it
-- stays up while the UI is hidden
local tileRefs: Style.Refs = {}
local tileItem = Style.build(
	gui,
	HudSpec.menuItem(
		{ id = "Settings", icon = "gear", label = "Settings" },
		UserInputService.TouchEnabled
	),
	tileRefs
)
tileRefs.Badge.Visible = false
local tile = tileRefs.SettingsButton :: TextButton
local function follow(slot: GuiObject)
	local function place()
		local k = Style.scale()
		local at = slot.AbsolutePosition - gui.AbsolutePosition
		tileItem.Position = UDim2.fromOffset(math.round(at.X / k), math.round(at.Y / k))
	end
	slot:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	Style.onLayout(place)
	place()
end
task.spawn(function()
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("Hud")
	follow(hud:WaitForChild("Menu"):WaitForChild("SettingsSlot") :: GuiObject)
end)

---------------------------------------------------------------- the panel

local W = Cfg.PanelWidth
local H = Cfg.Header + Cfg.RowHeight * 2 + Cfg.RideRowHeight + Cfg.RowGap * 2 + Cfg.Pad

local sheet = Style.panel(gui)
sheet.Name = "SettingsSheet"
sheet.AnchorPoint = Vector2.new(0.5, 0.5)
sheet.Size = UDim2.fromOffset(W, H)
sheet.Visible = false
sheet.ZIndex = 5
Style.cardTitle(sheet, "Settings", "gear")
local close = Style.closeX(sheet, function() end)
close.Name = "Close"
local dim = Instance.new("Frame")
dim.Name = "Dim"
dim.BackgroundColor3 = C.ink
dim.BackgroundTransparency = 0.5
dim.BorderSizePixel = 0
dim.Size = UDim2.fromScale(1, 1)
dim.ZIndex = 4
dim.Visible = false
dim.Parent = gui
sheet:GetPropertyChangedSignal("Visible"):Connect(function()
	dim.Visible = sheet.Visible
end)

-- a row in a well: its icon, a bold name and a soft line under it
local function row(y: number, height: number, name: string, line: string, icon: string): Frame
	local r = Style.well(sheet)
	r.Position = UDim2.fromOffset(Cfg.Pad, y)
	r.Size = UDim2.new(1, -Cfg.Pad * 2, 0, height)
	r.ZIndex = 6
	local i = Style.icon(r, icon, Cfg.Icon)
	i.Position = UDim2.fromOffset(12, 8)
	i.ZIndex = 7
	local n = Style.label(r, name, 22, F.display, C.text)
	n.Position = UDim2.fromOffset(Cfg.Icon + 26, 8)
	n.Size = UDim2.new(1, -24, 0, 26)
	n.TextXAlignment = Enum.TextXAlignment.Left
	n.ZIndex = 7
	local l = Style.label(r, line, 16, F.medium, C.mist)
	l.Position = UDim2.fromOffset(Cfg.Icon + 26, 34)
	l.Size = UDim2.new(1, -24, 0, 16)
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextTruncate = Enum.TextTruncate.AtEnd
	l.ZIndex = 7
	return r
end

-- a choice button: gold while picked, grey otherwise
local function choice(parent: Frame, word: string, size: number): TextButton
	local b = Style.button(parent, word, "dark", size)
	b.ZIndex = 8
	return b
end

local function pick(buttons: { TextButton }, on: number)
	for i, b in buttons do
		Style.setKind(b, if i == on then "blue" else "steel")
		Style.select(b, i == on)
	end
end

-- an ON / OFF pair on the right of a toggle row
local function onOff(r: Frame, changed: (on: boolean) -> ()): { TextButton }
	local pair = {}
	for i, word in { "On", "Off" } do
		local b = choice(r, word, 20)
		b.AnchorPoint = Vector2.new(1, 0.5)
		local fromRight = 12 + (2 - i) * (Cfg.ChoiceWidth + Cfg.ChoiceGap)
		b.Position = UDim2.new(1, -fromRight, 0.5, -2)
		b.Size = UDim2.fromOffset(Cfg.ChoiceWidth, Cfg.ChoiceHeight)
		Style.onTap(b, function()
			changed(i == 1)
		end)
		pair[i] = b
	end
	return pair
end

local y = Cfg.Header
local musicRow = row(y, Cfg.RowHeight, "Music", "Background tracks", "note")
local musicPair = onOff(musicRow, function(on)
	Music.setOff(not on)
end)
y += Cfg.RowHeight + Cfg.RowGap

local uiRow =
	row(y, Cfg.RowHeight, "Show UI", "Hides every screen but this. U toggles it too", "eye")
local uiPair = onOff(uiRow, function(on)
	if HideUi.hidden() == on then
		HideUi.toggle()
	end
end)
y += Cfg.RowHeight + Cfg.RowGap

local rideRow = row(
	y,
	Cfg.RideRowHeight,
	"Who can ride in my car",
	"Takes effect at once, for riders already in too",
	"people"
)
-- three equal choices across the row, 12 in from its sides, ChoiceGap apart
local choices = Instance.new("Frame")
choices.BackgroundTransparency = 1
choices.Position = UDim2.fromOffset(Cfg.Icon + 26, 62)
choices.Size = UDim2.new(1, -(Cfg.Icon + 38), 0, Cfg.ChoiceHeight)
choices.Parent = rideRow
local rideButtons: { TextButton } = {}
local n = #RidersConfig.Modes
local gap = Cfg.ChoiceGap
for i, mode in RidersConfig.Modes do
	local b = choice(choices, Cfg.RideWords[i] or string.upper(mode), 17)
	b.Position = UDim2.new((i - 1) / n, (i - 1) * gap / n, 0, 0)
	b.Size = UDim2.new(1 / n, -gap * (n - 1) / n, 1, 0)
	Style.onTap(b, function()
		player:SetAttribute("RideMode", mode) -- shown now; the server saves it and sets it back the same
		Net.waitFor("SetRideMode"):FireServer(mode)
	end)
	rideButtons[i] = b
end

local function show()
	pick(musicPair, if Music.isOff() then 2 else 1)
	pick(uiPair, if HideUi.hidden() then 2 else 1)
	local mode = RiderRules.mode(player:GetAttribute("RideMode"), RidersConfig)
	pick(rideButtons, table.find(RidersConfig.Modes, mode) or 1)
end

---------------------------------------------------------------- open and close

local screenFit = gui:FindFirstChild("ScreenFit") :: UIScale?
local function place()
	local h = gui.AbsoluteSize.Y / (if screenFit then screenFit.Scale else Style.scale())
	local centre = LayoutRules.sheetCentre(h, H, LayoutConfig.SheetTop, LayoutConfig.SheetBottom)
	sheet.Position = UDim2.new(0.5, 0, 0, centre)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	task.defer(place)
end)
if screenFit then
	screenFit:GetPropertyChangedSignal("Scale"):Connect(place)
end

local function setOpen(open: boolean)
	if open then
		show()
		place()
	end
	sheet.Visible = open
end

function Settings.open()
	setOpen(true)
end

function Settings.close()
	setOpen(false)
end

function Settings.start()
	-- the View button is ours (it opens this); Roblox's own select-mode toggle on it would fight it
	GuiService.AutoSelectGuiEnabled = false
	Style.onTap(tile, function()
		setOpen(not sheet.Visible)
	end)
	Style.onTap(close, Settings.close)
	Pad.press(tile, (Enum.KeyCode :: any)[Cfg.PadKey], function()
		setOpen(not sheet.Visible)
	end)
	Pad.menu(sheet, {
		first = function()
			return musicPair[if Music.isOff() then 2 else 1]
		end,
		close = Settings.close,
	})
	Music.changed(show)
	HideUi.changed(show)
	player:GetAttributeChangedSignal("RideMode"):Connect(show)
	show()
	gui.Parent = player:WaitForChild("PlayerGui")
	place()
end

return Settings
