--!strict
-- The full-screen city map: a top-down picture of the city (Config/CityMap.Tiles) with a pin per player. You are
-- a pink arrow turned the way you face, friends are yellow pins with their names, everyone else is a small faded
-- white pin, and the live contest's leader wears a crown. Tap or click a pin (gamepad: LB / RB) to see who it is
-- and what they drive. The stunt park, Stadium Row and the live event's spot are marked. Zoom with the mouse
-- wheel, a pinch, the + / - buttons or gamepad Y / X; drag (or the right stick) to move round; ME centres on you.
-- Opens from the MAP tab, M or a left-stick click (Config Key / PadKey); closes from its X, the same again, or B. Driving
-- goes on behind it; it counts as a menu (Popups.addBusy), so the phone driving buttons hide while it's open.
-- The server sends spots once a second only while it's open (MapOpen / MapDots, server/CityMapService); dots
-- slide between updates. Your own arrow follows your character every frame.
-- Purple squares mark the areas you can teleport to (Config/Teleport): tap one and its panel's TELEPORT key
-- sends you there, car and all (server/TeleportService), then counts down the cooldown.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Cfg = require(ReplicatedStorage.Shared.Config.CityMap)
local Country = require(ReplicatedStorage.Shared.Config.Country)
local Suburbs = require(ReplicatedStorage.Shared.Config.Suburbs)
local TeleportCfg = require(ReplicatedStorage.Shared.Config.Teleport)
local TeleportRules = require(ReplicatedStorage.Shared.Rules.Teleport)
local World = require(ReplicatedStorage.Shared.Config.World)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Rules = require(ReplicatedStorage.Shared.Rules.CityMap)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)
local Pad = require(script.Parent.Pad)
local Popups = require(script.Parent.Popups)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Style = require(script.Parent.Style)

local CityMap = {}
CityMap.onOpen = nil :: (() -> ())? -- set by the client entry: closes the garage, store and goals

local player = Players.LocalPlayer
local C = Style.colors

local gui = Style.gui("CityMap", Cfg.DisplayOrder)

-- the sheet (Shared.Ui.SheetSpec.cityMap): the map on the left with the zoom keys over it, and a column on the
-- right with the picked player's or teleport area's panel and the key to the marks
local modal = Style.modal(
	gui,
	SheetSpec.cityMap({
		sub = Style.upper(
			Loc.source(
				if UserInputService.TouchEnabled
					then "Tap a dot to see who it is"
					else "Click a dot to see who it is"
			)
		),
		legend = {
			{ icon = "arrowme", label = Style.upper(Loc.text("BoardYou")) },
			{ icon = "pinf", label = Style.upper(Loc.source("FRIEND")) },
			{ icon = "pinw", label = Style.upper(Loc.source("PLAYER")) },
			{ icon = "crown", label = Style.upper(Loc.source("EVENT LEADER")) },
			{ icon = "trophy", label = Style.upper(Loc.source("LIVE EVENT")) },
			{ box = TeleportCfg.RingColour, label = Style.upper(Loc.source("TELEPORT")) },
		},
		me = Style.upper(Loc.source("ME")),
		teleport = Style.upper(Loc.source("TELEPORT")),
	}),
	"Sheet"
)
local sheet = modal.cover
local refs = modal.refs
Style.setText(refs.Title, Loc.source("City map"))
local close = refs.Close :: TextButton
local WINDOW_W, WINDOW_H = SheetSpec.MapWindow[1], SheetSpec.MapWindow[2]

