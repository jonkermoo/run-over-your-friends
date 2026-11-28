--!strict
-- One look for every screen, "light cards": slate cards, colour surfaces (lighter top, darker bottom band,
-- white chevrons, a darker inner ring, a 2 px ink outline and a hard shadow 4 down), and Fredoka text in white
-- with an ink stroke. Every colour comes from one palette and every number from Config/Palette. Everything
-- visual goes through here so the UI stays consistent.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local LayoutRules = require(ReplicatedStorage.Shared.Rules.Layout)
local P = require(ReplicatedStorage.Shared.Config.Palette)

local Style = {}

Style.P = P

-- Every ScreenGui is laid out at desktop size and drawn at one shared scale (Style.fit): 1 on desktop,
-- smaller on phones. Offsets in the UI are therefore layout pixels; AbsoluteSize, AbsolutePosition and
-- camera points are real pixels, so divide those by Style.scale() before using them as offsets.
local currentScale = 1
local fitted: { UIScale } = {}

local function refreshScale()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local inset = GuiService:GetGuiInset()
	currentScale = LayoutRules.scale(cam.ViewportSize.X, cam.ViewportSize.Y - inset.Y, LayoutConfig)
	for _, s in fitted do
		s.Scale = currentScale
	end
end

local cameraWatch: RBXScriptConnection? = nil
local function watchCamera()
	if cameraWatch then
		cameraWatch:Disconnect()
	end
	local cam = workspace.CurrentCamera
	if cam then
		cameraWatch = cam:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	end
	refreshScale()
end
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
watchCamera()

function Style.scale(): number
	return currentScale
end

-- the HUD pieces at the screen's edges that pointers must stay off (Rules/Clear), as real-pixel boxes in
-- the inset-adjusted space of a ScreenGui that doesn't ignore the inset; pieces that aren't showing are left out
local KEEP_CLEAR = { "Controls", "KeysChip", "Speedometer" }
function Style.keepClear(): { { x: number, y: number, w: number, h: number } }
	local out = {}
	local player = game:GetService("Players").LocalPlayer
	local hud = player
		and player:FindFirstChild("PlayerGui")
		and player.PlayerGui:FindFirstChild("Hud")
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
	local player = game:GetService("Players").LocalPlayer
	local pg = player and player:FindFirstChild("PlayerGui")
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

-- draw this ScreenGui at the shared scale
function Style.fit(gui: ScreenGui)
	local s = Instance.new("UIScale")
	s.Name = "ScreenFit"
	s.Scale = currentScale
	s.Parent = gui
	table.insert(fitted, s)
end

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

-- the palette by name, plus the names older screens use (each mapped onto a palette colour)
Style.colors = table.freeze({
	ink = pal.ink,
	white = pal.white,
	slate = pal.slate,
	slateDeep = pal.slateDeep,
	slateLine = pal.slateLine,
	steel = pal.steel,
	mist = pal.mist,
	blue = pal.blue,
	green = pal.green,
	red = pal.red,
	amber = pal.amber,
	purple = pal.purple,
	gold = pal.gold,
	orange = pal.orange,
	done = pal.done,
	blueLight = pal.blueLight,
	greenLight = pal.greenLight,
	redLight = pal.redLight,
	amberLight = pal.amberLight,
	purpleLight = pal.purpleLight,
	goldLight = pal.goldLight,
	greenDark = pal.greenDark,
	amberDark = pal.amberDark,
	goldDark = pal.goldDark,
	-- older names
	panel = pal.slate,
	panelTop = pal.slate,
	card = pal.slateDeep,
	edge = pal.ink,
	text = pal.white,
	dim = pal.mist,
	yellow = pal.gold,
	pink = pal.purple,
	money = pal.greenLight, -- cash numbers
	grey = pal.steel,
	billEdge = pal.green,
	billInk = pal.greenDark,
	prize = pal.purple,
})
local C = Style.colors

-- a colour mixed toward white (share > 0) or black (share < 0)
function Style.shade(c: Color3, share: number): Color3
	return if share >= 0 then c:Lerp(WHITE, share) else c:Lerp(BLACK, -share)
end

