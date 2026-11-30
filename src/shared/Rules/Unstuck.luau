--!strict
-- What the unstuck reset does (Config/Unstuck, server/UnstuckService, client/Drive): the road points it can land
-- on, which to try first, when the server allows it and when the client offers it or does it by itself. Pure,
-- so Lune tests it.

local Unstuck = {}

export type Point = { x: number, z: number, dx: number, dz: number }
export type Config = {
	Step: number,
	RepeatWindow: number,
	RepeatRadius: number,
	RepeatStep: number,
	Cooldown: number,
	MaxMph: number,
	FlipBelow: number,
	StuckRadius: number,
	OfferSeconds: number,
	AutoSeconds: number,
	SeaSeconds: number,
}
-- the last landing: where and when
export type Last = { x: number, z: number, at: number }

-- points every `step` studs along each centre line (polylines of { x, z }), with the line's direction there
function Unstuck.samples(lines: { { { number } } }, step: number): { Point }
	local out = {}
	for _, pts in lines do
		local carry = 0 -- how far into the next piece the next point falls
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local ex, ez = b[1] - a[1], b[2] - a[2]
			local len = math.sqrt(ex * ex + ez * ez)
			if len > 1e-6 then
				local dx, dz = ex / len, ez / len
				local t = carry
				while t <= len do
					table.insert(out, { x = a[1] + dx * t, z = a[2] + dz * t, dx = dx, dz = dz })
					t += step
				end
				carry = t - len
			end
		end
	end
	return out
end

-- the points' indices nearest (x, z) first, leaving out those within `skip` of (sx, sz) when given
function Unstuck.order(
	points: { Point },
	x: number,
	z: number,
	sx: number?,
	sz: number?,
	skip: number?
): { number }
	local d2: { [number]: number } = {}
	local out = {}
	for i, p in points do
		local far = true
		if sx and sz and skip then
			far = (p.x - sx) ^ 2 + (p.z - sz) ^ 2 >= skip * skip
		end
		if far then
			d2[i] = (p.x - x) ^ 2 + (p.z - z) ^ 2
			table.insert(out, i)
		end
	end
	table.sort(out, function(a, b)
		return d2[a] < d2[b]
	end)
	return out
end

-- asked again soon after the last landing and still near it: that landing was no good (true)
function Unstuck.repeated(last: Last?, x: number, z: number, now: number, cfg: Config): boolean
	return last ~= nil
		and now - last.at <= cfg.RepeatWindow
		and (last.x - x) ^ 2 + (last.z - z) ^ 2 <= cfg.RepeatRadius ^ 2
end

-- the way along the road (dx, dz) that is closer to where the car points (lx, lz): 1 or -1
function Unstuck.facing(dx: number, dz: number, lx: number, lz: number): number
	return if dx * lx + dz * lz < 0 then -1 else 1
end

-- why the server refuses a reset now, or nil when it may: "Cooldown", "Moving"
function Unstuck.refusal(
	now: number,
	readyAt: number,
	mph: number,
	upY: number,
	atSea: boolean,
	cfg: Config
): string?
	if now < readyAt then
		return "Cooldown"
	end
	if mph > cfg.MaxMph and upY >= cfg.FlipBelow and not atSea then
		return "Moving"
	end
	return nil
end

export type Timer = { held: number, sea: number, ax: number?, az: number? }

-- one frame of the client's stuck timer: `pushing` = throttle held, (x, z) where the car is, `atSea` off the
-- island, `busy` flying (nothing counts). The car is stuck while it is pushed but stays within StuckRadius of
-- where the timer started (a car jittering against a wall still counts; one that gets going does not).
-- Returns whether to offer the button and whether to reset now (then the timer starts over).
function Unstuck.tick(
	t: Timer,
	dt: number,
	pushing: boolean,
	x: number,
	z: number,
	atSea: boolean,
	busy: boolean,
	cfg: Config
): (boolean, boolean)
	if busy then
		t.held, t.sea, t.ax, t.az = 0, 0, nil, nil
		return false, false
	end
	local ax, az = t.ax, t.az
	if not pushing then
		t.held, t.ax, t.az = 0, nil, nil
	elseif ax == nil or az == nil or (x - ax) ^ 2 + (z - az) ^ 2 > cfg.StuckRadius ^ 2 then
		-- pushing from here: the timer starts (again) where the car is now
		t.held, t.ax, t.az = 0, x, z
	else
		t.held += dt
	end
	t.sea = if atSea then t.sea + dt else 0
	local auto = t.held >= cfg.AutoSeconds or t.sea >= cfg.SeaSeconds
	local offer = t.held >= cfg.OfferSeconds or t.sea > 0
	if auto then
		t.held, t.sea, t.ax, t.az = 0, 0, nil, nil
	end
	return offer, auto
end

-- the island from the game's own Config: its shape (Config/Land), the straight coast's x and every centre line
-- a car may land on (roads, connectors, suburb streets)
export type Island = { shape: any, seaEdge: number, lines: { { { number } } } }
local island: Island? = nil
function Unstuck.island(): Island
	if island then
		return island
	end
	local inRoblox = typeof(script) == "Instance"
	local LandCfg = if inRoblox
		then require(script.Parent.Parent.Config.Land)
		else require("../Config/Land")
	local Out = if inRoblox
		then require(script.Parent.Parent.Config.Outskirts)
		else require("../Config/Outskirts")
	local Zones = if inRoblox then require(script.Parent.Outskirts) else require("./Outskirts")
	local RoadLayout = if inRoblox
		then require(script.Parent.RoadLayout)
		else require("./RoadLayout")
	local L = RoadLayout.fromConfig()
	local zones = Zones.zones(L.ringOuter, Out.Stunt, Out.Port, Out.Desert, Out.Site)
	local lines = {}
	for _, r in L.roads do
		table.insert(lines, r.pts)
	end
	for _, l in L.links do
		table.insert(lines, l.pts)
	end
	for _, sub in L.suburbs do
		for _, st in sub.streets do
			table.insert(lines, st.pts)
		end
	end
	island = { shape = LandCfg, seaEdge = zones.port.x - zones.port.w / 2, lines = lines }
	return island :: Island
end

return Unstuck
