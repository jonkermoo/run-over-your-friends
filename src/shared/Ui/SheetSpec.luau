--!strict
-- The menu sheets as kit trees (Ui/Kit), with the numbers of the design boards: a sky panel with a header band
-- (icon, title, a soft line beside it, the red X), then wells and tiles. Each function takes plain content and
-- returns the sheet's panel at 0, 0; client modules build it with Style.modal and tests/uilayout checks it.

local Kit = if typeof(script) == "Instance" then require(script.Parent.Kit) else require("./Kit")

local SheetSpec = {}

type Node = Kit.Node

SheetSpec.Width = 921
SheetSpec.Height = 501
SheetSpec.Header = 66

-- a sheet: its header and the pieces under it. sub: the soft line after the title
function SheetSpec.sheet(
	title: string,
	icon: string,
	kids: { Node },
	o: { w: number?, h: number?, sub: string?, name: string? }?
): Node
	local w = (o and o.w) or SheetSpec.Width
	local h = (o and o.h) or SheetSpec.Height
	local titleW = Kit.len(title) * 24
	local all: { Node } = {
		Kit.icon(icon, 18, 15, 3, "w"),
		Kit.text(66, 21, titleW, 24, title, { name = "Title", raw = true }),
		Kit.keyIcon(w - 66, 9, 48, "r", "x", { sc = 2, name = "Close" }),
	}
	local subX = 66 + titleW + 18
	table.insert(
		all,
		Kit.text(subX, 27, math.max(w - 66 - 18 - subX, 12), 12, (o and o.sub) or "", {
			c = "p",
			name = "Sub",
			raw = true,
		})
	)
	for _, k in kids do
		table.insert(all, k)
	end
	return Kit.panel(0, 0, w, h, all, { hd = SheetSpec.Header, name = (o and o.name) or "Sheet" })
end

---------------------------------------------------------------------------------------------------------------
-- garage: the picked car on the left (picture, name, stats, its keys), every car as a tile in a scrolling well

export type GarageCar = {
	id: string,
	name: string,
	color: string,
	kind: string, -- tile colour: "own", "p" (can buy), "o" (the one to save for) or "gy" (out of reach)
	line: string, -- DRIVING, OWNED or the price
	locked: boolean?,
	sale: string?, -- "-25%"
}

SheetSpec.GarageColumns = 4
SheetSpec.StatSegments = 10

-- a car's tile in the grid, named by its id
local function carTile(c: GarageCar, x: number, y: number): { Node }
	local out = {
		Kit.tile(x, y, 126, 117, c.kind, {
			Kit.carPic(39, 3, 4, c.color),
			Kit.text(
				6,
				54,
				114,
				12,
				c.name,
				{ c = "ink", ol = false, al = "c", lines = 2, vc = true, raw = true }
			),
			Kit.text(6, 87, 114, 12, c.line, {
				c = if c.locked then "dim" else "ink",
				ol = false,
				al = "c",
				name = c.id .. "Line",
				raw = true,
			}),
			Kit.icon("lock", 96, 6, 2, "#3a4050", { lap = true, name = c.id .. "Lock" }),
		}, { name = c.id, button = true }),
	}
	table.insert(
		out,
		Kit.chip(
			x + 60,
			y - 6,
			c.sale or "-00%",
			"r",
			{ w = 66, lap = true, name = c.id .. "Sale" }
		)
	)
	return out
end