local FREDOKA = "rbxasset://fonts/families/Fredoka.json"
Style.fonts = table.freeze({
	display = Font.new(FREDOKA, Enum.FontWeight.Bold), -- titles, buttons, numbers
	heavy = Font.new(FREDOKA, Enum.FontWeight.Bold),
	bold = Font.new(FREDOKA, Enum.FontWeight.Bold),
	medium = Font.new(FREDOKA, Enum.FontWeight.SemiBold), -- body text on cards
})
local F = Style.fonts

Style.SHADOW = P.DropY

---------------------------------------------------------------------------------------------------------------
-- the surface recipe

function Style.corner(obj: Instance, radius: number): UICorner
	local c = obj:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = obj
	return c
end

-- an ink (or any colour) stroke round an object's edge, outside it
function Style.stroke(
	obj: Instance,
	color: Color3?,
	thickness: number?,
	transparency: number?
): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color or C.ink
	s.Thickness = thickness or P.Outline
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = obj
	return s
end

-- the hard shadow under an object (Roblox's UIShadow; one per object). Always ink: the colour is kept for older callers.
function Style.shadow(obj: GuiObject, _color: Color3?, offset: number?): UIShadow
	local s = obj:FindFirstChildOfClass("UIShadow") or Instance.new("UIShadow")
	s.Name = "Drop"
	s.Color = C.ink
	s.Transparency = P.DropTransparency
	s.Offset = UDim2.fromOffset(0, offset or P.DropY)
	s.BlurRadius = UDim.new(0, 1)
	s.Parent = obj
	return s
end

-- kept for older callers: shadows are ink in this style
function Style.setShadow(_obj: GuiObject, _color: Color3) end

-- a vertical gradient that shades a white background into the colour (or two colours, top and bottom)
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

-- the chevron pattern tile over a surface (skipped until the tile image is uploaded)
local function chevrons(obj: GuiObject, transparency: number, radius: number)
	local old = obj:FindFirstChild("Chevrons")
	if old then
		(old :: ImageLabel).ImageTransparency = transparency
		return
	end
	if Icons.Chevron == 0 then
		return
	end
	local img = Instance.new("ImageLabel")
	img.Name = "Chevrons"
	img.BackgroundTransparency = 1
	img.Size = UDim2.fromScale(1, 1)
	img.Image = `rbxassetid://{Icons.Chevron}`
	img.ScaleType = Enum.ScaleType.Tile
	img.TileSize = UDim2.fromOffset(P.ChevronTile[1], P.ChevronTile[2])
	img.ImageTransparency = transparency
	img.ZIndex = obj.ZIndex
	img.Parent = obj
	Style.corner(img, radius)
end

-- Colour an object as a surface of colour c: lighter top, the colour, a darker band at the bottom, chevrons,
-- the darker inner ring, the ink outline and the hard shadow. The gradient also tints the object's own text, so
-- surfaces never carry text themselves: buttons draw theirs in a child label (Style.button). The chevrons are a
-- child ImageLabel, so a UIListLayout/UIGridLayout must sit in an inner frame, never in the surface itself.
function Style.surface(obj: GuiObject, c: Color3, radius: number?): GuiObject
	local r = radius or P.CornerTile
	obj.BackgroundColor3 = WHITE
	obj.BackgroundTransparency = 0
	obj.BorderSizePixel = 0
	Style.corner(obj, r)
	local top = Style.shade(c, P.TopLight)
	local band = Style.shade(c, -P.BandDark)
	local g = (obj:FindFirstChild("Surface") or Instance.new("UIGradient")) :: UIGradient
	g.Name = "Surface"
	g.Rotation = 90
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, top),
		ColorSequenceKeypoint.new(P.TopEnd, c),
		ColorSequenceKeypoint.new(P.BandAt - 0.001, c),
		ColorSequenceKeypoint.new(P.BandAt, band),
		ColorSequenceKeypoint.new(1, band),
	})
	g.Parent = obj
	local outline = (
		obj:FindFirstChild("Outline") or Style.stroke(obj, C.ink, P.Outline)
	) :: UIStroke
	outline.Name = "Outline"
	local ring = (obj:FindFirstChild("Ring") or Style.stroke(obj, C.ink, P.Ring)) :: UIStroke
	ring.Name = "Ring"
	ring.Color = Style.shade(c, -P.RingDark)
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	Style.shadow(obj)
	chevrons(obj, P.Chevron, r)
	obj:SetAttribute("Surface", c:ToHex())
	return obj
