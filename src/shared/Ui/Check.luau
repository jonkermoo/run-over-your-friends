--!strict
-- The layout check for kit screens (Ui/Kit): walks a screen's node tree and lists everything that would look
-- wrong. The same rules as the design boards' checker, plus the pixel grid:
--  1. text fits its own box, stays off its container's 3 px border and stays on the screen, and is never cut short
--  2. every piece stays inside its container (badges, brackets and shadows may hang out; scrolling wells clip)
--  3. pieces side by side never overlap
--  4. nothing of ours sits on Roblox's controls, and no button sits where the thumbstick takes touches
--  5. boxes sit on the 3 px art grid and text uses the kit's sizes
-- Used by tests/uilayout on every screen at computer and phone sizes.

local Kit = if typeof(script) == "Instance" then require(script.Parent.Kit) else require("./Kit")

local Check = {}

export type Rect = { x: number, y: number, w: number, h: number }
export type Screen = {
	w: number,
	h: number,
	zones: { Rect }?, -- Roblox's own controls
	thumb: { Rect }?, -- where its thumbstick takes touches (no buttons of ours there)
}

local TOL = 1.5
local SIZES =
	{ [12] = true, [18] = true, [24] = true, [30] = true, [36] = true, [48] = true, [60] = true }
local GRID =
	{ panel = true, well = true, key = true, tile = true, bar = true, chip = true, marquee = true }
GRID.toggle = true
GRID.box = true
GRID.seg = true

local function inside(a: Rect, b: Rect, tol: number): boolean
	return a.x >= b.x - tol
		and a.y >= b.y - tol
		and a.x + a.w <= b.x + b.w + tol
		and a.y + a.h <= b.y + b.h + tol
end

local function hit(a: Rect, b: Rect): boolean
	return a.x < b.x + b.w - 0.5
		and a.x + a.w > b.x + 0.5
		and a.y < b.y + b.h - 0.5
		and a.y + a.h > b.y + 0.5
end

local function label(n: Kit.Node): string
	local t = n.name or n.text or n.icon or n.kind
	return n.kind .. " '" .. string.sub(t, 1, 28) .. "'"
end

-- the box a text node's characters fill, from its own top left at ox, oy
local function textRect(n: Kit.Node, ox: number, oy: number): (Rect, boolean)
	local size = n.size or 12
	local lines, cut = Kit.textLines(n)
	local longest = 0
	for _, l in lines do
		longest = math.max(longest, Kit.len(l))
	end
	local w = longest * size
	local max = n.lines or 1
	local h = if max <= 1 then size else #lines * size * Kit.LINE
	local x = ox
	if n.align == "c" then
		x = ox + (n.w - w) / 2
	elseif n.align == "r" then
		x = ox + n.w - w
	end
	local y = oy
	if n.vcenter then
		y = oy + (n.h - h) / 2
	end
	return { x = x, y = y, w = w, h = h }, cut
end

-- the rect a node takes up when measured against its siblings and Roblox's controls
local function solid(n: Kit.Node, ox: number, oy: number): Rect
	if n.kind == "text" then
		return (textRect(n, ox, oy))
	end
	return { x = ox, y = oy, w = n.w, h = n.h }
end

type Block = { n: Kit.Node, r: Rect }

-- the pieces among these nodes that must not overlap each other; a plain group counts as its pieces, not as
-- one box
local function collect(into: { Block }, nodes: { Kit.Node }, ox: number, oy: number)
	for _, c in nodes do
		if c.kind == "group" then
			if c.children and not c.lap then
				collect(into, c.children, ox + c.x, oy + c.y)
			end
		elseif c.block and not c.lap then
			table.insert(into, { n = c, r = solid(c, ox + c.x, oy + c.y) })
		end
	end
end

local function overlaps(wk: any, blocks: { Block })
	for i = 1, #blocks do
		for j = i + 1, #blocks do
			local a, b = blocks[i], blocks[j]
			if a.r.w > 0 and b.r.w > 0 and hit(a.r, b.r) then
				wk.add(`overlap: {label(a.n)} / {label(b.n)}`)
			end
		end
	end
end

type Walk = {
	problems: { string },
	seen: { [string]: boolean },
	screen: Screen,
}

local function add(wk: Walk, text: string)
	if not wk.seen[text] then
		wk.seen[text] = true
		table.insert(wk.problems, text)
	end
end

