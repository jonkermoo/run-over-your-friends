--!strict
-- Where the driving HUD's groups sit (client/HudGroups, Rules/HudLayout). Layout px at the 1280 x 720 base,
-- measured from the GUI area under Roblox's top bar; the whole HUD is drawn at Style.scale().
-- Computer: cash and a 2 x 3 menu block on the left, next car / pinned goals / gift on the right under the player
-- list, speed bottom centre, toasts bottom left. Touch screens: Roblox's thumbstick takes the left 40 % from a third
-- of the way down, so the menu is one row of tiles next to the cash in the top bar instead.

return table.freeze({
	Left = table.freeze({ 24, 18 }), -- the left group's top left
	Coin = 48, -- the coin before the cash
	CashText = 36,
	CashGap = 8, -- between the coin and the number
	CashRow = 48,
	CashDrop = 4, -- the ink copy under the cash number
	MenuTop = 22, -- from the cash row's bottom to the first tiles
	Tile = 64,
	TileIcon = 52,
	IconRaise = 10, -- the icon pokes this far out of the tile's top
	TileName = 18,
	NameDrop = 14, -- a tile's name hangs this far below its bottom edge
	Columns = 2,
	GapX = 16,
	GapY = 28, -- rows sit further apart, for the names

	-- touch screens: one row of tiles after the cash, in the top bar's free part (GuiService.TopbarInset)
	RowGap = 16, -- between tiles
	RowCashGap = 28, -- between the cash and the first tile
	RowLeftSpare = 8, -- after Roblox's own top bar buttons

	-- the right group: next car, up to 3 pinned goals, the gift tile
	RightWidth = 256,
	RightInset = 24,
	RightTop = 234, -- computer: under Roblox's player list
	RightTopTouch = 26, -- touch: under the menu row
	RightGap = 14,
	TrackIcon = 40,
	TrackText = 18,
	TrackGap = 8, -- icon to text
	TrackLine = 6, -- text to bar
	GiftGap = 14, -- extra room above the gift tile (its name hangs below the row above)

	-- top centre: the event sign
	EventTop = 8,
	EventTopTouch = 60,
	EventHeight = 44,

	-- bottom centre: the speed, bare
	SpeedBottom = 20,
	SpeedText = 64,
	SpeedUnit = 22,

	-- bottom left: toasts stack upward, the newest at the bottom
	Toasts = table.freeze({ 24, 24 }),
	ToastGap = 22,
	ToastHeight = 56,
	ToastSmall = 44, -- money gains and the friend bonus line
	ToastIcon = 64,
	ToastIconSmall = 52,
	ToastText = 22,
	ToastTextSmall = 18,
})