-- the window onto the map ("Picture"), and inside it the canvas: the whole picture in tiles with the layers
-- drawn on it (places, the event, pins, names), all in its 0..1 square. Zooming sizes the canvas, moving shifts it.
local picture = Instance.new("Frame")
picture.Name = "Picture"
picture.BackgroundColor3 = C.skyDD
picture.BorderSizePixel = 0
picture.ClipsDescendants = true
picture.Size = UDim2.fromScale(1, 1)
picture.Parent = refs.Map
local canvas = Instance.new("Frame")
canvas.Name = "Canvas"
canvas.BackgroundTransparency = 1
canvas.Size = UDim2.fromScale(1, 1)
canvas.Parent = picture
do
	local g = Cfg.TileGrid
	for i, id in Cfg.Tiles do
		local col, row = (i - 1) % g, (i - 1) // g
		local t = Instance.new("ImageLabel")
		t.Name = `Tile{i}`
		t.BackgroundTransparency = 1
		t.Image = if id ~= 0 then `rbxassetid://{id}` else ""
		t.ScaleType = Enum.ScaleType.Stretch
		t.Position = UDim2.fromScale(col / g, row / g)
		t.Size = UDim2.new(1 / g, 1, 1 / g, 1) -- one px over, so no seam shows between tiles
		t.Parent = canvas
	end
end
-- taps, clicks, drags and the wheel land here (over the canvas, under the zoom buttons)
local tapArea = Instance.new("TextButton")
tapArea.Name = "TapArea" -- not a gamepad stop (Pad.selectAll skips it): LB / RB pick players there
tapArea.BackgroundTransparency = 1
tapArea.Text = ""
tapArea.Size = UDim2.fromScale(1, 1)
tapArea.ZIndex = 10
tapArea.Parent = picture

local function layer(name: string, z: number): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = z
	f.Parent = canvas
	return f
end
local placesLayer = layer("Places", 2)
-- every mark is ZIndex 1 in its layer, so layers stack in the order made: the teleport squares go in before the
-- players' marks, so one never hides a player (your own arrow at the spawn plaza)
local teleportLayer = layer("Teleports", 2)
local othersLayer = layer("Others", 3)
local friendsLayer = layer("Friends", 4)
local selfLayer = layer("You", 6)

-- + / - and ME over the window's right side
local zoomIn, zoomOut, meButton =
	refs.ZoomIn :: TextButton, refs.ZoomOut :: TextButton, refs.ZoomMe :: TextButton

-- the marks, from the pixel icon sheet: other players' pins (friends' are yellow), your arrow, the leader's crown
local function pin(parent: Instance, size: number, friend: boolean, fade: number): ImageLabel
	local d = Style.icon(parent, if friend then "pinf" else "pinw", size)
	d.Name = "Pin"
	d.AnchorPoint = Vector2.new(0.5, 0.8)
	d.Position = UDim2.fromOffset(0, 0)
	d.ImageTransparency = fade
	return d
end

local function arrow(parent: Instance, size: number): ImageLabel
	local a = Style.icon(parent, "arrowme", size)
	a.Name = "Arrow"
	a.AnchorPoint = Vector2.new(0.5, 0.5)
	a.Position = UDim2.fromScale(0.5, 0.5)
	return a
end

local function crown(parent: Instance, size: number): ImageLabel
	local c = Style.icon(parent, "crown", size)
	c.Name = "Crown"
	c.AnchorPoint = Vector2.new(0.5, 1)
	return c
end

local function placeLabel(parent: Instance, text: string, u: number, v: number): Frame
	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(u, v)
	holder.Size = UDim2.fromOffset(0, 0)
	holder.Parent = parent
	local words = Style.upper(Loc.source(text))
	local w = Style.Kit.len(words) * 12
	Style.text(holder, -w / 2, -6, w, 12, words, { al = "c" })
	return holder
end

-- the teleport areas (Config/Teleport) and their squares; a place label on the same spot gives way to the square
local areas = TeleportRules.areas(TeleportCfg.Places, World.Map, Suburbs.Hoods, Country.Moto.Rect)
local rings: { [string]: { holder: Frame, ring: GuiObject, name: Frame } } = {}

for _, p in Cfg.Places do
	if not TeleportRules.find(areas, p.key) then
		local u, v = Rules.toMap(p.x, p.z, Cfg)
		placeLabel(placesLayer, p.name, u, v).Name = p.key
	end
end