end

-- show a surface, card or swatch as picked: a white ring outside it, then ink (the hard shadow becomes the ink line)
function Style.select(obj: GuiObject, on: boolean)
	local outline = obj:FindFirstChild("Outline") :: UIStroke?
	if outline then
		outline.Color = if on then WHITE else C.ink
		outline.Thickness = if on then P.SelectRing else P.Outline
	end
	local drop = obj:FindFirstChildOfClass("UIShadow")
	if drop then
		drop.Offset = if on then UDim2.fromOffset(0, 0) else UDim2.fromOffset(0, P.DropY)
		drop.Spread = if on
			then UDim2.fromOffset(P.SelectRing + P.Outline, P.SelectRing + P.Outline)
			else UDim2.fromOffset(0, 0)
		drop.Transparency = if on then 0 else P.DropTransparency
		drop.BlurRadius = UDim.new(0, if on then 0 else 1)
	end
end

---------------------------------------------------------------------------------------------------------------
-- text

-- the ink stroke on white text: thicker for big text
local function strokeFor(size: number): number
	return if size >= 30 then P.TextStroke elseif size >= 18 then P.TextStrokeSmall else 3
end

-- text: white Fredoka by default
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

-- size a label to its text plus padding, and keep it that way when the text changes
function Style.fitText(l: TextLabel | TextButton, padX: number, padY: number)
	local function fit()
		local s = currentScale
		l.Size = UDim2.fromOffset(l.TextBounds.X / s + padX * 2, l.TextBounds.Y / s + padY * 2)
	end
	l:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
end

-- the ink stroke round white text, so it reads over anything; its width follows the text size
function Style.outline(l: TextLabel | TextButton, thickness: number?): UIStroke
	local s = (l:FindFirstChild("TextStroke") or Instance.new("UIStroke")) :: UIStroke
	s.Name = "TextStroke"
	s.Color = C.ink
	s.Thickness = math.max(thickness or 0, strokeFor(l.TextSize))
	s.Transparency = 0
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = l
	return s
end

