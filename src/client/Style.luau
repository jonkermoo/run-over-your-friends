--!strict
-- One look for every screen, "Pixel Arcade": sky-blue stepped panels, chunky pixel keys with a dark bottom lip,
-- Press Start 2P text and 12 x 12 pixel icons. Screens are laid out as plain node trees (Shared.Ui.Kit, checked by
-- tests/uilayout) and Style.build turns a tree into instances; the setters below change what a built piece shows.
-- Boxes are drawn from plain frames on the 3 px art grid (exact at every UI scale, any colour, nothing to load);
-- icons, the panel dot grid and the sign's bulbs come from images (Config/Icons). Every colour and number comes
-- from Config/Palette.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local LayoutRules = require(ReplicatedStorage.Shared.Rules.Layout)
local Loc = require(ReplicatedStorage.Shared.Loc)
local P = require(ReplicatedStorage.Shared.Config.Palette)

local Style = {}

Style.P = P
Style.Kit = Kit

---------------------------------------------------------------------------------------------------------------
-- palette

local function hex(n: number): Color3
	return Color3.fromRGB(bit32.rshift(n, 16) % 256, bit32.rshift(n, 8) % 256, n % 256)
end

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local pal: { [string]: Color3 } = {}
for name, n in P.Colours do
	pal[name] = hex(n)
end
local INK = pal.ink
local textColours: { [string]: Color3 } = {}
for name, n in P.Text do
	textColours[name] = hex(n)
end

-- a colour by name: a text colour ("w", "y", "o", "p", "g", "r", "ink", "dim"), a palette colour, "#rrggbb", or
-- "tx" (the text colour of the key, chip or tile the piece sits in)
local function colourOf(c: string?, tx: Color3?): Color3
	if not c then
		return WHITE
	elseif c == "tx" then
		return tx or INK
	elseif string.sub(c, 1, 1) == "#" then
		return Color3.fromHex(c)
	end
	return textColours[c] or pal[c] or WHITE
end
Style.colour = colourOf

-- the palette by name, plus the names screens built with the older kit still use
Style.colors = table.freeze({
	ink = pal.ink,
	white = pal.white,
	sky1 = pal.sky1,
	sky2 = pal.sky2,
	skyD = pal.skyD,
	skyDD = pal.skyDD,
	pale = pal.pale,
	yellow = pal.yellow,
	orange = pal.orange,
	red = pal.red,
	green = pal.green,
	blue = pal.blue,
	-- older names
	slate = pal.sky2,
	slateDeep = pal.skyDD,
	slateLine = pal.ink,
	steel = hex(P.Keys.gy[1]),
	mist = pal.pale,
	amber = pal.orange,
	purple = pal.blue,
	gold = pal.yellow,
	done = hex(P.Tiles.own[1]),
	blueLight = pal.pale,
	greenLight = hex(P.Text.g),
	redLight = hex(P.Text.r),
	amberLight = pal.yellow,
	purpleLight = pal.pale,
	goldLight = pal.yellow,
	greenDark = hex(P.Keys.g[2]),
	amberDark = hex(P.Keys.o[2]),
	goldDark = hex(P.Keys.y[2]),
	panel = pal.sky2,
	panelTop = pal.sky1,
	card = pal.skyD,
	edge = pal.ink,
	text = pal.white,
	dim = pal.pale,
	pink = pal.orange,
	money = pal.yellow,
	grey = hex(P.Keys.gy[1]),
	billEdge = pal.green,
	billInk = hex(P.Keys.g[2]),
	prize = pal.orange,
})
local C = Style.colors

-- a colour mixed toward white (share > 0) or black (share < 0)
function Style.shade(c: Color3, share: number): Color3
	return if share >= 0 then c:Lerp(WHITE, share) else c:Lerp(BLACK, -share)
end

local ARCADE = Font.fromEnum(Enum.Font.Arcade)
Style.font = ARCADE
Style.fonts = table.freeze({ display = ARCADE, heavy = ARCADE, bold = ARCADE, medium = ARCADE })
local F = Style.fonts

---------------------------------------------------------------------------------------------------------------
-- the screen: one snapped scale for every ScreenGui (Rules/Layout.scale), and the screen's size in layout px

local player = Players.LocalPlayer
local currentScale = 1
local screenW, screenH = LayoutConfig.Desk[1], LayoutConfig.Desk[2]
local fitted: { UIScale } = {}
local listeners: { () -> () } = {}
local relayoutText: () -> ()
local refreshIcons: () -> ()
local placePins: () -> ()

-- an empty full-screen gui to read the screen's size from (the same area every kit gui covers)
local probe = Instance.new("ScreenGui")
probe.Name = "ScreenProbe"
probe.ResetOnSpawn = false
probe.IgnoreGuiInset = true
probe.Parent = player:WaitForChild("PlayerGui")

local function refreshScreen()
	local size = probe.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		local cam = workspace.CurrentCamera
		if not cam then
			return
		end
		size = cam.ViewportSize
	end
	local scale = LayoutRules.scale(size.X, size.Y, LayoutConfig)
	local w, h = size.X / scale, size.Y / scale
	if scale == currentScale and w == screenW and h == screenH then
		return
	end
	local rescaled = scale ~= currentScale
	currentScale, screenW, screenH = scale, w, h
	for _, s in fitted do
		s.Scale = scale
	end
	if rescaled then
		relayoutText()
		refreshIcons()
	end
	placePins()
	for _, fn in listeners do
		task.spawn(fn)
	end
end
probe:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshScreen)

-- the shared UI scale: offsets in the UI are layout px; AbsoluteSize, AbsolutePosition and camera points are
-- real px, so divide those by this before using them as offsets
function Style.scale(): number
	return currentScale
end