for _, a in areas do
	local u, v = Rules.toMap(a.x, a.z, Cfg)
	local holder = Instance.new("Frame")
	holder.Name = a.key
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(u, v)
	holder.Size = UDim2.fromOffset(TeleportCfg.RingPicked, TeleportCfg.RingPicked)
	holder.Parent = teleportLayer
	-- a kit box: purple with an ink edge (the picked one is yellow and bigger)
	local ring = Style.build(
		holder,
		Style.Kit.box(
			0,
			0,
			TeleportCfg.RingPicked,
			TeleportCfg.RingPicked,
			TeleportCfg.RingColour,
			{ shine = true }
		)
	)
	ring.Name = "Ring"
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	local grow = Instance.new("UIScale")
	grow.Scale = TeleportCfg.Ring / TeleportCfg.RingPicked
	grow.Parent = ring
	-- its name shows under it while it's picked
	local name = placeLabel(holder, a.name, 0.5, 1)
	name.Position = UDim2.new(0.5, 0, 1, 12)
	name.Visible = false
	rings[a.key] = { holder = holder, ring = ring, name = name }
end

local eventPin = Instance.new("Frame")
eventPin.Name = "Event"
eventPin.BackgroundTransparency = 1
eventPin.AnchorPoint = Vector2.new(0.5, 0.5)
eventPin.Size = UDim2.fromOffset(0, 0)
eventPin.Visible = false
eventPin.ZIndex = 5
eventPin.Parent = canvas
do
	local s = Style.icon(eventPin, "trophy", Cfg.EventPin)
	s.AnchorPoint = Vector2.new(0.5, 0.5)
	s.ZIndex = 5
end

---------------------------------------------------------------- dots

type Dot = {
	id: number,
	holder: Frame,
	mark: GuiObject, -- the pin or your arrow
	size: number, -- the mark's size when not picked
	pinned: boolean, -- a pin (tip on the spot), not your arrow (centred)
	name: GuiObject,
	crown: ImageLabel,
	-- where it slides from and to, and when the last update came
	fromX: number,
	fromZ: number,
	fromH: number,
	toX: number,
	toZ: number,
	toH: number,
	at: number,
	x: number, -- where it's drawn now
	z: number,
	h: number,
	friend: boolean,
	inCar: boolean,
	ride: number?, -- whose car they ride in, when it's someone else's
}

local dots: { [number]: Dot } = {}
local friends: { [number]: boolean } = {}
local leaderId = 0
local selectedId: number? = nil
local selectedArea: TeleportRules.Area? = nil
local tpAnswer = "" -- the server's last refusal, shown on the panel until the next pick
local isOpen = false

-- whether a player is one of yours (asked once each; Studio test players count when Config says so)
local function isFriend(p: Player): boolean
	if p == player then
		return false
	end
	local known = friends[p.UserId]
	if known ~= nil then
		return known
	end
	if p.UserId <= 0 then
		friends[p.UserId] = RunService:IsStudio() and Cfg.StudioFriends
		return friends[p.UserId]
	end
	friends[p.UserId] = false
	task.spawn(function()
		local ok, yes = pcall(function()
			return player:IsFriendsWith(p.UserId)
		end)
		friends[p.UserId] = ok and yes == true
	end)
	return false
end

local function destroyDot(id: number)
	local d = dots[id]
	if d then
		d.holder:Destroy()
		dots[id] = nil
	end
end

local function makeDot(id: number, x: number, z: number, h: number): Dot
	local p = Players:GetPlayerByUserId(id)
	local you = p == player
	local friend = p ~= nil and isFriend(p)
	local holder = Instance.new("Frame")
	holder.Name = tostring(id)
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Size = UDim2.fromOffset(0, 0)
	holder.Parent = if you then selfLayer elseif friend then friendsLayer else othersLayer
	local mark: GuiObject
	local size = if you then Cfg.SelfArrow elseif friend then Cfg.FriendPin else Cfg.OtherPin
	if you then
		mark = arrow(holder, size)
	else
		mark = pin(holder, size, friend, if friend then 0 else Cfg.OtherFade)
	end
	-- a pin's name hangs under its tip and its crown sits on its head; your arrow is centred on your spot
	local below = if you then size / 2 + 2 else 2
	local top = if you then -size / 2 + 2 else -size + 2
	local nameText = Style.upper(if p then p.DisplayName else "")
	local nameW = Style.Kit.len(nameText) * 12
	local name = Style.text(holder, -nameW / 2, below + 3, nameW, 12, nameText, {
		c = if friend then "y" else "w",
		al = "c",
	})
	name.Visible = friend
	local c = crown(holder, Cfg.Crown)
	c.Position = UDim2.fromOffset(0, top)
	c.Visible = false
	local d: Dot = {
		id = id,
		holder = holder,
		mark = mark,
		size = size,
		pinned = not you,
		name = name,
		crown = c,
		fromX = x,
		fromZ = z,
		fromH = h,
		toX = x,
		toZ = z,
		toH = h,
		at = os.clock(),
		x = x,
		z = z,
		h = h,
		friend = friend,
		inCar = false,
	}
	dots[id] = d
	return d
