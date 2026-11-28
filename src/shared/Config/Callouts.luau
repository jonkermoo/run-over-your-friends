--!strict
-- How big the cheers, pointers and world labels are drawn, and where the centre-screen ones sit. Text sizes
-- are layout pixels: screen text shrinks with the rest of the UI on small screens (Config/Layout), world
-- labels (billboards) by Layout.BillboardMinScale at most. Name tags over friends and giants: Config/Crowd
-- Tags.

return table.freeze({
	-- Heights (Top) are layout px below Roblox's top bar, so the cheers sit high up but under the live event
	-- card at the top centre (client/EventBanner, about 215 px tall); a share of the screen would land on it
	-- on phones.

	-- combo words after a hit (2x, 3x...), right of centre and up, out of the road ahead
	ComboSize = 40, -- at a 2-hit combo
	ComboStep = 1.8, -- added per hit in the combo, up to ComboMaxHits
	ComboMaxHits = 10,
	ComboX = 0.66, -- share of the screen width
	ComboTop = 265,

	-- a whole building down: DEMOLISHED! and the pay, in the middle near the top
	BigSize = 60,
	BigTop = 250,
	BigAmountSize = 48,
	BigAmountTop = 312,

	-- the tutorial's step cheer (BUILDING SMASHED!) and the line under it
	CheerSizes = table.freeze({ 48, 36, 24 }), -- the biggest that fits the words on one line
	CheerSizesTouch = table.freeze({ 36, 24, 18, 12 }),
	CheerTop = 250,
	CheerTopTouch = 126, -- on touch screens: under the menu row, over the tip strip
	Confetti = 70, -- squares falling with a cheer
	RowArrowScale = 0.55, -- the guide's arrow at a tile in a grid: smaller, its middle this far out from the tile's edge
	RowArrowOut = -3, -- (its tip lies on the tile, its tail stays short of the next tile's words)
	CheerPoll = 0.25, -- seconds between looks while it waits
	CheerWait = 20, -- a cheer waits this long for an open sheet or pop-up to close, then is dropped
	TipHold = 7, -- seconds a tip stays above the speed

	-- the middle of the screen is shared (client/Style.stage): big callouts wait their turn, one after another
	StageGap = 0.4, -- seconds between one big callout going and the next
	BigHold = 1.1, -- DEMOLISHED! and its amount: seconds it holds the middle (the slam and its fade)
	CheerHold = 3.4, -- a cheer (tutorial step, SERVER GOAL, SO CLOSE, contest winners): seconds it stays up
	NewRideHold = 4, -- a new car's moment stays up this long unless NICE! is pressed (client/NewRide)
	NewRideTurn = 1.6, -- seconds for one full turn
	PodiumHold = 4, -- the contest podium stays up this long (client/Podium)
	CashBigGain = 500, -- a gain this big makes the cash box bump harder, flash white and throw coins
	CashSparks = 8, -- coins and bills it throws
	SlamFrom = 1.8, -- a shout slams in from this scale
	SlamTime = 0.18,
	ShoutSeconds = 1.1, -- and stays this long
	GainSeconds = 1.1, -- how long a hit's money stays up mid-screen
	CashSparkSize = 22, -- layout px: each one's box
	AirTickerSize = 28, -- the air-time count while airborne
	LandingSize = 24, -- "120 STUDS!" over the landing spot (a world label)

	-- the tutorial's arrow over its target (a world label) and the one pinned to the screen edge
	ArrowScale = 0.64, -- of its full drawn size (220 px tall, 38 px label)
	EdgeScale = 0.67, -- the edge chevron, of 150 px
	EdgeTextSize = 15,
	EdgeTextGap = 55, -- px from the chevron's centre to its distance label
})
