--!strict
-- The pop-ups as kit trees (Ui/Kit), with the numbers of the design boards: a 642-wide sky panel with a header
-- band (icon and title in the middle, the red X when it can be closed), the content, one big key and a quiet
-- grey key under it. Each function takes plain content and returns the panel at 0, 0; client modules build it
-- with Style.modal and tests/uilayout checks it.

local Kit = if typeof(script) == "Instance" then require(script.Parent.Kit) else require("./Kit")

local PopSpec = {}

type Node = Kit.Node

PopSpec.Width = 642
local W = PopSpec.Width

-- a pop-up: header (60) with its title centred; o.x = false leaves the X out; o.chip sits in the header's left;
-- o.wide: the title is a centred line across the header (no icon), so its words can change
function PopSpec.pop(
	title: string,
	icon: string?,
	h: number,
	kids: { Node },
	o: { x: boolean?, chip: Node?, name: string?, wide: boolean? }?
): Node
	local wide = o ~= nil and o.wide == true
	local room = W - 2 * 69 - (if icon and not wide then 48 else 0)
	local size = 12
	for _, try in { 24, 18 } do
		if Kit.len(title) * try <= room then
			size = try
			break
		end
	end
	local all: { Node } = {}
	local ty = Kit.snap((60 - size) / 2)
	if wide then
		table.insert(
			all,
			Kit.text(69, ty, W - 2 * 69, size, title, { name = "Title", raw = true, al = "c" })
		)
	else
		local tw = Kit.len(title) * size
		local gx = Kit.snap((W - (tw + (if icon then 48 else 0))) / 2)
		if icon then
			table.insert(all, Kit.icon(icon, gx, 12, 3, "w"))
		end
		table.insert(
			all,
			Kit.text(
				gx + (if icon then 48 else 0),
				ty,
				tw,
				size,
				title,
				{ name = "Title", raw = true }
			)
		)
	end
	if not (o and o.x == false) then
		table.insert(all, Kit.keyIcon(W - 57, 9, 42, "r", "x", { sc = 2, name = "Close" }))
	end
	if o and o.chip then
		table.insert(all, o.chip)
	end
	for _, k in kids do
		table.insert(all, k)
	end
	return Kit.panel(0, 0, W, h, all, { hd = 60, name = (o and o.name) or "Pop" })
end

-- the size for a wide title's words (client: Style.setText keeps the node's size, so it is picked at build)
function PopSpec.titleSize(title: string): number
	for _, try in { 24, 18 } do
		if Kit.len(title) * try <= W - 2 * 69 then
			return try
		end
	end
	return 12
end

-- the big key (384 x 60) and the quiet key under it (240 x 42)
function PopSpec.main(y: number, text: string, size: number?, style: string?): Node
	return Kit.key(129, y, 384, 60, style or "g", text, { s = size or 24, name = "Main" })
end

function PopSpec.quiet(y: number, text: string): Node
	return Kit.key(201, y, 240, 42, "gy", text, { s = 12, name = "Quiet" })
end

-- a centred line across the pop-up; lines: how many it may take
function PopSpec.line(y: number, text: string, size: number, o: { [string]: any }?): Node
	local opts: { [string]: any } = { al = "c", raw = true }
	for k, v in o or {} do
		opts[k] = v
	end
	return Kit.text(21, y, W - 42, size, text, opts)
end

---------------------------------------------------------------------------------------------------------------
-- Starter Pack: what's in it as three tiles, what it's worth, the deal's clock, the price

export type StarterItem = { icon: string, color: string?, label: string, value: string }
export type Starter = {
	title: string,
	note: string,
	items: { StarterItem },
	worth: string,
	timer: string?, -- "DEAL ENDS IN 47:12" while the deal runs
	was: string?, -- the full price, struck through
	off: string?, -- "-50%"
	price: string,
	priceSize: number,
	no: string,
}

