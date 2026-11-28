--!strict
-- The Pixel Arcade kit as plain data: every screen is a tree of nodes (boxes, keys, text, icons) with exact
-- positions and sizes in layout px, built by the functions here. Nothing in this file touches the engine, so the
-- layout test (tests/uilayout, Ui/Check) can build every screen and measure it; client/Style turns the same trees
-- into instances. Positions are relative to the parent node's top left. One art pixel is 3 layout px: every box
-- sits on that grid. Text is Press Start 2P, one size wide per character, so a line needs characters x size px.

local Kit = {}

export type Node = {
	kind: string,
	name: string?,
	x: number,
	y: number,
	w: number,
	h: number,
	children: { Node }?,
	-- what the layout check may ignore
	lap: boolean?, -- may overlap its siblings (marks, badges, shadows)
	out: boolean?, -- may hang out of its container
	clip: boolean?, -- clips its children (scrolling wells, the map)
	box: boolean?, -- a bordered box: text inside must stay off its 3 px border
	block: boolean?, -- takes part in the sibling overlap check
	button: boolean?, -- takes taps: must stay out of the thumbstick's area on touch screens
	-- anchoring for top-level groups: x / y are measured from this share of the screen (0, 0.5 or 1)
	ax: number?,
	ay: number?,
	-- text
	text: string?,
	size: number?,
	color: string?, -- a Palette.Text name, a "#rrggbb" colour, or "tx" (the key's or tile's own text colour)
	outline: boolean?,
	align: string?, -- "l" (default), "c" or "r"
	lines: number?, -- the most lines the box holds (1 = no wrapping)
	vcenter: boolean?, -- centre fewer lines in the box's height
	strike: boolean?, -- a line through the text (an old price)
	blink: boolean?,
	raw: boolean?, -- text that is never translated (a player's name, a number)
	-- boxes
	style: string?, -- a key, tile, bar, chip or marquee colour name
	flat: boolean?, -- a pressed or picked key: no lip
	step: number?, -- corner steps: 1 (3 px) or 2 (6 px)
	deep: boolean?,
	header: number?, -- a panel's header band height
	fill: string?, -- plain boxes: "#rrggbb"
	alpha: number?, -- plain boxes: how see-through (0 solid)
	-- icons
	icon: string?,
	scale: number?, -- icon px per art pixel
	flip: boolean?,
	glass: string?, -- the colour of an icon's cut-out pixels (a car picture's windows)
	-- bars and segments
	value: number?, -- bars: 0..100; segments: how many are lit
	count: number?,
	on: boolean?,
	-- keys with text and an icon before it
	gap: number?,
	-- scroll areas
	canvas: number?, -- the content's height
}

type Opts = { [string]: any }

Kit.ART = 3 -- one art pixel
Kit.LINE = 1.25 -- wrapped lines sit this many sizes apart

local function node(kind: string, x: number, y: number, w: number, h: number, o: Opts?): Node
	local n: Node = { kind = kind, x = x, y = y, w = w, h = h }
	if o then
		for k, v in o do
			(n :: any)[k] = v
		end
	end
	return n
end

-- how many characters a string has (one cell each)
function Kit.len(s: string): number
	return utf8.len(s) or #s
end

-- characters that fit in a box this wide at this size
function Kit.cols(w: number, size: number): number
	return math.floor(w / size + 1e-6)
end

local function chars(s: string): { string }
	local out = {}
	for _, code in utf8.codes(s) do
		table.insert(out, utf8.char(code))
	end
	return out
end

