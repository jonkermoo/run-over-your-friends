--!strict
-- What the garage cards say about a car beyond its stat bars: about what one hit on a person pays, whether it
-- can bring a whole building down, and which car is NEXT UP. Pure, so Lune tests it.

local Impact = if typeof(script) == "Instance"
	then require(script.Parent.Impact)
	else require("./Impact")

local Garage = {}

local MPH = 0.44704 -- metres a second in one mph

-- about what one hit on a person pays (no combo, no boosts), at `share` of the car's top speed, times the car's
-- own pay multiplier (Config/Vehicles `pay`), to the dollar
function Garage.hitPay(
	weightKg: number,
	topSpeedMph: number,
	share: number,
	economy: Impact.PayoutConfig,
	payScale: number
): number
	local speed = topSpeedMph * share * MPH
	local pay = Impact.npcPayout(Impact.energy(weightKg, speed), 1, economy) * payScale
	return math.floor(pay + 0.5)
end

-- can it bring a whole building down, flat out?
function Garage.topples(
	weightKg: number,
	topSpeedMph: number,
	smash: Impact.SmashConfig,
	maxBreak: number?
): boolean
	return Impact.collapses(weightKg, topSpeedMph * MPH, smash, maxBreak)
end

-- the owned car that pays the most a hit (payOf: the garage's "about $N a hit"), and that pay; nil and 0 when
-- nothing is owned
function Garage.bestOwned(
	list: { { id: string, price: number } },
	owned: { [string]: boolean },
	payOf: (string) -> number
): (string?, number)
	local best, bestPay = nil, 0
	for _, v in list do
		if owned[v.id] and payOf(v.id) > bestPay then
			best, bestPay = v.id, payOf(v.id)
		end
	end
	return best, bestPay
end

-- the next car to buy, affordable or not: the cheapest one not owned, at least minPrice, not skipped and, given
-- payOf, paying more a hit than every car owned (so it always reads as a step up: never the Sedan after the
-- Taxi). The next-car bar under the cash. nil when every such car is owned.
function Garage.buyNext(
	list: { { id: string, price: number } },
	owned: { [string]: boolean },
	priceOf: (string) -> number,
	skip: { [string]: boolean },
	minPrice: number?,
	payOf: ((string) -> number)?
): string?
	return Garage.nextUp(list, owned, -math.huge, priceOf, skip, minPrice, payOf)
end

-- the car to save for: the cheapest one not owned that costs more than the cash in hand and at least
-- minPrice (so cheap joke rides that are a step down aren't pushed); skip: ones that aren't bought with cash,
-- like a pass car; given payOf, only cars that pay more a hit than every car owned. nil when every car is
-- owned or affordable.
function Garage.nextUp(
	list: { { id: string, price: number } },
	owned: { [string]: boolean },
	cash: number,
	priceOf: (string) -> number,
	skip: { [string]: boolean },
	minPrice: number?,
	payOf: ((string) -> number)?
): string?
	local floorPay = if payOf then select(2, Garage.bestOwned(list, owned, payOf)) else -math.huge
	local best, bestPrice = nil, math.huge
	for _, v in list do
		local price = priceOf(v.id)
		if
			not owned[v.id]
			and not skip[v.id]
			and v.price >= (minPrice or 0)
			and price > cash
			and price < bestPrice
			and (payOf == nil or payOf(v.id) > floorPay)
		then
			best, bestPrice = v.id, price
		end
	end
	return best
end

return Garage
