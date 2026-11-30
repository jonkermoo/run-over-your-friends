--!strict
-- The driving HUD as kit trees (Ui/Kit), one function per piece, with the numbers of the design boards: cash and
-- menu keys on the left (a column on a computer, one row on a touch screen), the right column's panels (job card,
-- car card, next car + pinned goals + gift), the speed, toasts, the controls card and the phone's touch buttons.
-- Positions are layout px; top-level groups are anchored to a screen edge or the middle (Kit.anchor).
-- client/Hud and its helpers build these; tests/uilayout checks them at computer and phone sizes.

local Kit = if typeof(script) == "Instance" then require(script.Parent.Kit) else require("./Kit")

local HudSpec = {}

type Node = Kit.Node

-- Roblox's own top bar (58 px, its buttons on the left) and player list (down to 264 px) are drawn in real
-- pixels, whatever our UI scale. The boards allow 58 layout px for the bar on a computer and 60 on a phone; where
-- the real bar takes more (a phone at the 2/3 scale: 87; a small computer window), the pieces under it move down
-- by this much.
HudSpec.TopBar = 58
function HudSpec.topShift(touch: boolean, scale: number?): number
	local k = scale or (if touch then 2 / 3 else 1)
	return math.max(0, Kit.snap(HudSpec.TopBar / k - (if touch then 60 else 58)))
end

---------------------------------------------------------------------------------------------------------------
-- cash

HudSpec.CashCols = { desk = 10, touch = 6 }

-- a cash amount in at most cols characters: "$4,080", then "$10.5K", "$110K", "$1.25M" when the full number is
-- too long
function HudSpec.cashText(n: number, cols: number): string
	n = math.max(0, math.floor(n))
	local s = tostring(n)
	local full = "$" .. string.reverse((string.gsub(string.reverse(s), "(%d%d%d)", "%1,")))
	full = string.gsub(full, "^%$,", "$")
	if #full <= cols then
		return full
	end
	for _, unit in { { 1e3, "K" }, { 1e6, "M" }, { 1e9, "B" }, { 1e12, "T" } } do
		local v = n / unit[1]
		if v < 1000 then
			for digits = 2, 0, -1 do
				-- round down: never show more cash than there is
				local shown = math.floor(v * 10 ^ digits) / 10 ^ digits
				local text = string.format("$%." .. digits .. "f%s", shown, unit[2])
				if #text <= cols then
					return text
				end
			end
		end
	end
	return "$" .. string.rep("9", cols - 1)
end

-- a line naming why the cash went up (client/Hud), k-th from the newest: right of the number on a computer
-- (the menu is under it), under it on a touch screen (the menu is beside it). Inside the cash group.
function HudSpec.cashTagAt(touch: boolean, k: number): (number, number)
	if touch then
		return 0, 39 + k * 18
	end
	return 45 + HudSpec.CashCols.desk * 30 + 15, 3 + k * 18
end

-- the cash: a coin and the number
function HudSpec.cash(text: string, touch: boolean, scale: number?): Node
	local size = if touch then 24 else 30
	local cols = if touch then HudSpec.CashCols.touch else HudSpec.CashCols.desk
	local g = Kit.group(
		if touch then 15 else 21,
		69 + HudSpec.topShift(touch, scale),
		45 + cols * size,
		36,
		{
			Kit.icon("coin", 0, 0, 3, nil, { name = "Coin" }),
			Kit.text(45, if touch then 6 else 3, cols * size, size, text, {
				c = "y",
				name = "Amount",
				raw = true,
			}),
		},
		{ name = "Cash" }
	)
	return Kit.anchor(g, 0, 0)
end

---------------------------------------------------------------------------------------------------------------
-- menu keys

export type MenuItem = {
	id: string, -- the key is named id .. "Button"
	icon: string,
	label: string,
	key: string?, -- the keyboard key that opens it, shown as a hint (only where one exists)
}

HudSpec.MenuPitch = 72
HudSpec.MenuKey = 60

-- where the menu starts: under the cash on a computer, after it on a touch screen
function HudSpec.menuOrigin(touch: boolean, scale: number?): (number, number)
	if touch then
		return 213, 63 + HudSpec.topShift(touch, scale)
	end
	return 21, 126 + HudSpec.topShift(touch, scale)
end

-- one menu item, from its slot's top left: the key, and on a computer its name and key hint. Its badge (a red
-- chip on the key's corner) is built hidden.
function HudSpec.menuItem(item: MenuItem, touch: boolean): Node
	local kids: { Node } = {
		Kit.keyIcon(0, 0, HudSpec.MenuKey, "b", item.icon, { sc = 3, name = item.id .. "Button" }),
	}
	local w = HudSpec.MenuKey
	if not touch then
		w = 288
		-- the key that opens it sits right after the name
		local labelW = if item.key then Kit.len(item.label) * 18 else 216
		table.insert(kids, Kit.text(72, 21, labelW, 18, item.label, { name = "Label" }))
		if item.key then
			table.insert(
				kids,
				Kit.key(
					72 + labelW + 12,
					15,
					30,
					30,
					"w",
					item.key,
					{ s = 12, still = true, name = "Hint" }
				)
			)
		end
	end
	table.insert(kids, Kit.chip(42, -9, "!", "r", { w = 24, lap = true, name = "Badge" }))
	return Kit.group(0, 0, w, HudSpec.MenuKey, kids, { name = item.id .. "Item" })
end

