--!strict
-- The UI's one look, "Pixel Arcade": sky-blue stepped panels, chunky pixel keys with a dark bottom lip, Press
-- Start 2P text and 12 x 12 pixel icons. Every colour in the game UI comes from here (Colours, Keys, Tiles, Text);
-- the only exception is the paint swatches, which show the real paint colours. Colours are 0xRRGGBB numbers; sizes
-- are layout px. One art pixel is 3 layout px; the UI is drawn at a snapped scale (Config/Layout).

return table.freeze({
	Colours = table.freeze({
		ink = 0x16161c, -- every border, text outline and shadow
		white = 0xffffff,
		sky1 = 0x4aa8ff, -- panel face, top of its gradient
		sky2 = 0x2d86ee, -- panel face, bottom
		skyD = 0x1b5fc4, -- panel bottom band, sheet headers, wells
		skyDD = 0x154a9c, -- deep wells, bar and segment tracks
		pale = 0xd3ecff, -- soft text
		yellow = 0xffe066, -- money, highlights, bar fill
		orange = 0xffae1f, -- act now
		red = 0xf0475a, -- close, alerts
		green = 0x55cc3a, -- the main action
		blue = 0x2fb2f2, -- menu keys
		window = 0xbde9ff, -- the windows of a car picture
		mute = 0x7f869a, -- the off toggle
	}),

	-- keys (buttons): face, dark lip at the bottom, light band at the top, text and icon colour
	Keys = table.freeze({
		g = table.freeze({ 0x55cc3a, 0x2f8a1c, 0xa6f08a, 0x16420c }), -- the main action
		b = table.freeze({ 0x2fb2f2, 0x1a6fa8, 0x9ee0ff, 0x0b3658 }), -- menu keys, closed tabs
		o = table.freeze({ 0xffae1f, 0xb86a00, 0xffe08a, 0x5c3000 }), -- the one thing to do now
		r = table.freeze({ 0xf0475a, 0x9c1d2c, 0xffa3ad, 0x4e0610 }), -- close, alert chips
		w = table.freeze({ 0xffffff, 0xa9b4c6, 0xffffff, 0x16161c }), -- picked tab, key hints
		gy = table.freeze({ 0xc9cdd8, 0x7f869a, 0xeef0f5, 0x3a4050 }), -- quiet
		y = table.freeze({ 0xffe066, 0xc9a400, 0xfff3b0, 0x4d3b00 }), -- levels, horn
	}),
	-- tiles (items inside panels): face, lip, text
	Tiles = table.freeze({
		p = table.freeze({ 0xd8eeff, 0x8fc2f0, 0x16161c }), -- normal
		own = table.freeze({ 0xb6f5a0, 0x55cc3a, 0x16161c }), -- owned or done
		gy = table.freeze({ 0xb9c0cc, 0x8a93a5, 0x3a4050 }), -- locked
		o = table.freeze({ 0xffd38a, 0xffae1f, 0x16161c }), -- act now
		y = table.freeze({ 0xfff0a0, 0xffd21c, 0x16161c }), -- big prize
		w2 = table.freeze({ 0xffffff, 0xc9cdd8, 0x16161c }), -- the store's small prize cards
	}),
	-- text colours by name
	Text = table.freeze({
		w = 0xffffff,
		y = 0xffe066,
		o = 0xffae1f,
		p = 0xd3ecff,
		g = 0x8dff6e,
		r = 0xff8a98,
		ink = 0x16161c,
		dim = 0x5a6273,
	}),
	-- marquee (the event sign): face, lip
	Marquee = table.freeze({
		r = table.freeze({ 0xf0475a, 0x9c1d2c }),
		o = table.freeze({ 0xffae1f, 0xb86a00 }),
		b = table.freeze({ 0x2fb2f2, 0x1a6fa8 }),
	}),
	BarFills = table.freeze({ y = 0xffe066, o = 0xffae1f, g = 0x55cc3a }),
	-- the colour of each vehicle's small pixel picture (HUD, garage tiles), by vehicle id
	CarPics = table.freeze({
		Hatchback = "#ff5a5a",
		Scooter = "#3ec1ff",
		Sedan = "#f4f4f8",
		Cart = "#c9cdd8",
		Taxi = "#ffcc1a",
		Muscle = "#9b6bff",
		IceCream = "#ff9ccc",
		FireTruck = "#f0475a",
		Semi = "#9aa3b5",
		Bulldozer = "#ffd21c",
		Monster = "#55cc3a",
		Supercar = "#ff8a1f",
		Roadster = "#f0475a",
	}),

	-- the pixel grid (layout px)
	Border = 3, -- every box's ink border
	Step = 3, -- one corner step; big boxes have two
	BigStep = 48, -- a key or tile is "small" (one step) at this size or under
	HighBand = 6, -- a key's light top band (the border covers 3 of it)
	Lip = 9, -- a raised key's or tile's dark bottom lip (the border covers 3 of it)
	PanelTop = 6, -- a panel's light top band, white at PanelTopAlpha
	PanelTopAlpha = 0.28,
	PanelBand = 9, -- a panel's dark bottom band
	HeaderLight = 0.18, -- a sheet header's light top line (white share)
	WellShade = 9, -- a well's dark top shade, black at WellShadeAlpha
	WellShadeAlpha = 0.18,
	Shadow = 6, -- a panel's shadow drops this far
	ShadowAlpha = 0.38, -- ink at this share
	Dots = 12, -- the dot grid's pitch on panels
	DotsAlpha = 0.16,
	BarShine = 0.55, -- the light line on top of a bar fill (white share)
	BarShade = 0.16, -- the dark line under it (black share)
	SwatchShine = 0.35,
	SwatchShade = 0.25,
	Bulb = 6, -- the event sign's bulbs: size, pitch, inset
	BulbPitch = 18,
	BulbInset = 6,
	Bracket = table.freeze({ 18, 6 }), -- picked-item corner brackets: arm length, thickness
	BlinkTime = 0.55, -- brackets and "SOON" blink on and off this often
	Dim = 0.45, -- the game dims behind a sheet or pop-up (transparency of an ink cover)
	MomentDim = 0.25, -- behind a moment with no panel of its own (a new car): darker, so its words stand clear of the HUD

	-- text: Press Start 2P (Enum.Font.Arcade), one size wide per character in the design. Roblox draws the font
	-- at whole real-pixel sizes (TextSize x UI scale, rounded down): each character is FontAdvance real px wide per
	-- px of that size, rounded up to half a pixel, and the capitals fill the line box from FontCapTop to
	-- FontCapBottom of its height (measured in Studio). Ui/Kit.fontSize picks the TextSize for a design size.
	FontAdvance = 0.5456,
	FontCapTop = 0.3205,
	FontCapBottom = 0.7984,
	FontMax = 100, -- Roblox's biggest TextSize; bigger text is drawn at half size and scaled up
	TextOutline = 1 / 8, -- the ink outline round white text, a share of the size
	TextDrop = 1 / 4, -- the ink copy under it sits this far lower

	-- icons: 12 x 12 art, drawn at whole multiples only
	IconArt = 12,

	-- motion
	OpenFrom = 0.9, -- a sheet or pop-up opens from this scale
	OpenTime = 0.15,
	PressDrop = 3, -- a key's face drops this far while pressed

	-- older screens still built with the light-card kit (removed as each screen moves to the pixel kit)
	CornerTile = 6,
	CornerSmall = 3,
	CornerButton = 6,
	CornerWell = 6,
	Sheet = table.freeze({ 920, 500 }),
	SheetPad = table.freeze({ 84, 18, 18 }),
	SheetGap = 18,
	CloseSize = 48,
	CloseInset = 33,
	WellPad = 9,
	WellFade = 24,
	CardGap = 9,
	Tab = table.freeze({ 198, 54 }),
	TabGap = 9,
	TabText = 12,
	ScrollBar = 6,
	MainButton = table.freeze({ 384, 60 }),
	MainText = 24,
	Bar = 21,
})
