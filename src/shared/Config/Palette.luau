--!strict
-- The UI's one palette and the numbers of its surface recipe (client/Style). Every colour in the game UI comes
-- from Colours; shades only mix these with black or white (Style.shade). The only exception is the paint
-- swatches, which show the real paint colours. Colours are 0xRRGGBB numbers; sizes are layout px at the
-- 1280 x 720 base the whole UI is drawn for.

return table.freeze({
	Colours = table.freeze({
		-- surfaces and text
		ink = 0x16161c, -- every outline, text stroke and shadow
		white = 0xffffff,
		slate = 0x3a4663, -- menu and pop-up cards
		slateDeep = 0x262f45, -- the card behind a card, wells, bar tracks
		slateLine = 0x1b2234, -- a well's ring
		steel = 0x7f889c, -- closed tabs, neutral buttons, "No thanks"
		mist = 0xc6ccd8, -- soft text
		-- game colours, one job each
		blue = 0x2f7bf0, -- a normal item
		green = 0x3fbf55, -- the main button
		red = 0xe0453c, -- the X and badges
		amber = 0xf0b429, -- the one thing to act on
		purple = 0x8a4be8, -- gifts and invites
		gold = 0xffd84d, -- money and highlights
		orange = 0xff6a13, -- cones only
		done = 0x8fa896, -- owned or finished
		-- tints (45 % white) and darks (35 % black)
		blueLight = 0x8db6f7,
		greenLight = 0x95dca2,
		redLight = 0xee9994,
		amberLight = 0xf7d689,
		purpleLight = 0xbf9cf2,
		goldLight = 0xffea9d,
		greenDark = 0x297c37,
		amberDark = 0x9c751b,
		goldDark = 0xa68c32,
	}),

	-- a colour surface: lighter at the top, the colour from TopEnd down, a darker band from BandAt to the
	-- bottom, white chevrons over it, a darker inner ring, an ink outline and a hard shadow below
	TopLight = 0.3, -- share of white mixed into the top edge
	TopEnd = 0.55, -- where the top light has faded out (share of the height)
	BandAt = 0.9, -- where the darker bottom band starts
	BandDark = 0.2, -- share of black in the bottom band
	Ring = 3, -- inner ring width
	RingDark = 0.26, -- share of black in the inner ring
	Outline = 2, -- the ink outline round everything
	DropY = 4, -- the hard shadow's offset down
	DropTransparency = 0.6, -- the shadow is ink at 40 %
	Chevron = 0.87, -- chevron pattern transparency on colour (13 % white)
	ChevronCard = 0.94, -- on slate cards (6 % white)
	ChevronTile = table.freeze({ 32, 28 }), -- the pattern's tile size
	SelectRing = 3, -- the white ring round a picked tile, tab or day (then a 2 px ink line)

	-- corners
	CornerTile = 14,
	CornerButton = 16,
	CornerSmall = 12,
	CornerCard = 16,
	CornerWell = 12,

	-- text: Fredoka (Bold, SemiBold for body text), white with an ink stroke
	TextStroke = 5, -- titles and big numbers
	TextStrokeSmall = 4, -- 18-22 px text
	TextMin = 18, -- nothing smaller at the 720 base, except tags and badges
	TagText = 15, -- small tags ("Driving", "NEW HERE?")
	BadgeText = 16, -- red count and "-25%" badges
	TagPad = 10,
	BadgePad = 6,
	BadgeInset = 3, -- a badge's centre sits this far inside its owner's top right corner
	CloseInset = 6, -- the X's centre sits this far inside the card's top right corner
	TitleAt = table.freeze({ 16, -34 }), -- a card title's top left, from the card's top left
	TitleWidth = 600,
	TitleGap = 8, -- between a title's icon and its text
	ButtonText = 20,
	QuietWidth = 200,
	Icon = 52, -- an icon's default size

	-- the card behind a slate card (offset right, down)
	BackCard = table.freeze({ 6, 8 }),

	-- shared pieces (round 11 build numbers)
	Sheet = table.freeze({ 880, 460 }), -- a menu sheet
	SheetPad = table.freeze({ 44, 28, 28 }), -- top, sides, bottom
	SheetGap = 16,
	TitleIcon = 64, -- the icon at the start of a title across the card's top edge
	TitleSize = 36,
	CloseSize = 48, -- the red X on the card's corner
	Tab = table.freeze({ 176, 56 }), -- side tabs
	TabGap = 12,
	TabText = 20,
	TabIcon = 40,
	WellPad = 16,
	WellFade = 36, -- the fade at a scrolling well's bottom
	ScrollBar = 6,
	CardGap = 16,
	Row = 72, -- goals and settings rows
	RowIcon = 52,
	SmallButton = 40, -- small buttons on cards and rows
	QuietButton = 48, -- the grey "No thanks"
	MainButton = table.freeze({ 320, 64 }), -- a pop-up's green button
	MainText = 28,
	Pop = 640, -- a pop-up card's width
	PopPad = table.freeze({ 48, 28, 28 }),
	PopGap = 18,
	Toggle = table.freeze({ 96, 44 }),
	ToggleKnob = 34,
	Swatch = 52,
	Bar = 20, -- progress bars
	Badge = 26,
	Tag = 26,
	Toast = 56,

	-- motion
	OpenFrom = 0.8, -- a pop-up opens from this scale
	OpenTime = 0.25,
	Hover = 1.06,
	Press = 0.94,
})