-- slot i's offset from the menu's origin (i from 0)
function HudSpec.menuSlot(i: number, touch: boolean): (number, number)
	if touch then
		return i * HudSpec.MenuPitch, 0
	end
	return 0, i * HudSpec.MenuPitch
end

-- the whole menu as one anchored group, for the layout test (the client places each item by slot)
function HudSpec.menu(items: { MenuItem }, touch: boolean, scale: number?): Node
	local ox, oy = HudSpec.menuOrigin(touch, scale)
	local kids = {}
	for i, item in items do
		local n = HudSpec.menuItem(item, touch)
		n.x, n.y = HudSpec.menuSlot(i - 1, touch)
		n.block = true
		table.insert(kids, n)
	end
	local last = #items - 1
	local w = if touch then last * HudSpec.MenuPitch + HudSpec.MenuKey else 288
	local h = if touch then HudSpec.MenuKey else last * HudSpec.MenuPitch + HudSpec.MenuKey
	return Kit.anchor(Kit.group(ox, oy, w, h, kids, { name = "Menu" }), 0, 0)
end

---------------------------------------------------------------------------------------------------------------
-- the right column: panels stacked from its top, as many as its room holds

export type Goal = { icon: string, text: string, value: number, label: string, style: string? }
export type ControlRow = { key: string?, pictures: number?, label: string }
export type Right = {
	touch: boolean,
	room: number, -- layout px from the column's top to where it must end
	-- after a "No thanks" to the tutorial: a key that starts it (named TutorialButton)
	tutorial: { title: string, button: string }?,
	-- the tutorial's job card
	job: {
		title: string,
		text: string,
		value: number,
		label: string,
		reward: string?,
		skip: boolean?,
		done: boolean?, -- the step was just done: a check mark and a green bar
	}?,
	-- the car you drive, when it has a meter (jet, thruster), keys of its own or is on a trial
	car: {
		title: string,
		line: string?,
		meters: { { value: number, label: string, style: string? } },
		keys: { ControlRow }?, -- the car's own keys (keyboard and gamepad players)
		hint: string?,
	}?,
	-- the next car to buy
	next: { name: string, color: string, value: number, label: string, toGo: string, ready: boolean }?,
	goals: { Goal },
	gift: { text: string, ready: boolean }?,
	note: string?, -- the come-back-tomorrow line once the gifts are done
}

HudSpec.RightWidth = 282
HudSpec.RightGap = 18 -- between its panels
local INNER = 252 -- a panel's width inside its 15 px padding

-- where the column starts: under Roblox's player list on a computer, under the menu row on a touch screen;
-- x is measured from the screen's right edge
function HudSpec.rightOrigin(touch: boolean, scale: number?): (number, number)
	if touch then
		return -297, 66
	end
	return -300, math.max(279, Kit.snap(279 / (scale or 1)))
end

-- the key that folds the right column's own panels away (next car, goals, gift) and brings them back: a small
-- key by the column's top. The tutorial's cards and the car's card never fold.
function HudSpec.rightFold(touch: boolean, scale: number?): Node
	local x, y = HudSpec.rightOrigin(touch, scale)
	-- a computer: just left of the column's top. A touch screen has no room beside it (the open menu row and
	-- the toasts reach it on narrow phones), so the key sits over the column's right end, in the empty right of
	-- Roblox's top bar
	local kx, ky = x - 42, y + 42 -- (a row down: clear of the toasts on a narrow window)
	if touch then
		kx, ky = x + HudSpec.RightWidth - 36, y - 42
	end
	return Kit.anchor(Kit.keyIcon(kx, ky, 36, "b", "minus", { sc = 2, name = "RightFold" }), 1, 0)
end

HudSpec.PadPicture = 27 -- a gamepad button picture
HudSpec.PadPictureGap = 3

local function capWidth(r: ControlRow): number
	if r.pictures then
		return r.pictures * HudSpec.PadPicture + (r.pictures - 1) * HudSpec.PadPictureGap
	end
	return Kit.len(r.key or "") * 12 + 18
end

-- a key cap (or a slot the client fills with gamepad button pictures) at x, y; returns its width
local function cap(kids: { Node }, r: ControlRow, x: number, y: number, name: string): number
	local kw = capWidth(r)
	if r.pictures then
		table.insert(kids, Kit.slot(x, y, kw, 27, name))
	else
		table.insert(
			kids,
			Kit.key(x, y, kw, 27, "w", r.key or "", { s = 12, flat = true, still = true })
		)
	end
	return kw
end

local function tutorialPanel(t: any): Node
	return Kit.panel(0, 0, 282, 96, {
		Kit.text(15, 15, INNER, 12, t.title, { c = "p" }),
		Kit.key(15, 36, INNER, 45, "o", t.button, { s = 12, name = "TutorialButton" }),
	}, { name = "TutorialCard" })
end