-- where car i's tile sits in the grid well (i from 1)
function SheetSpec.garageSlot(i: number): (number, number)
	local k = i - 1
	return 9 + (k % SheetSpec.GarageColumns) * 138, 12 + (k // SheetSpec.GarageColumns) * 129
end

-- The left well both garage pages share: a chip, the picture's slot, the name, the blurb, then `extra` and the
-- keys at the bottom.
local function carWell(name: string, blurb: string, extra: { Node }): Node
	local kids: { Node } = {
		Kit.slot(15, 30, 270, 132, "Picture"),
		Kit.chip(15, 15, "NEXT UP", "o", { w = 126, name = "Chip" }),
		Kit.text(15, 168, 270, 18, name, { name = "CarName", raw = true }),
		Kit.text(15, 195, 270, 12, blurb, { c = "p", lines = 3, name = "Blurb", raw = true }),
	}
	for _, n in extra do
		table.insert(kids, n)
	end
	return Kit.well(18, 84, 300, 399, kids, { name = "CarWell" })
end

export type Garage = {
	count: string, -- "5 OF 13 CARS"
	cars: { GarageCar },
	name: string,
	blurb: string,
	stats: { { label: string, on: number } }, -- three rows
	note: string, -- "YOU HAVE $4,080"
}

function SheetSpec.garage(m: Garage): Node
	local extra: { Node } = {}
	for i, st in m.stats do
		local y = 246 + (i - 1) * 21
		table.insert(extra, Kit.text(15, y + 2, 90, 12, st.label, { c = "p", raw = true }))
		table.insert(
			extra,
			Kit.seg(111, y, 174, 15, SheetSpec.StatSegments, st.on, "y", { name = "Stat" .. i })
		)
	end
	table.insert(extra, Kit.text(15, 309, 270, 12, m.note, { c = "y", name = "Note", raw = true }))
	-- the keys: one wide key, or DRIVE beside TUNE, or two stacked keys (a pass car's trial and its pass)
	table.insert(
		extra,
		Kit.key(15, 330, 270, 54, "g", "BUY $200,000", { s = 18, name = "KeyWide" })
	)
	table.insert(
		extra,
		Kit.key(15, 330, 174, 54, "g", "DRIVING", { s = 18, name = "KeyDrive", lap = true })
	)
	table.insert(
		extra,
		Kit.key(198, 330, 87, 54, "b", "TUNE", { s = 12, name = "KeyTune", lap = true })
	)
	table.insert(
		extra,
		Kit.key(15, 330, 270, 27, "o", "FREE TRIAL", { s = 12, name = "KeyTop", lap = true })
	)
	table.insert(
		extra,
		Kit.key(15, 357, 270, 27, "g", "GET PASS", { s = 12, name = "KeyBottom", lap = true })
	)

	local grid: { Node } = {}
	local bottom = 0
	for i, c in m.cars do
		local x, y = SheetSpec.garageSlot(i)
		for _, n in carTile(c, x, y) do
			table.insert(grid, n)
		end
		bottom = y + 117
	end
	table.insert(grid, Kit.brackets(3, 6, 138, 129, "o", { name = "Pick" }))
	return SheetSpec.sheet("GARAGE", "car", {
		carWell(m.name, m.blurb, extra),
		-- the last row scrolls clear of the fade at the well's bottom
		Kit.well(336, 84, 567, 399, grid, { canvas = bottom + 12 + 24, name = "Rows" }),
		Kit.fade(339, 456, 555, 24),
	}, { sub = m.count, name = "GarageCard" })
end

---------------------------------------------------------------------------------------------------------------
-- a car's page: the same left well with < > through the cars you own, and four tabs over one well

export type Upgrade = {
	level: string, -- the mastery level that opens it
	name: string,
	text: string,
	state: string, -- "fitted", "stored", "buy", "poor" (can't pay yet) or "lock"
	key: string, -- the key's words
}
export type Swatch = { id: string, color: string, locked: boolean }
export type Decal = { id: string, name: string, need: string? }
export type CarPage = {
	name: string,
	sub: string, -- "MASTERY 3"
	blurb: string,
	nav: string, -- "1 OF 5 OWNED"
	tabs: { string }, -- the four tab names
	tab: number,
	-- STATS
	stats: { { label: string, on: number } }?,
	lines: { { text: string, c: string } }?,
	-- UPGRADES
	mastery: string?, -- "MASTERY 3: 820 / 1,200"
	masteryValue: number?,
	upgrades: { Upgrade }?,
	-- PAINT
	paintNote: string?,
	swatches: { Swatch }?,
	paintLine: string?,
	paintKey: string?,
	-- DECALS
	decals: { Decal }?,
}

SheetSpec.PaintColumns = 8

function SheetSpec.paintSlot(i: number): (number, number)
	local k = i - 1
	return 9 + (k % SheetSpec.PaintColumns) * 69, 45 + (k // SheetSpec.PaintColumns) * 69
end

function SheetSpec.decalSlot(i: number): (number, number)
	local k = i - 1
	return 9 + (k % 3) * 186, 9 + (k // 3) * 162
end

function SheetSpec.carPage(m: CarPage): Node
	local left = carWell(m.name, m.blurb, {
		Kit.keyIcon(15, 249, 48, "b", "left", { sc = 2, name = "Prev" }),
		Kit.text(66, 267, 168, 12, m.nav, { al = "c", c = "p", name = "Nav", raw = true }),
		Kit.keyIcon(237, 249, 48, "b", "left", { sc = 2, flip = true, name = "Next" }),
		Kit.key(15, 330, 270, 54, "g", "DRIVING", { s = 18, name = "Action" }),
	})
	local kids: { Node } = { left }
	for i, t in m.tabs do
		table.insert(
			kids,
			Kit.key(336 + (i - 1) * 144, 84, 135, 48, if i == m.tab then "w" else "b", t, {
				s = 12,
				flat = i == m.tab,
				name = "Tab" .. i,
			})
		)
	end
	local page: { Node } = {}
	if m.stats then
		for i, st in m.stats do
			local y = 21 + (i - 1) * 30
			table.insert(page, Kit.text(15, y + 2, 120, 12, st.label, { c = "p", raw = true }))
			table.insert(page, Kit.seg(141, y, 411, 15, 20, st.on, "y", { name = "Stat" .. i }))
		end
		for i, l in m.lines or {} do
			table.insert(
				page,
				Kit.text(
					15,
					150 + (i - 1) * 39,
					537,
					12,
					l.text,
					{ c = l.c, lines = 2, raw = true }
				)
			)
		end
	elseif m.upgrades then
		table.insert(
			page,
			Kit.text(15, 18, 537, 12, m.mastery or "", { name = "Mastery", raw = true })
		)
		table.insert(
			page,
			Kit.bar(15, 39, 537, 21, m.masteryValue or 0, "y", nil, { name = "MasteryBar" })
		)
		for i, u in m.upgrades do
			local lock = u.state == "lock"
			local tile: { Node } = {
				Kit.key(
					12,
					12,
					48,
					48,
					if lock then "gy" else "y",
					u.level,
					{ s = 18, flat = true, still = true }
				),
				Kit.text(72, 15, 300, 12, u.name, { c = "ink", ol = false, raw = true }),
				Kit.text(72, 33, 300, 12, u.text, {
					c = if lock then "dim" else "ink",
					ol = false,
					lines = 2,
					raw = true,
				}),
			}
			if lock then
				table.insert(tile, Kit.icon("lock", 447, 15, 3, "#3a4050"))
			else
				local style = if u.state == "fitted"
					then "g"
					elseif u.state == "buy" then "o"
					else "gy"
				table.insert(
					tile,
					Kit.key(
						387,
						12,
						150,
						45,
						style,
						u.key,
						{ s = 12, flat = u.state == "fitted", name = "Up" .. i }
					)
				)
			end
			table.insert(
				page,
				Kit.tile(
					9,
					72 + (i - 1) * 81,
					549,
					72,
					if u.state == "fitted" then "own" elseif lock then "gy" else "p",
					tile
				)
			)
		end
	elseif m.swatches then
		table.insert(page, Kit.text(15, 18, 537, 12, m.paintNote or "", { c = "p", raw = true }))
		for i, sw in m.swatches do
			local x, y = SheetSpec.paintSlot(i)
			local inside: { Node } = {}
			if sw.locked then
				table.insert(inside, Kit.icon("lock", 18, 15, 2, "ink"))
			end
			table.insert(
				page,
				Kit.box(x, y, 60, 60, sw.color, {
					shine = true,
					button = true,
					name = "Paint" .. sw.id,
					children = inside,
				})
			)
		end
		table.insert(page, Kit.brackets(3, 39, 72, 72, "w", { name = "Pick" }))
		table.insert(
			page,
			Kit.text(
				15,
				258,
				537,
				12,
				m.paintLine or "",
				{ al = "c", name = "PaintLine", raw = true }
			)
		)
		table.insert(
			page,
			Kit.key(105, 279, 357, 48, "o", m.paintKey or "", { s = 12, name = "PaintKey" })
		)
	elseif m.decals then
		for i, d in m.decals do
			local x, y = SheetSpec.decalSlot(i)
			table.insert(
				page,
				Kit.tile(x, y, 177, 153, if d.need then "gy" else "p", {
					Kit.slot(9, 9, 159, 84, "Art" .. d.id),
					Kit.text(
						9,
						102,
						159,
						12,
						d.name,
						{ c = "ink", ol = false, al = "c", raw = true }
					),
					Kit.text(
						9,
						120,
						159,
						12,
						d.need or "",
						{ c = "dim", ol = false, al = "c", raw = true }
					),
				}, { name = "Decal" .. d.id, button = true })
			)
		end
		table.insert(page, Kit.brackets(3, 3, 189, 165, "o", { name = "Pick" }))
	end
	table.insert(kids, Kit.well(336, 144, 567, 339, page, { name = "Page" }))
	local sheet = SheetSpec.sheet(m.name, "car", kids, { sub = m.sub, name = "CarCard" })
	-- BACK to the list, left of the X
	table.insert(
		sheet.children :: { Node },
		Kit.keyIcon(SheetSpec.Width - 66 - 57, 9, 48, "b", "left", { sc = 2, name = "Back" })
	)
	return sheet
end

---------------------------------------------------------------------------------------------------------------
-- store: side tabs (DEALS, MONEY, PASSES, FREE) and one well with the open tab's page

export type StoreCard = {
	id: string,
	icon: string,
	color: string?, -- a car picture's colour (the icon is then the car)
	name: string,
	text: string,
	key: string,
	style: string,
	tag: string?,
}
export type StoreRow = {
	id: string,
	icon: string,
	name: string,
	text: string,
	key: string,
	style: string,
}
export type StarterBanner = {
	title: string,
	line: string,
	items: { { icon: string, color: string?, label: string } },
	off: string?, -- "-50% TODAY"
	was: string?,
	price: string,
	priceSize: number,
	timer: string?,
}
export type Store = {
	cash: string,
	tabs: { { label: string, badge: string? } },
	tab: number,
	starter: StarterBanner?,
	cards: { StoreCard }?,
	rows: { StoreRow }?,
}

-- a small picture for a card or tile: a car in its colour, or an icon
local function pic(icon: string, color: string?, x: number, y: number, scale: number): Node
	return if color then Kit.carPic(x, y, scale, color) else Kit.icon(icon, x, y, scale, "#2fb2f2")
end

function SheetSpec.store(m: Store): Node
	local kids: { Node } = {}
	for i, t in m.tabs do
		local y = 84 + (i - 1) * 63
		table.insert(
			kids,
			Kit.key(18, y, 198, 54, if i == m.tab then "w" else "b", t.label, {
				s = 12,
				flat = i == m.tab,
				name = "Tab" .. i,
			})
		)
		if t.badge then
			table.insert(kids, Kit.chip(192, y - 6, t.badge, "r", { w = 30, lap = true }))
		end
	end
	local page: { Node } = {}
	local y = 9
	local st = m.starter
	if st then
		local b: { Node } = {
			Kit.text(15, 15, 390, 18, st.title, { c = "ink", ol = false, raw = true }),
			Kit.text(15, 39, 399, 12, st.line, { c = "ink", ol = false, raw = true }),
		}
		for i, it in st.items do
			table.insert(
				b,
				Kit.tile(15 + (i - 1) * 129, 60, 120, 90, "w2", {
					pic(it.icon, it.color, 42, 6, 3),
					Kit.text(
						3,
						48,
						114,
						12,
						it.label,
						{ c = "ink", ol = false, al = "c", lines = 2, raw = true }
					),
				})
			)
		end
		table.insert(
			b,
			Kit.chip(420, 15, st.off or "-00% TODAY", "r", { w = 144, name = "StarterOff" })
		)
		table.insert(
			b,
			Kit.text(
				420,
				54,
				210,
				18,
				st.was or "",
				{ c = "ink", ol = false, strike = true, name = "StarterWas", raw = true }
			)
		)
		table.insert(
			b,
			Kit.key(420, 78, 210, 54, "g", st.price, { s = st.priceSize, name = "StarterBuy" })
		)
		table.insert(
			b,
			Kit.text(
				420,
				141,
				210,
				12,
				st.timer or "",
				{ c = "ink", ol = false, name = "StarterTimer", raw = true }
			)
		)
		table.insert(page, Kit.tile(9, 9, 651, 168, "o", b, { name = "StarterBanner" }))
		y = 186
	end
	for i, c in m.cards or {} do
		local k = i - 1
		local x, cy = 9 + (k % 3) * 222, y + (k // 3) * 189
		table.insert(
			page,
			Kit.tile(x, cy, 207, 180, "p", {
				pic(c.icon, c.color, 84, 12, 3),
				Kit.text(9, 57, 189, 12, c.name, { c = "ink", ol = false, al = "c", raw = true }),
				Kit.text(
					9,
					75,
					189,
					12,
					c.text,
					{ c = "ink", ol = false, al = "c", lines = 3, vc = true, raw = true }
				),
				Kit.key(9, 123, 189, 45, c.style, c.key, { s = 12, name = "Buy" .. c.id }),
			})
		)
		if c.tag then
			local w = Kit.len(c.tag) * 12 + 18
			table.insert(page, Kit.chip(x + 207 - w - 3, cy - 6, c.tag, "r", { lap = true }))
		end
	end
	for i, r in m.rows or {} do
		local ry = y + (i - 1) * 126
		table.insert(
			page,
			Kit.tile(9, ry, 651, 117, "p", {
				Kit.icon(r.icon, 15, 30, 4, "#2fb2f2"),
				Kit.text(81, 12, 345, 18, r.name, { c = "ink", ol = false, raw = true }),
				Kit.text(81, 36, 345, 12, r.text, { c = "ink", ol = false, lines = 4, raw = true }),
				Kit.key(441, 30, 195, 48, r.style, r.key, { s = 12, name = "Buy" .. r.id }),
			})
		)
	end
	table.insert(kids, Kit.well(234, 84, 669, 399, page, { name = "Page" }))
	return SheetSpec.sheet("STORE", "bag", kids, { sub = m.cash, name = "StoreCard" })
end

---------------------------------------------------------------------------------------------------------------
-- goals: side tabs (CHALLENGES, GIFTS, SERVER, HOURLY, DAILY) and one scrolling well of rows under headings

export type GoalRow = {
	id: string,
	icon: string,
	kind: string, -- tile colour: "p" to do, "o" act now, "own" done
	text: string,
	value: number?, -- a bar under the text (0..100)
	label: string?,
	key: string?, -- a key on the right (OPEN CHEST, CLAIM)
	keyStyle: string?,
	chip: string?, -- or a chip (DONE, a timer)
	chipStyle: string?,
	pin: string?, -- or a pin key: "b" (pin it) or "o" (pinned)
	prize: string?, -- or a prize icon (a chest)
}
export type GoalSection = { head: string, right: string?, rows: { GoalRow } }
export type Goals = {
	sub: string,
	tabs: { { label: string, badge: string? } },
	tab: number,
	sections: { GoalSection },
	note: string?, -- a yellow line under the last row
}

function SheetSpec.goals(m: Goals): Node
	local kids: { Node } = {}
	for i, t in m.tabs do
		local y = 84 + (i - 1) * 63
		table.insert(
			kids,
			Kit.key(18, y, 198, 54, if i == m.tab then "w" else "b", t.label, {
				s = 12,
				flat = i == m.tab,
				name = "Tab" .. i,
			})
		)
		table.insert(
			kids,
			Kit.chip(192, y - 6, t.badge or "0", "r", { w = 30, lap = true, name = "Badge" .. i })
		)
	end
	local page: { Node } = {}
	local y = 18
	for n, sec in m.sections do
		table.insert(page, Kit.text(15, y, 330, 12, sec.head, { raw = true }))
		table.insert(
			page,
			Kit.text(
				348,
				y,
				306,
				12,
				sec.right or "",
				{ c = "p", al = "r", name = "Right" .. n, raw = true }
			)
		)
		y += 24
		for _, r in sec.rows do
			local textW = 360
			local right: Node? = nil
			if r.key then
				right = Kit.key(
					444,
					12,
					195,
					45,
					r.keyStyle or "o",
					r.key,
					{ s = 12, name = "Key" .. r.id }
				)
			elseif r.chip then
				local w = Kit.len(r.chip) * 12 + 18
				right = Kit.chip(
					639 - w,
					21,
					r.chip,
					r.chipStyle or "gy",
					{ w = w, h = 30, name = "Chip" .. r.id }
				)
				textW = math.min(480, 639 - w - 12 - 63)
			elseif r.pin then
				right = Kit.keyIcon(591, 9, 48, r.pin, "pin", { sc = 2, name = "Pin" .. r.id })
				textW = 510
			elseif r.prize then
				right = Kit.icon(r.prize, 600, 15, 3)
				textW = 510
			end
			local bar = r.value ~= nil
			local row: { Node } = {
				Kit.icon(r.icon, 15, 15, 3, if r.kind == "own" then "#2f8a1c" else "ink"),
				Kit.text(63, 9, textW, 12, r.text, {
					c = "ink",
					ol = false,
					lines = if bar then 2 else 3,
					vc = not bar,
					raw = true,
				}),
			}
			if bar then
				table.insert(
					row,
					Kit.bar(63, 42, 240, 21, r.value or 0, "o", r.label, { name = "Bar" .. r.id })
				)
			end
			if right then
				table.insert(row, right)
			end
			table.insert(page, Kit.tile(9, y, 651, 72, r.kind, row, { name = "Row" .. r.id }))
			y += 81
		end
		y += 9
	end
	if m.note then
		table.insert(page, Kit.text(15, y, 636, 12, m.note, { c = "y", lines = 2, raw = true }))
		y += 39
	end
	table.insert(kids, Kit.well(234, 84, 669, 399, page, { canvas = y + 24, name = "Page" }))
	table.insert(kids, Kit.fade(237, 456, 657, 24))
	return SheetSpec.sheet("GOALS", "flag", kids, { sub = m.sub, name = "GoalsCard" })
end

---------------------------------------------------------------------------------------------------------------
-- city map: one well holding the map (drawn by the client into the "Map" slot), with the zoom keys, the key to
-- the marks and, top left, the picked player's panel or the picked teleport area's (its name, a line, TELEPORT)

-- a mark in the key: a pixel icon, or a plain square in `box` colour (a teleport ring)
export type MapMark = { icon: string?, box: string?, label: string }
export type CityMap = {
	sub: string,
	legend: { MapMark },
	me: string,
	teleport: string, -- the TELEPORT key's words (the longest it will show)
}

SheetSpec.MapWindow = { 879, 393 }
SheetSpec.MapKeyPer = 3 -- marks per row of the key once there are more than five

function SheetSpec.cityMap(m: CityMap): Node
	-- the key: one row, or rows of three in columns as wide as their longest word
	local per = if #m.legend > 5 then SheetSpec.MapKeyPer else #m.legend
	local colW: { number } = {}
	for i, it in m.legend do
		local col = (i - 1) % per + 1
		colW[col] = math.max(colW[col] or 0, 30 + Kit.len(it.label) * 12 + 18)
	end
	local key: { Node } = {}
	local rows = math.ceil(#m.legend / per)
	for i, it in m.legend do
		local col, row = (i - 1) % per + 1, (i - 1) // per
		local x = 12
		for c = 1, col - 1 do
			x += colW[c]
		end
		local y = 12 + row * 30
		if it.box then
			table.insert(key, Kit.box(x + 3, y + 3, 18, 18, it.box))
		else
			table.insert(key, Kit.icon(it.icon or "pinw", x, y, 2, "w"))
		end
		table.insert(
			key,
			Kit.text(x + 30, y + 6, Kit.len(it.label) * 12, 12, it.label, { raw = true })
		)
	end
	local keyW = 12 - 6
	for _, w in colW do
		keyW += w
	end
	local keyH = 48 + (rows - 1) * 30
	local well = Kit.well(18, 84, 885, 399, {
		Kit.slot(3, 3, SheetSpec.MapWindow[1], SheetSpec.MapWindow[2], "Map"),
		Kit.keyIcon(819, 12, 48, "b", "plus", { sc = 2, name = "ZoomIn" }),
		Kit.keyIcon(819, 66, 48, "b", "minus", { sc = 2, name = "ZoomOut" }),
		Kit.key(795, 336, 72, 48, "w", m.me, { s = 12, name = "ZoomMe" }),
		Kit.panel(12, 384 - keyH, Kit.snap(keyW + 2), keyH, key, { name = "Key" }),
		Kit.panel(12, 12, 330, 78, {
			Kit.text(15, 15, 300, 18, "", { name = "PickedName", raw = true }),
			Kit.text(15, 45, 300, 12, "", { c = "y", name = "PickedLine", raw = true }),
		}, { name = "Picked" }),
		-- in the picked player's place while a teleport ring is picked
		Kit.panel(12, 12, 330, 135, {
			Kit.text(15, 15, 300, 18, "", { name = "AreaName", raw = true }),
			Kit.text(15, 45, 300, 12, "", { c = "y", name = "AreaLine", raw = true }),
			Kit.key(15, 69, 300, 48, "o", m.teleport, { s = 18, name = "Go" }),
		}, { name = "Area", lap = true }),
	}, { name = "MapWell" })
	return SheetSpec.sheet("CITY MAP", "map", { well }, { sub = m.sub, name = "MapCard" })
end

---------------------------------------------------------------------------------------------------------------
-- settings: three tiles (music, show UI, who can ride)

export type Settings = {
	rows: { { id: string, icon: string, name: string, line: string } }, -- the two switches
	rideTitle: string,
	rideWords: { string },
}

function SheetSpec.settings(m: Settings): Node
	local kids: { Node } = {}
	local y = 78
	for _, r in m.rows do
		local lines = math.clamp(#Kit.wrap(r.line, 33), 1, 2)
		local h = if lines == 2 then 96 else 84
		table.insert(
			kids,
			Kit.tile(18, y, 606, h, "p", {
				Kit.icon(r.icon, 15, Kit.snap((h - 36) / 2 - 3), 3, "ink"),
				Kit.text(66, 18, 396, 18, r.name, { c = "ink", ol = false }),
				Kit.text(66, 45, 396, 12, r.line, { c = "ink", ol = false, lines = lines }),
				Kit.toggle(492, Kit.snap((h - 42) / 2 - 3), true, { name = r.id .. "Toggle" }),
			}, { name = r.id .. "Row" })
		)
		y += h + 12
	end
	local ride: { Node } = {
		Kit.icon("people", 15, 15, 2, "ink"),
		Kit.text(48, 18, 540, 18, m.rideTitle, { c = "ink", ol = false }),
	}
	for i, word in m.rideWords do
		table.insert(
			ride,
			Kit.key(
				15 + (i - 1) * 192,
				51,
				180,
				48,
				"w",
				word,
				{ s = 12, flat = true, name = "Ride" .. i }
			)
		)
	end
	table.insert(kids, Kit.tile(18, y, 606, 120, "p", ride, { name = "RideRow" }))
	return SheetSpec.sheet(
		"SETTINGS",
		"gear",
		kids,
		{ w = 642, h = y + 120 + 18, name = "SettingsCard" }
	)
end

return SheetSpec