local function visit(
	wk: Walk,
	n: Kit.Node,
	ox: number,
	oy: number,
	box: Rect?, -- the nearest bordered container
	clipped: boolean, -- some container above clips
	loose: boolean, -- this piece or one above may hang out
	top: boolean,
	free: boolean -- inside top-level groups only: it sits straight on the screen
)
	local me: Rect = { x = ox, y = oy, w = n.w, h = n.h }
	local screen: Rect = { x = 0, y = 0, w = wk.screen.w, h = wk.screen.h }
	loose = loose or n.out == true

	-- 5. grid and sizes
	if GRID[n.kind] then
		if n.x % Kit.ART ~= 0 or n.y % Kit.ART ~= 0 or n.w % Kit.ART ~= 0 or n.h % Kit.ART ~= 0 then
			add(wk, `off the 3 px grid: {label(n)} ({n.x}, {n.y}, {n.w} x {n.h})`)
		end
	end
	if n.w < 0 or n.h < 0 then
		add(wk, "negative size: " .. label(n))
	end

	-- 1. text
	if n.kind == "text" then
		local size = n.size or 12
		if not SIZES[size] then
			add(wk, `text size {size} is not a kit size: {label(n)}`)
		end
		local r, cut = textRect(n, ox, oy)
		if cut then
			add(wk, "text cut short: " .. label(n))
		end
		if r.w > 0 then
			if not inside(r, me, TOL) then
				add(wk, "text spills its box: " .. label(n))
			end
			if box then
				local inner = { x = box.x + 3, y = box.y + 3, w = box.w - 6, h = box.h - 6 }
				if not inside(r, inner, TOL) then
					add(wk, "text outside its box: " .. label(n))
				end
			end
			if not clipped and not inside(r, screen, 0) then
				add(wk, "text off screen: " .. label(n))
			end
		end
	elseif n.text and n.text ~= "" then
		-- text carried by a key, chip or bar: one line, inside the border
		local size = n.size or 12
		local need = Kit.len(n.text) * size
		if n.kind == "key" and n.icon then
			need += 12 * (n.scale or 2) + (n.gap or 0)
		end
		if need > n.w - 6 + TOL or size > n.h - 6 + TOL then
			add(wk, `text outside its box: {label(n)} needs {need} of {n.w - 6}`)
		end
	elseif n.kind == "key" and n.icon then
		local need = 12 * (n.scale or 2)
		if need > n.w - 6 or need > n.h - 6 then
			add(wk, "icon outside its key: " .. label(n))
		end
	end

	-- 2. inside its container
	if box and not loose and not clipped and n.w > 0 then
		if not inside(me, box, TOL) then
			add(wk, "sticks out of its box: " .. label(n))
		end
	end
	-- top-level pieces stay on the screen
	if top and not loose and n.w > 0 and not inside(me, screen, TOL) then
		add(wk, "off screen: " .. label(n))
	end

	-- 4. Roblox's controls and the thumbstick's area (a top-level group is checked piece by piece)
	local outer = top or (free and box == nil)
	if outer and n.kind ~= "group" and (not n.lap or n.kind == "panel") then
		local r = solid(n, ox, oy)
		if n.kind == "panel" then
			r = { x = r.x, y = r.y, w = r.w, h = r.h + 6 } -- with its shadow
		end
		if r.w > 0 then
			for _, z in wk.screen.zones or {} do
				if hit(r, z) then
					add(wk, "on Roblox controls: " .. label(n))
				end
			end
		end
	end
	if n.button and not clipped then
		for _, z in wk.screen.thumb or {} do
			if hit(me, z) then
				add(wk, "button in the thumbstick's area: " .. label(n))
			end
		end
	end

	local kids = n.children
	if not kids then
		return
	end
	local inner = if n.box then me else box
	local clips = clipped or n.clip == true or n.canvas ~= nil -- a scrolling well clips too
	-- 3. siblings (a group's pieces are checked with its parent's, so the group itself checks nothing)
	if n.kind ~= "group" then
		local blocks: { Block } = {}
		collect(blocks, kids, ox, oy)
		overlaps({
			add = function(text: string)
				add(wk, text)
			end,
		}, blocks)
	end
	for _, c in kids do
		visit(wk, c, ox + c.x, oy + c.y, inner, clips, loose, false, free and n.kind == "group")
	end
end

-- Check a screen: its top-level groups (anchored with Kit.anchor, or absolute) on a screen of this size.
-- Returns the list of problems (empty when the layout is clean).
function Check.run(groups: { Kit.Node }, screen: Screen): { string }
	local wk: Walk = { problems = {}, seen = {}, screen = screen }
	local tops: { Block } = {}
	for _, g in groups do
		local x, y = Kit.place(g, screen.w, screen.h)
		-- measured from the screen's top left, like its pieces
		collect(tops, { g }, x - g.x, y - g.y)
		visit(wk, g, x, y, nil, false, false, true, true)
	end
	overlaps({
		add = function(text: string)
			add(wk, text)
		end,
	}, tops)
	return wk.problems
end

return Check
