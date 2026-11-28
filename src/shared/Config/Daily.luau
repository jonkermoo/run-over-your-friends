--!strict
-- Daily login streak and the car of the day. Days are UTC days (unix seconds // DaySeconds).

return table.freeze({
	DaySeconds = 86400,
	-- streak day 1, 2, ... 7; every day after the 7th pays the last one
	StreakRewards = table.freeze({ 250, 500, 750, 1250, 1750, 2500, 5000 }),
	TomorrowUpTo = 1, -- "come back tomorrow: Day 2 pays $500" shows while the streak is at most this many days
	CoinBelow = 500, -- the streak card draws smaller day pay as a coin, this much and up as a banknote
	-- one car a day is this share off, picked for each player from the cars they don't own yet
	DiscountShare = 0.25,
	DiscountRound = 10, -- the sale price rounds to this many dollars
	-- never on sale (free cars never are either)
	DiscountSkip = table.freeze({ Roadster = true, Scooter = true, Sedan = true, Cart = true }),
	DiscountSalt = 7121,
	SaleAhead = 3, -- the car of the day comes from the next this many cars you don't own (shop order)
})