-- a title in stroked white (the kit's "ts" text)
function Style.title(parent: Instance, text: string, size: number): TextLabel
	local l = Style.label(parent, text, size, F.display, C.text)
	Style.outline(l)
	return l
end

---------------------------------------------------------------------------------------------------------------
-- cards and panels

-- a slate card with the darker card peeking out behind it (the panel every menu and pop-up sits on)
function Style.panel(parent: Instance, _radius: number?, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.slate
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	Style.corner(f, P.CornerCard)
	local o = Style.stroke(f, C.ink, P.Outline)
	o.Name = "Outline"
	local back = Instance.new("UIShadow")
	back.Name = "BackCard"
	back.Color = C.slateDeep
	back.Transparency = 0
	back.Offset = UDim2.fromOffset(P.BackCard[1], P.BackCard[2])
	back.Parent = f
	chevrons(f, P.ChevronCard, P.CornerCard)
	return f
end

-- a well inside a card: deep slate with a darker ring
function Style.card(parent: Instance, _radius: number?): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = C.slateDeep
	f.BorderSizePixel = 0
	f.Parent = parent
	Style.corner(f, P.CornerWell)
	local ring = Style.stroke(f, C.slateLine, 2)
	ring.Name = "Ring"
	ring.BorderStrokePosition = Enum.BorderStrokePosition.Inner
	return f
end
Style.well = Style.card

---------------------------------------------------------------------------------------------------------------
-- buttons

local function press(b: GuiButton)
	local scale = Instance.new("UIScale")
	scale.Name = "Press"
	scale.Parent = b
	local function to(v: number, t: number)
		TweenService:Create(scale, TweenInfo.new(t, Enum.EasingStyle.Back), { Scale = v }):Play()
	end
	b.MouseEnter:Connect(function()
		to(P.Hover, 0.12)
	end)
	b.MouseLeave:Connect(function()
		to(1, 0.12)
	end)
	b.MouseButton1Down:Connect(function()
		to(P.Press, 0.06)
	end)
	b.MouseButton1Up:Connect(function()
		to(P.Hover, 0.18)
	end)
end

-- button colours by kind (older kind names map onto the palette)
local KINDS: { [string]: Color3 } = {
	red = C.red,
	orange = C.amber,
	gold = C.amber,
	amber = C.amber,
	green = C.green,
	blue = C.blue,
	purple = C.purple,
	dark = C.steel,
	steel = C.steel,
	done = C.done,
}

-- The button's own text stays invisible (the surface gradient would tint it); a child label draws it in white
-- with an ink stroke and follows the button's Text, TextSize, TextColor3, FontFace and TextTransparency.
local MIRRORED = {
	"Text",
	"TextSize",
	"TextColor3",
	"FontFace",
	"TextTransparency",
	"TextXAlignment",
	"TextYAlignment",
	"TextWrapped",
	"TextScaled",
	"RichText",
	"LineHeight",
}
local function mirrorText(b: TextButton): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.ZIndex = b.ZIndex + 2
	l.Parent = b
	local busy = false
	local function copy(prop: string)
		if busy then
			return
		end
		busy = true
		if prop == "TextTransparency" then
			local t = (b :: any).TextTransparency
			if t < 1 then
				l.TextTransparency = t
				b.TextTransparency = 1
			end
		else
			(l :: any)[prop] = (b :: any)[prop]
		end
		busy = false
		if prop == "TextSize" then
			Style.outline(l)
		end
	end
	for _, prop in MIRRORED do
		copy(prop)
		b:GetPropertyChangedSignal(prop):Connect(function()
			copy(prop)
		end)
	end
	b:GetPropertyChangedSignal("ZIndex"):Connect(function()
		l.ZIndex = b.ZIndex + 2
	end)
	l.TextTransparency = 0
	b.TextTransparency = 1
	Style.outline(l)
	return l
end

-- a colour button: surface recipe, white stroked text, squashes on press
function Style.button(parent: Instance, text: string, kind: string?, size: number?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.Text = text
	b.TextSize = size or P.ButtonText
	b.FontFace = F.display
	b.TextColor3 = C.text
	b.Parent = parent
	Style.surface(b, KINDS[kind or "green"] or C.green, P.CornerSmall)
	mirrorText(b)
	press(b)
	return b
end

-- the quiet "No thanks" button: steel, no gradient, never green
function Style.quietButton(parent: Instance, text: string): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.BackgroundColor3 = C.steel
	b.BorderSizePixel = 0
	b.Text = text
	b.TextSize = P.ButtonText
	b.FontFace = F.medium
	b.TextColor3 = C.text
	b.Size = UDim2.fromOffset(P.QuietWidth, P.QuietButton)
	b.Parent = parent
	Style.corner(b, P.CornerTile)
	local o = Style.stroke(b, C.ink, P.Outline)
	o.Name = "Outline"
	Style.shadow(b)
	press(b)
	return b
end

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

-- recolour a surface or a button made by Style.button
function Style.setKind(b: GuiObject, kind: string)
	Style.surface(
		b,
		KINDS[kind] or C.green,
		(b:FindFirstChildOfClass("UICorner") :: UICorner?)
				and (b:FindFirstChildOfClass("UICorner") :: UICorner).CornerRadius.Offset
			or P.CornerSmall
	)
end

---------------------------------------------------------------------------------------------------------------
-- bars, tags, badges

-- a progress bar: deep slate track with dark stripes and an ink outline, a glossy rounded fill; returns both
function Style.bar(parent: Instance, color: Color3?): (Frame, Frame)
	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.BackgroundColor3 = C.slateDeep
	back.BorderSizePixel = 0
	back.ClipsDescendants = true
	back.Parent = parent
	Style.corner(back, P.Bar / 2)
	local o = Style.stroke(back, C.ink, P.Outline)
	o.Name = "Outline"
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	Style.corner(fill, P.Bar / 2)
	Style.setBarColor(fill, color or C.green)
	return back, fill
end

-- recolour a bar's fill
function Style.setBarColor(fill: Frame, c: Color3)
	Style.gradient(fill, Style.shade(c, 0.4), c)
	local g = fill:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Style.shade(c, 0.4)),
			ColorSequenceKeypoint.new(0.6, c),
			ColorSequenceKeypoint.new(1, c),
		})
	end