function PopSpec.starter(m: Starter): Node
	local kids: { Node } = { PopSpec.line(78, m.note, 12, { name = "Note" }) }
	for i, it in m.items do
		table.insert(
			kids,
			Kit.tile(39 + (i - 1) * 192, 102, 180, 126, "p", {
				if it.color then Kit.carPic(66, 9, 4, it.color) else Kit.icon(it.icon, 66, 9, 4),
				Kit.text(
					6,
					63,
					168,
					12,
					it.label,
					{ c = "ink", ol = false, al = "c", lines = 2, vc = true, raw = true }
				),
				Kit.text(6, 96, 168, 12, it.value, { c = "ink", ol = false, al = "c", raw = true }),
			})
		)
	end
	table.insert(kids, PopSpec.line(246, m.worth, 18, { c = "y", name = "Worth" }))
	table.insert(kids, PopSpec.line(273, m.timer or "", 12, { c = "p", name = "Timer" }))
	table.insert(
		kids,
		Kit.text(90, 315, 126, 18, m.was or "", { c = "p", al = "r", strike = true, name = "Was" })
	)
	table.insert(kids, Kit.key(237, 294, 258, 60, "g", m.price, { s = m.priceSize, name = "Main" }))
	table.insert(kids, PopSpec.quiet(372, m.no))
	return PopSpec.pop(m.title, "gift", 432, kids, {
		chip = Kit.chip(18, 18, m.off or "-00%", "r", { w = 66, name = "Off" }),
		name = "StarterCard",
	})
end

---------------------------------------------------------------------------------------------------------------
-- can't afford a car: what it costs against what you have, and the cash pack that covers the gap

export type CantAfford = {
	title: string, -- "NEED $1,920 MORE"
	line: string,
	pack: string,
	gives: string,
	key: string,
	no: string,
}

function PopSpec.cantAfford(m: CantAfford): Node
	return PopSpec.pop(m.title, "coin", 285, {
		PopSpec.line(72, m.line, 12, { lines = 2, vc = true, name = "Line" }),
		Kit.tile(18, 111, 606, 96, "p", {
			Kit.icon("cash", 15, 18, 4),
			Kit.text(81, 21, 291, 18, m.pack, { c = "ink", ol = false, name = "Pack", raw = true }),
			Kit.text(
				81,
				48,
				291,
				12,
				m.gives,
				{ c = "ink", ol = false, name = "Gives", raw = true }
			),
			Kit.key(381, 18, 210, 54, "g", m.key, { s = 12, name = "Main" }),
		}),
		PopSpec.quiet(225, m.no),
	}, { name = "UpsellCard" })
end

---------------------------------------------------------------------------------------------------------------
-- the tutorial offer: what you do in the game as three tiles, the finish bonus, START and NO THANKS

export type Tutorial = {
	title: string,
	tiles: { { icon: string, label: string } },
	line: string,
	bonus: string,
	start: string,
	startSize: number,
	no: string,
}

local INK_TEXT = { c = "ink", ol = false, al = "c", raw = true }
local function inkText(
	x: number,
	y: number,
	w: number,
	size: number,
	text: string,
	o: { [string]: any }?
): Node
	local opts: { [string]: any } = table.clone(INK_TEXT)
	for k, v in o or {} do
		opts[k] = v
	end
	return Kit.text(x, y, w, size, text, opts)
end

function PopSpec.tutorial(m: Tutorial): Node
	local kids: { Node } = {}
	for i, t in m.tiles do
		table.insert(
			kids,
			Kit.tile(39 + (i - 1) * 192, 78, 180, 90, "p", {
				Kit.icon(t.icon, 72, 9, 3, "ink"),
				inkText(6, 51, 168, 12, t.label, { lines = 2, vc = true }),
			})
		)
	end
	table.insert(kids, PopSpec.line(186, m.line, 12))
	table.insert(kids, PopSpec.line(210, m.bonus, 18, { c = "y" }))
	table.insert(kids, PopSpec.main(246, m.start, m.startSize))
	table.insert(kids, PopSpec.quiet(318, m.no))
	return PopSpec.pop(m.title, "car", 378, kids, { name = "OfferCard" })
end

---------------------------------------------------------------------------------------------------------------
-- daily streak: the week as six day tiles and the tall big-prize tile, and COLLECT

export type StreakDay = { name: string, pay: string, icon: string, style: string }
export type Streak = {
	title: string,
	sub: string,
	days: { StreakDay }, -- seven: six days and the big prize
	prize: string, -- "BIG PRIZE"
	collect: string,
	collectSize: number,
}

