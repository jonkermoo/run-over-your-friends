--!strict
-- HUD shape images in the Road Paint style (tools/ui/icons.py): image ids. Arrow, Pointer, Pin and Sign are
-- white with ink outlines, so the game tints them (ImageColor3); Coin, Bill and the Pass pictures are full colour.

return table.freeze({
	-- the light-card kit (client/Style): the white chevron tile laid over every colour surface, and one 1024 sheet
	-- of 3D icons (tools/ui/icon_sheet.html), Cell px a side, picked by {column, row} (ImageRectOffset)
	Chevron = 0,
	Sheet = 0,
	Cell = 128,
	Cells = table.freeze({} :: { [string]: { number } }),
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