end

-- kept for older callers: the road look's lane gaps, dashes and hazard bands are gone
function Style.laneGaps(_back: Frame, _behind: Color3) end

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
	local band = Instance.new("Frame")
	band.Name = "Hazard"
	band.BackgroundTransparency = 1
	band.Size = UDim2.new(1, 0, 0, height)
	band.Visible = false
	band.Parent = parent
	return band
end

-- one image from Config/Icons, fitted into its box; color tints the white ones
function Style.image(parent: Instance, id: number, color: Color3?): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Image = if id ~= 0 then `rbxassetid://{id}` else ""
	img.ScaleType = Enum.ScaleType.Fit
	img.ImageColor3 = color or C.text
	img.Parent = parent
	return img
end

-- one icon from the icon sheet (Config/Icons.Sheet), by name
function Style.icon(parent: Instance, name: string, size: number?): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = "Icon"
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Fit
	img.Size = UDim2.fromOffset(size or P.Icon, size or P.Icon)
	img.Parent = parent
	Style.setIcon(img, name)
	return img
end

function Style.setIcon(img: ImageLabel, name: string)
	local cell = Icons.Cells[name]
	if Icons.Sheet == 0 or not cell then
		img.Image = ""
		return
	end
	local n = Icons.Cell
	img.Image = `rbxassetid://{Icons.Sheet}`
	img.ImageRectSize = Vector2.new(n, n)
	img.ImageRectOffset = Vector2.new(cell[1] * n, cell[2] * n)
end

-- a small tag ("TUTORIAL", "HOURLY", "Driving"): a dark rounded chip, or a colour one, with stroked text
function Style.pill(parent: Instance, text: string, color: Color3?): TextLabel
	local p = Style.label(parent, text, P.TagText, F.display, C.text)
	p.BackgroundColor3 = color or C.ink
	p.BackgroundTransparency = if color then 0 else 0.45
	p.AutomaticSize = Enum.AutomaticSize.X
	p.Size = UDim2.fromOffset(0, P.Tag)
	Style.corner(p, P.Tag / 2)
	local o = Style.stroke(p, C.ink, P.Outline)
	o.Name = "Outline"
	o.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local ts = Instance.new("UIStroke")
	ts.Name = "TextStroke"
	ts.Color = C.ink
	ts.Thickness = 3
	ts.LineJoinMode = Enum.LineJoinMode.Round
	ts.Parent = p
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, P.TagPad)
	pad.PaddingRight = UDim.new(0, P.TagPad)
	pad.Parent = p
	return p
end

-- a red count or "-25%" badge on an object's top right corner
function Style.badge(parent: GuiObject, text: string): TextLabel
	local b = Style.label(parent, text, P.BadgeText, F.display, C.text)
	b.Name = "Badge"
	b.AnchorPoint = Vector2.new(0.5, 0.5)
	b.Position = UDim2.new(1, -P.BadgeInset, 0, P.BadgeInset)
	b.AutomaticSize = Enum.AutomaticSize.X
	b.Size = UDim2.fromOffset(P.Badge, P.Badge)
	b.BackgroundColor3 = C.red
	b.BackgroundTransparency = 0
	b.ZIndex = parent.ZIndex + 5
	Style.corner(b, P.Badge / 2)
	local o = Style.stroke(b, C.ink, P.Outline)
	o.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, P.BadgePad)
	pad.PaddingRight = UDim.new(0, P.BadgePad)
	pad.Parent = b
	local ts = Instance.new("UIStroke")
	ts.Color = C.ink
	ts.Thickness = 3
	ts.LineJoinMode = Enum.LineJoinMode.Round
	ts.Parent = b
	Style.shadow(b)
	return b
end