-- where day i's tile sits: x, y, w, h
function PopSpec.streakTile(i: number): (number, number, number, number)
	if i == 7 then
		return 435, 108, 168, 204
	end
	return 39 + ((i - 1) % 3) * 132, 108 + ((i - 1) // 3) * 108, 120, 96
end

function PopSpec.streak(m: Streak): Node
	local kids: { Node } = { PopSpec.line(72, m.sub, 12, { lines = 2, vc = true, name = "Sub" }) }
	for i, d in m.days do
		local x, y, w, h = PopSpec.streakTile(i)
		local tint = if d.icon == "check" then "ink" else nil
		local inner: { Node }
		if i == 7 then
			inner = {
				inkText(0, 12, w, 12, d.name, { name = "DayName" .. i }),
				Kit.icon(d.icon, 36, 42, 8, tint, { name = "DayIcon" .. i }),
				inkText(0, 150, w, 18, d.pay, { name = "DayPay" .. i }),
				inkText(0, 174, w, 12, m.prize),
			}
		else
			inner = {
				inkText(0, 9, w, 12, d.name, { name = "DayName" .. i }),
				Kit.icon(d.icon, 42, 27, 3, tint, { name = "DayIcon" .. i }),
				inkText(0, 69, w, 12, d.pay, { name = "DayPay" .. i }),
			}
		end
		table.insert(kids, Kit.tile(x, y, w, h, d.style, inner, { name = "Day" .. i }))
		-- white brackets round today (the client shows one)
		table.insert(
			kids,
			Kit.brackets(x - 6, y - 6, w + 12, h + 12, "#ffffff", { name = "Ring" .. i })
		)
	end
	table.insert(kids, PopSpec.main(330, m.collect, m.collectSize))
	return PopSpec.pop(m.title, "gift", 408, kids, { name = "StreakCard" })
end

---------------------------------------------------------------------------------------------------------------
-- daily challenges: today's goals as rows, each with the chest it gives

export type Nudge = { title: string, sub: string, rows: { string }, go: string, later: string }

function PopSpec.nudge(m: Nudge): Node
	local kids: { Node } = { PopSpec.line(72, m.sub, 12, { lines = 2, vc = true, name = "Sub" }) }
	for i, row in m.rows do
		table.insert(
			kids,
			Kit.tile(18, 111 + (i - 1) * 63, 606, 54, "p", {
				Kit.icon("flag", 12, 15, 2, "ink"),
				Kit.text(48, 12, 492, 12, row, {
					c = "ink",
					ol = false,
					lines = 2,
					vc = true,
					raw = true,
					name = "Row" .. i,
				}),
				Kit.icon("chest", 555, 9, 3),
			}, { name = "RowTile" .. i })
		)
	end
	table.insert(kids, PopSpec.main(315, m.go))
	table.insert(kids, PopSpec.quiet(387, m.later))
	return PopSpec.pop(m.title, "flag", 447, kids, { name = "NudgeCard" })
end

---------------------------------------------------------------------------------------------------------------
-- a chest being opened: a stage for the chest and then its prize (the client draws both), the prize's name, a
-- line about it and NICE!

export type Chest = { title: string, big: string, small: string, nice: string }

PopSpec.ChestStage = 168

function PopSpec.chest(m: Chest): Node
	return PopSpec.pop(m.title, nil, 414, {
		Kit.slot(237, 78, 168, 168, "Stage"),
		Kit.icon("cstar", 393, 66, 2, nil, { name = "Star1", lap = true, out = true }),
		Kit.icon("cstar", 219, 222, 2, nil, { name = "Star2", lap = true, out = true }),
		PopSpec.line(264, m.big, 18, { name = "Big" }),
		Kit.text(81, 291, 480, 12, m.small, { al = "c", lines = 2, raw = true, name = "Small" }),
		PopSpec.main(336, m.nice),
	}, { x = false, wide = true, name = "ChestCard" })
end

---------------------------------------------------------------------------------------------------------------
-- the free trial is over: the car, what it does, your cash toward it, the pass

export type TrialOver = {
	title: string,
	color: string,
	text: string,
	value: number,
	label: string,
	pass: string,
	passSize: number,
	no: string,
}

function PopSpec.trialOver(m: TrialOver): Node
	return PopSpec.pop(m.title, "clock", 438, {
		Kit.tile(201, 78, 240, 120, "p", { Kit.carPic(72, 6, 8, m.color) }),
		Kit.text(
			39,
			210,
			564,
			12,
			m.text,
			{ al = "c", lines = 3, vc = true, raw = true, name = "Text" }
		),
		Kit.bar(39, 264, 564, 27, m.value, "", m.label, { name = "Bar" }),
		PopSpec.main(306, m.pass, m.passSize),
		PopSpec.quiet(378, m.no),
	}, { name = "TrialOver" })
end

---------------------------------------------------------------------------------------------------------------
-- an event's end card: your place (or what happened), the top 3 when it was a contest, what you earned line by
-- line and in all, when the next one starts, NICE!

export type EndRow = { left: string, right: string }
export type EventEnd = {
	title: string, -- "FLING FEST RESULTS"
	headline: string, -- "YOU CAME 2ND OF 5!"
	top: { EndRow }, -- the top 3 ("1ST  NAME", "140 STUDS"); empty when not a contest
	lines: { EndRow }, -- what you earned ("TRUCK HITS x3", "+$1,350"), at most EndLines
	total: string, -- "+$3,250"
	totalLabel: string, -- "TOTAL"
	next: string, -- "NEXT: BOSS TRUCK IN 2:31"
	nice: string,
}

PopSpec.EndLines = 5

local function rows(y: number, list: { EndRow }, name: string, c: string?): (Node, number)
	local kids: { Node } = {}
	for i, r in list do
		local ry = 9 + (i - 1) * 24
		table.insert(
			kids,
			Kit.text(15, ry, 318, 12, r.left, { raw = true, name = name .. "L" .. i })
		)
		table.insert(
			kids,
			Kit.text(
				W - 78 - 15 - 210,
				ry,
				210,
				12,
				r.right,
				{ al = "r", c = c or "y", raw = true, name = name .. "R" .. i }
			)
		)
	end
	local h = 9 + #list * 24 + 3
	return Kit.well(39, y, W - 78, h, kids, { name = name }), h
end

function PopSpec.eventEnd(m: EventEnd): Node
	local kids: { Node } = { PopSpec.line(78, m.headline, 18, { c = "y", name = "Headline" }) }
	local y = 111
	if #m.top > 0 then
		local well, h = rows(y, m.top, "Top", "w")
		table.insert(kids, well)
		y += h + 12
	end
	local list = {}
	for i = 1, math.min(#m.lines, PopSpec.EndLines) do
		list[i] = m.lines[i]
	end
	if #list > 0 then
		local well, h = rows(y, list, "Pay")
		table.insert(kids, well)
		y += h + 9
	end
	table.insert(kids, Kit.text(39, y, 240, 18, m.totalLabel, { raw = true, name = "TotalLabel" }))
	table.insert(
		kids,
		Kit.text(
			W - 39 - 300,
			y,
			300,
			18,
			m.total,
			{ al = "r", c = "y", raw = true, name = "Total" }
		)
	)
	y += 33
	table.insert(kids, PopSpec.line(y, m.next, 12, { c = "p", name = "Next" }))
	y += 27
	table.insert(kids, PopSpec.main(y, m.nice))
	return PopSpec.pop(m.title, nil, y + 81, kids, { x = false, wide = true, name = "EventEnd" })
end

---------------------------------------------------------------------------------------------------------------
-- a new car's moment (no panel): NEW RIDE!, whose it is, the car turning (the client draws it in the Car
-- slot), what tomorrow pays on the first day, and a key

export type NewRide = { title: string, sub: string, note: string?, key: string }

PopSpec.NewRideW = 804

function PopSpec.newRide(m: NewRide): Node
	local kids: { Node } = {
		Kit.text(0, 0, 804, 48, m.title, { c = "o", al = "c", raw = true, name = "Title" }),
		Kit.text(
			0,
			66,
			804,
			18,
			m.sub,
			{ al = "c", lines = 2, vc = true, raw = true, name = "Sub" }
		),
		Kit.slot(192, 108, 420, 216, "Car"),
	}
	if m.note then
		table.insert(
			kids,
			Kit.text(0, 345, 804, 12, m.note, { c = "y", al = "c", raw = true, name = "Note" })
		)
	end
	table.insert(kids, Kit.key(252, 372, 300, 60, "g", m.key, { s = 24, name = "Main" }))
	return Kit.group(0, 0, 804, 438, kids, { name = "NewRide" })
end

---------------------------------------------------------------------------------------------------------------
-- the tutorial's own boxes

-- the first goal is done: the reward's key and the bar that runs down to the automatic claim
export type Claim = { title: string, sub: string, key: string, keySize: number }

function PopSpec.claim(m: Claim): Node
	return PopSpec.pop(m.title, "check", 222, {
		PopSpec.line(72, m.sub, 12, { lines = 2, vc = true, name = "Sub" }),
		PopSpec.main(108, m.key, m.keySize),
		Kit.bar(129, 180, 384, 18, 100, "y", nil, { name = "Bar" }),
	}, { x = false, name = "FirstGoalClaim" })
end

-- the garage tour's box, over a bottom corner of the garage sheet (the one away from what it talks about): the
-- step as a chip, a title on up to two lines, six lines, the next car's money bar on the last page, and
-- NEXT / DONE (the guide's arrow sits left of the key, where the bar is when it shows)
export type Tour = { step: string, title: string, text: string, next: string }

PopSpec.TourW, PopSpec.TourH = 300, 240
PopSpec.TourGap = 18 -- from the sheet's edges

function PopSpec.tour(m: Tour): Node
	return Kit.panel(0, 0, 300, 240, {
		Kit.chip(18, 15, m.step, "y", { w = 162, name = "Step" }),
		Kit.text(
			18,
			48,
			264,
			12,
			m.title,
			{ c = "y", lines = 2, vc = true, raw = true, name = "Title" }
		),
		Kit.text(18, 84, 264, 12, m.text, { lines = 6, raw = true, name = "Text" }),
		Kit.bar(18, 192, 120, 18, 0, "g", nil, { name = "Bar" }),
		Kit.key(150, 180, 132, 42, "g", m.next, { s = 12, name = "TourNext" }),
	}, { name = "TourBox" })
end

-- a tip: a strip above the speed (where the stuck hint goes) with a TIP chip and up to three lines; narrower
-- on touch screens, between the thumbstick and the touch keys
export type Tip = { tag: string, text: string }

PopSpec.TipY = -246 -- its top, from the screen's bottom

function PopSpec.tip(m: Tip, touch: boolean): Node
	local w = if touch then 492 else 600
	local chipW = Kit.len(m.tag) * 12 + 18
	return Kit.panel(0, 0, w, 72, {
		Kit.chip(12, 24, m.tag, "y", { w = chipW }),
		Kit.text(
			24 + chipW,
			12,
			w - 36 - chipW,
			12,
			m.text,
			{ lines = 3, vc = true, raw = true, name = "Text" }
		),
	}, { name = "Tip" })
end

-- a cheer: big orange words and a line on an ink strip under them; narrower on touch screens, where the right
-- column and the touch keys leave the middle 492 px
export type Cheer = { title: string, sub: string, size: number }

function PopSpec.cheerWidth(touch: boolean): number
	return if touch then 492 else 804
end

function PopSpec.cheer(m: Cheer, touch: boolean): Node
	local w = PopSpec.cheerWidth(touch)
	local subLines = if Kit.len(m.sub) * 12 > w - 24 then 2 else 1
	local subW = if subLines == 2 then w else Kit.snap(Kit.len(m.sub) * 12 + 2) + 24
	local subH = 24 + Kit.snap(Kit.textHeight(12, subLines))
	local kids: { Node } = {
		Kit.text(0, 0, w, m.size, m.title, { c = "o", al = "c", raw = true, name = "Title" }),
	}
	if m.sub ~= "" then
		table.insert(
			kids,
			Kit.box(Kit.snap((w - subW) / 2), m.size + 18, subW, subH, "ink", {
				name = "Strip",
				children = {
					Kit.text(12, 12, subW - 24, 12, m.sub, {
						al = "c",
						lines = subLines,
						ol = false,
						raw = true,
						name = "Sub",
					}),
				},
			})
		)
	end
	return Kit.group(0, 0, w, m.size + 18 + subH, kids, { name = "Cheer" })
end

return PopSpec
