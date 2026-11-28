--!strict
-- The AIR ticker: while you're up, a big tilted "AIR 1.4s" counts up over the speedometer. The server
-- measures the jump and pays it (StuntService). Jet cars fly, so they don't get it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.Stunts)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Drive = require(script.Parent.Drive)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Style = require(script.Parent.Style)

local Stunts = {}

local gui = Style.gui("Stunts", -1)

-- the air-time count while airborne, in the callouts' "air" slot (Shared.Ui.HudSpec)
local ticker = Style.mount(gui, HudSpec.callout("air", "", "y", Style.touch()))
ticker.Name = "AirTicker"
ticker.Visible = false

function Stunts.start()
	local upSince: number? = nil
	RunService.RenderStepped:Connect(function()
		local s = Drive.state
		local stats = Vehicles.ById[s.vehicleId]
		local now = os.clock()
		if not (s.driving and s.airborne and stats and not Vehicles.has(stats, "Jet")) then
			upSince = nil
			ticker.Visible = false
			return
		end
		upSince = upSince or now
		local air = now - (upSince :: number)
		ticker.Visible = air >= Config.TickerAfter
		Style.setText(ticker, Loc.text("AirTime", { t = string.format("%.1f", air) }))
		Style.setTextColour(ticker, if air >= 3 then "g" elseif air >= 1.5 then "o" else "y")
	end)
end

return Stunts
