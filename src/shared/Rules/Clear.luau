--!strict
-- Keeping screen-edge pointers (the tutorial's edge arrow, the giant finder) off the HUD pieces that sit at
-- the screen's edges (the controls card, the speedometer). Pure, so Lune tests it.

local Clear = {}

-- a box by its top-left corner and size, in the same pixels as the pointer
export type Rect = { x: number, y: number, w: number, h: number }

local function overlaps(x: number, y: number, w: number, h: number, r: Rect, gap: number): boolean
	return math.abs(x - (r.x + r.w / 2)) < (w + r.w) / 2 + gap
		and math.abs(y - (r.y + r.h / 2)) < (h + r.h) / 2 + gap
end

-- moves a box of size w x h centred at (x, y) out of every rect in `keep`, sliding it along the screen edge
-- it sits on: up or down off a box on the left or right edge, sideways off one on the top or bottom edge.
-- It goes the way that stays on a screen of sw x sh, and stays `gap` clear of the box it left. Caught between
-- two boxes, it goes to the nearest clear spot beside one of them.
function Clear.slide(
	x: number,
	y: number,
	w: number,
	h: number,
	keep: { Rect },
	sw: number,
	sh: number,
	gap: number
): (number, number)
	local x0, y0 = x, y
	-- on screen and off every box
	local function clear(cx: number, cy: number): boolean
		if cx < w / 2 or cx > sw - w / 2 or cy < h / 2 or cy > sh - h / 2 then
			return false
		end
		for _, r in keep do
			if overlaps(cx, cy, w, h, r, gap) then
				return false
			end
		end
		return true
	end
	for _ = 1, 3 do -- a move can land on another box; a few passes settle it
		local moved = false
		for _, r in keep do
			if overlaps(x, y, w, h, r, gap) then
				local sideways = math.min(y, sh - y) < math.min(x, sw - x) -- on the top or bottom edge
				if sideways then
					local left = r.x - gap - w / 2
					local right = r.x + r.w + gap + w / 2
					x = if left >= w / 2 and (x <= r.x + r.w / 2 or right > sw - w / 2)
						then left
						else right
				else
					local up = r.y - gap - h / 2
					local down = r.y + r.h + gap + h / 2
					y = if up >= h / 2 and (y <= r.y + r.h / 2 or down > sh - h / 2)
						then up
						else down
				end
				moved = true
			end
		end
		if not moved then
			return x, y
		end
	end
	-- still on a box: it was pushed back and forth between two (a corner between the right column and the event
	-- card, on a phone). Take the nearest spot just beside any box that is clear of every box and on screen;
	-- moving off the edge it sits on counts double, so it still prefers to slide along the edge
	if clear(x, y) then
		return x, y
	end
	local sideways = math.min(y0, sh - y0) < math.min(x0, sw - x0)
	local bestX, bestY, bestCost = x, y, math.huge
	for _, r in keep do
		local spots: { { x: number, y: number, along: boolean } } = {
			{ x = r.x - gap - w / 2, y = y0, along = sideways },
			{ x = r.x + r.w + gap + w / 2, y = y0, along = sideways },
			{ x = x0, y = r.y - gap - h / 2, along = not sideways },
			{ x = x0, y = r.y + r.h + gap + h / 2, along = not sideways },
		}
		for _, spot in spots do
			local cost = (math.abs(spot.x - x0) + math.abs(spot.y - y0))
				* (if spot.along then 1 else 2)
			if cost < bestCost and clear(spot.x, spot.y) then
				bestX, bestY, bestCost = spot.x, spot.y, cost
			end
		end
	end
	return bestX, bestY
end

return Clear