-- Break a string into lines of at most cols characters, at spaces; a word longer than a line is cut. Returns the
-- lines, and whether the text was cut short to fit maxLines (the last line then ends in "..").
function Kit.wrap(s: string, cols: number, maxLines: number?): ({ string }, boolean)
	cols = math.max(cols, 1)
	local lines: { string } = {}
	for _, para in string.split(s, "\n") do
		local line = ""
		local lineLen = 0
		for word in string.gmatch(para, "%S+") do
			local wordLen = Kit.len(word)
			if lineLen > 0 and lineLen + 1 + wordLen <= cols then
				line ..= " " .. word
				lineLen += 1 + wordLen
			else
				if lineLen > 0 then
					table.insert(lines, line)
				end
				local cs = chars(word)
				while #cs > cols do
					table.insert(lines, table.concat(cs, "", 1, cols))
					cs = table.move(cs, cols + 1, #cs, 1, {})
				end
				line = table.concat(cs)
				lineLen = #cs
			end
		end
		table.insert(lines, line)
	end
	local cut = false
	if maxLines and #lines > maxLines then
		cut = true
		local kept = table.move(lines, 1, maxLines, 1, {})
		local last = chars(kept[maxLines])
		while #last > math.max(cols - 2, 0) do
			table.remove(last)
		end
		kept[maxLines] = table.concat(last) .. ".."
		lines = kept
	end
	return lines, cut
end

-- the lines a text node shows, and whether its text had to be cut
function Kit.textLines(n: Node): ({ string }, boolean)
	local size = n.size or 12
	local max = n.lines or 1
	local text = n.text or ""
	if max <= 1 then
		local cols = Kit.cols(n.w, size)
		if Kit.len(text) <= cols then
			return { text }, false
		end
		return Kit.wrap(text, cols, 1)
	end
	return Kit.wrap(text, Kit.cols(n.w, size), max)
end

-- the height of a text box holding this many lines
function Kit.textHeight(size: number, lines: number): number
	return if lines <= 1 then size else math.ceil(size * Kit.LINE * lines)
end

-- Roblox's Press Start 2P: a character is `advance` real px wide per real px of text size, rounded up to half a
-- pixel, and the real size is the TextSize times the UI scale, rounded down. The TextSize for a design size is
-- the biggest whose characters are no wider than the design's (size px each) at this scale.
function Kit.fontSize(size: number, scale: number, advance: number): number
	local budget = size * scale
	local best = 1
	for t = 1, 100 do
		local real = math.floor(t * scale + 1e-6)
		local wide = math.ceil(real * advance * 2 - 1e-6) / 2
		if wide <= budget + 1e-6 then
			best = t
		else
			break
		end
	end
	return best
end

---------------------------------------------------------------------------------------------------------------
-- nodes (the same pieces, names and numbers as the design boards)

-- a transparent holder
function Kit.group(x: number, y: number, w: number, h: number, children: { Node }, o: Opts?): Node
	local n = node("group", x, y, w, h, o)
	n.children = children
	return n
end

-- text: white with an ink outline unless o says otherwise. o: c (colour), ol = false (no outline), al ("c"/"r"),
-- lines, vc (centre vertically), name, strike, blink
function Kit.text(x: number, y: number, w: number, size: number, text: string, o: Opts?): Node
	local lines = (o and o.lines) or 1
	local n = node("text", x, y, w, Kit.textHeight(size, lines))
	n.text = text
	n.size = size
	n.block = true
	n.lines = lines
	n.color = (o and o.c) or "w"
	n.outline = not (o and o.ol == false)
	n.align = (o and o.al) or "l"
	if o then
		n.vcenter = o.vc
		n.name = o.name
		n.strike = o.strike
		n.blink = o.blink
		n.lap = o.lap
		n.raw = o.raw
	end
	return n
end

-- a 12 x 12 pixel icon drawn at `scale` px per art pixel; color tints the one-colour icons
function Kit.icon(name: string, x: number, y: number, scale: number, color: string?, o: Opts?): Node
	local n = node("icon", x, y, 12 * scale, 12 * scale, o)
	n.icon = name
	n.scale = scale
	n.color = color
	return n
end

-- a car picture: the car icon in the car's colour with pale windows
function Kit.carPic(x: number, y: number, scale: number, color: string, o: Opts?): Node
	local n = Kit.icon("car", x, y, scale, color, o)
	n.glass = "window"
	return n
end

-- a sky panel with its pixel shadow; o.hd = header band height
function Kit.panel(x: number, y: number, w: number, h: number, children: { Node }, o: Opts?): Node
	local n = node("panel", x, y, w, h, o)
	n.children = children
	n.box = true
	n.block = true
	n.step = 2
	n.header = o and o.hd
	return n
end

-- a well: a darker inset box. o.deep, o.clip (scrolls or crops), o.canvas (content height when it scrolls)
function Kit.well(x: number, y: number, w: number, h: number, children: { Node }, o: Opts?): Node
	local n = node("well", x, y, w, h, o)
	n.children = children
	n.box = true
	n.block = true
	n.step = 2
	return n
end

-- a key (button) with text. o: s (text size, default 18), flat, icon + iconScale (an icon before the text), name
function Kit.key(
	x: number,
	y: number,
	w: number,
	h: number,
	style: string,
	text: string,
	o: Opts?
): Node
	local n = node("key", x, y, w, h)
	n.style = style
	n.text = text
	n.size = (o and o.s) or 18
	n.flat = o and o.flat
	n.step = if math.min(w, h) <= 48 then 1 else 2
	n.box = true
	n.block = true
	n.button = not (o and o.still)
	if o then
		n.name = o.name
		n.icon = o.icon
		n.scale = o.iconScale or 2
		n.lap = o.lap
	end
	n.gap = math.round(n.size / 2)
	return n
end

-- a square key holding one icon. o: sc (icon scale), flat, flip, name
function Kit.keyIcon(
	x: number,
	y: number,
	size: number,
	style: string,
	icon: string,
	o: Opts?
): Node
	local n = node("key", x, y, size, size)
	n.style = style
	n.icon = icon
	n.scale = (o and o.sc) or math.max(math.floor((size - 18) / 12), 2)
	n.flat = o and o.flat
	n.flip = o and o.flip
	n.step = 1
	n.box = true
	n.block = true
	n.button = not (o and o.still)
	n.name = o and o.name
	return n
end

-- a tile: an item inside a panel
function Kit.tile(
	x: number,
	y: number,
	w: number,
	h: number,
	style: string,
	children: { Node },
	o: Opts?
): Node
	local n = node("tile", x, y, w, h, o)
	n.style = style
	n.children = children
	n.step = if w <= 60 or h <= 60 then 1 else 2
	n.box = true
	n.block = true
	return n
end

-- a progress bar, value 0..100, with an optional label over it. style: "y" (default), "o" or "g"
function Kit.bar(
	x: number,
	y: number,
	w: number,
	h: number,
	value: number,
	style: string?,
	label: string?,
	o: Opts?
): Node
	local n = node("bar", x, y, w, h, o)
	n.value = value
	n.style = if style and style ~= "" then style else "y"
	n.text = label
	n.size = 12
	n.step = 1
	n.box = true
	n.block = true
	return n
end

-- a row of `count` segments with `on` of them lit
function Kit.seg(
	x: number,
	y: number,
	w: number,
	h: number,
	count: number,
	on: number,
	style: string?,
	o: Opts?
): Node
	local n = node("seg", x, y, w, h, o)
	n.count = count
	n.value = on
	n.style = style or "y"
	n.block = true
	return n
end

-- a chip: a small flat tag. o: w (width; default fits the text), h (default 24), lap (a badge on a corner), name
function Kit.chip(x: number, y: number, text: string, style: string, o: Opts?): Node
	local w = (o and o.w) or (Kit.len(text) * 12 + 18)
	local n = node("chip", x, y, w, (o and o.h) or 24)
	n.text = text
	n.size = 12
	n.style = style
	n.step = 1
	n.box = true
	if o and o.lap then
		n.lap = true
		n.out = true
	else
		n.block = true
	end
	n.name = o and o.name
	return n
end

-- blinking corner brackets round a picked item; color defaults to orange
function Kit.brackets(x: number, y: number, w: number, h: number, color: string?, o: Opts?): Node
	local n = node("brackets", x, y, w, h, o)
	n.color = color or "o"
	n.lap = true
	n.out = true
	return n
end

-- the event sign: a colour box with a row of bulbs along its top and bottom. style: "r", "o" or "b"
function Kit.marquee(
	x: number,
	y: number,
	w: number,
	h: number,
	style: string?,
	children: { Node },
	o: Opts?
): Node
	local n = node("marquee", x, y, w, h, o)
	n.style = if style and style ~= "" then style else "r"
	n.children = children
	n.step = 2
	n.box = true
	n.block = true
	return n
end

-- an on / off switch (96 x 42)
function Kit.toggle(x: number, y: number, on: boolean, o: Opts?): Node
	local n = node("toggle", x, y, 96, 42, o)
	n.on = on
	n.step = 1
	n.box = true
	n.block = true
	n.button = true
	return n
end

-- a plain stepped box in any colour ("#rrggbb" or a palette name): paint swatches, map blocks. o: step (1 or 2),
-- shine (light top and dark bottom bands, like a key), ink = false (no border), alpha
function Kit.box(x: number, y: number, w: number, h: number, fill: string, o: Opts?): Node
	local n = node("box", x, y, w, h, o)
	n.fill = fill
	n.step = (o and o.step) or 1
	n.box = true
	if not (o and o.lap) then
		n.block = true
	end
	return n
end

-- a fade from clear to the well colour: the bottom of a scrolling list
function Kit.fade(x: number, y: number, w: number, h: number): Node
	return node("fade", x, y, w, h, { lap = true })
end

-- a hole for something the engine draws (a 3D car picture, the map image); the client fills it
function Kit.slot(x: number, y: number, w: number, h: number, name: string, o: Opts?): Node
	local n = node("slot", x, y, w, h, o)
	n.name = name
	return n
end

---------------------------------------------------------------------------------------------------------------
-- placing

-- snap a length to the art-pixel grid
function Kit.snap(v: number): number
	return math.floor(v / Kit.ART + 0.5) * Kit.ART
end

-- anchor a top-level group: its x / y are then measured from that share of the screen (0 left or top, 0.5 the
-- middle, 1 right or bottom)
function Kit.anchor(n: Node, ax: number, ay: number): Node
	n.ax = ax
	n.ay = ay
	return n
end

-- where an anchored group's top left lands on a screen of w x h layout px, on the art-pixel grid
function Kit.place(n: Node, w: number, h: number): (number, number)
	return Kit.snap((n.ax or 0) * w + n.x), Kit.snap((n.ay or 0) * h + n.y)
end

-- find a node by name anywhere under root
function Kit.find(root: Node, name: string): Node?
	if root.name == name then
		return root
	end
	if root.children then
		for _, c in root.children do
			local hit = Kit.find(c, name)
			if hit then
				return hit
			end
		end
	end
	return nil
end

return Kit
