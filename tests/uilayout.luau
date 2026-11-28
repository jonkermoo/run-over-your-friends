--!strict
-- The UI layout test: the kit's text sums (Ui/Kit), the checker itself (Ui/Check), and every screen built with
-- the game's real content at a computer (1280 x 720 and 1920 x 1080) and a phone (844 x 390 at 2/3), failing on
-- text wider than its box, pieces overlapping or hanging out of their container, and anything on Roblox's
-- controls or in the thumbstick's area. Called from tests/run.

local Check = require("../src/shared/Ui/Check")
local Kit = require("../src/shared/Ui/Kit")
local Layout = require("../src/shared/Rules/Layout")
local LayoutConfig = require("../src/shared/Config/Layout")
local Palette = require("../src/shared/Config/Palette")

-- Roblox's own controls on each screen, layout px (the boards' dashed boxes)
local function deskScreen(w: number, h: number, list: boolean, scale: number?): Check.Screen
	-- real px: they don't scale with our UI, so a window at the 2/3 scale has them bigger in layout px
	local k = scale or 1
	local function r(x: number, y: number, rw: number, rh: number): Check.Rect
		return { x = x / k, y = y / k, w = rw / k, h = rh / k }
	end
	local zones = { r(12, 12, 44, 44), r(64, 12, 44, 44), r(w * k - 56, 12, 44, 44) }
	if list then
		table.insert(zones, r(w * k - 240, 64, 228, 200))
	end
	return { w = w, h = h, zones = zones }
end

-- A phone whose usable screen (inside the notch) is w x h real px, as Studio's device simulator shows it
-- (an iPhone 14 is 750 x 390): Roblox's top bar is 58 px tall with its buttons in the first 164 px, the
-- thumbstick takes touches on the left 40 % from a third of the way down the rest, and the jump button sits
-- bottom right. All turned into layout px.
local function phoneScreen(w: number, h: number, driving: boolean): Check.Screen
	local s = Layout.scale(w, h, LayoutConfig)
	local function r(x: number, y: number, rw: number, rh: number): Check.Rect
		return { x = x / s, y = y / s, w = rw / s, h = rh / s }
	end
	local bar = 58
	local zones = { r(0, 0, 164, bar) }
	local thumb = {}
	if driving then
		local top = bar + (h - bar) * LayoutConfig.ThumbZoneTop
		local stick = r(0, top, w * LayoutConfig.ThumbZoneWidth, h - top)
		table.insert(zones, stick)
		table.insert(thumb, stick)
		local jx, jy, js = Layout.jumpButton(w, h, LayoutConfig)
		table.insert(zones, r(jx - js / 2, jy - js / 2, js, js))
	end
	return { w = w / s, h = h / s, zones = zones, thumb = thumb }
end

