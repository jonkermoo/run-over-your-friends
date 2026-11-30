--!strict
-- The unstuck reset (Config/Unstuck, Rules/Unstuck): the driver asks (T, the STUCK? button, or their client by
-- itself when the car has been stuck a while or is off the island); the server puts the car, with everyone in
-- it, on the nearest road point on land with room for it, upright and facing along the road the way the car
-- pointed. Asked again soon at the same spot, it skips the points near the last landing. Answers the driver with
-- Unstuck (true) so their client stops the car's own speed too.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cfg = require(ReplicatedStorage.Shared.Config.Unstuck)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Land = require(ReplicatedStorage.Shared.Rules.Land)
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Rules.Unstuck)
local HitGuard = require(script.Parent.HitGuard)
local RateLimit = require(script.Parent.RateLimit)
local VehicleService = require(script.Parent.VehicleService)

local UnstuckService = {}

local MPH = 2.23694 -- metres a second to miles an hour

local island = Rules.island()
local points = Rules.samples(island.lines, Cfg.Step)
-- each point's ground: a Vector3 on a road, false where it can't be used (sea, edge, roof, pit); nil = not
-- looked at yet (looked at once, the first time it comes up)
local ground: { [number]: Vector3 | false } = {}
local readyAt: { [Player]: number } = {}
local last: { [Player]: Rules.Last } = {}
local busy: { [Player]: boolean } = {}

local function onLand(x: number, z: number, pad: number): boolean
	return Land.isLand(island.shape, island.seaEdge, x, z, pad)
end

-- everyone's character and car: never what a landing spot stands on or bumps into
local function ignoreList(): { Instance }
	local list: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
		local car = VehicleService.of(p)
		if car then
			table.insert(list, car)
		end
	end
	local npcs = workspace:FindFirstChild("Npcs")
	if npcs then
		table.insert(list, npcs)
	end
	return list
end

local function groundOf(i: number, params: RaycastParams): Vector3 | false
	local known = ground[i]
	if known ~= nil then
		return known
	end
	local p = points[i]
	local g: Vector3 | false = false
	if onLand(p.x, p.z, Cfg.EdgeClear) then
		local hit = workspace:Raycast(
			Vector3.new(p.x, Cfg.RoadRay, p.z),
			Vector3.new(0, -2 * Cfg.RoadRay, 0),
			params
		)
		if
			hit
			and hit.Material ~= Enum.Material.Water
			and hit.Position.Y >= Cfg.GroundMin
			and hit.Position.Y <= Cfg.GroundMax
		then
			g = hit.Position
		end
	end
	ground[i] = g
	return g
end

-- the landing for a car at `at` pointing `look`; nil if no road point has room
local function landing(
	at: Vector3,
	look: Vector3,
	size: Vector3,
	ignore: { Instance },
	skip: Rules.Last?
): CFrame?
	-- the ground under a point is looked at once, so street furniture and parked cars standing on it then
	-- don't count (what stands there now is checked by blockedAt)
	local rayIgnore = table.clone(ignore)
	local map = workspace:FindFirstChild("Map")
	local props = map and map:FindFirstChild("Props")
	if props then
		table.insert(rayIgnore, props)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = rayIgnore
	params.IgnoreWater = false
	local order = Rules.order(
		points,
		at.X,
		at.Z,
		skip and skip.x,
		skip and skip.z,
		if skip then Cfg.RepeatStep else nil
	)
	for n = 1, math.min(#order, Cfg.MaxTries) do
		local i = order[n]
		local g = groundOf(i, params)
		if g then
			local p = points[i]
			local sign = Rules.facing(p.dx, p.dz, look.X, look.Z)
			local cf = CFrame.lookAt(g, g + Vector3.new(p.dx * sign, 0, p.dz * sign))
			if not VehicleService.blockedAt(cf, size, ignore) then
				return cf
			end
		end
	end
	return nil
end

local function reset(player: Player)
	local car = VehicleService.of(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = car and car:FindFirstChild("DriverSeat") :: VehicleSeat?
	if not (car and humanoid and seat and seat.Occupant == humanoid and humanoid.Health > 0) then
		return
	end
	local chassis = car.PrimaryPart
	if not chassis then
		return
	end
	local now = os.clock()
	local at = chassis.Position
	local mph = chassis.AssemblyLinearVelocity.Magnitude / Vehicles.StudsPerMetre * MPH
	local atSea = not onLand(at.X, at.Z, 0)
	if Rules.refusal(now, readyAt[player] or 0, mph, chassis.CFrame.UpVector.Y, atSea, Cfg) then
		return
	end
	readyAt[player] = now + Cfg.Cooldown
	local flat = chassis.CFrame.LookVector * Vector3.new(1, 0, 1)
	local look = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local _, size = car:GetBoundingBox()
	local skip = if Rules.repeated(last[player], at.X, at.Z, now, Cfg) then last[player] else nil
	local ignore = ignoreList()
	local cf = landing(at, look, size, ignore, skip)
	if not cf and skip then
		cf = landing(at, look, size, ignore, nil)
	end
	if not cf then
		return
	end
	if (cf.Position - at).Magnitude > Cfg.StreamFrom then
		busy[player] = true
		pcall(function()
			player:RequestStreamAroundAsync(cf.Position, 3)
		end)
		busy[player] = nil
		if VehicleService.of(player) ~= car or seat.Occupant ~= humanoid then
			return
		end
	end
	VehicleService.moveTo(player, car, cf)
	HitGuard.moved(player)
	last[player] = { x = cf.Position.X, z = cf.Position.Z, at = now }
	Net.remote("Unstuck"):FireClient(player, true)
end

function UnstuckService.start()
	Net.remote("Unstuck").OnServerEvent:Connect(function(player)
		if busy[player] or not RateLimit.allow(player, "unstuck", 0.5) then
			return
		end
		reset(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		readyAt[player] = nil
		last[player] = nil
		busy[player] = nil
	end)
end

return UnstuckService