-- the job in big words: its first words at 18 px, the rest under them at 12; then its bar, the nudge for what
-- to do now (when there is one) and a SKIP key on the title's line (when the step can be skipped)
local function jobPanel(job: any): Node
	local lines = Kit.wrap(job.text, Kit.cols(INNER, 18))
	local rest = table.concat(lines, " ", 2)
	local kids = {
		Kit.text(15, 18, 180, 12, job.title, { c = "p", name = "JobTitle", raw = true }),
		Kit.text(15, 36, INNER, 18, lines[1], { name = "JobHead", raw = true }),
		Kit.text(15, 60, INNER, 12, rest, { lines = 2, name = "JobText", raw = true }),
		Kit.bar(
			15,
			96,
			INNER,
			27,
			job.value,
			if job.done then "g" else "o",
			job.label,
			{ name = "JobBar" }
		),
	}
	if job.done then
		table.insert(kids, Kit.icon("check", 231, 9, 3, "g", { name = "JobCheck" }))
	elseif job.skip then
		table.insert(kids, Kit.key(207, 9, 60, 24, "gy", "SKIP", { s = 12, name = "SkipStep" }))
	end
	local y = 123
	if job.reward and job.reward ~= "" then
		local n = math.clamp(#Kit.wrap(job.reward, Kit.cols(INNER, 12)), 1, 4)
		table.insert(
			kids,
			Kit.text(
				15,
				135,
				INNER,
				12,
				job.reward,
				{ c = "y", lines = n, name = "JobReward", raw = true }
			)
		)
		y = 135 + Kit.textHeight(12, n)
	end
	return Kit.panel(0, 0, 282, Kit.snap(y + 15), kids, { name = "JobCard" })
end

local function carPanel(car: any): Node
	local kids =
		{ Kit.text(15, 15, INNER, 12, car.title, { c = "p", name = "CarTitle", raw = true }) }
	local y = 33
	if car.line then
		table.insert(
			kids,
			Kit.text(15, y, INNER, 18, car.line, { c = "y", name = "CarLine", raw = true })
		)
		y += 30
	end
	for i, m in car.meters do
		table.insert(
			kids,
			Kit.bar(15, y, INNER, 27, m.value, m.style or "y", m.label, {
				name = "Meter" .. i,
			})
		)
		y += 36
	end
	for i, r in car.keys or {} do
		local kw = cap(kids, r, 15, y, "CarPictures" .. i)
		table.insert(
			kids,
			Kit.text(15 + kw + 9, y - 1, INNER - kw - 9, 12, r.label, {
				lines = 2,
				vc = true,
				name = "CarKey" .. i,
				raw = true,
			})
		)
		y += 33
	end
	if car.hint then
		local lines = math.clamp(#Kit.wrap(car.hint, Kit.cols(INNER, 12)), 1, 2)
		table.insert(
			kids,
			Kit.text(
				15,
				y + 3,
				INNER,
				12,
				car.hint,
				{ lines = lines, name = "CarHint", raw = true }
			)
		)
		y += 3 + Kit.textHeight(12, lines) + 9
	end
	return Kit.panel(0, 0, 282, Kit.snap(y + 6), kids, { name = "CarCard" })
end

local GOAL_COLS = 18 -- characters of 12 px text beside a goal's icon

-- the main panel with its first `goals` goals, and whether the gift row is in; returns nil when it would be empty
local function mainPanel(m: Right, goals: number, gift: boolean): Node?
	local touch = m.touch
	local pad = if touch then 15 else 18
	local kids: { Node } = {}
	local y = pad
	local next = m.next
	-- a touch screen has room for one line of goal text; a longer goal takes the "to go" line's room (the bar
	-- then says how much is left)
	local tight = touch
		and goals > 0
		and next ~= nil
		and not next.ready
		and #Kit.wrap(m.goals[1].text, GOAL_COLS) > 1
	if next then
		table.insert(kids, Kit.text(15, y, 150, 12, "NEXT CAR", { c = "p" }))
		-- names over 10 characters drop to the small size to stay on one line beside the picture
		local long = Kit.len(next.name) > 10
		table.insert(
			kids,
			Kit.text(15, y + (if long then 21 else 18), 186, if long then 12 else 18, next.name, {
				name = "NextName",
			})
		)
		table.insert(kids, Kit.carPic(207, y - 6, 4, next.color, { name = "NextPic" }))
		if next.ready then
			table.insert(
				kids,
				Kit.key(
					15,
					y + 42,
					INNER,
					27,
					"g",
					"BUY!",
					{ s = 12, still = true, name = "NextBuy" }
				)
			)
			y += 69
		else
			table.insert(
				kids,
				Kit.bar(
					15,
					y + 48,
					INNER,
					27,
					next.value,
					"y",
					if tight then next.toGo else next.label,
					{
						name = "NextBar",
					}
				)
			)
			if tight then
				y += 75
			else
				table.insert(
					kids,
					Kit.text(
						15,
						y + 87,
						INNER,
						12,
						next.toGo,
						{ c = "y", name = "NextToGo", raw = true }
					)
				)
				y += 99
			end
		end
	end
	if goals > 0 then
		if next then
			if not touch then
				table.insert(
					kids,
					Kit.box(15, y + 12, INNER, 3, "ink", { ink = false, alpha = 0.65, lap = true })
				)
				y += 27
			else
				y += 9
			end
		end
		for i = 1, goals do
			local g = m.goals[i]
			local needs = #Kit.wrap(g.text, GOAL_COLS)
			-- a computer keeps two lines of room (three for the longest goals); a phone one or two
			local lines = if touch then math.clamp(needs, 1, 2) else math.clamp(needs, 2, 3)
			local one = lines == 1
			table.insert(
				kids,
				Kit.icon(g.icon, 15, y + (if one then 0 else 3), 2, "w", {
					name = "GoalIcon" .. i,
				})
			)
			table.insert(
				kids,
				Kit.text(48, y + (if one then 6 else 0), GOAL_COLS * 12, 12, g.text, {
					lines = lines,
					name = "GoalText" .. i,
					raw = true,
				})
			)
			local barY = y + (if one then 24 else Kit.textHeight(12, lines) + 3)
			table.insert(
				kids,
				Kit.bar(15, barY, INNER, 21, g.value, g.style or "o", g.label, {
					name = "GoalBar" .. i,
				})
			)
			y = barY + 21 + (if i < goals then 6 else 0)
		end
	end
	if gift and (m.gift or m.note) then
		if #kids > 0 then
			y += if goals > 0 then 9 else 12
		end
		if m.gift then
			table.insert(
				kids,
				Kit.key(
					15,
					Kit.snap(y),
					INNER,
					45,
					if m.gift.ready then "o" else "gy",
					m.gift.text,
					{
						s = 12,
						icon = "gift",
						flat = not m.gift.ready,
						name = "GiftKey",
					}
				)
			)
			y = Kit.snap(y) + 45
		elseif m.note then
			local lines = math.min(#Kit.wrap(m.note, Kit.cols(INNER, 12)), 3)
			table.insert(
				kids,
				Kit.text(15, y, INNER, 12, m.note, {
					c = "y",
					lines = math.max(lines, 2),
					name = "GiftNote",
					raw = true,
				})
			)
			y += Kit.textHeight(12, math.max(lines, 2))
		end
	end
	if #kids == 0 then
		return nil
	end
	return Kit.panel(0, 0, 282, Kit.snap(y + pad), kids, { name = "MainPanel" })
end

local SHADOW = 6

-- The column's panels, top to bottom, each with its y from the column's top. What doesn't fit the room is left
-- out in this order: pinned goals (last first), the gift row, then whole panels from the bottom. On a touch
-- screen the car card stands alone (the touch buttons need the rest) and one goal shows at most.
function HudSpec.right(m: Right): { Node }
	local out: { Node } = {}
	local y = 0
	local function add(p: Node?): boolean
		if not p or y + p.h + SHADOW > m.room then
			return false
		end
		p.y = y
		table.insert(out, p)
		y += p.h + HudSpec.RightGap
		return true
	end
	if m.tutorial then
		add(tutorialPanel(m.tutorial))
	end
	if m.job then
		add(jobPanel(m.job))
	end
	if m.car then
		add(carPanel(m.car))
		if m.touch then
			return out
		end
	end
	local most = math.min(#m.goals, if m.touch then 1 else 3)
	for _, gift in { true, false } do
		for goals = most, 0, -1 do
			if add(mainPanel(m, goals, gift)) then
				return out
			end
		end
	end
	return out
end

-- the column as one anchored group, for the layout test
function HudSpec.rightGroup(m: Right, scale: number?): Node
	local panels = HudSpec.right(m)
	local x, y = HudSpec.rightOrigin(m.touch, scale)
	local h = 0
	for _, p in panels do
		h = math.max(h, p.y + p.h)
	end
	return Kit.anchor(Kit.group(x, y, HudSpec.RightWidth, h, panels, { name = "Right" }), 1, 0)
end

---------------------------------------------------------------------------------------------------------------
-- speed

-- The speed, bottom centre: three digits, a row of segments and MPH; an R chip while reversing. x is measured
-- from the screen's middle, y from its bottom.
function HudSpec.speed(touch: boolean): Node
	local s = if touch then 36 else 48
	local w = if touch then 180 else 240
	local numW = 3 * s + 12
	local kids = {
		Kit.text((w - numW) / 2, 0, numW, s, "000", { al = "c", name = "Number", raw = true }),
		Kit.seg(0, s + 9, w, 15, 16, 0, "y", { name = "Segments" }),
		Kit.text((w - 120) / 2, s + 33, 120, 12, "MPH", { al = "c", c = "p" }),
		Kit.chip(Kit.snap((w - numW) / 2 - 36), Kit.snap((s - 24) / 2), "R", "r", {
			w = 30,
			lap = true,
			name = "Reverse",
		}),
	}
	local h = s + 45
	local y = if touch then -123 else -117
	return Kit.anchor(Kit.group(-w / 2, y, w, h, kids, { name = "Speed" }), 0.5, 1)
end

-- Callouts: short shouts, one slot each so they never land on each other. y is measured from the screen's
-- middle; sizes are tried biggest first until the words fit the width. On a computer they sit right of the
-- middle, right-aligned against the right column (right = px from the screen's right edge to their right
-- end), so the road ahead stays clear. A touch screen's slots sit mid-screen, lower and narrower: between the
-- toast and the speed, clear of the right column.
HudSpec.Callouts = table.freeze({
	desk = table.freeze({
		w = 520,
		right = HudSpec.RightWidth + 36,
		combo = { -129, { 48, 36, 24 } }, -- "5 HITS! MEGA!", DEMOLISHED!
		gain = { -69, { 24, 18 } }, -- the money a hit just paid
		studs = { -21, { 24, 18 } }, -- how far someone flew
		air = { 51, { 36, 24 } }, -- air time and stunt names
		sub = { 99, { 18, 12 } }, -- a stunt's points under it
	}),
	touch = table.freeze({
		w = 492,
		combo = { -42, { 36, 24, 18 } },
		gain = { 6, { 24, 18 } },
		studs = { 42, { 18, 12 } },
		air = { 72, { 24, 18 } },
		sub = { 105, { 12 } },
	}),
})

-- one callout in its slot ("combo", "gain", "studs", "air" or "sub")
function HudSpec.callout(slot: string, text: string, color: string, touch: boolean): Node
	local set: any = if touch then HudSpec.Callouts.touch else HudSpec.Callouts.desk
	local spot = set[slot]
	local sizes = spot[2]
	local size = sizes[#sizes]
	for _, s in sizes do
		if Kit.len(text) * s <= set.w then
			size = s
			break
		end
	end
	local right = set.right
	local n = Kit.text(
		if right then -right - set.w else -set.w / 2,
		spot[1],
		set.w,
		size,
		text,
		{ c = color, al = if right then "r" else "c", name = slot, raw = true }
	)
	return Kit.anchor(n, if right then 1 else 0.5, 0.5)
end

-- The mastery plate (computers; a touch screen shows only the points, in the "sub" slot): the car, its name,
-- its mastery bar and level, and the points just earned. Measured from the screen's middle.
function HudSpec.masteryPlate(name: string, color: string): Node
	local p = Kit.panel(-150, 120, 300, 96, {
		Kit.carPic(15, 15, 3, color, { name = "Pic" }),
		Kit.text(63, 18, 222, 12, name, { name = "Name", raw = true }),
		Kit.bar(63, 39, 159, 24, 0, "y", "0/0", { name = "Bar" }),
		Kit.chip(231, 39, "M1", "o", { w = 54, name = "Level" }),
		Kit.text(63, 72, 222, 12, "", { c = "y", name = "Gain", raw = true }),
	}, { name = "MasteryPlate" })
	return Kit.anchor(p, 0.5, 0.5)
end

-- the money a hit just paid: its slot's text, built once and refilled
function HudSpec.gain(touch: boolean): Node
	local n = HudSpec.callout("gain", "", "y", touch)
	n.name = "Gain"
	return n
end

---------------------------------------------------------------------------------------------------------------
-- toasts

HudSpec.ToastPitch = 72

-- toasts stack down from here, the newest on top; x is the screen's middle. On a touch screen that is just
-- under the menu row, above the thumbstick's area.
function HudSpec.toastTop(touch: boolean, scale: number?, below: number?): number
	local top = (if touch then 135 else 177) + HudSpec.topShift(touch, scale)
	-- under the event card when one shows (HudSpec.eventCard's bottom)
	return if below and below > 0 then math.max(top, Kit.snap(below + 9)) else top
end

-- the widest a touch screen's toast may be: the room between the right column and its mirror on the left
function HudSpec.toastRoom(screenW: number): number
	local rx = HudSpec.rightOrigin(true)
	return math.clamp(Kit.snap(2 * (screenW + rx - 18 - screenW / 2) - 2), 300, 600)
end

HudSpec.ToastMax = { desk = 2, touch = 1 } -- how many show at once
HudSpec.ToastCheck = 0.25 -- seconds between looks at whether held toasts can show

-- One toast: an icon, the words (two lines when they are long) and an optional yellow amount on the right.
-- 420 wide on a computer; 399 on a touch screen, or as much as `room` px allows (HudSpec.toastRoom).
function HudSpec.toast(
	icon: string,
	text: string,
	amount: string?,
	touch: boolean,
	room: number?
): Node
	local moneyW = if amount then Kit.len(amount) * 12 + 12 else 0
	local w = if touch then math.min(399, room or 399) else 420
	local lines = if Kit.len(text) > Kit.cols(w - 66 - moneyW, 12) then 2 else 1
	local textW = w - 66 - moneyW
	local h = if lines == 2 then 69 else 54
	local kids = {
		Kit.icon(icon, 15, Kit.snap((h - 24) / 2), 2, "w"),
		Kit.text(51, if lines == 2 then 18 else 21, textW, 12, text, {
			lines = lines,
			vc = lines == 2,
			name = "Words",
			raw = true,
		}),
	}
	if amount then
		table.insert(
			kids,
			Kit.text(
				w - 3 - moneyW,
				Kit.snap((h - 12) / 2),
				moneyW - 12,
				12,
				amount,
				{ c = "y", raw = true }
			)
		)
	end
	return Kit.panel(-Kit.snap(w / 2), 0, w, h, kids, { name = "Toast" })
end

---------------------------------------------------------------------------------------------------------------
-- the event sign (top centre) and the title that flies in when an event starts

export type Sign = {
	phase: string, -- "quiet" (the next event and when), "warn" (starts soon) or "live"
	title: string,
	time: string, -- "IN 12:40", "SOON 0:45", "2:41"
}

HudSpec.SignWidth = { desk = 540, compact = 420 }

-- the compact sign (420 x 48) sits in the free middle of Roblox's top bar: on touch screens, and on computer
-- screens too narrow for the full sign between the cash and the player list
function HudSpec.signCompact(touch: boolean, screenW: number): boolean
	return touch or screenW < 1280
end

-- the sign's top: under Roblox's top bar, or in it when compact
function HudSpec.signTop(compact: boolean, scale: number?): number
	return if compact then 3 else 69 + HudSpec.topShift(false, scale)
end

-- The sign: blue with a clock while quiet, orange and blinking before a start, red with a LIVE chip while an
-- event runs. A title too long for its room is drawn small. The whole sign is a button (a tap folds it).
-- `touch` here means the compact sign.
function HudSpec.sign(sign: Sign, touch: boolean): Node
	local w = if touch then HudSpec.SignWidth.compact else HudSpec.SignWidth.desk
	local h = if touch then 48 else 60
	local ty = if touch then 15 else 21
	local live, quiet = sign.phase == "live", sign.phase == "quiet"
	local timeW = Kit.len(sign.time) * 18
	local room = w - 57 - 21 - timeW - 12
	local chip = live and room - 81 >= Kit.len(sign.title) * 18
	if chip then
		room -= 81
	end
	local small = Kit.len(sign.title) * 18 > room
	local size = if small then 12 else 18
	local titleW = math.min(room, Kit.len(sign.title) * size)
	local kids = {
		Kit.icon(
			if quiet then "clock" else "trophy",
			21,
			ty - 6,
			2,
			if quiet then "#0b3658" else nil
		),
		Kit.text(
			57,
			ty + (if small then 3 else 0),
			room,
			size,
			sign.title,
			{ name = "Title", raw = true }
		),
		Kit.text(w - 21 - timeW, ty, timeW, 18, sign.time, {
			c = if sign.phase == "warn" then "w" else "y",
			al = "r",
			name = "Time",
			blink = sign.phase == "warn",
			raw = true,
		}),
	}
	if chip then
		table.insert(kids, Kit.chip(Kit.snap(57 + titleW + 15), ty - 3, "LIVE", "w", { w = 66 }))
	end
	local style = if live then "r" elseif quiet then "b" else "o"
	return Kit.marquee(-w / 2, 0, w, h, style, kids, { name = "Sign", button = true })
end

-- the folded sign: its icon and the time
function HudSpec.signChip(sign: Sign, touch: boolean): Node
	local h = if touch then 48 else 60
	local ty = if touch then 15 else 21
	local quiet = sign.phase == "quiet"
	local time = string.match(sign.time, "[%d:]+$") or sign.time
	local timeW = Kit.len(time) * 18
	local w = Kit.snap(21 + 24 + 12 + timeW + 21 + 1)
	return Kit.marquee(
		-Kit.snap(w / 2),
		0,
		w,
		h,
		if sign.phase == "live" then "r" elseif quiet then "b" else "o",
		{
			Kit.icon(
				if quiet then "clock" else "trophy",
				21,
				ty - 6,
				2,
				if quiet then "#0b3658" else nil
			),
			Kit.text(57, ty, timeW, 18, time, { c = "y", name = "Time", raw = true }),
		},
		{ name = "SignChip", button = true }
	)
end

-- The event card under the live event's sign: what to do (the rule), how far it is, JOIN (a free teleport near
-- it; left out when you're there already), and during a contest the leader and your place. On a compact sign
-- it sits under Roblox's top bar, narrower, the standings on one line. Returns the card and its height.
export type Card = {
	rule: string, -- "" leaves it out
	away: string, -- "240M AWAY" ("" hides it)
	join: string?, -- the key's word; nil: no key
	leader: string?, -- contest lines (nil: not a contest)
	you: string?,
}

-- With a compact sign (a phone, a narrow window) there's no room for the card and the toasts together: they
-- share one place, the card standing aside while a toast shows. On a touch screen that place is the toasts'
-- own, under the menu row.
function HudSpec.cardShares(compact: boolean): boolean
	return compact
end

function HudSpec.eventCard(
	c: Card,
	compact: boolean,
	scale: number?,
	screenW: number?,
	touch: boolean?,
	leftClear: number? -- a touch screen: layout px from the left the card keeps right of (the thumbstick's area)
): (Node, number)
	local w = if compact then HudSpec.SignWidth.compact else HudSpec.SignWidth.desk
	local rightX: number? = nil -- a touch screen: the card's right edge, left of the right column
	if touch and screenW then
		rightX = screenW + HudSpec.rightOrigin(true, scale) - 12
		w = math.min(w, Kit.snap((rightX :: number) - (leftClear or 0) - 12))
	end
	-- never into the HUD's columns: the right column, and on a computer the menu's names
	if screenW and not touch then
		local rx = HudSpec.rightOrigin(compact, scale)
		local half = screenW / 2 + rx - 12
		if not compact then
			half = math.min(half, screenW / 2 - (HudSpec.menuOrigin(false, scale) + 288 + 12))
		end
		w = math.min(w, math.floor(half / 3) * 6)
	end
	local top = if touch
		then HudSpec.toastTop(true, scale)
		else HudSpec.signTop(compact, scale) + (if compact then 48 else 60) + 6
	local textW = w - 36
	local function lines(text: string, most: number): number
		return math.clamp(#Kit.wrap(text, Kit.cols(textW, 12)), 1, most)
	end
	-- the rule only while the event is new ("" leaves it out: the card is then one slim row)
	local kids: { Node } = {}
	local y = 12
	if c.rule ~= "" then
		local ruleLines = lines(c.rule, if touch then 4 else 3)
		table.insert(
			kids,
			Kit.text(18, 15, textW, 12, c.rule, { lines = ruleLines, name = "Rule", raw = true })
		)
		y = 15 + Kit.textHeight(12, ruleLines) + 9
	end
	-- the way and JOIN on one row
	local keyW = if c.join then math.max(84, Kit.snap(Kit.len(c.join) * 12 + 30)) else 0
	local rowH = if c.join then 42 else 12
	local awayW = textW - (if c.join then keyW + 12 else 0)
	-- beside the key it may take two lines (a narrow phone)
	local awayLines = if c.join then math.clamp(#Kit.wrap(c.away, Kit.cols(awayW, 12)), 1, 2) else 1
	table.insert(
		kids,
		Kit.text(18, y + Kit.snap((rowH - Kit.textHeight(12, awayLines)) / 2), awayW, 12, c.away, {
			c = "y",
			lines = awayLines,
			name = "Away",
			raw = true,
		})
	)
	if c.join then
		table.insert(
			kids,
			Kit.key(w - 18 - keyW, y, keyW, 42, "g", c.join, { s = 12, name = "Join" })
		)
	end
	y += rowH + 9
	-- a contest's lines, once someone has scored: the leader (not on a touch screen), then you once you have
	if c.leader and not touch then
		local leadLines = lines(c.leader, 2)
		table.insert(
			kids,
			Kit.text(18, y, textW, 12, c.leader, { lines = leadLines, name = "Leader", raw = true })
		)
		y += Kit.textHeight(12, leadLines) + 9
	end
	if c.you then
		table.insert(kids, Kit.text(18, y, textW, 12, c.you, { c = "y", name = "You", raw = true }))
		y += 21
	end
	local h = Kit.snap(y + 6)
	if rightX and screenW then
		-- clear of the thumbstick: against the right column rather than in the middle
		local x = Kit.snap(rightX - w - screenW)
		return Kit.anchor(Kit.panel(x, top, w, h, kids, { name = "EventCard" }), 1, 0), top + h
	end
	return Kit.anchor(Kit.panel(-Kit.snap(w / 2), top, w, h, kids, { name = "EventCard" }), 0.5, 0),
		top + h
end

-- the combo meter over the speed: how many hits, the money multiplier, the time left to keep it going, and the
-- money it has made so far
function HudSpec.comboMeter(hits: string, mult: string, cash: string, touch: boolean): Node
	local w = if touch then 240 else 300
	local h = 51
	local y = (if touch then -123 else -117) - 12 - h
	return Kit.anchor(
		Kit.panel(-Kit.snap(w / 2), y, w, h, {
			Kit.text(12, 9, w - 24, 12, hits, { name = "Hits", raw = true }),
			Kit.text(12, 9, w - 24, 12, mult, { c = "o", al = "r", name = "Mult", raw = true }),
			Kit.bar(12, 27, w - 24, 15, 100, "o", cash, { name = "Left" }),
		}, { name = "ComboMeter" }),
		0.5,
		1
	)
end

-- The title when an event starts: its name in big orange letters and what to do under it, mid-screen (measured
-- from the screen's middle). The size drops for long names; a touch screen's title stays between the thumbstick
-- side and the right column.
function HudSpec.eventTitle(title: string, text: string, touch: boolean, screenW: number): Node
	-- between the menu's names (a computer) and the right column, about the screen's middle; never wider than
	-- the board's box
	local rx = HudSpec.rightOrigin(touch, 1)
	local half = screenW / 2 + rx - 6
	if not touch then
		half = math.min(half, screenW / 2 - (HudSpec.menuOrigin(touch, 1) + 288))
	end
	local w = math.min(if touch then 492 else 660, math.floor(half / 3) * 6)
	local n = Kit.len(title)
	local size = 12
	for _, s in if touch then { 36, 24, 18 } else { 60, 48, 36, 24, 18 } do
		if n * s <= w then
			size = s
			break
		end
	end
	local sub = if touch or w < 540 then 12 else 18 -- a narrow computer window gets the small line too
	local cols = Kit.cols(w, sub)
	local lines = math.clamp(#Kit.wrap(text, cols), 1, 4)
	-- the lines come out even: the narrowest box that still takes this many lines (no lone last word)
	while cols > 1 and #Kit.wrap(text, cols - 1) <= lines do
		cols -= 1
	end
	local subW = math.min(w, Kit.snap(cols * sub + 2))
	local h = size + 18 + Kit.textHeight(sub, lines)
	local g = Kit.group(-w / 2, if touch then -66 else -150, w, h, {
		Kit.text(0, 0, w, size, title, { c = "o", al = "c", raw = true }),
		Kit.text(
			Kit.snap((w - subW) / 2),
			size + 18,
			subW,
			sub,
			text,
			{ al = "c", lines = lines, raw = true }
		),
	}, { name = "EventTitle" })
	return Kit.anchor(g, 0.5, 0.5)
end

---------------------------------------------------------------------------------------------------------------
-- controls card (keyboard and gamepad), bottom left

HudSpec.ControlsLeft = 21
HudSpec.ControlsBottom = 15 -- the card's shadow ends this far above the screen's bottom
HudSpec.ControlsRows = 3 -- per column (the card sits between the menu column and the screen's bottom)

-- how wide the card may be: from its left edge to a gap before the speed in the screen's middle
function HudSpec.controlsRoom(screenW: number): number
	return screenW / 2 - 120 - 18 - HudSpec.ControlsLeft
end

-- The controls card: rows of a key cap (or gamepad button pictures, drawn by the client into the "Pictures"
-- slots) and what it does, three to a column. Columns that don't fit `room` px are left out (the rows come most
-- useful first). Anchored bottom left.
function HudSpec.controls(rows: { ControlRow }, room: number): Node
	local per = HudSpec.ControlsRows
	local kids: { Node } = {}
	local x = 15
	local i = 1
	while i <= #rows do
		local colW = 0
		for k = i, math.min(i + per - 1, #rows) do
			colW = math.max(colW, capWidth(rows[k]) + 9 + Kit.len(rows[k].label) * 12)
		end
		colW = Kit.snap(colW + 1)
		if i > 1 and x + colW + 15 > room then
			break
		end
		for k = i, math.min(i + per - 1, #rows) do
			local r = rows[k]
			local y = 15 + (k - i) * 33
			local kw = cap(kids, r, x, y, "Pictures" .. k)
			table.insert(
				kids,
				Kit.text(x + kw + 9, y + 8, Kit.len(r.label) * 12, 12, r.label, {
					name = "Label" .. k,
					raw = true,
				})
			)
		end
		x += colW + 21
		i += per
	end
	local w = x - 21 + 15
	local h = 15 + math.min(per, #rows) * 33 - 6 + 15
	local p = Kit.panel(HudSpec.ControlsLeft, -(h + 6 + HudSpec.ControlsBottom), w, h, kids, {
		name = "Controls",
		button = true,
	})
	return Kit.anchor(p, 0, 1)
end

-- the folded card: the key that opens it and KEYS
function HudSpec.keysChip(key: string): Node
	local p = Kit.panel(HudSpec.ControlsLeft, -(57 + 6 + HudSpec.ControlsBottom), 135, 57, {
		Kit.key(
			15,
			15,
			Kit.len(key) * 12 + 18,
			27,
			"w",
			key,
			{ s = 12, flat = true, still = true }
		),
		Kit.text(15 + Kit.len(key) * 12 + 18 + 9, 23, 60, 12, "KEYS"),
	}, { name = "KeysChip", button = true })
	return Kit.anchor(p, 0, 1)
end

-- the hint over the speed when the car is stuck: the key (or a slot for the gamepad picture) and the words;
-- it sits above the controls card's top so neither covers the other
function HudSpec.stuckHint(key: string, text: string): Node
	local kw = Kit.len(key) * 12 + 18
	local textW = Kit.len(text) * 12
	local w = Kit.snap(15 + kw + 9 + textW + 15 + 2)
	local p = Kit.panel(-Kit.snap(w / 2), -231, w, 57, {
		Kit.key(15, 15, kw, 27, "w", key, { s = 12, flat = true, still = true, name = "HintKey" }),
		Kit.slot(15, 15, 27, 27, "HintPicture"),
		Kit.text(15 + kw + 9, 23, textW, 12, text, { c = "y", name = "HintText", raw = true }),
	}, { name = "DriveHint" })
	return Kit.anchor(p, 0.5, 1)
end

-- near the island's edge, heading out: an arrow toward the town and a line saying so, over the stuck hint
function HudSpec.edgeHint(text: string): Node
	local textW = Kit.len(text) * 12
	local w = Kit.snap(15 + 27 + 9 + textW + 15 + 2)
	local p = Kit.panel(-Kit.snap(w / 2), -297, w, 57, {
		Kit.slot(15, 15, 27, 27, "EdgeArrow"),
		Kit.text(15 + 27 + 9, 23, textW, 12, text, { c = "y", name = "EdgeText", raw = true }),
	}, { name = "EdgeHint" })
	return Kit.anchor(p, 0.5, 1)
end

---------------------------------------------------------------------------------------------------------------
-- the phone's touch buttons, fanned round Roblox's jump button

export type TouchKey = { id: string, icon: string, label: string, style: string, flip: boolean? }

-- each button's centre from the jump button's centre, layout px: the inner arc (radius about 150) and the
-- outer arc (about 255). `plain` is a car with no jet: three or four buttons at 84 px; `jet` adds the flight
-- buttons, all at 78 px.
HudSpec.TouchSpots = table.freeze({
	plain = table.freeze({
		size = 84,
		Honk = { -150, 6 },
		View = { -117, -114 },
		Stuck = { 18, -129 },
		Feature = { -255, 6 },
		Boost = { -222, -114 },
	}),
	jet = table.freeze({
		size = 78,
		Fly = { -150, 0 },
		Boost = { -117, -123 },
		View = { 0, -150 },
		RollL = { -255, 0 },
		RollR = { -222, -114 },
		Honk = { -147, -222 }, -- STUCK? takes this spot while the car is stuck
		Stuck = { -147, -222 },
	}),
})

-- one touch button, its key centred on 0, 0, its name under it
function HudSpec.touchKey(k: TouchKey, size: number): Node
	local half = Kit.snap(size / 2)
	return Kit.group(-60, -half, 120, size + 6 + 12, {
		Kit.keyIcon(60 - half, 0, size, k.style, k.icon, { sc = 4, flip = k.flip, name = "Key" }),
		Kit.text(0, size + 6, 120, 12, k.label, { al = "c", name = "Label", raw = true }),
	}, { name = k.id })
end

-- the buttons a car shows, placed round a jump button centred at jx, jy (layout px), for the layout test
function HudSpec.touchGroup(keys: { TouchKey }, jet: boolean, jx: number, jy: number): { Node }
	local spots = if jet then HudSpec.TouchSpots.jet else HudSpec.TouchSpots.plain
	local out = {}
	for _, k in keys do
		local spot = (spots :: any)[k.id]
		local n = HudSpec.touchKey(k, spots.size)
		n.x = Kit.snap(jx + spot[1]) + n.x
		n.y = Kit.snap(jy + spot[2]) + n.y
		n.block = true
		table.insert(out, n)
	end
	return out
end

-- where the right column must end on a touch screen: above the highest touch button
function HudSpec.touchTop(jet: boolean, jy: number): number
	local spots = if jet then HudSpec.TouchSpots.jet else HudSpec.TouchSpots.plain
	local top = math.huge
	for name, spot in spots :: any do
		if name ~= "size" then
			top = math.min(top, jy + spot[2] - spots.size / 2)
		end
	end
	return top
end

return HudSpec
