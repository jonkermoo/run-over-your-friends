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

-- a pop-up: header (60) with its title centred; o.x = false leaves the X out; o.chip sits in the header's left
function PopSpec.pop(
	title: string,
	icon: string?,
	h: number,
	kids: { Node },
	o: { x: boolean?, chip: Node?, name: string? }?
): Node
	local size = if Kit.len(title) * 24 <= W - 2 * 69 - (if icon then 48 else 0) then 24 else 18
	local tw = Kit.len(title) * size
	local gx = Kit.snap((W - (tw + (if icon then 48 else 0))) / 2)
	local all: { Node } = {}
	if icon then
		table.insert(all, Kit.icon(icon, gx, 12, 3, "w"))
	end
	table.insert(
		all,
		Kit.text(gx + (if icon then 48 else 0), if size == 24 then 18 else 21, tw, size, title, {
			name = "Title",
			raw = true,
		})
	)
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

return PopSpec