-- the red X on a card's top right corner: every pop-up and sheet has one
function Style.closeX(card: GuiObject, onClose: () -> ()): TextButton
	local x = Style.button(card, "X", "red", P.MainText)
	x.Name = "CloseX"
	x.AnchorPoint = Vector2.new(0.5, 0.5)
	x.Position = UDim2.new(1, -P.CloseInset, 0, P.CloseInset)
	x.Size = UDim2.fromOffset(P.CloseSize, P.CloseSize)
	x.ZIndex = card.ZIndex + 10
	Style.onTap(x, onClose)
	return x
end

-- a card's title across its top edge: an icon breaking the edge, then the stroked name
function Style.cardTitle(card: GuiObject, text: string, icon: string?): Frame
	local t = Instance.new("Frame")
	t.Name = "Title"
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(P.TitleAt[1], P.TitleAt[2])
	t.Size = UDim2.fromOffset(P.TitleWidth, P.TitleIcon)
	t.ZIndex = card.ZIndex + 4
	t.Parent = card
	local x = 0
	if icon then
		local i = Style.icon(t, icon, P.TitleIcon)
		i.ZIndex = t.ZIndex
		x = P.TitleIcon + P.TitleGap
	end
	local l = Style.title(t, text, P.TitleSize)
	l.Name = "Text"
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = UDim2.fromOffset(x, 0)
	l.Size = UDim2.new(1, -x, 1, 0)
	l.ZIndex = t.ZIndex
	return t
end

---------------------------------------------------------------------------------------------------------------
-- HUD pieces (sizes in Config/HudLayout)

local HL = require(ReplicatedStorage.Shared.Config.HudLayout)

-- a menu tile: a colour surface with its icon poking out of the top and its name hanging across the bottom edge
function Style.tile(parent: Instance, c: Color3, icon: string, name: string?): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = false
	b.Text = ""
	b.Size = UDim2.fromOffset(HL.Tile, HL.Tile)
	b.Parent = parent
	Style.surface(b, c, P.CornerTile)
	local i = Style.icon(b, icon, HL.TileIcon)
	i.AnchorPoint = Vector2.new(0.5, 0.5)
	i.Position = UDim2.new(0.5, 0, 0.5, -HL.IconRaise)
	i.ZIndex = b.ZIndex + 2
	if name then
		local l = Style.title(b, name, HL.TileName)
		l.Name = "Name"
		l.AnchorPoint = Vector2.new(0.5, 1)
		l.Position = UDim2.new(0.5, 0, 1, HL.NameDrop)
		l.Size = UDim2.fromOffset(HL.Tile, HL.TileName + 4)
		l.ZIndex = b.ZIndex + 3
	end
	press(b)
	return b
end

export type Tracker = {
	frame: TextButton,
	icon: ImageLabel,
	name: TextLabel,
	value: TextLabel,
	bar: Frame,
	fill: Frame,
}

-- a bare HUD row: an icon, a stroked name and number, and a bar under them (next car, pinned goals)
function Style.tracker(parent: Instance, icon: string, barColor: Color3): Tracker
	local f = Instance.new("TextButton")
	f.Name = "Tracker"
	f.AutoButtonColor = false
	f.Text = ""
	f.BackgroundTransparency = 1
	local h = HL.TrackText + 4 + HL.TrackLine + P.Bar
	f.Size = UDim2.fromOffset(HL.RightWidth, h)
	f.Parent = parent
	local i = Style.icon(f, icon, HL.TrackIcon)
	i.AnchorPoint = Vector2.new(0, 0.5)
	i.Position = UDim2.fromScale(0, 0.5)
	local x = HL.TrackIcon + HL.TrackGap
	local name = Style.title(f, "", HL.TrackText)
	name.Name = "Name"
	name.AutoLocalize = false
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.TextTruncate = Enum.TextTruncate.AtEnd
	name.Position = UDim2.fromOffset(x, 0)
	name.Size = UDim2.new(0.68, -x, 0, HL.TrackText + 4)
	local value = Style.title(f, "", HL.TrackText)
	value.Name = "Value"
	value.AutoLocalize = false
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.AnchorPoint = Vector2.new(1, 0)
	value.Position = UDim2.fromScale(1, 0)
	value.Size = UDim2.new(0.32, 0, 0, HL.TrackText + 4)
	value.TextColor3 = Style.shade(barColor, 0.45)
	local back, fill = Style.bar(f, barColor)
	back.Position = UDim2.new(0, x, 1, -P.Bar)
	back.Size = UDim2.new(1, -x, 0, P.Bar)
	Style.shadow(back)
	return { frame = f, icon = i, name = name, value = value, bar = back, fill = fill }
