--!strict
-- Finding the live event from anywhere on the map, on this screen only: a tall light column rises over it,
-- and a plate with its word and the distance pins to the screen edge pointing the way. The giant (Giant in
-- Town) when it has streamed in, the Money Truck and the Boss Truck (client/EventProps.target), else the
-- EventSpot attribute (server/EventService.spot): where the crate lands, the giant from far away, the crowd,
-- ramp or downtown spot every other event happens at. Each with its own word and colour (Config/Events). Once the giant is in view the plate floats over its head instead; up close it hides and the name
-- tag (client/NameTags) takes over. Gone once the giant is toppled or walks off. Numbers: Config/Events
-- GiantFinder.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.Events)
local CrowdConfig = require(ReplicatedStorage.Shared.Config.Crowd)
local Clear = require(ReplicatedStorage.Shared.Rules.Clear)
local Joints = require(ReplicatedStorage.Shared.Joints)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local Loc = require(ReplicatedStorage.Shared.Loc)
local EventProps = require(script.Parent.EventProps)
local Style = require(script.Parent.Style)

local GiantFinder = {}

local G = Config.GiantFinder
local tint = CrowdConfig.Tags.Giant
local RED = Color3.fromRGB(tint[1], tint[2], tint[3])

local gui = Instance.new("ScreenGui")
gui.Name = "GiantFinder"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true -- camera points and this screen share one origin
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Enabled = false
Style.fit(gui)

-- the wedge that points the way (Config/Icons.Pointer), tucked behind the plate's edge and turned to the giant
local pointer = Style.image(gui, Icons.Pointer, RED)
pointer.Name = "Pointer"
pointer.AnchorPoint = Vector2.new(0.5, 0.5)
pointer.Size = UDim2.fromOffset(G.PointerImage, G.PointerImage)

-- the plate: a pixel box in the target's colour with its name and how far it is
local plateRefs: Style.Refs = {}
local plate = Style.build(
	gui,
	Kit.box(0, 0, G.PlateWidth, G.PlateHeight, "#" .. RED:ToHex(), {
		step = 2,
		shine = true,
		name = "Plate",
		children = {
			Kit.text(12, 15, G.PlateWidth - 24, 12, "GIANT", { al = "c", name = "Word" }),
			Kit.text(
				12,
				36,
				G.PlateWidth - 24,
				12,
				"",
				{ al = "c", c = "y", name = "Distance", raw = true }
			),
		},
	}),
	plateRefs
)
plate.AnchorPoint = Vector2.new(0.5, 0.5)
plate.ZIndex = 2

-- the light column, hovering BeamGap studs over its head: a billboard (drawn like screen UI, so the air's haze can't wash it out from across
-- the map), a fixed number of studs wide plus a few pixels so it never thins to nothing
local beam = Instance.new("BillboardGui")
beam.Name = "GiantBeam"
beam.ResetOnSpawn = false
beam.LightInfluence = 0
beam.AlwaysOnTop = false -- buildings in front still hide its foot
beam.Size = UDim2.new(G.BeamWidth, G.BeamMinPixels, G.BeamHeight, 0)
-- its foot just over the giant's head, rising straight up the screen (a billboard stays upright on screen, so
-- centring it high in the sky would lean it away from the giant)
beam.SizeOffset = Vector2.new(0, 0.5)
beam.Enabled = false
local glow = Instance.new("Frame")
glow.Size = UDim2.fromScale(1, 1)
glow.BackgroundColor3 = RED
glow.BackgroundTransparency = G.BeamTransparency
glow.BorderSizePixel = 0
glow.Parent = beam
local core = Instance.new("Frame")
core.AnchorPoint = Vector2.new(0.5, 0)
core.Position = UDim2.fromScale(0.5, 0)
core.Size = UDim2.fromScale(G.BeamCore, 1)
core.BackgroundColor3 = Color3.new(1, 1, 1)
core.BackgroundTransparency = G.BeamTransparency
core.BorderSizePixel = 0
core.Parent = beam

local giant: Model? = nil
-- an invisible part at the EventSpot, for the column and the plate to stand on
local spotPart = Instance.new("Part")
spotPart.Name = "EventSpotMark"
spotPart.Anchored = true
spotPart.CanCollide = false
spotPart.CanQuery = false
spotPart.CanTouch = false
spotPart.Transparency = 1
spotPart.Size = Vector3.new(1, 8, 1)
local byKey: { [string]: Config.Event } = {}
for _, e in Config.List do
	byKey[e.key] = e
end
-- the trucks name themselves (their health bar): their plate only points the way while they're off screen
local NAMED = { [Config.MoneyTruck.Mark] = true, [Config.BossTruck.Mark] = true }
local scanAt = 0
local look = { word = "GIANT", color = RED }

-- the plate's word and the marks' colour
local function setLook(word: string, color: Color3)
	if look.word == word and look.color == color then
		return
	end
	look.word, look.color = word, color
	Style.setText(plateRefs.Word, Loc.source(word))
	Style.setBox(plate, color)
	pointer.ImageColor3 = color
	glow.BackgroundColor3 = color
end

-- what this module wants shown; Enabled is written only when that changes, so the UI OFF button
-- (client/HideUi) can hold these off and bring them back as they should be
local want = { gui = false, beam = false }
local function showGui(on: boolean)
	if want.gui ~= on then
		want.gui = on
		gui.Enabled = on
	end
end
local function showBeam(on: boolean)
	if want.beam ~= on then
		want.beam = on
		beam.Enabled = on
	end
end

local function findGiant(): Model?
	local folder = workspace:FindFirstChild("Npcs")
	if not folder then
		return nil
	end
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and typeof(m:GetAttribute("GiantHp")) == "number" then
			return m
		end
	end
	return nil
end

