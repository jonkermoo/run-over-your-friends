--!strict
-- The UI layout test: the kit's text sums (Ui/Kit), the checker itself (Ui/Check), and every screen built with
-- the game's real content at a computer (1280 x 720 and 1920 x 1080) and a phone (844 x 390 at 2/3), failing on
-- text wider than its box, pieces overlapping or hanging out of their container, and anything on Roblox's
-- controls or in the thumbstick's area. Called from tests/run.

local Check = require("../src/shared/Ui/Check")
local DriveHud = require("../src/shared/Rules/DriveHud")
local Events = require("../src/shared/Config/Events")
local HudSpec = require("../src/shared/Ui/HudSpec")
local Kit = require("../src/shared/Ui/Kit")
local Layout = require("../src/shared/Rules/Layout")
local LayoutConfig = require("../src/shared/Config/Layout")
local Palette = require("../src/shared/Config/Palette")
local PaintConfig = require("../src/shared/Config/Paints")
local PopSpec = require("../src/shared/Ui/PopSpec")
local Products = require("../src/shared/Config/Products")
local QuestConfig = require("../src/shared/Config/Quests")
local SheetSpec = require("../src/shared/Ui/SheetSpec")
local Upgrades = require("../src/shared/Config/Upgrades")
local ServerGoals = require("../src/shared/Config/ServerGoals")
local Vehicles = require("../src/shared/Config/Vehicles")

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
	local bar = HudSpec.TopBar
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

-- the jump button's centre on a phone, layout px
local function jumpCentre(w: number, h: number): (number, number)
	local s = Layout.scale(w, h, LayoutConfig)
	local jx, jy = Layout.jumpButton(w, h, LayoutConfig)
	return jx / s, jy / s
end

local MENU: { HudSpec.MenuItem } = {
	{ id = "Garage", icon = "car", label = "GARAGE" },
	{ id = "Store", icon = "bag", label = "STORE" },
	{ id = "Goals", icon = "flag", label = "GOALS" },
	{ id = "Map", icon = "map", label = "MAP", key = "M" },
	{ id = "Invite", icon = "people", label = "INVITE" },
	{ id = "Settings", icon = "gear", label = "SETTINGS" },
}

-- every goal line the game can pin, with its biggest number filled in
local function goalTexts(): { string }
	local out = {}
	local function take(list: any)
		for _, g in list do
			if typeof(g) == "table" then
				if typeof(g.text) == "string" then
					local text = string.gsub(g.text, "{n}", "2500")
					text = string.gsub(text, "{car}", "Ice-Cream Truck")
					table.insert(out, string.upper(text))
				end
				take(g)
			end
		end
	end
	take(QuestConfig)
	take(ServerGoals)
	return out
end

