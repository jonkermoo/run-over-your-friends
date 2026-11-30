--!strict
-- Fun spots on the open grass between the town and the island's edge (Config/Country Hotspots): a kicker ramp
-- aimed at a stack of smashable crates, hay bales and barrels round it, pennant posts and a crowd watching from
-- the side. Ramps are static (and count as stunt jumps, RampKit); crates, bales, barrels and posts are props
-- (any vehicle knocks them flying); the crowd is an open place (CrowdService).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Country = require(ReplicatedStorage.Shared.Config.Country)
local Rules = require(ReplicatedStorage.Shared.Rules.Outskirts)
local Places = require(script.Parent.Places)
local RampKit = require(script.Parent.RampKit)

local HotspotKit = {}

local H = Country.Hotspots

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function block(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function prop(folder: Instance, kind: string): Model
	local m = Instance.new("Model")
	m.Name = kind
	m:SetAttribute("Prop", kind)
	m.Parent = folder
	return m
end

export type Ctx = {
	static: Instance,
	props: Instance,
	reach: number, -- the island's furthest edge from the middle
	allowed: (x: number, z: number, r: number) -> boolean, -- open ground inside the edge's fill band
}

-- one spot at (x, z): the ramp runs along `dir`
local function build(
	ctx: Ctx,
	folder: Instance,
	x: number,
	z: number,
	k: number,
	random: Random
): Places.Place
	local centre = Vector3.new(x, 0, z)
	local a = random:NextNumber(0, math.pi * 2)
	local dir = Vector3.new(math.cos(a), 0, math.sin(a))
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local R = H.Ramp
	-- the ramp: its foot behind the middle, its lip toward the crates
	local foot = centre - dir * (R.length + H.CrateGap / 2)
	local mid = foot + dir * (R.length / 2) + Vector3.new(0, R.height / 2, 0)
	local w = Instance.new("WedgePart")
	w.Anchored = true
	w.Size = Vector3.new(R.width, R.height, R.length)
	w.CFrame = CFrame.lookAt(mid, mid - dir) -- the high end ahead of the driver
	w.Color = rgb(H.RampColours[(k - 1) % #H.RampColours + 1])
	w.Parent = folder
	RampKit.dress(w)
	-- the crate pyramid past the lip: CrateBase in the bottom row, one fewer each row up
	local S = H.CrateSize
	local stack = centre + dir * (H.CrateGap / 2)
	local n, row = 0, 0
	while n < H.Crates and row < H.CrateBase do
		local inRow = H.CrateBase - row
		for i = 0, inRow - 1 do
			if n >= H.Crates then
				break
			end
			local off = (i - (inRow - 1) / 2) * (S + H.CrateSpacing)
			local crate = prop(ctx.props, "Crate")
			block(
				crate,
				Vector3.new(S, S, S),
				CFrame.lookAt(stack, stack + dir) * CFrame.new(off, S / 2 + row * S, 0),
				rgb(H.CrateColour),
				Enum.Material.WoodPlanks
			)
			n += 1
		end
		row += 1
	end
	-- hay bales and barrels scattered round the landing
	for _ = 1, H.Bales do
		local at = stack
			+ dir * random:NextNumber(H.BaleAhead[1], H.BaleAhead[2])
			+ side * random:NextNumber(-H.Radius * H.BaleSpread, H.Radius * H.BaleSpread)
		local bale = prop(ctx.props, "Bale")
		local b = block(
			bale,
			Vector3.new(H.BaleSize[2], H.BaleSize[1], H.BaleSize[1]),
			CFrame.new(at + Vector3.new(0, H.BaleSize[1] / 2, 0))
				* CFrame.Angles(0, random:NextNumber(0, math.pi), 0),
			rgb(H.Hay),
			Enum.Material.Fabric
		)
		b.Shape = Enum.PartType.Cylinder
	end
	for _ = 1, H.Barrels do
		local at = centre
			+ dir * random:NextNumber(-H.Radius * H.BarrelAlong, H.Radius * H.BarrelAlong)
			+ side
				* random:NextNumber(H.BarrelOut[1], H.Radius * H.BarrelOut[2])
				* (if random:NextNumber() < 0.5 then -1 else 1)
		local barrel = prop(ctx.props, "Barrel")
		local c = H.BarrelColours[random:NextInteger(1, #H.BarrelColours)]
		local b = block(
			barrel,
			Vector3.new(H.BarrelSize[1], H.BarrelSize[2], H.BarrelSize[2]),
			CFrame.new(at + Vector3.new(0, 2.2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			rgb(c),
			Enum.Material.Metal
		)
		b.Shape = Enum.PartType.Cylinder
	end
	-- pennant posts in a ring
	for f = 1, H.Flags do
		local fa = f / H.Flags * math.pi * 2
		local at = centre + Vector3.new(math.cos(fa), 0, math.sin(fa)) * (H.Radius - 6)
		local post = prop(ctx.props, "Flag")
		block(
			post,
			Vector3.new(H.FlagPole[1], H.FlagPole[2], H.FlagPole[1]),
			CFrame.new(at + Vector3.new(0, 5, 0)),
			Color3.fromRGB(240, 240, 236)
		)
		local c = H.RampColours[(f - 1) % #H.RampColours + 1]
		local flag = block(
			post,
			Vector3.new(0.2, H.FlagSize[1], H.FlagSize[2]),
			CFrame.new(at + Vector3.new(0, 8.6, 0))
				* CFrame.Angles(0, fa, 0)
				* CFrame.new(0, 0, 1.9),
			rgb(c),
			Enum.Material.Fabric
		)
		flag.CanCollide = false
	end
	-- the crowd, on one side of the ramp's line, facing it
	local spots: { Vector3 } = {}
	local crowdSide = if random:NextNumber() < 0.5 then -1 else 1
	for _ = 1, random:NextInteger(H.Crowd[1], H.Crowd[2]) do
		table.insert(
			spots,
			centre
				+ side * crowdSide * (H.CrowdSide + random:NextNumber(0, H.CrowdDepth))
				+ dir * random:NextNumber(-R.length, H.CrateGap)
		)
	end
	return Places.open("park", centre + side * crowdSide * (H.CrowdSide + 16), spots)
end

-- the spots on what's still open: each one's room goes into `exclude`; returns the crowds' places
function HotspotKit.build(ctx: Ctx, exclude: { Rules.Rect }): { Places.Place }
	local folder = Instance.new("Model")
	folder.Name = "Hotspots"
	folder.Parent = ctx.static
	local random = Random.new(H.Seed)
	local function rng(): number
		return random:NextNumber()
	end
	local places = {}
	local list = Rules.clearSpots(
		ctx.reach,
		exclude,
		H.n,
		H.Radius,
		H.Margin,
		rng,
		function(x, z, r)
			local d2 = x * x + z * z
			return d2 >= H.MinFromMiddle ^ 2 and d2 <= H.MaxFromMiddle ^ 2 and ctx.allowed(x, z, r)
		end
	)
	for k, s in list do
		table.insert(places, build(ctx, folder, s.x, s.z, k, random))
		table.insert(exclude, { x = s.x, z = s.z, w = H.Radius * 2, d = H.Radius * 2 })
	end
	return places
end

return HotspotKit
