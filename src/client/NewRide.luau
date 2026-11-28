--!strict
-- A new car's moment (any way it arrives: the garage, the Starter Pack): NEW RIDE! over a dimmed screen, the car
-- turning once on a blue disc, confetti (client/Guide) and the till. Waits its turn for the middle of the screen
-- (Style.stage); the NICE! key ends it early. Timings: Config/Callouts.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local VehicleParts = require(ReplicatedStorage.Shared.VehicleParts)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Guide = require(script.Parent.Guide)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Sfx = require(script.Parent.Sfx)
local Style = require(script.Parent.Style)

local NewRide = {}

local player = Players.LocalPlayer

-- marker parts in the vehicle templates (pivots, hand grips) that a picture shouldn't show (as in client/Garage)
local MARKERS =
	{ SteerPivot = true, GripL = true, GripR = true, StickLPivot = true, StickRPivot = true }

local gui = Style.gui("NewRide", 6) -- over the HUD and the garage sheet

-- the moment (Shared.Ui.PopSpec.newRide) on a dimmed screen: the words, the car turning on its disc, the key
local function turntable(stats: Vehicles.Vehicle)
	local models = ReplicatedStorage:FindFirstChild("VehicleModels")
	local template = models and models:FindFirstChild(stats.id) :: Model?
	if not template then
		return
	end
	local hud = player.PlayerGui:FindFirstChild("Hud")
	local garage = hud and hud:FindFirstChild("Garage") :: GuiObject?
	-- first day: what coming back tomorrow pays (DailyService publishes it once today's reward is in)
	local tomorrowPay = player:GetAttribute("TomorrowPays")
	local modal = Style.modal(
		gui,
		PopSpec.newRide({
			title = Style.upper(Loc.source("NEW RIDE!")),
			sub = Style.upper(
				Loc.text(
					if garage and garage.Visible then "NewRideTouch" else "NewRideKeys",
					{ car = Loc.src(stats.name) }
				)
			),
			note = if typeof(tomorrowPay) == "number"
				then Style.upper(Loc.text("TomorrowPays", {
					n = player:GetAttribute("TomorrowDay") or 2,
					pay = Style.money(tomorrowPay),
				}))
				else nil,
			key = Style.upper(Loc.source("NICE!")),
		}),
		"NewRide"
	)
	modal.cover.BackgroundTransparency = Style.P.MomentDim
	local vf = Instance.new("ViewportFrame")
	vf.Name = "Picture"
	vf.Size = UDim2.fromScale(1, 1)
	vf.BackgroundTransparency = 1
	vf.Ambient = Color3.fromRGB(150, 150, 170)
	vf.LightColor = Color3.fromRGB(255, 236, 200)
	vf.LightDirection = Vector3.new(-1, -1.5, -0.6)
	vf.Parent = modal.refs.Car

	local m = template:Clone()
	VehicleParts.fit(m, {}) -- a new car comes stock
	for _, part in m:GetChildren() do
		if MARKERS[part.Name] then
			part:Destroy()
		end
	end
	m.Parent = vf
	local cf, size = m:GetBoundingBox()
	local cam = Instance.new("Camera")
	cam.FieldOfView = 30
	cam.Parent = vf
	vf.CurrentCamera = cam
	local dist = size.Magnitude * 1.6
	local centre = cf.Position

	modal.cover.Visible = true
	Sfx.play("Till")
	Guide.confetti()

	local t0 = os.clock()
	local done = false
	Style.onTap(modal.refs.Main :: GuiButton, function()
		done = true
	end)
	local spin = RunService.RenderStepped:Connect(function()
		local a = (os.clock() - t0) / Callouts.NewRideTurn * math.pi * 2 + math.rad(225)
		cam.CFrame =
			CFrame.lookAt(centre + Vector3.new(math.cos(a), 0.45, math.sin(a)).Unit * dist, centre)
	end)
	while not done and os.clock() - t0 < Callouts.NewRideHold do
		task.wait()
	end
	spin:Disconnect()
	modal.destroy()
end

local function arrived(stats: Vehicles.Vehicle)
	task.delay(Style.stage(Callouts.NewRideHold), turntable, stats)
end

local function ownedSet(): { [string]: boolean }
	local set = {}
	for _, id in string.split((player:GetAttribute("Owned") or "") :: string, ",") do
		if id ~= "" then
			set[id] = true
		end
	end
	return set
end

function NewRide.start()
	while not player:GetAttribute("DataReady") do
		task.wait(0.5)
	end
	local known = ownedSet()
	player:GetAttributeChangedSignal("Owned"):Connect(function()
		local now = ownedSet()
		for id in now do
			local stats = Vehicles.ById[id]
			if not known[id] and stats then
				arrived(stats)
			end
		end
		known = now
	end)
end

return NewRide