end

-- the car you're sitting in (yours, or someone else's as a rider: a model with an OwnerId) and its owner's id
local function selfCar(): (Model?, number?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local at: Instance? = humanoid and humanoid.SeatPart and humanoid.SeatPart.Parent
	while at and at ~= workspace do
		local owner = at:GetAttribute("OwnerId")
		if at:IsA("Model") and typeof(owner) == "number" then
			return at, owner
		end
		at = at.Parent
	end
	return nil, nil
end

-- your own spot, straight from your character (or your car while you're in it)
local function selfSpot(): (number?, number?, number?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local cf = root.CFrame
	local car = selfCar()
	if car then
		cf = car:GetPivot()
	end
	local look = cf.LookVector
	return cf.Position.X, cf.Position.Z, Rules.heading(look.X, look.Z)
end

local function onDots(flat: { any }, leader: any, ex: any, ez: any)
	if not isOpen then
		return
	end
	leaderId = if typeof(leader) == "number" then leader else 0
	if typeof(ex) == "number" and typeof(ez) == "number" then
		local u, v = Rules.toMap(ex, ez, Cfg)
		eventPin.Position = UDim2.fromScale(u, v)
		eventPin.Visible = true
	else
		eventPin.Visible = false
	end
	local seen: { [number]: boolean } = {}
	local now = os.clock()
	for _, s in Rules.unpack(flat) do
		if s.id ~= player.UserId and Players:GetPlayerByUserId(s.id) then
			seen[s.id] = true
			local d = dots[s.id]
			if not d then
				local fresh = makeDot(s.id, s.x, s.z, s.h)
				fresh.inCar, fresh.ride = s.car, s.ride
			else
				d.fromX, d.fromZ, d.fromH = d.x, d.z, d.h
				d.toX, d.toZ, d.toH = s.x, s.z, s.h
				d.at = now
				d.inCar, d.ride = s.car, s.ride
			end
		end
	end
	for id in dots do
		if id ~= player.UserId and not seen[id] then
			destroyDot(id)
		end
	end
	if selectedId and selectedId ~= player.UserId and not dots[selectedId] then
		selectedId = nil
	end
end

---------------------------------------------------------------- the picked player's card

-- the picked player's pin grows, shows full strength and shows their name (friends' names always show)
local function setRing(id: number?)
	for did, d in dots do
		local want = did == id
		if d.pinned then
			local img = d.mark :: ImageLabel
			img.ImageTransparency = if want or d.friend then 0 else Cfg.OtherFade
			d.holder.ZIndex = if want then 2 else 1
		end
		d.name.Visible = d.friend or (want and did ~= player.UserId)
	end
end

local function refreshCard()
	local p = selectedId and Players:GetPlayerByUserId(selectedId)
	refs.Picked.Visible = p ~= nil and selectedArea == nil
	if not p then
		return
	end
	local you = p == player
	local friend = not you and friends[p.UserId] == true
	local tag = if you
		then Loc.text("BoardYou")
		elseif p.UserId == leaderId then Loc.source("LEADER")
		else nil
	Style.setText(refs.PickedName, string.sub(p.DisplayName, 1, SheetSpec.MapNameChars))
	Style.setTextColour(refs.PickedName, if friend then "y" else "w")
	-- driving their own car, riding in someone else's, or on foot
	local d = dots[p.UserId]
	local seated, rideId = false, nil
	if you then
		local inside, owner = selfCar()
		seated = inside ~= nil and owner == player.UserId
		rideId = if inside and owner ~= player.UserId then owner else nil
	elseif d then
		seated, rideId = d.inCar, d.ride
	end
	local owner = if rideId then Players:GetPlayerByUserId(rideId) else (if seated then p else nil)
	local carId = owner and owner:GetAttribute("VehicleId")
	local car = typeof(carId) == "string" and Vehicles.ById[carId] or nil
	local line
	if rideId then
		line = if owner
			then Loc.text("MapRidingIn", { name = Loc.upper(string.sub(owner.DisplayName, 1, 12)) })
			else Loc.text("MapRiding")
	elseif car then
		line = Loc.source("DRIVING") .. ": " .. Loc.source(car.name)
	else
		line = Loc.source("ON FOOT")
	end
	Style.setText(refs.PickedLine, if tag then tag .. " | " .. line else line)
end

-- the teleport panel: the picked area, and the key's cooldown or why the server said no
local REFUSED = {
	Cooldown = "NOT READY YET",
	Passenger = "ONLY THE DRIVER CAN",
	Event = "TOO CLOSE TO THE EVENT",
	Dead = "WAIT TO RESPAWN",
	Unknown = "NO ROOM THERE, TRY AGAIN",
}
local goKey = refs.Go :: GuiButton
refs.Area.Visible = false
local function refreshTeleport()
	local a = selectedArea
	refs.Area.Visible = a ~= nil
	if not a then
		return
	end
	refs.Picked.Visible = false
	Style.setText(refs.AreaName, Loc.source(a.name))
	local readyAt = player:GetAttribute("TeleportReadyAt")
	local left = TeleportRules.secondsLeft(
		workspace:GetServerTimeNow(),
		if typeof(readyAt) == "number" then readyAt else 0
	)
	local words = if left > 0
		then Loc.text("TeleportReady", { time = string.format("%d:%02d", left // 60, left % 60) })
		else Loc.source("TELEPORT")
	Style.setKeyText(goKey, words, Style.keySize(words, 267, { 18, 12 }))
	Style.setKey(goKey, if left > 0 then "gy" else "o", left > 0)
	Style.setText(
		refs.AreaLine,
		Loc.source(if tpAnswer ~= "" then tpAnswer else "YOU AND YOUR CAR")
	)
end

local function showRings()
	for key, r in rings do
		local on = selectedArea ~= nil and selectedArea.key == key
		local grow = r.ring:FindFirstChildOfClass("UIScale")
		if grow then
			grow.Scale = if on then 1 else TeleportCfg.Ring / TeleportCfg.RingPicked
		end
		Style.setBox(
			r.ring,
			Color3.fromHex(if on then TeleportCfg.RingPickedColour else TeleportCfg.RingColour)
		)
		r.name.Visible = on
		r.holder.ZIndex = if on then 2 else 1
	end
end

local function pickArea(a: TeleportRules.Area?)
	selectedArea = a
	tpAnswer = ""
	showRings()
	refreshTeleport()
end

local function pick(id: number?)
	selectedId = id
	setRing(id)
	if selectedArea then
		pickArea(nil)
	end
	refreshCard()
end

---------------------------------------------------------------- zoom and move

local zoom = 1
local panX, panY = 0, 0 -- the canvas's offset in the window, layout px

-- the window is wider than it is tall; the square picture is as wide as the window at zoom 1, so it pans up
-- and down from the start
local function windowSize(): number
	return WINDOW_W
end

local function applyView()
	local w = windowSize()
	panX = Rules.clampPan(panX, zoom, w)
	panY = math.clamp(panY, math.min(0, WINDOW_H - w * zoom), 0)
	canvas.Size = UDim2.fromOffset(w * zoom, w * zoom)
	canvas.Position = UDim2.fromOffset(panX, panY)
end

-- zoom to z, keeping the window point (ax, ay) (layout px from its top left; the middle if not given) still
local function zoomTo(z: number, ax: number?, ay: number?)
	local w = windowSize()
	z = math.clamp(z, Cfg.MinZoom, Cfg.MaxZoom)
	panX = Rules.zoomAbout(panX, ax or w / 2, zoom, z)
	panY = Rules.zoomAbout(panY, ay or WINDOW_H / 2, zoom, z)
	zoom = z
	applyView()
end

-- put a spot on the picture (u, v: 0..1) in the window's middle (as near as the edges allow)
local function centreOn(u: number, v: number)
	local w = windowSize()
	panX = w / 2 - u * w * zoom
	panY = WINDOW_H / 2 - v * w * zoom
	applyView()
end

local function centreOnPlayer(id: number?)
	local d = if id then dots[id] else nil
	if d then
		local u, v = Rules.toMap(d.x, d.z, Cfg)
		centreOn(u, v)
	end
end

-- a real-px point as layout px from the window's top left
local function inWindow(pos: Vector2): (number, number)
	local k = Style.scale()
	local a = picture.AbsolutePosition
	return (pos.X - a.X) / k, (pos.Y - a.Y) / k
end

-- the marker nearest a tap or click (real px), if one is close enough and the point is inside the window
local function pickAt(pos: Vector2)
	local a, sz = picture.AbsolutePosition, picture.AbsoluteSize
	if pos.X < a.X or pos.Y < a.Y or pos.X > a.X + sz.X or pos.Y > a.Y + sz.Y then
		return
	end
	-- a teleport square beats a player's mark
	do
		local rpts, keys = {}, {}
		for key, r in rings do
			local m = r.ring.AbsolutePosition + r.ring.AbsoluteSize / 2
			table.insert(rpts, { x = m.X, y = m.Y })
			table.insert(keys, key)
		end
		local i = Rules.pick(rpts, pos.X, pos.Y, TeleportCfg.TapRadius * Style.scale())
		if i then
			pick(nil)
			pickArea(TeleportRules.find(areas, keys[i]))
			return
		end
	end
	local pts, ids = {}, {}
	for id, d in dots do
		local m = d.mark.AbsolutePosition + d.mark.AbsoluteSize / 2
		table.insert(pts, { x = m.X, y = m.Y })
		table.insert(ids, id)
	end
	local i = Rules.pick(pts, pos.X, pos.Y, Cfg.TapRadius * Style.scale())
	pick(if i then ids[i] else nil)
end

local mouseDown = false
local pressAt = Vector2.zero
local lastMouse = Vector2.zero
local moved = false
local touches: { [InputObject]: Vector2 } = {}

local function touchCount(): number
	local n = 0
	for _ in touches do
		n += 1
	end
	return n
end

local function at2(input: InputObject): Vector2
	return Vector2.new(input.Position.X, input.Position.Y)
end

tapArea.InputBegan:Connect(function(input)
	local pos = at2(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		mouseDown, moved = true, false
		pressAt, lastMouse = pos, pos
	elseif input.UserInputType == Enum.UserInputType.Touch then
		touches[input] = pos
		if touchCount() == 1 then
			pressAt, moved = pos, false
		else
			moved = true -- a pinch is never a tap
		end
	end
end)

-- the mouse wheel over the window zooms about the pointer
tapArea.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel then
		local ax, ay = inWindow(at2(input))
		zoomTo(zoom * Cfg.WheelStep ^ input.Position.Z, ax, ay)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if not isOpen then
		return
	end
	local k = Style.scale()
	local pos = at2(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement and mouseDown then
		if (pos - pressAt).Magnitude > Cfg.DragStart * k then
			moved = true
		end
		if moved then
			local delta = (pos - lastMouse) / k
			panX += delta.X
			panY += delta.Y
			applyView()
		end
		lastMouse = pos
	elseif input.UserInputType == Enum.UserInputType.Touch and touches[input] then
		local before = touches[input]
		local other: Vector2? = nil
		for t, p in touches do
			if t ~= input then
				other = p
			end
		end
		touches[input] = pos
		if not other then
			if (pos - pressAt).Magnitude > Cfg.DragStart * k then
				moved = true
			end
			if moved then
				local delta = (pos - before) / k
				panX += delta.X
				panY += delta.Y
				applyView()
			end
		else
			-- two fingers: follow their middle, and zoom by how much further apart they are, about it
			local d0, d1 = (before - other).Magnitude, (pos - other).Magnitude
			local mid0, mid1 = (before + other) / 2, (pos + other) / 2
			panX += (mid1.X - mid0.X) / k
			panY += (mid1.Y - mid0.Y) / k
			if d0 > 1 then
				local ax, ay = inWindow(mid1)
				zoomTo(zoom * d1 / d0, ax, ay)
			else
				applyView()
			end
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 and mouseDown then
		mouseDown = false
		if isOpen and not moved then
			pickAt(at2(input))
		end
	elseif input.UserInputType == Enum.UserInputType.Touch and touches[input] then
		touches[input] = nil
		if isOpen and not moved and touchCount() == 0 then
			pickAt(at2(input))
		end
	end
end)

Style.onTap(zoomIn, function()
	zoomTo(zoom * Cfg.ZoomStep)
end)
Style.onTap(zoomOut, function()
	zoomTo(zoom / Cfg.ZoomStep)
end)
Style.onTap(meButton, function()
	pick(player.UserId)
	zoomTo(math.max(zoom, Cfg.MeZoom))
	centreOnPlayer(player.UserId)
end)

-- gamepad: the right stick moves it, Y / X zoom (bound only while it's open, over the camera and the car's keys)
local padPan = Vector2.zero
local function bindPad()
	ContextActionService:BindActionAtPriority("RoyfCityMapPan", function(_, _, input)
		padPan = at2(input)
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Thumbstick2)
	ContextActionService:BindActionAtPriority("RoyfCityMapZoom", function(_, state, input)
		if state == Enum.UserInputState.Begin then
			zoomTo(
				if input.KeyCode == Enum.KeyCode.ButtonY
					then zoom * Cfg.ZoomStep
					else zoom / Cfg.ZoomStep
			)
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonY, Enum.KeyCode.ButtonX)
end
local function unbindPad()
	ContextActionService:UnbindAction("RoyfCityMapPan")
	ContextActionService:UnbindAction("RoyfCityMapZoom")
	padPan = Vector2.zero
end

-- the players in the order LB / RB steps through them: you, then friends, then everyone else, by name
local function order(): { number }
	local list = {}
	for id in dots do
		table.insert(list, id)
	end
	table.sort(list, function(a, b)
		local da, db = dots[a], dots[b]
		local ra = if a == player.UserId then 0 elseif da.friend then 1 else 2
		local rb = if b == player.UserId then 0 elseif db.friend then 1 else 2
		if ra ~= rb then
			return ra < rb
		end
		return da.name.Text < db.name.Text
	end)
	return list
end

-- LB / RB: through the players, then the teleport areas (Config/Teleport's order), and round again. On an area
-- the selection goes to its TELEPORT key, so A sends you there
local function step(dir: number)
	local list = order()
	local n = #list + #areas
	if n == 0 then
		return
	end
	local at: number? = nil
	if selectedArea then
		for k, a in areas do
			if a.key == selectedArea.key then
				at = #list + k
			end
		end
	else
		at = table.find(list, selectedId or -math.huge)
	end
	local i = if at then (at - 1 + dir) % n + 1 elseif dir > 0 then 1 else n
	if i <= #list then
		pick(list[i])
		if Pad.usingGamepad() then
			GuiService.SelectedObject = close
		end
		if zoom > 1 then
			centreOnPlayer(list[i])
		end
		return
	end
	local a = areas[i - #list]
	pick(nil)
	pickArea(a)
	if Pad.usingGamepad() then
		GuiService.SelectedObject = goKey
	end
	if zoom > 1 then
		centreOn(Rules.toMap(a.x, a.z, Cfg))
	end
end

---------------------------------------------------------------- layout and drawing

local function layout()
	modal.place()
	applyView()
end

local lastCard = 0
local lastDraw = os.clock()
local function draw()
	local now = os.clock()
	local dt = math.min(now - lastDraw, 0.1)
	lastDraw = now
	if padPan.Magnitude > Cfg.PadDead then
		panX -= padPan.X * Cfg.PadPan * dt
		panY += padPan.Y * Cfg.PadPan * dt
		applyView()
	end
	local sx, sz, sh = selfSpot()
	if sx and sz and sh then
		local me = dots[player.UserId] or makeDot(player.UserId, sx, sz, sh)
		me.x, me.z, me.h = sx, sz, sh
	end
	for _, d in dots do
		if d.id ~= player.UserId then
			local t = Rules.slide(now - d.at, Cfg.Smooth)
			d.x = d.fromX + (d.toX - d.fromX) * t
			d.z = d.fromZ + (d.toZ - d.fromZ) * t
			d.h = Rules.blendHeading(d.fromH, d.toH, t)
		end
		local u, v = Rules.toMap(d.x, d.z, Cfg)
		d.holder.Position = UDim2.fromScale(u, v)
		if d.mark.Name == "Arrow" then
			d.mark.Rotation = d.h -- the pixel arrow points up the screen at heading 0
		end
		d.crown.Visible = d.id == leaderId
	end
	if now - lastCard > 0.25 then
		lastCard = now
		-- a friend found out after their dot was made gets the friend's look
		for id, d in dots do
			if friends[id] == true and not d.friend then
				local x, z, h = d.x, d.z, d.h
				destroyDot(id)
				makeDot(id, x, z, h)
				setRing(selectedId)
			end
		end
		refreshCard()
		refreshTeleport()
	end
end

---------------------------------------------------------------- open and close

local drawing: RBXScriptConnection? = nil

function CityMap.isOpen(): boolean
	return isOpen
end

function CityMap.open()
	if isOpen then
		return
	end
	if CityMap.onOpen then
		CityMap.onOpen()
	end
	isOpen = true
	zoom, panX, panY = 1, 0, 0
	layout()
	sheet.Visible = true
	bindPad()
	Net.remote("MapOpen"):FireServer(true)
	drawing = RunService.RenderStepped:Connect(draw)
	draw()
	pick(selectedId or player.UserId)
	-- the window shows a band of the square picture: start on the band you are in
	centreOnPlayer(player.UserId)
end

function CityMap.close()
	if not isOpen then
		return
	end
	isOpen = false
	sheet.Visible = false
	unbindPad()
	mouseDown = false
	table.clear(touches)
	Net.remote("MapOpen"):FireServer(false)
	if drawing then
		drawing:Disconnect()
		drawing = nil
	end
	-- the next open starts from fresh spots, not a slide from where they were minutes ago
	for id in dots do
		destroyDot(id)
	end
	eventPin.Visible = false
end

function CityMap.toggle()
	if isOpen then
		CityMap.close()
	else
		CityMap.open()
	end
end

function CityMap.start()
	Net.waitFor("MapDots").OnClientEvent:Connect(onDots)
	close.Activated:Connect(CityMap.close)
	Style.onTap(goKey, function()
		local a = selectedArea
		if a then
			tpAnswer = ""
			Net.remote("Teleport"):FireServer(a.key)
		end
	end)
	Net.waitFor("Teleport").OnClientEvent:Connect(function(ok: any, reason: any)
		if ok == true then
			pickArea(nil)
			CityMap.close()
			return
		end
		tpAnswer = if typeof(reason) == "string" then REFUSED[reason] or "" else ""
		refreshTeleport()
	end)
	Popups.addBusy(CityMap.isOpen)
	Pad.menu(sheet, {
		first = function()
			return close
		end,
		close = CityMap.close,
		shoulders = step,
	})
	local key = (Enum.KeyCode :: any)[Cfg.Key] :: Enum.KeyCode
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == key then
			CityMap.toggle()
		end
	end)
	-- its own gamepad key, if it has one (sunk, so nothing else takes the same press)
	if Cfg.PadKey ~= "" then
		ContextActionService:BindActionAtPriority("RoyfCityMap", function(_, state)
			if state == Enum.UserInputState.Begin then
				CityMap.toggle()
			end
			return Enum.ContextActionResult.Sink
		end, false, Enum.ContextActionPriority.High.Value, (Enum.KeyCode :: any)[Cfg.PadKey])
	end
	Players.PlayerRemoving:Connect(function(p)
		destroyDot(p.UserId)
		friends[p.UserId] = nil
		if selectedId == p.UserId then
			pick(nil)
		end
	end)
end

return CityMap