local function hide()
	showGui(false)
	showBeam(false)
end

local function update()
	local now = os.clock()
	if now >= scanAt or (giant and not giant.Parent) then
		scanAt = now + G.ScanSeconds
		giant = findGiant()
		-- this screen's copy of a rescaled rig can keep ordinary-sized joints: put them right (Shared/Joints)
		if giant and Joints.stale(giant) > 0 then
			Joints.refresh(giant)
		end
	end
	local m = giant
	local cam = workspace.CurrentCamera
	local head = m and m:FindFirstChild("Head") :: BasePart?
	if m and head and not m:GetAttribute("Down") then
		setLook("GIANT", RED)
	else
		-- no giant up: the live event's truck or crate, if it has one
		local part, word, color = EventProps.target()
		local key = workspace:GetAttribute("Event")
		local spot = workspace:GetAttribute("EventSpot")
		local e = if typeof(key) == "string" then byKey[key] else nil
		if not part and e and typeof(spot) == "Vector3" then
			spotPart.Position = spot + Vector3.new(0, 4, 0)
			if not spotPart.Parent then
				spotPart.Parent = workspace
			end
			part, word, color =
				spotPart, e.mark, (Style.colors :: any)[e.color] or Style.colors.gold
		end
		head = part
		setLook(word, color)
	end
	if not cam or not head then
		hide()
		return
	end
	local top = head.Position + Vector3.new(0, head.Size.Y / 2, 0)
	if beam.Adornee ~= head then
		beam.Adornee = head
		-- the column's foot hovers a little over the head, so it never covers the giant itself
		beam.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y / 2 + G.BeamGap, 0)
	end
	showBeam(true)

	local root = Players.LocalPlayer.Character and Players.LocalPlayer.Character.PrimaryPart
	local from = if root then root.Position else cam.CFrame.Position
	local studs = (Vector3.new(top.X, 0, top.Z) - Vector3.new(from.X, 0, from.Z)).Magnitude
	-- close by the name tag takes over; an open sheet (garage, store, goals) has the screen
	if studs < G.HideWithin or Style.sheetOpen() then
		showGui(false)
		return
	end
	showGui(true)
	Style.setText(plateRefs.Distance, `{math.floor(studs + 0.5)}{G.Unit}`)

	-- everything below in real pixels, then divided by the shared scale for offsets
	local s = Style.scale()
	local vp = cam.ViewportSize
	local center = vp / 2
	local margin = G.EdgeMargin * s
	local sp = cam:WorldToViewportPoint(top)
	local p = Vector2.new(sp.X, sp.Y)
	local behind = sp.Z < 0
	local at: Vector2, dir: Vector2
	if
		not behind
		and p.X >= margin
		and p.X <= vp.X - margin
		and p.Y >= margin
		and p.Y <= vp.Y - margin
	then
		-- in view: a truck's own health bar names it, so its plate only points the way while it's off screen
		if NAMED[look.word] then
			showGui(false)
			return
		end
		-- the giant: float over its head, pointing down at it
		at, dir = p - Vector2.new(0, G.AboveHead * s), Vector2.new(0, 1)
	else
		-- off screen: pin to the edge in its direction (behind the camera the projection is mirrored)
		local d = if behind then center - p else p - center
		if d.Magnitude < 1 then
			d = Vector2.new(0, 1)
		end
		local kx = if math.abs(d.X) > 1e-3 then (center.X - margin) / math.abs(d.X) else math.huge
		local ky = if math.abs(d.Y) > 1e-3 then (center.Y - margin) / math.abs(d.Y) else math.huge
		at, dir = center + d * math.min(kx, ky), d.Unit
	end
	-- never past the margin (a short window, or the head right at the top)
	at = Vector2.new(
		math.clamp(at.X, margin, vp.X - margin),
		math.clamp(at.Y, margin, vp.Y - margin)
	)
	-- off the controls card and the speedometer (they're in inset space; this screen ignores the inset)
	local inset = GuiService:GetGuiInset()
	local keep = Style.keepClear()
	for _, r in keep do
		r.x += inset.X
		r.y += inset.Y
	end
	-- and off the event sign and its card (their screen ignores the inset, like this one)
	local banner = Players.LocalPlayer.PlayerGui:FindFirstChild("EventBanner")
	for _, g in (if banner then banner:GetChildren() else {}) do
		if g:IsA("GuiObject") and g.Visible and g.AbsoluteSize.X > 0 then
			local gp, gs = g.AbsolutePosition, g.AbsoluteSize
			table.insert(keep, { x = gp.X, y = gp.Y, w = gs.X, h = gs.Y })
		end
	end
	local cx, cy = Clear.slide(
		at.X,
		at.Y,
		(G.PlateWidth + G.Pointer * 2) * s,
		(G.PlateHeight + G.Pointer * 2) * s,
		keep,
		vp.X,
		vp.Y,
		G.ClearGap * s
	)
	at = Vector2.new(cx, cy)
	local pos = at / s
	plate.Position = UDim2.fromOffset(pos.X, pos.Y)
	-- the pointer sits where the plate's edge meets the way to the giant
	local hw, hh = G.PlateWidth / 2, G.PlateHeight / 2
	local tx = if math.abs(dir.X) > 1e-3 then hw / math.abs(dir.X) else math.huge
	local ty = if math.abs(dir.Y) > 1e-3 then hh / math.abs(dir.Y) else math.huge
	local tip = pos + dir * (math.min(tx, ty) + G.Pointer * 0.3)
	pointer.Position = UDim2.fromOffset(tip.X, tip.Y)
	pointer.Rotation = math.deg(math.atan2(dir.Y, dir.X))
end

function GiantFinder.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	beam.Parent = playerGui
	RunService.RenderStepped:Connect(update)
end

return GiantFinder