end

-- a toast: a colour surface pill with an icon breaking its left edge and stroked words (and an optional number)
function Style.toast(
	parent: Instance,
	c: Color3,
	icon: string?,
	text: string,
	small: boolean?
): Frame
	local h = if small then HL.ToastSmall else HL.ToastHeight
	local size = if small then HL.ToastTextSmall else HL.ToastText
	local iconSize = if small then HL.ToastIconSmall else HL.ToastIcon
	local t = Instance.new("Frame")
	t.Name = "Toast"
	t.Size = UDim2.fromOffset(0, h)
	t.Parent = parent
	Style.surface(t, c, P.CornerButton)
	local left = 20
	if icon then
		local i = Style.icon(t, icon, iconSize)
		i.AnchorPoint = Vector2.new(0, 0.5)
		i.Position = UDim2.new(0, 2, 0.5, -6)
		i.ZIndex = t.ZIndex + 2
		left = iconSize + 2
	end
	local l = Style.title(t, text, size)
	l.Name = "Text"
	l.AutoLocalize = false
	l.RichText = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Position = UDim2.fromOffset(left, 0)
	l.Size = UDim2.new(1, -left, 1, 0)
	l.ZIndex = t.ZIndex + 2
	local function fit()
		local pop = t:FindFirstChildOfClass("UIScale")
		local s = currentScale * (if pop then pop.Scale else 1)
		t.Size = UDim2.fromOffset(math.ceil(left + l.TextBounds.X / s + 20), h)
	end
	l:GetPropertyChangedSignal("TextBounds"):Connect(fit)
	fit()
	return t
end

-- Move a pop-up's own big title onto its top edge (with an icon, like Style.cardTitle) and close the gap it
-- leaves: everything placed from the top below the title moves up, and the card gets that much shorter. For pop-ups
-- built with a title row at the top; call it once the card's pieces are placed.
function Style.liftTitle(card: GuiObject, title: TextLabel, icon: string?)
	local top = title.Position.Y.Offset
	local bottom = top + title.Size.Y.Offset
	local delta = bottom - P.PopPad[1] + 6
	title.Rotation = 0
	title.TextColor3 = C.text
	title.TextSize = P.TitleSize
	title.TextScaled = false
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.AnchorPoint = Vector2.new(0, 0)
	title.FontFace = Style.fonts.display
	Style.outline(title)
	local x = P.TitleAt[1] + (if icon then P.TitleIcon + P.TitleGap else 0)
	title.Position = UDim2.fromOffset(x, P.TitleAt[2])
	title.Size = UDim2.new(1, -x - P.CloseSize, 0, P.TitleIcon)
	title.ZIndex = card.ZIndex + 4
	if icon then
		local i = Style.icon(card, icon, P.TitleIcon)
		i.Name = "TitleIcon"
		i.Position = UDim2.fromOffset(P.TitleAt[1], P.TitleAt[2])
		i.ZIndex = card.ZIndex + 4
	end
	if delta <= 0 then
		return
	end
	for _, c in card:GetChildren() do
		if c ~= title and c:IsA("GuiObject") and c.Name ~= "CloseX" and c.Name ~= "TitleIcon" then
			local pos = c.Position
			if pos.Y.Scale == 0 and pos.Y.Offset >= top then
				c.Position = UDim2.new(pos.X.Scale, pos.X.Offset, 0, pos.Y.Offset - delta)
			end
		end
	end
	if card.Size.Y.Scale == 0 then
		card.Size = UDim2.new(card.Size.X.Scale, card.Size.X.Offset, 0, card.Size.Y.Offset - delta)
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

return Style
