--!strict
-- How the screen UI fits small screens: everything is laid out at desktop size and drawn smaller when the
-- screen has less room than the layout needs (Rules/Layout, Style.fit). The numbers are GUI pixels.

return table.freeze({
	-- the UI is drawn for a 1280 x 720 screen: 662 px of GUI under Roblox's 58 px top bar. It scales with the
	-- GUI height, and with the width below RefWidth (a menu sheet is 880 wide), between MinScale and MaxScale.
	RefWidth = 1100,
	RefHeight = 662,
	MinScale = 0.7, -- never smaller, so text stays readable (a 64 tile stays 45 px)
	MaxScale = 1.25, -- big screens grow the UI up to this

	-- the menu sheets (Style.P.Sheet, 880 x 460) sit in the middle of the screen, kept between these margins
	-- (their titles poke 34 px above the card) (Rules/Layout.sheetCentre)
	SheetTop = 48,
	SheetBottom = 18,
	-- the garage, two pages: every vehicle as a card (GarageColumns across, GarageRowHeight tall), then one
	-- vehicle's page: its picture (GaragePictureWidth wide, GaragePictureHeight tall) over its blurb and DRIVE /
	-- BUY button (GarageActionHeight), and the STATS / UPGRADES / PAINT / DECALS tabs beside it (client/UpgradePanel)
	GarageColumns = 4,
	GarageRowHeight = 128,
	GarageHeader = 44, -- the sheet's top padding: the card title sits across the edge above it
	GarageHeaderButton = 40, -- the car page's small < > and BACK buttons
	GaragePictureWidth = 300,
	GaragePictureHeight = 206,
	GarageActionHeight = 56,
	GarageTabsHeight = 44,
	StatRowGap = 34, -- between the STATS tab's bars

	-- the phone driving buttons stay at least this big, however much the rest shrinks
	TouchMinScale = 0.85,
	SmallScreen = 500, -- short side at or under this counts as small (Roblox's own touch-button rule)
	-- they fan out from Roblox's jump button: slots are {left, up} steps from it (the jump button is {0, 0});
	-- the first step clears the jump button's edge by TouchGap, each further step is TouchPitch. Layout px.
	TouchPitch = 80,
	TouchKey = 74,
	TouchGap = 5,
	TouchSlots = table.freeze({
		Honk = { 1, 0 },
		Fly = { 2, 0 },
		View = { 0, 1 },
		Feature = { 1, 1 },
		Stuck = { 2, 1 },
		RollR = { 0, 2 },
		RollL = { 1, 2 },
		Boost = { 2, 2 },
	}),
	-- where Roblox puts its jump button when it can't be read from the screen (TouchGui): size and its gaps to
	-- the right and bottom edges, real px, on small and large screens
	JumpSmall = table.freeze({ size = 70, right = 25, bottom = 20 }),
	JumpLarge = table.freeze({ size = 120, right = 50, bottom = 90 }),

	-- Roblox's dynamic thumbstick takes touches on the left of the screen, from a third of the way down
	ThumbZoneWidth = 0.4,
	ThumbZoneTop = 1 / 3,

	-- world labels (name tags, the tutorial arrow's word, landing text) shrink with the UI on small screens,
	-- but never below this, so their few words stay readable
	BillboardMinScale = 0.8,

	TapPad = 12,
	-- a store section counts as in view once its top is within this many layout px of the page's top
	SectionSlack = 40, -- extra touch area around small buttons on touch screens
})
