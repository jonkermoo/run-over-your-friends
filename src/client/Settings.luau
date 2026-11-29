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
local Loc = require(ReplicatedStorage.Shared.Loc)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Net = require(ReplicatedStorage.Shared.Net)
local RiderRules = require(ReplicatedStorage.Shared.Rules.Riders)
local RidersConfig = require(ReplicatedStorage.Shared.Config.Riders)
local HideUi = require(script.Parent.HideUi)
local Music = require(script.Parent.Music)
local Pad = require(script.Parent.Pad)
local Style = require(script.Parent.Style)

local Settings = {}

local player = Players.LocalPlayer

local gui = Instance.new("ScreenGui")
gui.Name = "Settings"
gui.ResetOnSpawn = false
gui.DisplayOrder = 6 -- over the HUD and its sheets
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
Style.fit(gui)

---------------------------------------------------------------- the key

-- the gear key in the HUD menu's sixth slot (client/HudGroups leaves it empty). It has a gui of its own, kept
-- while the UI is hidden (Config/HideUi Keep) and drawn under every sheet and pop-up, so their dim covers it
-- like the other menu keys
local keyGui = Style.gui("SettingsKey", -1)
local tileRefs: Style.Refs = {}
local tileItem = Style.build(
	keyGui,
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
		local at = slot.AbsolutePosition - keyGui.AbsolutePosition
		tileItem.Position = UDim2.fromOffset(math.round(at.X / k), math.round(at.Y / k))
	end
	-- the phone's menu row folds away: the key goes with its slot
	-- (while the UI is hidden it always shows: it is the way back)
	local function shown()
		tileItem.Visible = slot.Visible or HideUi.hidden()
	end
	slot:GetPropertyChangedSignal("Visible"):Connect(shown)
	HideUi.changed(shown)
	shown()
	slot:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	keyGui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	Style.onLayout(place)
	place()
end
task.spawn(function()
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("Hud")
	follow(hud:WaitForChild("Menu"):WaitForChild("SettingsSlot") :: GuiObject)
end)

---------------------------------------------------------------- the sheet

-- three tiles (Shared.Ui.SheetSpec): two switches and the three ride choices; the picked choice is the blue key
local ROWS = {
	{ id = "Music", icon = "music", name = "Music", line = "Background tracks" },
	{
		id = "Ui",
		icon = "eye",
		name = "Show UI",
		line = "Hides all but this (key U)",
	},
}
local function localized(): SheetSpec.Settings
	local rows = {}
	for _, r in ROWS do
		table.insert(rows, {
			id = r.id,
			icon = r.icon,
			name = Style.upper(Loc.source(r.name)),
			line = Style.upper(Loc.source(r.line)),
		})
	end
	local words = {}
	for i, mode in RidersConfig.Modes do
		words[i] = Style.upper(Loc.source(Cfg.RideWords[i] or string.upper(mode)))
	end
	return {
		rows = rows,
		rideTitle = Style.upper(Loc.source("Who can ride in my car")),
		rideWords = words,
	}
end
local modal = Style.modal(gui, SheetSpec.settings(localized()), "SettingsSheet")
local sheet = modal.cover
local refs = modal.refs
Style.setText(refs.Title, Loc.source("Settings"))

local function show()
	Style.setToggle(refs.MusicToggle, not Music.isOff())
	Style.setToggle(refs.UiToggle, not HideUi.hidden())
	local mode = RiderRules.mode(player:GetAttribute("RideMode"), RidersConfig)
	local picked = table.find(RidersConfig.Modes, mode) or 1
	for i in RidersConfig.Modes do
		Style.setKey(refs["Ride" .. i], if i == picked then "b" else "w", i ~= picked)
	end
end

Style.onTap(refs.MusicToggle, function()
	Music.setOff(not Music.isOff())
end)
Style.onTap(refs.UiToggle, function()
	HideUi.toggle()
end)
for i, mode in RidersConfig.Modes do
	Style.onTap(refs["Ride" .. i], function()
		player:SetAttribute("RideMode", mode) -- shown now; the server saves it and sets it back the same
		Net.waitFor("SetRideMode"):FireServer(mode)
	end)
end

---------------------------------------------------------------- open and close

local function setOpen(open: boolean)
	if open then
		show()
		modal.place()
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
	Style.onTap(refs.Close, Settings.close)
	Pad.press(tile, (Enum.KeyCode :: any)[Cfg.PadKey], function()
		setOpen(not sheet.Visible)
	end)
	Pad.menu(sheet, {
		first = function()
			return refs.MusicToggle
		end,
		close = Settings.close,
	})
	Music.changed(show)
	HideUi.changed(show)
	player:GetAttributeChangedSignal("RideMode"):Connect(show)
	show()
	gui.Parent = player:WaitForChild("PlayerGui")
end

return Settings
