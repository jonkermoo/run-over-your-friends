--!strict
-- Event schedule: after each event, how long until the next and which one. A longer wait brings a bigger event
-- (Config/Events Tiers: quick ones after short gaps, contests in the middle, big ones after the longest). The
-- same event never runs twice in a row, and neither do two place contests. Pure (the random rolls are passed
-- in), so Lune tests it.

local Events = {}

export type Tier = { key: string, weight: number, gap: { number }, duration: number }
export type Item = { tier: number, duration: number?, contest: { pay: string? }? }

-- a contest paid by place (top 3): these never run back to back. Share contests (the Boss Truck) don't count.
function Events.isContest(e: Item): boolean
	return e.contest ~= nil and e.contest.pay ~= "share"
end

-- the tier a wait of `gap` seconds belongs to (the first before the shortest, the last past the longest)
function Events.tierOf(gap: number, tiers: { Tier }): number
	for i, t in tiers do
		if gap < t.gap[2] then
			return i
		end
	end
	return #tiers
end

-- how long an event runs: its own length, else its tier's
function Events.duration(e: Item, tiers: { Tier }): number
	return e.duration or tiers[e.tier].duration
end

-- the next event (an index into `list`) and the wait before it starts, in seconds. `last` is the event that
-- just ran (nil at the start). rTier, rGap, rPick are random rolls 0-1: which tier (by weight), where in its
-- gap range, which of its events. forceGap fixes the wait (a new server's first event) and so the tier. A
-- tier with nothing allowed (a contest just ran and only contests are left) falls back to the tiers below,
-- then above, with that tier's own gap.
function Events.pick(
	list: { Item },
	tiers: { Tier },
	last: number?,
	rTier: number,
	rGap: number,
	rPick: number,
	forceGap: number?
): (number, number)
	local want = 1
	if forceGap then
		want = Events.tierOf(forceGap, tiers)
	else
		local total = 0
		for _, t in tiers do
			total += t.weight
		end
		local at = rTier * total
		want = #tiers
		for i, t in tiers do
			at -= t.weight
			if at < 0 then
				want = i
				break
			end
		end
	end
	local lastWasContest = last ~= nil and list[last] ~= nil and Events.isContest(list[last])
	local order = { want }
	for t = want - 1, 1, -1 do
		table.insert(order, t)
	end
	for t = want + 1, #tiers do
		table.insert(order, t)
	end
	for _, t in order do
		local options = {}
		for i, e in list do
			if e.tier == t and i ~= last and not (lastWasContest and Events.isContest(e)) then
				table.insert(options, i)
			end
		end
		if #options > 0 then
			local index = options[math.clamp(math.floor(rPick * #options) + 1, 1, #options)]
			local range = tiers[t].gap
			local gap = forceGap or (range[1] + (range[2] - range[1]) * rGap)
			return index, gap
		end
	end
	return 1, forceGap or tiers[1].gap[1]
end

-- how much a server of `players` needs (truck hits, boss health): base for one, plus `per` for each other one,
-- up to `max`
function Events.needed(base: number, per: number, players: number, max: number?): number
	local n = base + per * math.max(players - 1, 0)
	return if max then math.min(n, max) else n
end

export type DamageConfig = {
	Damage: number,
	DamageSpeed: number,
	WeightRef: number,
	DamageMin: number,
	DamageMax: number,
}
-- one hit on the Boss Truck: in step with the closing speed (m/s) and the square root of the hitter's weight (kg)
function Events.damage(closing: number, weightKg: number, c: DamageConfig): number
	local d = c.Damage * (closing / c.DamageSpeed) * math.sqrt(math.max(weightKg, 1) / c.WeightRef)
	return math.floor(math.clamp(d, c.DamageMin, c.DamageMax) + 0.5)
end

-- the Money Truck knocked into the air by a hit, as a car hitting a car is (server/PlayerHitService): the hit's
-- launch speed (Impact.launchSpeed) times the square root of the hitter's weight over the truck's (that ratio
-- clamped RatioMin-RatioMax, as a car hit), times Scale, capped by the hitter's car launch cap and MaxSpeed.
-- studs/s.
export type KnockConfig = {
	Weight: number,
	Scale: number,
	RatioMin: number,
	RatioMax: number,
	MaxSpeed: number,
}
function Events.knockSpeed(launch: number, weightKg: number, cap: number, c: KnockConfig): number
	local ratio = math.clamp(math.max(weightKg, 1) / c.Weight, c.RatioMin, c.RatioMax) ^ 0.5
	return math.min(launch * ratio * c.Scale, cap, c.MaxSpeed)
end

-- seconds a knock with `up` studs/s upward stays in the air under gravity `g`
function Events.airTime(up: number, g: number): number
	return if up > 0 and g > 0 then 2 * up / g else 0
end

-- where a knocked truck is `t` seconds after the hit, from its spot on the route (studs): it flies on (vx, vy, vz)
-- until it lands, then drives back into its lane over `back` seconds. Also its tumble, 0-1 through the flight.
function Events.knockOffset(
	t: number,
	vx: number,
	vy: number,
	vz: number,
	g: number,
	back: number
): (number, number, number, number)
	local air = Events.airTime(vy, g)
	if t <= 0 or air <= 0 then
		return 0, 0, 0, 0
	end
	if t < air then
		return vx * t, vy * t - g * t * t / 2, vz * t, t / air
	end
	local k = if back > 0 then math.clamp((t - air) / back, 0, 1) else 1
	local keep = 1 - k * k * (3 - 2 * k)
	return vx * air * keep, 0, vz * air * keep, 1
end

---------------------------------------------------------------- where an event happens, JOIN, the end card

export type Spot = { x: number, z: number }

-- Of `points`, one min-max studs from (ax, az) on the ground, picked by `roll` (0-1). When none is that far,
-- the one nearest the band. nil only for an empty list.
function Events.near(
	points: { Spot },
	ax: number,
	az: number,
	min: number,
	max: number,
	roll: number
): number?
	local fits: { number } = {}
	local best, bestOff = nil, math.huge
	for i, p in points do
		local d = math.sqrt((p.x - ax) ^ 2 + (p.z - az) ^ 2)
		if d >= min and d <= max then
			table.insert(fits, i)
		else
			local off = if d < min then min - d else d - max
			if off < bestOff then
				best, bestOff = i, off
			end
		end
	end
	if #fits > 0 then
		return fits[math.clamp(math.floor(roll * #fits) + 1, 1, #fits)]
	end
	return best
end

-- JOIN's landing spots, best first: the points min-max studs from the event's spot (sx, sz), nearest the
-- band's middle first, then the rest further than min, nearest first. Never one closer than min (a landing on
-- top of the truck or in the crowd isn't fair), unless nothing else is left.
function Events.joinOrder(
	points: { Spot },
	sx: number,
	sz: number,
	min: number,
	max: number
): { number }
	local mid = (min + max) / 2
	local inBand, outer, inner = {}, {}, {}
	local dist: { [number]: number } = {}
	for i, p in points do
		local d = math.sqrt((p.x - sx) ^ 2 + (p.z - sz) ^ 2)
		dist[i] = d
		if d >= min and d <= max then
			table.insert(inBand, i)
		elseif d > max then
			table.insert(outer, i)
		else
			table.insert(inner, i)
		end
	end
	table.sort(inBand, function(a, b)
		return math.abs(dist[a] - mid) < math.abs(dist[b] - mid)
	end)
	table.sort(outer, function(a, b)
		return dist[a] < dist[b]
	end)
	table.sort(inner, function(a, b)
		return dist[a] > dist[b]
	end)
	local out = inBand
	for _, i in outer do
		table.insert(out, i)
	end
	for _, i in inner do
		table.insert(out, i)
	end
	return out
end

export type Starter = { After: number, Before: number, NewSeconds: number }
-- is a new player's first event due? played: seconds played in all sessions (this one included); here: seconds
-- in this session; done: they've had one (or one was live or close) this session
function Events.starterDue(played: number, here: number, done: boolean, c: Starter): boolean
	return not done and played - here < c.NewSeconds and here >= c.After and here <= c.Before
end

-- the end card's payout lines: each label once, its amounts added and counted, in the order first paid
export type Line = { label: string, amount: number, count: number }
function Events.addLine(lines: { Line }, label: string, amount: number)
	for _, l in lines do
		if l.label == label then
			l.amount += amount
			l.count += 1
			return
		end
	end
	table.insert(lines, { label = label, amount = amount, count = 1 })
end

function Events.total(lines: { Line }): number
	local t = 0
	for _, l in lines do
		t += l.amount
	end
	return t
end

return Events