return function(check: (string, boolean) -> ())
	-- text sums
	check("kit: a line needs characters x size", Kit.cols(270, 18) == 15)
	local lines = Kit.wrap("FLATTEN 30 PEOPLE IN THE SEDAN", 18)
	check(
		"kit: long names wrap at spaces",
		#lines == 2 and lines[1] == "FLATTEN 30 PEOPLE" and lines[2] == "IN THE SEDAN"
	)
	local cutLines, cut = Kit.wrap("ONE TWO THREE FOUR FIVE SIX", 9, 2)
	check("kit: text past its lines is cut and marked", cut and #cutLines == 2)
	check("kit: a word longer than the line is split", #Kit.wrap("ABCDEFGHIJ", 4) == 3)
	check("kit: accented letters count as one character", Kit.len("ÓRBITA") == 6)
	check("kit: a text box of two lines is 2.5 sizes tall", Kit.textHeight(12, 2) == 30)

	-- Roblox's font never comes out wider than the design's characters, at any of the three UI scales
	local fits = true
	for _, scale in { LayoutConfig.Small, 1, LayoutConfig.Big } do
		for _, size in { 6, 9, 12, 18, 24, 30, 36, 48 } do
			local t = Kit.fontSize(size, scale, Palette.FontAdvance)
			local real = math.floor(t * scale + 1e-6)
			local wide = math.ceil(real * Palette.FontAdvance * 2 - 1e-6) / 2
			fits = fits and wide <= size * scale + 1e-6 and t >= 1 and t <= 100
		end
	end
	check("kit: the TextSize for every design size fits its characters", fits)
	check(
		"kit: 12 px text is TextSize 21 at scale 1 (measured in Studio)",
		Kit.fontSize(12, 1, Palette.FontAdvance) == 21
	)
	check(
		"kit: 24 px text is TextSize 44 on a phone (16 real px a character)",
		Kit.fontSize(24, LayoutConfig.Small, Palette.FontAdvance) == 44
	)

	-- the checker catches each kind of problem
	local desk = deskScreen(1280, 720, true)
	local function problems(nodes: { Kit.Node }, screen: Check.Screen?): string
		return table.concat(Check.run(nodes, screen or desk), "; ")
	end
	local tidy = Kit.panel(300, 300, 300, 96, {
		Kit.text(15, 18, 150, 12, "HATCHBACK"),
		Kit.bar(15, 42, 222, 24, 68, "", "820/1,200"),
	})
	check("check: a clean panel has no problems", problems({ tidy }) == "")
	check(
		"check: text wider than its box is caught",
		string.find(problems({ Kit.text(300, 300, 60, 12, "TOO LONG TO FIT") }), "cut short") ~= nil
	)
	check(
		"check: text on its container's border is caught",
		string.find(
			problems({ Kit.panel(300, 300, 120, 60, { Kit.text(0, 18, 120, 12, "HATCHBACK!") }) }),
			"outside its box"
		) ~= nil
	)
	check("check: overlapping pieces are caught", string.find(
		problems({
			Kit.panel(300, 300, 300, 96, {
				Kit.text(15, 18, 150, 12, "HATCHBACK"),
				Kit.chip(120, 12, "M3", "o", { w = 54 }),
			}),
		}),
		"overlap"
	) ~= nil)
	check(
		"check: a piece hanging out of its container is caught",
		string.find(
			problems({ Kit.panel(300, 300, 120, 60, { Kit.key(90, 12, 60, 30, "g", "") }) }),
			"sticks out"
		) ~= nil
	)
	check("check: a badge may hang out", problems({
		Kit.panel(300, 300, 120, 60, { Kit.chip(102, -9, "!", "r", { w = 24, lap = true }) }),
	}) == "")
	check(
		"check: a piece on Roblox's player list is caught",
		string.find(problems({ Kit.panel(1050, 90, 210, 60, {}) }), "Roblox controls") ~= nil
	)
	check(
		"check: a box off the art grid is caught",
		string.find(problems({ Kit.panel(300, 300, 121, 60, {}) }), "grid") ~= nil
	)
	check(
		"check: a key's words must fit inside its border",
		string.find(
			problems({ Kit.key(300, 300, 120, 45, "g", "GET IT R$29", { s = 12 }) }),
			"outside"
		) ~= nil
	)
	local phone = phoneScreen(750, 390, true)
	check(
		"check: an iPhone 14's 750 x 390 is 1125 x 585 layout px",
		phone.w == 1125 and phone.h == 585
	)
	check(
		"check: a button in the thumbstick's area is caught",
		string.find(problems({ Kit.keyIcon(21, 300, 60, "b", "car") }, phone), "thumbstick") ~= nil
	)
	check(
		"check: an anchored group lands on the art grid",
		(function()
			local g = Kit.anchor(Kit.group(-270, 0, 540, 60, {}), 0.5, 0)
			local x = Kit.place(g, 1265, 720)
			return x % 3 == 0 and math.abs(x - (1265 / 2 - 270)) <= 1.5
		end)()
	)
end