-- the whole driving HUD on one screen
local function hud(
	screen: Check.Screen,
	touch: boolean,
	right: HudSpec.Right,
	extra: { Kit.Node }?,
	scale: number?,
	below: number?,
	noToasts: boolean?
): { Kit.Node }
	local items = table.clone(MENU)
	if touch then
		-- the phone's row opens from a fold key, which takes the first slot
		table.insert(items, 1, { id = "Fold", icon = "minus", label = "" })
	end
	local nodes = {
		HudSpec.cash(HudSpec.cashText(123456789, if touch then 6 else 10), touch, scale),
		HudSpec.menu(items, touch, scale),
		HudSpec.rightGroup(right, scale),
		HudSpec.rightFold(touch, scale),
		HudSpec.speed(touch),
	}
	local top = HudSpec.toastTop(touch, scale, below)
	local toasts = not noToasts
	for i, t in
		{
			{ "boom", "YOU LAUNCHED BUILDERMAN1234 300 STUDS", nil },
			{ "people", "SAM CAME!", "+$250" },
		}
	do
		if not toasts or i > (if touch then HudSpec.ToastMax.touch else HudSpec.ToastMax.desk) then
			break
		end
		local toast = HudSpec.toast(t[1], t[2], t[3], touch, HudSpec.toastRoom(screen.w))
		toast.y = top + (i - 1) * HudSpec.ToastPitch
		table.insert(nodes, Kit.anchor(toast, 0.5, 0))
	end
	for _, n in extra or {} do
		table.insert(nodes, n)
	end
	return nodes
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

	---------------------------------------------------------------- the HUD

	local function clean(name: string, nodes: { Kit.Node }, screen: Check.Screen)
		local found = Check.run(nodes, screen)
		if #found > 0 then
			print("  " .. name .. ": " .. table.concat(found, "\n    "))
		end
		check(name, #found == 0)
	end

	check("hud: cash stays whole while it fits", HudSpec.cashText(4080, 6) == "$4,080")
	check("hud: cash shortens on a phone", HudSpec.cashText(110000, 6) == "$110K")
	check("hud: short cash rounds down", HudSpec.cashText(10590, 6) == "$10.5K")
	check("hud: a computer shows millions whole", HudSpec.cashText(1234567, 10) == "$1,234,567")
	check(
		"hud: cash never outgrows its box",
		(function()
			for _, n in { 0, 9, 9999, 10000, 99999, 999999, 1e6, 12345678, 999999999, 1e12, 5e14 } do
				if #HudSpec.cashText(n, 6) > 6 or #HudSpec.cashText(n, 10) > 10 then
					return false
				end
			end
			return true
		end)()
	)

	local goals = goalTexts()
	check("hud: the game's goal lines were found", #goals >= 12)
	local function rightModel(touch: boolean, room: number, i: number): HudSpec.Right
		local v = Vehicles.List[(i - 1) % #Vehicles.List + 1]
		local list = {}
		for k = 0, 2 do
			table.insert(list, {
				icon = "flag",
				text = goals[(i + k * 7 - 1) % #goals + 1],
				value = 40,
				label = "12.5K/25.0K",
			})
		end
		return {
			touch = touch,
			room = room,
			next = {
				name = string.upper(v.name),
				color = "#9b6bff",
				value = 68,
				label = "68%",
				toGo = "$1,234,567 TO GO",
				ready = i % 5 == 0,
			},
			goals = list,
			gift = {
				text = if i % 2 == 0 then "OPEN GIFT!" else "GIFT IN 14:59",
				ready = i % 2 == 0,
			},
		}
	end
	-- the controls card lists the keys every car has; a car's own keys go on its card in the right column
	local BASE = { WASD = true, SPACE = true, V = true, H = true, T = true, M = true }
	local controlRows, carKeys = {}, {}
	for _, car in
		{
			{ feature = "JINGLE", jet = true, unstuckWait = 12 },
			{ feature = "WATER", thruster = true, unstuckWait = 12 },
		}
	do
		for _, r in DriveHud.rows(car) do
			local row = { key = r.key, label = string.upper(r.label) }
			if not BASE[r.key] then
				table.insert(carKeys, row)
			elseif #controlRows < 6 then
				table.insert(controlRows, row)
			end
		end
	end
	local padRows = {}
	for _, r in
		DriveHud.padRows({
			feature = "JINGLE",
			unstuckWait = 12,
			view = "ButtonR3",
			tutorial = true,
		})
	do
		table.insert(padRows, { pictures = #r.keys, label = string.upper(r.label) })
	end

	for _, size in
		{
			{ 1280, 720 },
			{ 1280, 712 },
			{ 1920, 1080 },
			{ 2560, 1440 },
			{ 1313, 679 },
			{ 1366, 705 },
		}
	do
		local scale = Layout.scale(size[1], size[2], LayoutConfig)
		local w, h = size[1] / scale, size[2] / scale
		local screen = deskScreen(w, h, true, scale)
		local _, oy = HudSpec.rightOrigin(false, scale)
		for i = 1, math.max(#goals, #Vehicles.List) do
			clean(
				`hud: computer {size[1]} x {size[2]}, content {i}`,
				hud(screen, false, rightModel(false, h - oy - 18, i), {
					HudSpec.controls(
						if i % 2 == 0 then padRows else controlRows,
						HudSpec.controlsRoom(w)
					),
					HudSpec.stuckHint("T", "STUCK? BACK ON THE ROAD"),
				}, scale),
				screen
			)
		end
		-- the tutorial's job card and a car card over the main panel: what doesn't fit is left out
		local m = rightModel(false, h - oy - 18, 3)
		m.tutorial = { title = "NEW HERE?", button = "START TUTORIAL" }
		m.job = {
			title = "JOB 2 OF 7",
			text = "RUN OVER 3 PEOPLE ON THE ROAD",
			value = 33,
			label = "1/3",
			reward = "+$250 WHEN DONE",
		}
		m.car = {
			title = "ROADSTER TRIAL",
			line = "2:14 LEFT",
			meters = { { value = 40, label = "JET 40%" } },
			keys = carKeys,
		}
		clean(
			`hud: computer {size[1]} x {size[2]}, job and car cards`,
			hud(screen, false, m, nil, scale),
			screen
		)
		clean(
			`hud: computer {size[1]} x {size[2]}, folded controls`,
			hud(screen, false, rightModel(false, h - oy - 18, 1), { HudSpec.keysChip("K") }, scale),
			screen
		)
	end

	local PLAIN = {
		{ id = "Honk", icon = "horn", label = "HONK", style = "y" },
		{ id = "View", icon = "eye", label = "VIEW", style = "b" },
		{ id = "Stuck", icon = "stuck", label = "STUCK?", style = "r" },
		{ id = "Feature", icon = "music", label = "JINGLE OFF", style = "w" },
		{ id = "Boost", icon = "bolt", label = "BOOST", style = "o" },
	}
	local JET = {
		{ id = "Fly", icon = "up", label = "FLY", style = "b" },
		{ id = "Boost", icon = "bolt", label = "BOOST", style = "o" },
		{ id = "View", icon = "eye", label = "VIEW", style = "w" },
		{ id = "RollL", icon = "left", label = "ROLL L", style = "w" },
		{ id = "RollR", icon = "play", label = "ROLL R", style = "w" },
		{ id = "Honk", icon = "horn", label = "HONK", style = "y" },
	}
	-- usable screens: iPhone 14 (844 x 390 with its notch), iPhone SE, a small Android, a big iPhone
	for _, size in { { 750, 390 }, { 667, 375 }, { 705, 360 }, { 840, 430 } } do
		local screen = phoneScreen(size[1], size[2], true)
		local jx, jy = jumpCentre(size[1], size[2])
		local _, oy = HudSpec.rightOrigin(true)
		for i = 1, #Vehicles.List do
			local nodes = hud(
				screen,
				true,
				rightModel(true, HudSpec.touchTop(false, jy) - oy, i),
				HudSpec.touchGroup(PLAIN, false, jx, jy)
			)
			clean(`hud: phone {size[1]} x {size[2]}, content {i}`, nodes, screen)
		end
		local t = rightModel(true, HudSpec.touchTop(false, jy) - oy, 2)
		t.tutorial = { title = "NEW HERE?", button = "START TUTORIAL" }
		clean(
			`hud: phone {size[1]} x {size[2]}, tutorial key`,
			hud(screen, true, t, HudSpec.touchGroup(PLAIN, false, jx, jy)),
			screen
		)
		local m = rightModel(true, HudSpec.touchTop(true, jy) - oy, 1)
		m.car = {
			title = "ROADSTER TRIAL",
			line = "2:14 LEFT",
			meters = { { value = 40, label = "JET 40%" } },
			hint = "HOLD FLY TO RISE",
		}
		clean(
			`hud: phone {size[1]} x {size[2]}, jet car`,
			hud(screen, true, m, HudSpec.touchGroup(JET, true, jx, jy)),
			screen
		)
	end

	---------------------------------------------------------------- the event sign and its title

	local function signNodes(
		sign: HudSpec.Sign & { rule: string? },
		touch: boolean,
		w: number,
		scale: number,
		chip: boolean
	): ({ Kit.Node }, number)
		local compact = HudSpec.signCompact(touch, w)
		local node = if chip then HudSpec.signChip(sign, compact) else HudSpec.sign(sign, compact)
		node.y = HudSpec.signTop(compact, scale)
		local out = { Kit.anchor(node, 0.5, 0) }
		local bottom = 0
		if sign.phase == "live" and not chip then
			-- the card under it, with the longest words: the rule, JOIN and a contest's lines
			local card, cardBottom = HudSpec.eventCard({
				rule = string.upper(sign.rule or ""),
				away = "12,345M AWAY",
				join = "UNIRSE",
				leader = "1ST ABCDEFGHIJKLMNOPQRST 2,310 PIECES",
				you = "YOU: 12TH OF 30",
			}, compact, scale, w, touch, w * LayoutConfig.ThumbZoneWidth)
			bottom = cardBottom
			table.insert(out, card)
		end
		return out, bottom
	end
	for _, case in
		{
			{ 1280, 720, false },
			{ 1024, 768, false },
			{ 1920, 1080, false },
			{ 1313, 679, false },
			{ 750, 390, true },
			{ 667, 375, true },
		}
	do
		local touch = case[3]
		local scale = Layout.scale(case[1], case[2], LayoutConfig)
		local w, h = case[1] / scale, case[2] / scale
		local screen = if touch
			then phoneScreen(case[1], case[2], true)
			else deskScreen(w, h, true, scale)
		local _, oy = HudSpec.rightOrigin(touch, scale)
		local room = if touch then 240 else h - oy - 18
		local ok = true
		for i, e in Events.List do
			local title = string.upper(e.title)
			for _, sign in
				{
					{ phase = "quiet", title = title, time = "IN 12:40" },
					{ phase = "warn", title = title, time = "SOON 0:45" },
					{ phase = "live", title = title, time = "12:41", rule = e.text },
				}
			do
				for _, chip in { false, true } do
					local extra, below = signNodes(sign, touch, w, scale, chip)
					-- a compact sign's card and the toasts share one place, never both at once
					local shares = below > 0 and HudSpec.cardShares(HudSpec.signCompact(touch, w))
					local nodes = hud(
						screen,
						touch,
						rightModel(touch, room, i),
						extra,
						scale,
						if shares then nil else below,
						shares
					)
					local found = Check.run(nodes, screen)
					if #found > 0 then
						ok = false
						print(
							`  sign {case[1]} x {case[2]} {title} {sign.phase}: `
								.. table.concat(found, "; ")
						)
					end
				end
			end
			local titleNode = HudSpec.eventTitle(title .. "!", string.upper(e.text), touch, w)
			local found = Check.run({ titleNode }, { w = w, h = h, zones = {} })
			-- between the HUD's columns: right of the menu's names (a computer) and left of the right column
			local left = w / 2 + titleNode.x
			local rightEdge = left + titleNode.w
			local rx = HudSpec.rightOrigin(touch, scale)
			if rightEdge > w + rx then
				table.insert(found, "title reaches the right column")
			end
			if not touch and left < HudSpec.menuOrigin(touch, scale) + 288 then
				table.insert(found, "title reaches the menu column")
			end
			if #found > 0 then
				ok = false
				print(`  title {case[1]} x {case[2]} {title}: ` .. table.concat(found, "; "))
			end
		end
		check(`sign: every event's sign and title, {case[1]} x {case[2]}`, ok)
	end

	---------------------------------------------------------------- sheets

	-- a sheet or pop-up is checked on its own: everything inside its panel, nothing overlapping
	-- a car's small picture is its factory colour
	local sameColours = true
	for id, rgb in PaintConfig.Factory do
		local hex = string.format("#%02x%02x%02x", rgb[1], rgb[2], rgb[3])
		sameColours = sameColours and Palette.CarPics[id] == hex
	end
	check("kit: car pictures are the factory colours", sameColours)

	local function sheet(name: string, node: Kit.Node)
		local found = Check.run({ node }, { w = node.w, h = node.h + 6, zones = {} })
		if #found > 0 then
			print("  " .. name .. ": " .. table.concat(found, "\n    "))
		end
		check(name, #found == 0)
		-- and it fits a phone's room under the top bar without shrinking (585 - 54 - 6 layout px)
		check(name .. " fits a phone", node.h <= 525 and node.w <= 1125 - 12)
	end

	sheet(
		"sheet: settings",
		SheetSpec.settings({
			rows = {
				{ id = "Music", icon = "music", name = "MUSIC", line = "BACKGROUND TRACKS" },
				{
					id = "Ui",
					icon = "eye",
					name = "MOSTRAR INTERFAZ",
					line = "OCULTA TODAS LAS PANTALLAS MENOS ESTA. U TAMBIÉN LO HACE",
				},
			},
			rideTitle = "QUIÉN PUEDE SUBIR A MI AUTO",
			rideWords = { "EVERYONE", "FRIENDS", "NOBODY" },
		})
	)

	-- the garage with every car, each picked in turn, in every tile state
	local kinds = { "own", "p", "o", "gy" }
	local cars = {}
	for i, v in Vehicles.List do
		table.insert(cars, {
			id = v.id,
			name = string.upper(v.name),
			color = Palette.CarPics[v.id] or "#ffffff",
			kind = kinds[i % 4 + 1],
			line = if i % 4 == 0 then "DRIVING" else "$200,000",
			locked = i % 4 == 3,
			sale = "-25%",
		})
	end
	for i, v in Vehicles.List do
		sheet(
			`sheet: garage, {v.name} picked`,
			SheetSpec.garage({
				count = "13 OF 13 CARS",
				cars = cars,
				name = string.upper(v.name),
				blurb = string.upper(v.blurb),
				stats = {
					{ label = "SPEED", on = 5 },
					{ label = "WEIGHT", on = 7 },
					{ label = "GRIP", on = 4 },
				},
				note = "ABOUT $1,234 A HIT",
			})
		)
		local base = {
			name = string.upper(v.name),
			sub = "MASTERY 3",
			blurb = string.upper(v.blurb),
			nav = "13 OF 13 OWNED",
			tabs = { "STATS", "UPGRADES", "PAINT", "DECALS" },
		}
		local function page(tab: number, extra: { [string]: any }): Kit.Node
			local m: any = table.clone(base)
			m.tab = tab
			for k, x in extra do
				m[k] = x
			end
			return SheetSpec.carPage(m)
		end
		sheet(
			`sheet: {v.name} stats`,
			page(1, {
				stats = {
					{ label = "SPEED", on = 9 },
					{ label = "ACCEL", on = 12 },
					{ label = "HANDLING", on = 20 },
					{ label = "WEIGHT", on = 3 },
				},
				lines = {
					{ text = "ABOUT $1,234 A HIT", c = "y" },
					{ text = "TOPPLES BUILDINGS", c = "o" },
				},
			})
		)
		local ups = {}
		local states = { "fitted", "buy", "lock", "stored", "poor" }
		for n, up in Upgrades.ByVehicle[v.id] or {} do
			table.insert(ups, {
				level = tostring(Upgrades.UpgradeLevel[n] or n),
				name = string.upper(up.name),
				text = string.upper(up.text),
				state = states[(i + n) % 5 + 1],
				key = "FIT $200,000",
			})
		end
		sheet(
			`sheet: {v.name} upgrades`,
			page(2, {
				mastery = "MASTERY 3: 1,820 / 12,200",
				masteryValue = 68,
				upgrades = ups,
			})
		)
		if i == 1 then
			local sw = {}
			for k, paint in PaintConfig.List do
				table.insert(sw, { id = paint.id, color = "#ff5a5a", locked = k % 3 == 0 })
			end
			check("sheet: the paints fit three rows of eight", #sw <= 24)
			sheet(
				"sheet: paint",
				page(3, {
					paintNote = "PAINTS WORK ON EVERY CAR.",
					swatches = sw,
					paintLine = "MIDNIGHT PURPLE  $25,000  ALL CARS",
					paintKey = "BUY MIDNIGHT PURPLE $25,000",
				})
			)
			local decals = { { id = "None", name = "NONE" } }
			for _, d in Upgrades.Decals do
				table.insert(decals, { id = d.id, name = "MONSTER MASH", need = "MASTERY 5" })
			end
			sheet("sheet: decals", page(4, { decals = decals }))
		end
	end

	-- the store's four pages, with the longest words the game has (Spanish where it is longer)
	local storeTabs = {
		{ label = "OFERTAS", badge = "1" },
		{ label = "DINERO" },
		{ label = "PASES" },
		{ label = "GRATIS" },
	}
	local packs = {}
	for _, pack in Products.MoneyPacks do
		table.insert(packs, {
			id = pack.key,
			icon = "cash",
			name = string.upper(pack.title),
			text = "$100,000",
			key = "R$ 1,299 (test)",
			style = "g",
			tag = pack.tag,
		})
	end
	sheet(
		"sheet: store deals",
		SheetSpec.store({
			cash = "$123,456,789",
			tabs = storeTabs,
			tab = 1,
			starter = {
				title = "PAQUETE INICIAL",
				line = "VALE $71,000. UNA VEZ POR CUENTA.",
				items = {
					{ icon = "coin", label = "$30,000" },
					{ icon = "car", color = "#9b6bff", label = "ICE-CREAM TRUCK" },
					{ icon = "car", color = "#ffd21c", label = "MONSTER TRUCK" },
				},
				off = "-50% TODAY",
				was = "R$1,299",
				price = "R$ 49 (test)",
				priceSize = 12,
				timer = "TERMINA 47:59:59",
			},
			cards = {
				packs[3],
				{
					id = "PassRoadster",
					icon = "bolt",
					name = "PASE ROADSTER",
					text = "JET, CONTROL EN EL AIRE",
					key = "OWNED (TEST)",
					style = "g",
				},
				{
					id = "Group",
					icon = "people",
					name = "PREMIO DE GRUPO",
					text = "$2,500 GRATIS",
					key = "RECLAMADO",
					style = "o",
				},
			},
		})
	)
	sheet(
		"sheet: store money",
		SheetSpec.store({ cash = "$0", tabs = storeTabs, tab = 2, cards = packs })
	)
	local passRows = {}
	for _, text in
		{
			"EL AUTO SOÑADO: JET TRASERO, CONTROL EN EL AIRE Y UN IMPULSOR. ADEMÁS, $50,000 EN EL JUEGO.",
			"DOUBLE MONEY FROM EVERY HIT.",
			"ETIQUETA VIP DORADA SOBRE TU CABEZA Y EN EL CHAT, +25% DE DINERO POR GOLPE Y LA PINTURA DORADA VIP.",
		}
	do
		table.insert(passRows, {
			id = "Pass" .. #passRows,
			icon = "bolt",
			name = "2X MONEY",
			text = text,
			key = "TEST TOGGLE",
			style = "g",
		})
	end
	sheet(
		"sheet: store passes",
		SheetSpec.store({ cash = "$0", tabs = storeTabs, tab = 3, rows = passRows })
	)

	-- pop-ups
	sheet(
		"pop: starter pack",
		PopSpec.starter({
			title = "PAQUETE INICIAL",
			note = "SOLO UNA VEZ, UNA POR CUENTA.",
			items = {
				{ icon = "coin", label = "$30,000", value = "EFECTIVO" },
				{
					icon = "car",
					color = "#9b6bff",
					label = "ICE-CREAM TRUCK",
					value = "VALE $200,000",
				},
				{ icon = "car", color = "#ffd21c", label = "BULLDOZER", value = "VALE $35,000" },
			},
			worth = "VALE $71,000",
			timer = "LA OFERTA TERMINA EN 47:59:59",
			was = "R$1,299",
			off = "-50%",
			price = "R$ 49 (TEST)",
			priceSize = 18,
			no = "NO, GRACIAS",
		})
	)
	sheet(
		"pop: can't afford",
		PopSpec.cantAfford({
			title = "TE FALTAN $199,999",
			line = "EL ICE-CREAM TRUCK CUESTA $200,000. TIENES $199,999.",
			pack = "VAULT HEIST",
			gives = "+$100,000 EN EFECTIVO",
			key = "GET IT R$ 299",
			no = "SEGUIR MANEJANDO",
		})
	)

	sheet(
		"pop: tutorial offer",
		PopSpec.tutorial({
			title = "APRENDE A DESTROZAR LA CIUDAD",
			tiles = {
				{ icon = "person", label = "ATROPELLA GENTE" },
				{ icon = "boom", label = "QUEBRE COISAS" },
				{ icon = "up", label = "TURBINE CARROS" },
			},
			line = "TERMÍNALO Y RECIBE",
			bonus = "+$2,500",
			start = "INICIAR TUTORIAL",
			startSize = 18,
			no = "NO, GRACIAS",
		})
	)
	local streakDays = {}
	for i = 1, 7 do
		table.insert(streakDays, {
			name = if i == 4 then "TODAY" else "DÍA " .. (93 + i),
			pay = "$25,000",
			icon = if i < 4 then "check" elseif i == 7 then "chest" else "coin",
			style = if i < 4 then "gy" elseif i == 4 then "o" elseif i == 7 then "y" else "p",
		})
	end
	sheet(
		"pop: daily streak",
		PopSpec.streak({
			title = "RACHA DIARIA",
			sub = "100 DIAS SEGUIDOS! VOLTE AMANHÃ PARA GANHAR $25,000",
			days = streakDays,
			prize = "GRANDE PRÊMIO",
			collect = "COBRAR $25,000",
			collectSize = 24,
		})
	)
	sheet(
		"pop: challenges",
		PopSpec.nudge({
			title = "DESAFÍOS DIARIOS",
			sub = "3 DESAFÍOS NUEVOS HOY. ¡CADA UNO QUE COMPLETES DA UN COFRE!",
			rows = { goals[1], goals[2], goals[3] },
			go = "METAS",
			later = "MÁS TARDE",
		})
	)
	sheet(
		"pop: chest",
		PopSpec.chest({
			title = "COFRE SEMANAL",
			big = "MIDNIGHT PURPLE",
			small = "¡PINTURA NUEVA Y $25,000! ÚSALA EN CUALQUIER AUTO EN EL GARAJE",
			nice = "¡GENIAL!",
		})
	)
	sheet(
		"pop: trial over",
		PopSpec.trialOver({
			title = "¡FIN DE LA PRUEBA!",
			color = "#f0475a",
			text = "VUELVE MAÑANA PARA OTRA VUELTA GRATIS. REAR JET, AIR CONTROL AND A THRUSTER, AND A LITTLE MORE TO SAY.",
			value = 2,
			label = "$199,999 / $200,000",
			pass = "CONSEGUIR PASE ROADSTER",
			passSize = 12,
			no = "SEGUIR MANEJANDO",
		})
	)
	for count = 0, 3 do
		local top = {}
		for k = 1, count do
			table.insert(top, { left = k .. "ST  WWWWWWWWWWWWWWWWWWWW", right = "123,456 GOLPES" })
		end
		local pay = {}
		for _ = 1, PopSpec.EndLines do
			table.insert(pay, { left = "BATIDAS NO CARRO-FORTE x12", right = "+$125,000" })
		end
		sheet(
			"pop: event end with a top " .. count,
			PopSpec.eventEnd({
				title = "RESULTADOS: DEMOLITION DERBY",
				headline = "¡QUEDASTE 12TH DE 40!",
				top = top,
				lines = pay,
				total = "+$1,250,000",
				totalLabel = "TOTAL",
				next = "PRÓXIMO: CAMINHÃO CHEFÃO EM 12:31",
				nice = "¡GENIAL!",
			})
		)
	end
	sheet(
		"pop: first goal claim",
		PopSpec.claim({
			title = "FIRST GOAL DONE!",
			sub = "ATROPELLASTE A 10 PERSONAS. ¡HAY MÁS METAS EN METAS!",
			key = "RESGATAR $2,500",
			keySize = 24,
		})
	)
	-- pieces without a panel of their own, or over another sheet: measured alone
	for name, node in
		{
			["new ride"] = PopSpec.newRide({
				title = "¡AUTO NUEVO!",
				sub = "ICE-CREAM TRUCK É SEU! ABRA A GARAGEM PARA DIRIGIR. E MAIS UM POUCO DE TEXTO AQUI.",
				note = "VUELVE MAÑANA: EL DÍA 2 PAGA $25,000",
				key = "¡GENIAL!",
			}),
			["tour box"] = PopSpec.tour({
				step = "TUTORIAL 5/6",
				title = "PRÓXIMO CARRO: ICE-CREAM TRUCK",
				text = "TIENES $199,999 DE $200,000. ¡SIGUE ATROPELLANDO GENTE PARA COMPRARLO! Y UN POCO MÁS DE TEXTO PARA LLENAR.",
				next = "SIGUIENTE",
			}),
			tip = PopSpec.tip({
				tag = "TIP",
				text = "AIM WITH THE MOUSE, HOLD THE LEFT BUTTON (OR G) TO BLAST PEOPLE OFF THEIR FEET. AND SOME MORE.",
			}, false),
			["tip, phone"] = PopSpec.tip({
				tag = "DICA",
				text = "TAP JINGLE TO TURN THE TUNE ON OR OFF. WHILE IT PLAYS, EVERYONE WANTS ICE CREAM.",
			}, true),
			cheer = PopSpec.cheer({
				title = "¡AUTO NUEVO!",
				sub = "ICE-CREAM TRUCK É SEU! ABRA A GARAGEM PARA DIRIGIR.",
				size = 48,
			}, false),
			["cheer, long"] = PopSpec.cheer({
				title = "ICE-CREAM TRUCK MASTERY 10",
				sub = "EVERYONE GETS DOUBLE MONEY FOR THE NEXT TEN MINUTES, SO GO AND WRECK THE CITY NOW!",
				size = 24,
			}, false),
			["cheer, phone"] = PopSpec.cheer({
				title = "ICE-CREAM TRUCK MASTERY 10",
				sub = "UNLOCKED: HOT HATCH KIT + FLAMES DECAL, AND A LITTLE MORE TO SAY HERE",
				size = 18,
			}, true),
		}
	do
		sheet("piece: " .. name, node)
	end

	-- the goals sheet: every kind of row, the longest lines
	local goalTabs = {
		{ label = "DESAFÍOS", badge = "3" },
		{ label = "REGALOS", badge = "!" },
		{ label = "SERVIDOR" },
		{ label = "POR HORA" },
		{ label = "DIARIAS" },
	}
	local goalRows = {}
	for i, text in goals do
		table.insert(goalRows, {
			id = "Hourly" .. i,
			icon = "clock",
			kind = if i % 3 == 0 then "own" else "p",
			text = text,
			value = 40,
			label = "12.5K/25.0K",
			chip = if i % 3 == 0 then "HECHA" else nil,
			pin = if i % 3 == 1 then "b" elseif i % 3 == 2 then "o" else nil,
		})
	end
	sheet(
		"sheet: goals, hourly",
		SheetSpec.goals({
			sub = "MÁX. 3 FIJADAS",
			tabs = goalTabs,
			tab = 4,
			sections = { { head = "POR HORA", right = "NUEVAS EN 59:59", rows = goalRows } },
		})
	)
	sheet(
		"sheet: goals, challenges",
		SheetSpec.goals({
			sub = "12 / 16 HECHAS",
			tabs = goalTabs,
			tab = 1,
			sections = {
				{
					head = "DESAFÍOS",
					right = "NUEVAS EN 23H 59M",
					rows = {
						{
							id = "OpenDaily",
							icon = "chest",
							kind = "o",
							text = "COFRE DIARIO X3: DINERO, O UNA PINTURA EXCLUSIVA DE COFRE (15% DE PROBABILIDAD)",
							key = "ABRIR COFRE",
						},
						{
							id = "A",
							icon = "flag",
							kind = "p",
							text = "FLATTEN 30 PEOPLE IN THE ICE-CREAM TRUCK",
							value = 33,
							label = "10/30",
							prize = "chest",
						},
						{
							id = "B",
							icon = "check",
							kind = "own",
							text = "LAND A 360",
							chip = "HECHO",
						},
					},
				},
				{ head = "ESTA SEMANA", right = "TERMINA EN 6D 23H", rows = {} },
			},
		})
	)
	sheet(
		"sheet: goals, gifts",
		SheetSpec.goals({
			sub = "0 / 16 DONE",
			tabs = goalTabs,
			tab = 2,
			sections = {
				{
					head = "REGALOS POR JUGAR",
					rows = {
						{
							id = "Gift1",
							icon = "check",
							kind = "own",
							text = "REGALO 5 MIN: $500",
							chip = "RECLAMADO",
						},
						{
							id = "ClaimGift",
							icon = "gift",
							kind = "o",
							text = "REGALO 10 MIN: PINTURA MIDNIGHT PURPLE",
							key = "RECLAMAR",
							keyStyle = "g",
						},
						{
							id = "Gift3",
							icon = "gift",
							kind = "p",
							text = "REGALO 15 MIN: $2,500",
							chip = "14:59",
						},
					},
				},
			},
			note = "VUELVE MAÑANA: EL DÍA 2 PAGA $500",
		})
	)

	sheet(
		"sheet: city map",
		SheetSpec.cityMap({
			sub = "HAZ CLIC EN UN PUNTO PARA VER QUIÉN ES",
			legend = {
				{ icon = "arrowme", label = "TÚ" },
				{ icon = "pinf", label = "AMIGO" },
				{ icon = "pinw", label = "JUGADOR" },
				{ icon = "crown", label = "LÍDER DEL EVENTO" },
				{ icon = "trophy", label = "EVENTO EN VIVO" },
				{ box = "#9b6bff", label = "TELETRANSPORTE" },
			},
			me = "YO",
			teleport = "TELETRANSPORTE",
		})
	)
end
