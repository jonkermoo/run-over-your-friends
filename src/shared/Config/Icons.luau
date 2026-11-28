--!strict
-- UI image ids. The Pixel Arcade kit (client/Style) draws its icons from one sheet made by
-- tools/ui/pixel_sheet.py: 12 x 12 pixel icons at 4 texels per art pixel, in PixelCell px cells on a PixelPitch
-- px pitch, picked by {column, row}. Icons in PixelTint are white, so the game colours them; the others keep
-- their own colours. The older shape images (arrow, pointer, pin) are white with ink outlines and tinted in game.

return table.freeze({
	Pixel = 76319491800404,
	PixelCell = 48,
	PixelPitch = 64,
	PixelCells = table.freeze({
		car = { 0, 0 },
		bag = { 1, 0 },
		flag = { 2, 0 },
		map = { 3, 0 },
		people = { 4, 0 },
		gear = { 5, 0 },
		check = { 6, 0 },
		x = { 7, 0 },
		lock = { 0, 1 },
		horn = { 1, 1 },
		eye = { 2, 1 },
		play = { 3, 1 },
		plus = { 4, 1 },
		minus = { 5, 1 },
		music = { 6, 1 },
		pin = { 7, 1 },
		up = { 0, 2 },
		drop = { 1, 2 },
		star = { 2, 2 },
		person = { 3, 2 },
		boom = { 4, 2 },
		bolt = { 5, 2 },
		clock = { 6, 2 },
		cup = { 7, 2 },
		stuck = { 0, 3 },
		left = { 1, 3 },
		coin = { 2, 3 },
		cash = { 3, 3 },
		gift = { 4, 3 },
		chest = { 5, 3 },
		trophy = { 6, 3 },
		crown = { 7, 3 },
		cstar = { 0, 4 },
		arrowme = { 1, 4 },
		pinf = { 2, 4 },
		pinw = { 3, 4 },
		head = { 4, 4 },
		carGlass = { 5, 4 },
	} :: { [string]: { number } }),
	PixelTint = table.freeze({
		car = true,
		bag = true,
		flag = true,
		map = true,
		people = true,
		gear = true,
		check = true,
		x = true,
		lock = true,
		horn = true,
		eye = true,
		play = true,
		plus = true,
		minus = true,
		music = true,
		pin = true,
		up = true,
		drop = true,
		star = true,
		person = true,
		boom = true,
		bolt = true,
		clock = true,
		cup = true,
		stuck = true,
		left = true,
		carGlass = true,
	}),
	Dots = 95378876761720, -- the dot grid over sky panels: one white dot per tile (12 x 12 layout px)
	Bulbs = 77123071099785, -- the event sign's bulb row: one white bulb per tile (18 x 6 layout px)

	-- the light-card kit's sheet, for screens not yet moved to the pixel kit
	Chevron = 81294938525008,
	Sheet = 114370200125607,
	Cell = 192,
	Cells = table.freeze({
		car = { 0, 0 },
		carBlue = { 1, 0 },
		carGold = { 2, 0 },
		carMist = { 3, 0 },
		bag = { 4, 0 },
		bill = { 0, 1 },
		check = { 1, 1 },
		chest = { 2, 1 },
		coin = { 3, 1 },
		cone = { 4, 1 },
		crown = { 0, 2 },
		eye = { 1, 2 },
		flag = { 2, 2 },
		flagWhite = { 3, 2 },
		gear = { 4, 2 },
		gift = { 0, 3 },
		giftWhite = { 1, 3 },
		lock = { 2, 3 },
		map = { 3, 3 },
		note = { 4, 3 },
		people = { 0, 4 },
		pin = { 1, 4 },
		pinWhite = { 2, 4 },
		warn = { 3, 4 },
		x = { 4, 4 },
	} :: { [string]: { number } }),
	Arrow = 99299599300196, -- the guide's block arrow, pointing down (the world arrow, the edge pointer, the press arrow)
	Pointer = 100238627414292, -- the giant finder's wedge, pointing right
	Pin = 81668720367172, -- a push-pin for pinned goals
	Coin = 82732236787662, -- a gold coin out of the cash box
	Bill = 92497881821797, -- a banknote out of the cash box
	Sign = 98798122954662, -- the event chip's diamond warning sign with a "!"
	-- the store's game pass cards, full colour (tools/ui/store_icons.py)
	PassVIP = 94878460906390, -- a gold crown
	PassRoadster = 130169004213949, -- the red Roadster with its rear jet
	PassDoubleMoney = 107962796793732, -- two banknotes with a "2X" sticker
})