-- the screen in layout px (the whole screen, Roblox's top bar included)
function Style.screen(): (number, number)
	return screenW, screenH
end

-- run fn whenever the screen's size or scale changes
function Style.onLayout(fn: () -> ())
	table.insert(listeners, fn)
end

-- touch screens get the phone layout (Roblox's thumbstick and jump button need room)
function Style.touch(): boolean
	return UserInputService.TouchEnabled
end

-- draw this ScreenGui at the shared scale
function Style.fit(gui: ScreenGui)
	local s = Instance.new("UIScale")
	s.Name = "ScreenFit"
	s.Scale = currentScale
	s.Parent = gui
	table.insert(fitted, s)
end

-- a full-screen gui for kit pieces: layout px from the screen's top left, pieces stacked in build order
function Style.gui(name: string, order: number?): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order or 0
	Style.fit(gui)
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

-- Built pieces keep their state in tables keyed by instance; the entry goes when the piece is destroyed.
local function track<K, V>(registry: { [K]: V }, obj: K, state: V)
	registry[obj] = state;
	(obj :: any).Destroying:Connect(function()
		registry[obj] = nil
	end)
end

-- keep a piece at a spot measured from a share of the screen (0 left / top, 0.5 the middle, 1 right / bottom),
-- on the art-pixel grid, whatever the screen's size
type Pin = { ax: number, ay: number, x: number, y: number }
local pins: { [GuiObject]: Pin } = {}

local function placePin(obj: GuiObject, pin: Pin)
	obj.Position =
		UDim2.fromOffset(Kit.snap(pin.ax * screenW + pin.x), Kit.snap(pin.ay * screenH + pin.y))
end

function placePins()
	for obj, pin in pins do
		placePin(obj, pin)
	end
end

function Style.pin(obj: GuiObject, ax: number, ay: number, x: number, y: number)
	local pin = { ax = ax, ay = ay, x = x, y = y }
	if pins[obj] then
		pins[obj] = pin
	else
		track(pins, obj, pin)
	end
	placePin(obj, pin)
end

-- the HUD pieces at the screen's edges that pointers must stay off (Rules/Clear), as real-pixel boxes;
-- pieces that aren't showing are left out
local KEEP_CLEAR = { "Controls", "Speed" }
function Style.keepClear(): { { x: number, y: number, w: number, h: number } }
	local out = {}
	local hud = player:FindFirstChild("PlayerGui") and player.PlayerGui:FindFirstChild("Hud")
	if not hud then
		return out
	end
	for _, name in KEEP_CLEAR do
		local g = hud:FindFirstChild(name)
		if g and g:IsA("GuiObject") and g.Visible and g.AbsoluteSize.X > 0 then
			local p, s = g.AbsolutePosition, g.AbsoluteSize
			table.insert(out, { x = p.X, y = p.Y, w = s.X, h = s.Y })
		end
	end
	return out
end

-- a sheet (Garage, Store, Goals, Settings or the city map) is open over the screen
function Style.sheetOpen(): boolean
	local pg = player:FindFirstChild("PlayerGui")
	if not pg then
		return false
	end
	local hud = pg:FindFirstChild("Hud")
	local goals = pg:FindFirstChild("Goals")
	local settings = pg:FindFirstChild("Settings")
	for _, g in
		{
			hud and hud:FindFirstChild("Garage"),
			hud and hud:FindFirstChild("Store"),
			goals and goals:FindFirstChild("GoalsSheet"),
			settings and settings:FindFirstChild("SettingsSheet"),
			pg:FindFirstChild("CityMap")
				and (pg:FindFirstChild("CityMap") :: Instance):FindFirstChild("Sheet"),
		}
	do
		if g and g:IsA("GuiObject") and g.Visible then
			return true
		end
	end
	return false
end

-- The middle of the screen is shared by the big callouts (tutorial cheers, SERVER GOAL, DEMOLISHED!, contest
-- winners). Each one asks for the stage for `hold` seconds and is told how long to wait, so they come one
-- after another instead of landing on top of each other; combo shouts skip while one is up.
local stageFree = 0
function Style.stage(hold: number): number
	local now = os.clock()
	local start = math.max(now, stageFree)
	stageFree = start + hold + Callouts.StageGap
	return start - now
end

function Style.stageBusy(): boolean
	return os.clock() < stageFree
end

-- the scale for world labels (BillboardGuis): they shrink with the UI but stay readable
function Style.billboardScale(): number
	return math.max(currentScale, LayoutConfig.BillboardMinScale)
end

---------------------------------------------------------------------------------------------------------------
-- frames

local B = P.Border
local Z_FACE, Z_BAND, Z_BORDER, Z_CHILD = 1, 2, 5, 10

local function rect(
	parent: Instance,
	name: string,
	color: Color3,
	pos: UDim2,
	size: UDim2,
	z: number,
	transparency: number?
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Position = pos
	f.Size = size
	f.ZIndex = z
	f.Parent = parent
	return f
end

local function holder(parent: Instance, n: Kit.Node, class: string?): GuiObject
	local f = Instance.new(class or "Frame") :: GuiObject
	f.Name = n.name or (string.upper(string.sub(n.kind, 1, 1)) .. string.sub(n.kind, 2))
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(n.x, n.y)
	f.Size = UDim2.fromOffset(n.w, n.h)
	if f:IsA("TextButton") then
		f.Text = ""
		f.AutoButtonColor = false
	end
	f.Parent = parent
	return f
end

-- the 3 px ink border of a stepped box: four strips that stop short of the cut corners and, on two-step boxes,
-- the ink pixel on each corner's diagonal
local function border(parent: Instance, step: number)
	local c = B * step
	rect(parent, "BorderT", INK, UDim2.fromOffset(c, 0), UDim2.new(1, -2 * c, 0, B), Z_BORDER)
	rect(parent, "BorderB", INK, UDim2.new(0, c, 1, -B), UDim2.new(1, -2 * c, 0, B), Z_BORDER)
	rect(parent, "BorderL", INK, UDim2.fromOffset(0, c), UDim2.new(0, B, 1, -2 * c), Z_BORDER)
	rect(parent, "BorderR", INK, UDim2.new(1, -B, 0, c), UDim2.new(0, B, 1, -2 * c), Z_BORDER)
	if step >= 2 then
		local one = UDim2.fromOffset(B, B)
		rect(parent, "CornerTL", INK, UDim2.fromOffset(B, B), one, Z_BORDER)
		rect(parent, "CornerTR", INK, UDim2.new(1, -2 * B, 0, B), one, Z_BORDER)
		rect(parent, "CornerBL", INK, UDim2.new(0, B, 1, -2 * B), one, Z_BORDER)
		rect(parent, "CornerBR", INK, UDim2.new(1, -2 * B, 1, -2 * B), one, Z_BORDER)
	end
end

local INSET = UDim2.fromOffset(B, B)
local INNER = UDim2.new(1, -2 * B, 1, -2 * B)

-- a strip across the inside of a box: `at` px from the top (or from the bottom when negative), `h` px tall
local function band(
	parent: Instance,
	name: string,
	color: Color3,
	at: number,
	h: number,
	a: number?
): Frame
	local pos = if at >= 0 then UDim2.fromOffset(B, at) else UDim2.new(0, B, 1, at)
	return rect(parent, name, color, pos, UDim2.new(1, -2 * B, 0, h), Z_BAND, a)
end

---------------------------------------------------------------------------------------------------------------
-- blinking (picked-item brackets, "SOON"): one loop turns every registered piece on and off together

local blinkers: { [GuiObject]: boolean } = {}
task.spawn(function()
	local on = true
	while true do
		task.wait(P.BlinkTime)
		on = not on
		for obj in blinkers do
			obj.Visible = on
		end
	end
end)

---------------------------------------------------------------------------------------------------------------
-- text

local UPPER = {
	["á"] = "Á",
	["à"] = "À",
	["â"] = "Â",
	["ã"] = "Ã",
	["é"] = "É",
	["ê"] = "Ê",
	["í"] = "Í",
	["ó"] = "Ó",
	["ô"] = "Ô",
	["õ"] = "Õ",
	["ú"] = "Ú",
	["ü"] = "Ü",
	["ñ"] = "Ñ",
	["ç"] = "Ç",
}

-- the kit's copy is all capitals
function Style.upper(s: string): string
	return (string.gsub(string.upper(s), "[\195][\128-\191]", UPPER))
end

type TextState = {
	box: Frame,
	w: number,
	h: number,
	size: number,
	zoom: number, -- big text is laid out at half size and scaled up
	color: Color3,
	outline: boolean,
	align: string,
	maxLines: number,
	vcenter: boolean,
	strike: boolean,
	text: string,
	labels: { TextLabel },
	drops: { TextLabel },
	strikes: { Frame },
}
local texts: { [Instance]: TextState } = {}

local ALIGN = {
	l = Enum.TextXAlignment.Left,
	c = Enum.TextXAlignment.Center,
	r = Enum.TextXAlignment.Right,
}

local function lineLabel(st: TextState, list: { TextLabel }, i: number, drop: boolean): TextLabel
	local l = list[i]
	if not l then
		l = Instance.new("TextLabel")
		l.Name = if drop then "Drop" else "Line"
		l.BackgroundTransparency = 1
		l.FontFace = ARCADE
		l.AutoLocalize = false
		l.TextWrapped = false
		l.TextYAlignment = Enum.TextYAlignment.Top
		l.ZIndex = if drop then 1 else 2
		l.Parent = st.box
		if st.outline and not drop then
			local s = Instance.new("UIStroke")
			s.Name = "Outline"
			s.Color = INK
			s.LineJoinMode = Enum.LineJoinMode.Miter
			s.Parent = l
		end
		list[i] = l
	end
	return l
end

local function renderText(st: TextState)
	local size = st.size
	local scale = currentScale * st.zoom
	local lines = Kit.textLines({
		kind = "text",
		x = 0,
		y = 0,
		w = st.w,
		h = st.h,
		text = st.text,
		size = size,
		lines = st.maxLines,
	})
	local textSize = Kit.fontSize(size, scale, P.FontAdvance)
	local real = math.floor(textSize * scale + 1e-6)
	local lineBox = real / scale
	local capMid = (P.FontCapTop + P.FontCapBottom) / 2 * lineBox
	local multi = st.maxLines > 1
	local pitch = size * Kit.LINE
	local used = if multi then #lines * pitch else size
	local top = if st.vcenter then (st.h - used) / 2 else 0
	if multi then
		top += (pitch - size) / 2
	end
	local dropBy = math.round(size * P.TextDrop)
	for i, line in lines do
		local y = math.round(top + (i - 1) * pitch + size * 7 / 16 - capMid)
		local l = lineLabel(st, st.labels, i, false)
		l.Text = line
		l.TextSize = textSize
		l.TextColor3 = st.color
		l.TextXAlignment = ALIGN[st.align] or Enum.TextXAlignment.Left
		l.Position = UDim2.fromOffset(0, y)
		l.Size = UDim2.new(1, 0, 0, math.ceil(lineBox) + 1)
		l.Visible = true
		local stroke = l:FindFirstChild("Outline") :: UIStroke?
		if stroke then
			stroke.Thickness = size * P.TextOutline
		end
		if st.outline then
			local d = lineLabel(st, st.drops, i, true)
			d.Text = line
			d.TextSize = textSize
			d.TextColor3 = INK
			d.TextXAlignment = l.TextXAlignment
			d.Position = UDim2.fromOffset(0, y + dropBy)
			d.Size = l.Size
			d.Visible = true
		end
		if st.strike then
			local s = st.strikes[i]
			if not s then
				s = rect(st.box, "Strike", st.color, UDim2.new(), UDim2.new(), 3)
				st.strikes[i] = s
			end
			local wide = Kit.len(line) * size
			local x = if st.align == "c"
				then (st.w - wide) / 2
				elseif st.align == "r" then st.w - wide
				else 0
			s.BackgroundColor3 = st.color
			s.Position = UDim2.fromOffset(
				math.round(x),
				math.round(top + (i - 1) * pitch + size * 7 / 16 - B / 2)
			)
			s.Size = UDim2.fromOffset(wide, B)
			s.Visible = true
		end
	end
	for i = #lines + 1, math.max(#st.labels, #st.drops, #st.strikes) do
		if st.labels[i] then
			st.labels[i].Visible = false
		end
		if st.drops[i] then
			st.drops[i].Visible = false
		end
		if st.strikes[i] then
			st.strikes[i].Visible = false
		end
	end
end

function relayoutText()
	for _, st in texts do
		renderText(st)
	end
end

-- a text box in parent at x, y, w wide: `text` at design size `size`
local function newText(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	size: number,
	text: string,
	color: Color3,
	o: {
		outline: boolean?,
		align: string?,
		lines: number?,
		vcenter: boolean?,
		strike: boolean?,
		h: number?,
		name: string?,
		blink: boolean?,
	}?
): Frame
	local lines = (o and o.lines) or 1
	local h = (o and o.h) or Kit.textHeight(size, lines)
	local zoom = if Kit.fontSize(size, 1, P.FontAdvance) >= P.FontMax then 2 else 1
	local f = Instance.new("Frame")
	f.Name = (o and o.name) or "Text"
	f.BackgroundTransparency = 1
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w / zoom, h / zoom)
	f.Parent = parent
	if zoom ~= 1 then
		local s = Instance.new("UIScale")
		s.Name = "Zoom"
		s.Scale = zoom
		s.Parent = f
	end
	local st: TextState = {
		box = f,
		w = w / zoom,
		h = h / zoom,
		size = size / zoom,
		zoom = zoom,
		color = color,
		outline = not (o and o.outline == false),
		align = (o and o.align) or "l",
		maxLines = lines,
		vcenter = (o and o.vcenter) or false,
		strike = (o and o.strike) or false,
		text = Style.upper(text),
		labels = {},
		drops = {},
		strikes = {},
	}
	if o and o.blink then
		local inner = Instance.new("Frame")
		inner.Name = "Blink"
		inner.BackgroundTransparency = 1
		inner.Size = UDim2.fromScale(1, 1)
		inner.Parent = f
		st.box = inner
		track(blinkers, inner, true)
	end
	track(texts, f, st)
	renderText(st)
	return f
end

-- change what a built text piece says (drawn in capitals, wrapped to its box)
function Style.setText(obj: Instance, text: string)
	local st = texts[obj]
	if not st then
		return
	end
	local upper = Style.upper(text)
	if upper ~= st.text then
		st.text = upper
		renderText(st)
	end
end

function Style.getText(obj: Instance): string
	local st = texts[obj]
	return if st then st.text else ""
end

-- recolour a built text piece: a colour name (see Style.colour) or a Color3
function Style.setTextColour(obj: Instance, color: string | Color3)
	local st = texts[obj]
	if not st then
		return
	end
	st.color = if typeof(color) == "Color3" then color else colourOf(color)
	renderText(st)
end

-- fade a built text piece (0 solid, 1 gone)
function Style.setTextTransparency(obj: Instance, t: number)
	local st = texts[obj]
	if not st then
		return
	end
	for _, list in { st.labels, st.drops } do
		for _, l in list do
			l.TextTransparency = t
			local stroke = l:FindFirstChild("Outline") :: UIStroke?
			if stroke then
				stroke.Transparency = t
			end
		end
	end
	for _, s in st.strikes do
		s.BackgroundTransparency = t
	end
end

-- a text piece made on the spot (callouts and other text that isn't part of a screen's tree); o as Kit.text
function Style.text(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	size: number,
	text: string,
	o: { [string]: any }?
): Frame
	return newText(parent, x, y, w, size, text, colourOf((o and o.c) or "w"), {
		outline = not (o and o.ol == false),
		align = o and o.al,
		lines = o and o.lines,
		vcenter = o and o.vc,
		strike = o and o.strike,
		name = o and o.name,
	})
end

---------------------------------------------------------------------------------------------------------------
-- icons

local iconSizes: { [ImageLabel]: number } = {}

-- whole real pixels per art pixel draw crisp; anything else is smoothed so the pixels stay even
local function resample(img: ImageLabel, px: number)
	local real = px * currentScale / P.IconArt
	img.ResampleMode = if math.abs(real - math.round(real)) < 0.01
		then Enum.ResamplerMode.Pixelated
		else Enum.ResamplerMode.Default
end

function refreshIcons()
	for img, px in iconSizes do
		resample(img, px)
	end
end

-- names the older kit's sheet used
local OLD_ICONS: { [string]: string } = {
	carBlue = "car",
	carGold = "car",
	carMist = "car",
	bill = "cash",
	cone = "flag",
	flagWhite = "flag",
	giftWhite = "gift",
	pinWhite = "pin",
	note = "music",
	warn = "boom",
}

local function cellOf(img: ImageLabel, name: string, flip: boolean?): boolean
	name = OLD_ICONS[name] or name
	local cell = Icons.PixelCells[name]
	if not cell then
		img.Image = ""
		return false
	end
	local n, pitch = Icons.PixelCell, Icons.PixelPitch
	img.Image = `rbxassetid://{Icons.Pixel}`
	if flip then
		img.ImageRectOffset = Vector2.new(cell[1] * pitch + n, cell[2] * pitch)
		img.ImageRectSize = Vector2.new(-n, n)
	else
		img.ImageRectOffset = Vector2.new(cell[1] * pitch, cell[2] * pitch)
		img.ImageRectSize = Vector2.new(n, n)
	end
	return true
end

-- one icon from the pixel sheet, px a side (a whole multiple of 12); color tints the one-colour icons, glass
-- colours a car picture's windows
local function newIcon(
	parent: Instance,
	name: string,
	px: number,
	color: Color3?,
	glass: Color3?,
	flip: boolean?
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Size = UDim2.fromOffset(px, px)
	img.ScaleType = Enum.ScaleType.Stretch
	img.Parent = parent
	cellOf(img, name, flip)
	img.ImageColor3 = if Icons.PixelTint[name] then (color or WHITE) else WHITE
	img:SetAttribute("Icon", name)
	track(iconSizes, img, px)
	resample(img, px)
	if glass then
		local g = Instance.new("ImageLabel")
		g.Name = "Glass"
		g.BackgroundTransparency = 1
		g.Size = UDim2.fromScale(1, 1)
		g.ImageColor3 = glass
		g.ZIndex = 2
		g.Parent = img
		cellOf(g, name .. "Glass", flip)
		track(iconSizes, g, px)
		resample(g, px)
	end
	return img
end

-- an icon made on the spot: px a side, color a name (see Style.colour) or Color3
function Style.icon(
	parent: Instance,
	name: string,
	px: number?,
	color: (string | Color3)?
): ImageLabel
	local c = if typeof(color) == "Color3" then color elseif color then colourOf(color) else nil
	return newIcon(parent, name, px or 36, c)
end

-- change a built icon's picture and, for one-colour icons, its colour
function Style.setIcon(img: ImageLabel, name: string, color: (string | Color3)?)
	cellOf(img, name)
	img:SetAttribute("Icon", name)
	if color then
		img.ImageColor3 = if not Icons.PixelTint[name]
			then WHITE
			elseif typeof(color) == "Color3" then color
			else colourOf(color)
	elseif not Icons.PixelTint[name] then
		img.ImageColor3 = WHITE
	end
end

---------------------------------------------------------------------------------------------------------------
-- keys, tiles, bars, chips, toggles: state kept per built piece

type KeyState = {
	button: GuiObject,
	w: number,
	h: number,
	style: string,
	flat: boolean,
	pressed: boolean,
	face: Frame,
	high: Frame,
	lip: Frame,
	content: Frame,
	text: Frame?,
	icon: ImageLabel?,
	iconName: string?,
	iconPx: number,
	flip: boolean,
	label: string,
	size: number,
	gap: number,
}
local keys: { [Instance]: KeyState } = {}

local function keyColours(style: string): (Color3, Color3, Color3, Color3)
	local k = P.Keys[style] or P.Keys.g
	return hex(k[1]), hex(k[2]), hex(k[3]), hex(k[4])
end

-- the look of a key inside `parent` (which is the key's own size): face, light band, lip, border
local function keyLook(parent: Instance, style: string, step: number): (Frame, Frame, Frame)
	local face, lipC, highC = keyColours(style)
	local f = rect(parent, "Face", face, INSET, INNER, Z_FACE)
	local high = band(parent, "High", highC, B, P.HighBand - B)
	local lip = band(parent, "Lip", lipC, -P.Lip, P.Lip - B)
	border(parent, step)
	return f, high, lip
end

local function layoutKey(st: KeyState)
	local flat = st.flat or st.pressed
	local _, _, _, tx = keyColours(st.style)
	st.high.Visible = not flat
	st.lip.Visible = not flat
	local textW = Kit.len(st.label) * st.size
	local iconW = if st.iconName then st.iconPx else 0
	local gap = if st.iconName and st.label ~= "" then st.gap else 0
	local wide = iconW + gap + textW
	local tall = math.max(if st.label ~= "" then st.size else 0, iconW)
	-- a raised key's content sits in the face above the lip; a flat one in the middle
	local room = if flat then st.h else st.h - (P.Lip - B * 2)
	local x0 = math.round((st.w - wide) / 2)
	local y0 = math.round((room - tall) / 2)
	if st.pressed and not st.flat then
		y0 = math.round((st.h - (P.Lip - B * 2) - tall) / 2) + P.PressDrop
	end
	st.content.Position = UDim2.fromOffset(x0, y0)
	st.content.Size = UDim2.fromOffset(wide, tall)
	if st.iconName then
		local icon = st.icon
		if not icon then
			icon = newIcon(st.content, st.iconName, st.iconPx, tx, nil, st.flip)
			st.icon = icon
		end
		assert(icon, "icon")
		icon.Position = UDim2.fromOffset(0, math.round((tall - iconW) / 2))
		if Icons.PixelTint[st.iconName] then
			icon.ImageColor3 = tx
		end
	end
	if st.label ~= "" then
		local ty = math.round((tall - st.size) / 2)
		if not st.text then
			st.text = newText(st.content, iconW + gap, ty, textW, st.size, st.label, tx, {
				outline = false,
			})
		else
			local t = texts[st.text]
			t.w = textW
			t.color = tx
			t.text = st.label
			st.text.Position = UDim2.fromOffset(iconW + gap, ty)
			st.text.Size = UDim2.fromOffset(textW, st.size)
			renderText(t)
		end
		assert(st.text, "text")
		st.text.Visible = true
	elseif st.text then
		st.text.Visible = false
	end
end

local function recolourKey(st: KeyState)
	local face, lipC, highC = keyColours(st.style)
	st.face.BackgroundColor3 = face
	st.lip.BackgroundColor3 = lipC
	st.high.BackgroundColor3 = highC
	layoutKey(st)
end

-- change a built key's colour by meaning ("g", "b", "o", "r", "w", "gy", "y") and whether it is flat (picked,
-- pressed in or switched off)
function Style.setKey(key: Instance, style: string?, flat: boolean?)
	local st = keys[key]
	if not st then
		return
	end
	st.style = style or st.style
	if flat ~= nil then
		st.flat = flat
	end
	recolourKey(st)
end

-- change a built key's words
function Style.setKeyText(key: Instance, text: string)
	local st = keys[key]
	if not st then
		return
	end
	local upper = Style.upper(text)
	if upper ~= st.label then
		st.label = upper
		layoutKey(st)
	end
end

function Style.setKeyIcon(key: Instance, icon: string)
	local st = keys[key]
	if not st then
		return
	end
	st.iconName = icon
	if st.icon then
		Style.setIcon(st.icon, icon)
	end
	layoutKey(st)
end

type TileState = { face: Frame, lip: Frame }
local tiles: { [Instance]: TileState } = {}

-- change a built tile's kind: "p" normal, "own" owned or done, "gy" locked, "o" act now, "y" big prize, "w2"
function Style.setTile(tile: Instance, style: string)
	local st = tiles[tile]
	local t = P.Tiles[style]
	if st and t then
		st.face.BackgroundColor3 = hex(t[1])
		st.lip.BackgroundColor3 = hex(t[2])
	end
end

type BarState = { w: number, fill: Frame, label: Frame? }
local bars: { [Instance]: BarState } = {}

-- set a built bar: value 0..100, and optionally its label
function Style.setBar(bar: Instance, value: number, label: string?)
	local st = bars[bar]
	if not st then
		return
	end
	local inner = st.w - 2 * B
	local wide = math.clamp(Kit.snap(inner * math.clamp(value, 0, 100) / 100), 0, inner)
	st.fill.Size = UDim2.new(0, wide, 1, -2 * B)
	st.fill.Visible = wide > 0
	if label and st.label then
		Style.setText(st.label, label)
	end
end

-- recolour a built bar's fill: "y", "o" or "g"
function Style.setBarStyle(bar: Instance, style: string)
	local st = bars[bar]
	local c = P.BarFills[style]
	if st and c then
		st.fill.BackgroundColor3 = hex(c)
	end
end

type SegState = { cells: { Frame }, on: Color3 }
local segs: { [Instance]: SegState } = {}

-- light the first `on` segments of a built segment row
function Style.setSeg(seg: Instance, on: number)
	local st = segs[seg]
	if not st then
		return
	end
	for i, cell in st.cells do
		cell.BackgroundColor3 = if i <= on then st.on else pal.skyDD
	end
end

type ChipState = { face: Frame, text: Frame, auto: boolean, h: number }
local chips: { [Instance]: ChipState } = {}

-- change a built chip's words and colour; its width follows the words when it was built without one
function Style.setChip(chip: GuiObject, text: string?, style: string?)
	local st = chips[chip]
	if not st then
		return
	end
	if style then
		local face, _, _, tx = keyColours(style)
		st.face.BackgroundColor3 = face
		Style.setTextColour(st.text, tx)
	end
	if text then
		if st.auto then
			local w = Kit.len(text) * 12 + 18
			chip.Size = UDim2.fromOffset(w, st.h)
			local t = texts[st.text]
			t.w = w
			st.text.Size = UDim2.fromOffset(w, 12)
		end
		Style.setText(st.text, text)
	end
end

type ToggleState = { face: Frame, knob: Frame, text: Frame }
local toggles: { [Instance]: ToggleState } = {}

function Style.setToggle(toggle: Instance, on: boolean)
	local st = toggles[toggle]
	if not st then
		return
	end
	st.face.BackgroundColor3 = if on then pal.green else pal.mute
	st.knob.Position = UDim2.fromOffset(if on then 51 else 3, 3)
	st.text.Position = UDim2.fromOffset(if on then 9 else 51, 15)
	Style.setText(st.text, if on then "ON" else "OFF")
end

type BoxState = { face: Frame }
local boxes: { [Instance]: BoxState } = {}

-- recolour a built plain box (a paint swatch)
function Style.setBox(box: Instance, color: Color3)
	local st = boxes[box]
	if st then
		st.face.BackgroundColor3 = color
	end
end

local contents: { [Instance]: GuiObject } = {}

-- where a built piece's children go (a well that clips or scrolls keeps them in an inner frame)
function Style.content(obj: Instance): GuiObject
	return contents[obj] or (obj :: GuiObject)
end

-- set the content height of a built scrolling well (layout px, measured like its children's positions)
function Style.setCanvas(well: Instance, height: number)
	local inner = contents[well]
	local scroll = inner and inner.Parent
	if inner and scroll and scroll:IsA("ScrollingFrame") then
		scroll.CanvasSize = UDim2.fromOffset(0, math.max(height - 2 * B, 0))
		inner.Size = UDim2.new(1, 2 * B, 0, height)
	end
end

---------------------------------------------------------------------------------------------------------------
-- building

export type Refs = { [string]: any }
type Ctx = { tx: Color3?, refs: Refs? }

local build: (parent: Instance, n: Kit.Node, ctx: Ctx) -> GuiObject

local function buildChildren(parent: Instance, n: Kit.Node, ctx: Ctx)
	if not n.children then
		return
	end
	for i, c in n.children do
		local obj = build(parent, c, ctx)
		obj.ZIndex = Z_CHILD + i
	end
end

local builders: { [string]: (parent: Instance, n: Kit.Node, ctx: Ctx) -> GuiObject } = {}

function builders.group(parent, n, ctx)
	local f = holder(parent, n, if n.button then "TextButton" else "Frame")
	buildChildren(f, n, ctx)
	return f
end

function builders.slot(parent, n, _ctx)
	return holder(parent, n)
end

function builders.text(parent, n, ctx)
	local text = n.text or ""
	local f = newText(
		parent,
		n.x,
		n.y,
		n.w,
		n.size or 12,
		if text ~= "" and not n.raw then Loc.source(text) else text,
		colourOf(n.color, ctx.tx),
		{
			outline = n.outline,
			align = n.align,
			lines = n.lines,
			vcenter = n.vcenter,
			strike = n.strike,
			h = n.h,
			name = n.name,
			blink = n.blink,
		}
	)
	return f
end

function builders.icon(parent, n, ctx)
	local img = newIcon(
		parent,
		n.icon or "car",
		n.w,
		if n.color then colourOf(n.color, ctx.tx) else nil,
		if n.glass then colourOf(n.glass) else nil,
		n.flip
	)
	img.Name = n.name or "Icon"
	img.Position = UDim2.fromOffset(n.x, n.y)
	return img
end

function builders.panel(parent, n, ctx)
	local f = holder(parent, n)
	-- the pixel shadow: the panel's shape in ink, 6 lower (only what shows past the panel is drawn)
	local a = 1 - P.ShadowAlpha
	rect(f, "Shadow", INK, UDim2.new(0, 0, 1, -6), UDim2.fromOffset(3, 3), 0, a)
	rect(f, "Shadow", INK, UDim2.new(0, 0, 1, -3), UDim2.fromOffset(6, 3), 0, a)
	rect(f, "Shadow", INK, UDim2.new(1, -3, 1, -6), UDim2.fromOffset(3, 3), 0, a)
	rect(f, "Shadow", INK, UDim2.new(1, -6, 1, -3), UDim2.fromOffset(6, 3), 0, a)
	rect(f, "Shadow", INK, UDim2.new(0, 3, 1, 0), UDim2.new(1, -6, 0, 3), 0, a)
	rect(f, "Shadow", INK, UDim2.new(0, 6, 1, 3), UDim2.new(1, -12, 0, 3), 0, a)
	local face = rect(f, "Face", WHITE, INSET, INNER, Z_FACE)
	face.Active = true -- taps on a panel never reach the game behind it
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(pal.sky1, pal.sky2)
	g.Parent = face
	local dots = Instance.new("ImageLabel")
	dots.Name = "Dots"
	dots.BackgroundTransparency = 1
	dots.Position = INSET
	dots.Size = INNER
	dots.Image = `rbxassetid://{Icons.Dots}`
	dots.ImageTransparency = 1 - P.DotsAlpha
	dots.ScaleType = Enum.ScaleType.Tile
	dots.TileSize = UDim2.fromOffset(P.Dots, P.Dots)
	dots.ResampleMode = Enum.ResamplerMode.Pixelated
	dots.ZIndex = Z_BAND
	dots.Parent = f
	band(f, "TopLight", WHITE, B, P.PanelTop - B, 1 - P.PanelTopAlpha)
	band(f, "BottomBand", pal.skyD, -P.PanelBand, P.PanelBand - B)
	if n.header then
		local hd = rect(
			f,
			"Header",
			pal.skyD,
			INSET,
			UDim2.new(1, -2 * B, 0, n.header - 2 * B),
			Z_BAND + 1
		)
		rect(hd, "Light", WHITE, UDim2.new(), UDim2.new(1, 0, 0, B), 1, 1 - P.HeaderLight)
		rect(
			f,
			"HeaderLine",
			INK,
			UDim2.fromOffset(B, n.header - B),
			UDim2.new(1, -2 * B, 0, B),
			Z_BAND + 1
		)
	end
	border(f, 2)
	buildChildren(f, n, ctx)
	return f
end

function builders.well(parent, n, ctx)
	local f = holder(parent, n)
	rect(f, "Face", if n.deep then pal.skyDD else pal.skyD, INSET, INNER, Z_FACE)
	band(f, "Shade", BLACK, B, P.WellShade - B, 1 - P.WellShadeAlpha)
	border(f, 2)
	local into: Instance = f
	if n.clip or n.canvas then
		local view: GuiObject
		if n.canvas then
			local s = Instance.new("ScrollingFrame")
			s.CanvasSize = UDim2.fromOffset(0, math.max(n.canvas - 2 * B, 0))
			s.ScrollBarThickness = B * 2
			s.ScrollBarImageColor3 = pal.yellow
			s.ScrollingDirection = Enum.ScrollingDirection.Y
			s.TopImage = "rbxasset://textures/ui/Scroll/scroll-middle.png"
			s.MidImage = s.TopImage
			s.BottomImage = s.TopImage
			s.VerticalScrollBarInset = Enum.ScrollBarInset.None
			view = s
		else
			view = Instance.new("Frame")
			view.ClipsDescendants = true
		end
		view.Name = "View"
		view.BackgroundTransparency = 1
		view.BorderSizePixel = 0
		view.Position = INSET
		view.Size = INNER
		view.ZIndex = Z_BAND + 1
		view.Parent = f
		local inner = Instance.new("Frame")
		inner.Name = "Content"
		inner.BackgroundTransparency = 1
		inner.Position = UDim2.fromOffset(-B, -B)
		inner.Size = UDim2.new(1, 2 * B, 0, n.canvas or n.h)
		inner.Parent = view
		track(contents, f, inner)
		into = inner
	end
	buildChildren(into, n, ctx)
	return f
end

function builders.key(parent, n, _ctx)
	local b = holder(parent, n, if n.button then "TextButton" else "Frame")
	local style = n.style or "g"
	local face, high, lip = keyLook(b, style, n.step or 1)
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.ZIndex = Z_CHILD
	content.Parent = b
	local label = n.text or ""
	local st: KeyState = {
		button = b,
		w = n.w,
		h = n.h,
		style = style,
		flat = n.flat or false,
		pressed = false,
		face = face,
		high = high,
		lip = lip,
		content = content,
		iconName = n.icon,
		iconPx = 12 * (n.scale or 2),
		flip = n.flip or false,
		label = Style.upper(if label ~= "" and not n.raw then Loc.source(label) else label),
		size = n.size or 18,
		gap = n.gap or 0,
	}
	track(keys, b, st)
	layoutKey(st)
	if b:IsA("TextButton") then
		local function set(down: boolean)
			if st.pressed ~= down then
				st.pressed = down
				layoutKey(st)
			end
		end
		b.MouseButton1Down:Connect(function()
			set(true)
		end)
		b.MouseButton1Up:Connect(function()
			set(false)
		end)
		b.MouseLeave:Connect(function()
			set(false)
		end)
	end
	return b
end

function builders.tile(parent, n, ctx)
	local f = holder(parent, n, if n.button then "TextButton" else "Frame")
	local t = P.Tiles[n.style or "p"] or P.Tiles.p
	local face = rect(f, "Face", hex(t[1]), INSET, INNER, Z_FACE)
	local lip = band(f, "Lip", hex(t[2]), -P.Lip, P.Lip - B)
	border(f, n.step or 2)
	track(tiles, f, { face = face, lip = lip })
	buildChildren(f, n, { tx = hex(t[3]), refs = ctx.refs })
	return f
end

function builders.bar(parent, n, _ctx)
	local f = holder(parent, n)
	rect(f, "Face", pal.skyDD, INSET, INNER, Z_FACE)
	local fill = rect(
		f,
		"Fill",
		hex(P.BarFills[n.style or "y"] or P.BarFills.y),
		INSET,
		UDim2.new(0, 0, 1, -2 * B),
		Z_BAND
	)
	rect(fill, "Shine", WHITE, UDim2.new(), UDim2.new(1, 0, 0, B), 1, 1 - P.BarShine)
	rect(fill, "Shade", BLACK, UDim2.new(0, 0, 1, -B), UDim2.new(1, 0, 0, B), 1, 1 - P.BarShade)
	border(f, 1)
	local st: BarState = { w = n.w, fill = fill }
	if n.text then
		local label = newText(f, 0, math.round((n.h - 12) / 2), n.w, 12, n.text, WHITE, {
			align = "c",
			name = "Label",
		})
		label.ZIndex = Z_CHILD
		st.label = label
	end
	track(bars, f, st)
	Style.setBar(f, n.value or 0)
	return f
end

function builders.seg(parent, n, _ctx)
	local f = holder(parent, n)
	local count = n.count or 1
	local cells = {}
	local on = hex(P.BarFills[n.style or "y"] or P.BarFills.y)
	for i = 1, count do
		local x0 = math.round((i - 1) * (n.w + B) / count)
		local x1 = math.round(i * (n.w + B) / count) - B
		local cell = rect(f, "Seg", INK, UDim2.fromOffset(x0, 0), UDim2.new(0, x1 - x0, 1, 0), 1)
		cells[i] = rect(cell, "Light", pal.skyDD, INSET, INNER, 1)
	end
	track(segs, f, { cells = cells, on = on })
	Style.setSeg(f, n.value or 0)
	return f
end

function builders.chip(parent, n, _ctx)
	local f = holder(parent, n)
	local face, _, _, tx = keyColours(n.style or "r")
	local faceFrame = rect(f, "Face", face, INSET, INNER, Z_FACE)
	border(f, 1)
	local words = n.text or ""
	if words ~= "" and not n.raw then
		words = Loc.source(words)
	end
	local text = newText(f, 0, math.round((n.h - 12) / 2), n.w, 12, words, tx, {
		outline = false,
		align = "c",
		name = "Label",
	})
	text.Size = UDim2.new(1, 0, 0, 12)
	text.ZIndex = Z_CHILD
	track(chips, f, { face = faceFrame, text = text, auto = (n :: any).auto == true, h = n.h })
	return f
end

function builders.brackets(parent, n, ctx)
	local f = holder(parent, n)
	local inner = Instance.new("Frame")
	inner.Name = "Blink"
	inner.BackgroundTransparency = 1
	inner.Size = UDim2.fromScale(1, 1)
	inner.Parent = f
	local c = colourOf(n.color, ctx.tx)
	local arm, thick = P.Bracket[1], P.Bracket[2]
	for _, corner in { { 0, 0 }, { 1, 0 }, { 0, 1 }, { 1, 1 } } do
		local cx, cy = corner[1], corner[2]
		rect(
			inner,
			"H",
			c,
			UDim2.new(cx, -cx * arm, cy, -cy * thick),
			UDim2.fromOffset(arm, thick),
			1
		)
		rect(
			inner,
			"V",
			c,
			UDim2.new(cx, -cx * thick, cy, -cy * arm),
			UDim2.fromOffset(thick, arm),
			1
		)
	end
	track(blinkers, inner, true)
	return f
end

function builders.marquee(parent, n, ctx)
	local f = holder(parent, n, if n.button then "TextButton" else "Frame")
	local m = P.Marquee[n.style or "r"] or P.Marquee.r
	local face = rect(f, "Face", hex(m[1]), INSET, INNER, Z_FACE)
	local lip = band(f, "Lip", hex(m[2]), -2 * B, B)
	track(tiles, f, { face = face, lip = lip })
	for i = 1, 2 do
		local bulbs = Instance.new("ImageLabel")
		bulbs.Name = "Bulbs"
		bulbs.BackgroundTransparency = 1
		bulbs.Position = if i == 1
			then UDim2.fromOffset(P.BulbInset, P.BulbInset)
			else UDim2.new(0, P.BulbInset, 1, -P.BulbInset - P.Bulb)
		bulbs.Size = UDim2.new(1, -2 * P.BulbInset, 0, P.Bulb)
		bulbs.Image = `rbxassetid://{Icons.Bulbs}`
		bulbs.ImageColor3 = pal.yellow
		bulbs.ScaleType = Enum.ScaleType.Tile
		bulbs.TileSize = UDim2.fromOffset(P.BulbPitch, P.Bulb)
		bulbs.ResampleMode = Enum.ResamplerMode.Pixelated
		bulbs.ZIndex = Z_BAND + 1
		bulbs.Parent = f
	end
	border(f, 2)
	buildChildren(f, n, ctx)
	return f
end

-- recolour a built event sign: "r", "o" or "b"
function Style.setMarquee(sign: Instance, style: string)
	local st = tiles[sign]
	local m = P.Marquee[style]
	if st and m then
		st.face.BackgroundColor3 = hex(m[1])
		st.lip.BackgroundColor3 = hex(m[2])
	end
end

function builders.toggle(parent, n, _ctx)
	local f = holder(parent, n, "TextButton")
	local face = rect(f, "Face", pal.green, INSET, INNER, Z_FACE)
	border(f, 1)
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.BackgroundTransparency = 1
	knob.Size = UDim2.fromOffset(42, 36)
	knob.ZIndex = Z_CHILD
	knob.Parent = f
	keyLook(knob, "w", 1)
	local text = newText(f, 9, 15, 36, 12, "ON", WHITE, { align = "c", name = "State" })
	text.ZIndex = Z_CHILD
	track(toggles, f, { face = face, knob = knob, text = text })
	Style.setToggle(f, n.on or false)
	return f
end

function builders.box(parent, n, ctx)
	local f = holder(parent, n, if n.button then "TextButton" else "Frame")
	local any = n :: any
	local inked = any.ink ~= false
	local face = rect(
		f,
		"Face",
		colourOf(n.fill, ctx.tx),
		if inked then INSET else UDim2.new(),
		if inked then INNER else UDim2.fromScale(1, 1),
		Z_FACE,
		n.alpha
	)
	if any.shine then
		band(f, "Shine", WHITE, B, B, 1 - P.SwatchShine)
		band(f, "Shade", BLACK, -P.Lip, P.Lip - B, 1 - P.SwatchShade)
	end
	if inked then
		border(f, n.step or 1)
	end
	track(boxes, f, { face = face })
	buildChildren(f, n, ctx)
	return f
end

-- a fade from clear to the well colour (the bottom of a scrolling list)
function builders.fade(parent, n, _ctx)
	local f = holder(parent, n)
	f.BackgroundTransparency = 0
	f.BackgroundColor3 = pal.skyD
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = NumberSequence.new(1, 0)
	g.Parent = f
	return f
end

function build(parent: Instance, n: Kit.Node, ctx: Ctx): GuiObject
	local make = builders[n.kind]
	assert(make, "no kit piece called " .. n.kind)
	local obj = make(parent, n, ctx)
	if n.name and ctx.refs then
		ctx.refs[n.name] = obj
	end
	return obj
end

-- Build a node tree (Shared.Ui.Kit) into parent. Named nodes are stored in refs by name.
function Style.build(parent: Instance, n: Kit.Node, refs: Refs?): GuiObject
	return build(parent, n, { refs = refs })
end

-- Build a top-level group and keep it at its anchor (Kit.anchor) as the screen changes.
function Style.mount(parent: Instance, n: Kit.Node, refs: Refs?): GuiObject
	local obj = build(parent, n, { refs = refs })
	Style.pin(obj, n.ax or 0, n.ay or 0, n.x, n.y)
	return obj
end

---------------------------------------------------------------------------------------------------------------
-- sheets and pop-ups: a dimmed game and a card in the middle of the room under Roblox's top bar

export type Card = {
	cover: Frame, -- the dim behind the card (full screen); show and hide this
	card: GuiObject,
	refs: Refs,
	place: () -> (),
}

-- Build a sheet or pop-up tree (its root is the panel, at 0, 0) into gui, centred, with the game dimmed behind
-- it. The cover starts hidden.
function Style.modal(gui: Instance, n: Kit.Node, name: string, dim: boolean?): Card
	local cover = Instance.new("Frame")
	cover.Name = name
	cover.BackgroundColor3 = INK
	cover.BackgroundTransparency = if dim == false then 1 else P.Dim
	cover.BorderSizePixel = 0
	cover.Size = UDim2.fromScale(1, 1)
	cover.Visible = false
	cover.Active = dim ~= false
	cover.Parent = gui
	local refs: Refs = {}
	local card = build(cover, n, { refs = refs })
	local shrink = Instance.new("UIScale")
	shrink.Name = "Fit"
	shrink.Parent = card
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	local function place()
		local w, h = screenW, screenH
		-- Roblox's top bar is real px: on a computer it takes more layout px at a smaller UI scale
		local bar = if Style.touch()
			then LayoutConfig.PhoneBar
			else math.max(LayoutConfig.DeskBar, Kit.snap(LayoutConfig.DeskBar / currentScale))
		local k = LayoutRules.fitSheet(n.w, n.h, w, h, bar, LayoutConfig.SheetMargin)
		shrink.Scale = k
		-- the card's top left lands on the art grid; AnchorPoint keeps a shrunk card centred
		local x = Kit.snap((w - n.w) / 2) + n.w / 2
		local y = Kit.snap(bar + (h - bar - n.h) / 2) + n.h / 2
		card.Position = UDim2.fromOffset(x, y)
	end
	place()
	Style.onLayout(place)
	return { cover = cover, card = card, refs = refs, place = place }
end

---------------------------------------------------------------------------------------------------------------
-- taps

-- run the action when the button is pressed; on touch screens an invisible area around a small button
-- takes the tap too
function Style.onTap(button: GuiButton, action: () -> ())
	button.Activated:Connect(action)
	if UserInputService.TouchEnabled then
		local area = Instance.new("TextButton")
		area.Name = "TapArea"
		area.Text = ""
		area.BackgroundTransparency = 1
		area.AnchorPoint = Vector2.new(0.5, 0.5)
		area.Position = UDim2.fromScale(0.5, 0.5)
		area.Size = UDim2.new(1, LayoutConfig.TapPad * 2, 1, LayoutConfig.TapPad * 2)
		area.ZIndex = button.ZIndex + 1
		area.Parent = button
		area.Activated:Connect(action)
	end
end

function Style.money(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if string.sub(out, 1, 1) == "," then
		out = string.sub(out, 2)
	end
	return "$" .. out
end

---------------------------------------------------------------------------------------------------------------
-- The older kit's helpers, for screens not yet rebuilt as kit trees. They draw in the pixel look (square corners,
-- ink borders, Press Start 2P) but keep their old sizes; each goes away with the last screen that uses it.

Style.SHADOW = P.Shadow

function Style.corner(_obj: Instance, _radius: number): UICorner
	return Instance.new("UICorner")
end

function Style.stroke(
	obj: Instance,
	color: Color3?,
	thickness: number?,
	transparency: number?
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or C.ink
	s.Thickness = thickness or B
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Miter
	s.Parent = obj
	return s
end

function Style.shadow(_obj: GuiObject, _color: Color3?, _offset: number?) end
function Style.setShadow(_obj: GuiObject, _color: Color3) end
function Style.laneGaps(_back: Frame, _behind: Color3) end

function Style.gradient(obj: Instance, top: Color3, bottom: Color3): UIGradient
	if obj:IsA("GuiObject") then
		obj.BackgroundColor3 = WHITE
	end
	local g = obj:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = ColorSequence.new(top, bottom)
	g.Parent = obj
	return g
end

function Style.surface(obj: GuiObject, c: Color3, _radius: number?): GuiObject
	obj.BackgroundColor3 = c
	obj.BackgroundTransparency = 0
	obj.BorderSizePixel = 0
	local outline = (obj:FindFirstChild("Outline") or Style.stroke(obj, C.ink, B)) :: UIStroke
	outline.Name = "Outline"
	return obj
end

function Style.select(obj: GuiObject, on: boolean)
	local outline = obj:FindFirstChild("Outline") :: UIStroke?
	if outline then
		outline.Color = if on then WHITE else C.ink
	end
end

function Style.label(
	parent: Instance,
	text: string,
	size: number,
	font: Font?,
	color: Color3?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextSize = size
	l.FontFace = font or F.medium
	l.TextColor3 = color or C.text
	l.Parent = parent
	return l
end

function Style.fitText(l: TextLabel | TextButton, padX: number, padY: number)
	local function fit()
		local s = currentScale
		l.Size = UDim2.fromOffset(l.TextBounds.X / s + padX * 2, l.TextBounds.Y / s + padY * 2)
	end
	l:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
end

function Style.outline(l: TextLabel | TextButton, thickness: number?): UIStroke
	local s = (l:FindFirstChild("TextStroke") or Instance.new("UIStroke")) :: UIStroke
	s.Name = "TextStroke"
	s.Color = C.ink
	s.Thickness = math.max(thickness or 0, l.TextSize / 14)
	s.Transparency = 0
	s.LineJoinMode = Enum.LineJoinMode.Miter
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = l
	return s
end

function Style.title(parent: Instance, text: string, size: number): TextLabel
	local l = Style.label(parent, text, size, F.display, C.text)
	Style.outline(l)
	return l
end

function Style.panel(parent: Instance, _radius: number?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.sky2
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	Style.stroke(f, C.ink, B).Name = "Outline"
	return f
end

function Style.well(parent: Instance, _radius: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.skyD
	f.BorderSizePixel = 0
	f.Parent = parent
	Style.stroke(f, C.ink, B).Name = "Ring"
	return f
end

local KINDS: { [string]: string } = {
	red = "r",
	orange = "o",
	gold = "o",
	amber = "o",
	green = "g",
	blue = "b",
	purple = "b",
	dark = "gy",
	steel = "gy",
	done = "gy",
}

function Style.setKind(b: GuiObject, kind: string)
	local face, _, _, tx = keyColours(KINDS[kind] or "g")
	Style.surface(b, face)
	if b:IsA("TextButton") then
		b.TextColor3 = tx
	end
end

function Style.button(parent: Instance, text: string, kind: string?, size: number?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.Text = text
	b.TextSize = size or 18
	b.FontFace = F.display
	b.Parent = parent
	Style.setKind(b, kind or "green")
	return b
end

function Style.quietButton(parent: Instance, text: string): TextButton
	local b = Style.button(parent, text, "steel", 18)
	b.Size = UDim2.fromOffset(240, 42)
	return b
end

function Style.bar(parent: Instance, color: Color3?): (Frame, Frame)
	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.BackgroundColor3 = C.skyDD
	back.BorderSizePixel = 0
	back.ClipsDescendants = true
	back.Parent = parent
	Style.stroke(back, C.ink, B).Name = "Outline"
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.BackgroundColor3 = color or C.yellow
	fill.Parent = back
	return back, fill
end

function Style.setBarColor(fill: Frame, c: Color3)
	fill.BackgroundColor3 = c
end

function Style.dashes(
	parent: Instance,
	_color: Color3?,
	vertical: boolean?,
	thickness: number?
): Frame
	local t = thickness or 3
	local line = Instance.new("Frame")
	line.Name = "Dashes"
	line.BackgroundTransparency = 1
	line.Size = if vertical then UDim2.new(0, t, 1, 0) else UDim2.new(1, 0, 0, t)
	line.Parent = parent
	return line
end

function Style.hazard(parent: Instance, _width: number, height: number): Frame
	local bandFrame = Instance.new("Frame")
	bandFrame.Name = "Hazard"
	bandFrame.BackgroundTransparency = 1
	bandFrame.Size = UDim2.new(1, 0, 0, height)
	bandFrame.Visible = false
	bandFrame.Parent = parent
	return bandFrame
end

function Style.image(parent: Instance, id: number, color: Color3?): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = if id ~= 0 then `rbxassetid://{id}` else ""
	img.ScaleType = Enum.ScaleType.Fit
	img.ImageColor3 = color or C.text
	img.Parent = parent
	return img
end

function Style.pill(parent: Instance, text: string, color: Color3?): TextLabel
	local p = Style.label(parent, text, 12, F.display, C.text)
	p.BackgroundColor3 = color or C.ink
	p.BackgroundTransparency = if color then 0 else 0.45
	p.AutomaticSize = Enum.AutomaticSize.X
	p.Size = UDim2.fromOffset(0, 24)
	Style.stroke(p, C.ink, B).Name = "Outline"
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 9)
	pad.PaddingRight = UDim.new(0, 9)
	pad.Parent = p
	return p
end

function Style.badge(parent: GuiObject, text: string): TextLabel
	local b = Style.pill(parent, text, C.red)
	b.Name = "Badge"
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.new(1, -3, 0, 3)
	b.ZIndex = parent.ZIndex + 5
	return b
end

function Style.closeX(card: GuiObject, onClose: () -> ()): TextButton
	local x = Style.button(card, "X", "red", 24)
	x.Name = "CloseX"
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.new(1, -P.CloseInset, 0, P.CloseInset)
	x.Size = UDim2.fromOffset(P.CloseSize, P.CloseSize)
	x.ZIndex = card.ZIndex + 10
	Style.onTap(x, onClose)
	return x
end

function Style.cardTitle(card: GuiObject, text: string, _icon: string?): Frame
	local t = Instance.new("Frame")
	t.Name = "Title"
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(18, 18)
	t.Size = UDim2.fromOffset(600, 30)
	t.ZIndex = card.ZIndex + 4
	t.Parent = card
	local l = Style.title(t, text, 30)
	l.Name = "Text"
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Size = UDim2.fromScale(1, 1)
	return t
end

function Style.liftTitle(_card: GuiObject, _title: TextLabel, _icon: string?) end

function Style.tile(parent: Instance, _c: Color3, icon: string, _name: string?): TextButton
	return build(
			parent,
			Kit.keyIcon(0, 0, 60, "b", OLD_ICONS[icon] or icon, { sc = 3 }),
			{}
		) :: TextButton
end

export type Tracker = {
	frame: TextButton,
	icon: ImageLabel,
	name: TextLabel,
	value: TextLabel,
	bar: Frame,
	fill: Frame,
}

function Style.tracker(parent: Instance, icon: string, barColor: Color3): Tracker
	local f = Instance.new("TextButton")
	f.Name = "Tracker"
	f.AutoButtonColor = false
	f.Text = ""
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(250, 48)
	f.Parent = parent
	local i = Style.icon(f, icon, 24)
	local name = Style.title(f, "", 12)
	name.Name = "Name"
	name.AutoLocalize = false
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Position = UDim2.fromOffset(30, 0)
	name.Size = UDim2.new(0.68, -30, 0, 21)
	local value = Style.title(f, "", 12)
	value.Name = "Value"
	value.AutoLocalize = false
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.AnchorPoint = Vector2.new(1, 0)
	value.Position = UDim2.fromScale(1, 0)
	value.Size = UDim2.new(0.32, 0, 0, 21)
	local back, fill = Style.bar(f, barColor)
	back.Position = UDim2.new(0, 0, 1, -21)
	back.Size = UDim2.new(1, 0, 0, 21)
	return { frame = f, icon = i, name = name, value = value, bar = back, fill = fill }
end

function Style.toast(
	parent: Instance,
	c: Color3,
	_icon: string?,
	text: string,
	_small: boolean?
): Frame
	local t = Instance.new("Frame")
	t.Name = "Toast"
	t.Size = UDim2.fromOffset(420, 54)
	t.Parent = parent
	Style.surface(t, c)
	local l = Style.title(t, text, 12)
	l.Name = "Text"
	l.AutoLocalize = false
	l.RichText = true
	l.Size = UDim2.fromScale(1, 1)
	return t
end

Style.card = Style.well

return Style
