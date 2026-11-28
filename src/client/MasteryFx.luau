--!strict
-- Mastery while driving: when points come in (Net "Mastery", server/MasteryService) a small plate mid-screen
-- shows the car, its mastery level and bar, and the points just earned, then hides again after Config/Upgrades
-- PopupSeconds (on a touch screen only the points show, as a callout). A new level is cheered by the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Upgrades)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Rules.Upgrades)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Style = require(script.Parent.Style)

local MasteryFx = {}

local TOUCH = Style.touch()
local gui = Style.gui("MasteryFx", -1)

local refs: Style.Refs = {}
local plate: GuiObject
if TOUCH then
	plate = Style.mount(gui, HudSpec.callout("sub", "", "y", true), refs)
else
	plate = Style.mount(gui, HudSpec.masteryPlate("", "#ffffff"), refs)
end
plate.Name = "MasteryPlate"
plate.Visible = false

local shownUntil = 0

local function commas(n: number): string
	return string.sub(Style.money(n), 2)
end

local function show(vehicleId: string, points: number, total: number)
	local row = Vehicles.ById[vehicleId]
	local gain = Loc.text("MasteryGain", { n = points })
	if TOUCH then
		Style.setText(plate, gain)
	else
		local lvl, into, span = Rules.progress(total)
		local full = lvl >= Config.MaxLevel
		Style.setText(refs.Name, if row then Loc.source(row.name) else vehicleId)
		Style.setIcon(refs.Pic, "car", Style.P.CarPics[vehicleId] or "#ffffff")
		Style.setChip(refs.Level, "M" .. lvl)
		Style.setBar(
			refs.Bar,
			if full then 100 elseif span > 0 then into / span * 100 else 0,
			if full then Loc.source("MAX") else `{commas(into)}/{commas(span)}`
		)
		Style.setText(refs.Gain, gain)
	end
	plate.Visible = true
	shownUntil = os.clock() + Config.PopupSeconds
	local mine = shownUntil
	task.delay(Config.PopupSeconds, function()
		if shownUntil == mine then
			plate.Visible = false
		end
	end)
end

function MasteryFx.start()
	Net.waitFor("Mastery").OnClientEvent:Connect(function(vehicleId: any, points: any, total: any)
		if
			typeof(vehicleId) == "string"
			and typeof(points) == "number"
			and typeof(total) == "number"
		then
			-- driving points trickle in: only flash the bigger gains, but keep the bar honest
			if points >= 5 or plate.Visible then
				show(vehicleId, points, total)
			end
		end
	end)
end

return MasteryFx
