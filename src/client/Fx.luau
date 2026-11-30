--!strict
-- Game feel: what a hit, a landing, a smashed wall or a blast looks and sounds like.
-- Camera shake ("trauma", decays fast) scaled by impact strength, an impact flash and FOV punch on your
-- own hits, pooled 3D sounds (made once so they play on time, louder for harder hits), dust and glass
-- bursts, the combo announcer, the money a hit paid floating up where it happened ("+$24", Net Fx Paid), a
-- "LAUNCH 112 STUDS!" readout where your victim lands, the combo meter over the speed (cashed out when the
-- combo ends), and on a big hit or a building coming down the camera pulls back for a moment and turns a little
-- toward whoever is flying (after the driving camera has placed it; numbers: Config/Feel).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Cockpit = require(ReplicatedStorage.Shared.Config.Cockpit)
local CrowdConfig = require(ReplicatedStorage.Shared.Config.Crowd)
local Particles = require(ReplicatedStorage.Shared.Config.Particles)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Feel = require(ReplicatedStorage.Shared.Config.Feel)
local Impact = require(ReplicatedStorage.Shared.Rules.Impact)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Net = require(ReplicatedStorage.Shared.Net)
local Drive = require(script.Parent.Drive)
local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
local camera = workspace.CurrentCamera
local C, F = Style.colors, Style.fonts

local Fx = {}

-- Pro Sound Effects library sounds (free for Roblox games); several per kind for variety
local SOUNDS: { [string]: { id: { number }, volume: number, pitch: { number }, pool: number } } = {
	Thud = {
		id = { 9113524166, 9113564874, 9113573357 },
		volume = 1.4,
		pitch = { 0.9, 1.1 },
		pool = 6,
	},
	Boink = {
		id = { 9113854234, 9113854388, 9113854411 },
		volume = 0.7,
		pitch = { 0.95, 1.25 },
		pool = 4,
	},
	Squeal = { id = { 9114398347 }, volume = 0.6, pitch = { 0.95, 1.3 }, pool = 3 },
	Cash = { id = { 9113728756 }, volume = 0.45, pitch = { 1, 1 }, pool = 3 },
	Whoosh = { id = { 9126229255 }, volume = 0.6, pitch = { 0.9, 1.1 }, pool = 3 },
	Crash = { id = { 9120828678, 9120369181 }, volume = 1.3, pitch = { 0.85, 1.05 }, pool = 4 },
	Glass = { id = { 9114592102, 9114591515 }, volume = 0.9, pitch = { 0.9, 1.1 }, pool = 3 },
	Boom = { id = { 9116973611 }, volume = 2.2, pitch = { 0.8, 0.95 }, pool = 2 },
	Sting = { id = { 9125648149 }, volume = 0.6, pitch = { 1, 1 }, pool = 2 },
	-- people: whoever gets hit, someone jumping clear, and the crowd running from a crash
	Scream = {
		id = { 9118844102, 9125652432, 9125652466 },
		volume = 0.8,
		pitch = { 0.95, 1.15 },
		pool = 4,
	},
	Yelp = { id = { 9114399063, 9125652949 }, volume = 0.8, pitch = { 1, 1.2 }, pool = 3 },
	Honk = { id = { 9120385543, 9120382911 }, volume = 0.6, pitch = { 0.9, 1.1 }, pool = 3 }, -- traffic getting past you
	Panic = {
		id = { 9125905087, 9125905538, 9125905515 },
		volume = 1.1,
		pitch = { 0.95, 1.1 },
		pool = 3,
	},
}
-- the shout after a combo hit: the number of hits (the money multiplier is in the feed; words like DOUBLE
-- would read as 2x money), with a hype word from the 4th hit
local COMBO_WORDS = { "", "", "", "MEGA!", "ULTRA!", "MONSTER!", "RAMPAGE!" }
local COMBO_COLORS = { "w", "y", "y", "o", "o", "r", "r" } -- text colours, hotter with the combo

---------------------------------------------------------------- sound pool

local holder = Instance.new("Part")
holder.Name = "FxSounds"
holder.Anchored = true
holder.CanCollide = false
holder.CanQuery = false
holder.CanTouch = false
holder.Transparency = 1
holder.Size = Vector3.one
holder.Parent = workspace

type Voice = { attachment: Attachment, sound: Sound }
local pools: { [string]: { voices: { Voice }, next: number } } = {}
for kind, def in SOUNDS do
	local voices = {}
	for i = 1, def.pool do
		local a = Instance.new("Attachment")
		a.Parent = holder
		local s = Instance.new("Sound")
		s.SoundId = "rbxassetid://" .. def.id[(i - 1) % #def.id + 1]
		s.Volume = def.volume
		s.RollOffMinDistance = 20
		s.RollOffMaxDistance = 400
		s.Parent = a
		table.insert(voices, { attachment = a, sound = s })
	end
	pools[kind] = { voices = voices, next = 1 }
end

local function play(kind: string, at: Vector3?, pitchScale: number?, volumeScale: number?)
	local pool = pools[kind]
	local def = SOUNDS[kind]
	if not pool then
		return
	end
	local v = pool.voices[pool.next]
	pool.next = pool.next % #pool.voices + 1
	v.attachment.WorldPosition = at or camera.CFrame.Position
	v.sound.PlaybackSpeed = (def.pitch[1] + math.random() * (def.pitch[2] - def.pitch[1]))
		* (pitchScale or 1)
	v.sound.Volume = def.volume * (volumeScale or 1)
	v.sound.TimePosition = 0
	v.sound:Play()
end

---------------------------------------------------------------- camera shake and flash

local trauma = 0
local function shake(amount: number)
	trauma = math.min(1, trauma + amount)
end

-- after the first-person camera (Cockpit, Camera + 1)
RunService:BindToRenderStep("RoyfShake", Enum.RenderPriority.Camera.Value + 2, function(dt)
	if trauma <= 0 then
		return
	end
	local t = os.clock() * 28
	-- softer in first person, with little sideways sway so it can't push the camera through the glass
	local inside = Drive.view.firstPerson
	local k = trauma * trauma * (if inside then Cockpit.shake else 1)
	local angle = math.rad(3.2) * k
	camera.CFrame *= CFrame.Angles(
		angle * math.noise(t, 1.3),
		angle * math.noise(t, 7.1),
		angle * 0.6 * math.noise(t, 13.7)
	) + camera.CFrame.RightVector * ((if inside then Cockpit.shakeSway else 0.6) * k * math.noise(
		t,
		21.1
	))
	trauma = math.max(0, trauma - dt * 1.6)
end)

local gui = Instance.new("ScreenGui")
gui.Name = "Fx"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 4
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui
Style.fit(gui)
local flash = Instance.new("Frame")
flash.Size = UDim2.fromScale(1, 1)
flash.BackgroundColor3 = Color3.new(1, 1, 1)
flash.BackgroundTransparency = 1
flash.BorderSizePixel = 0
flash.Parent = gui

local function impactFlash(strength: number)
	flash.BackgroundTransparency = 1 - 0.35 * strength
	TweenService:Create(flash, TweenInfo.new(0.16), { BackgroundTransparency = 1 }):Play()
	-- a quick FOV punch (the driving code eases it back)
	camera.FieldOfView = math.max(40, camera.FieldOfView - 4 - 8 * strength)
end

---------------------------------------------------------------- particles

local function sprite(id: number): string
	return if id ~= 0
		then `rbxassetid://{id}`
		else "rbxasset://textures/particles/sparkles_main.dds"
end

-- a cartoon puff of smoke that pops out then fades, and broken chunks thrown out of it that fall
local function burst(
	at: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	noChunks: boolean?
)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Texture = sprite(Particles.Puff)
	p.Rotation = NumberRange.new(0, 360)
	p.RotSpeed = NumberRange.new(-60, 60)
	p.Color = ColorSequence.new(color)
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.5),
		NumberSequenceKeypoint.new(0.15, size * 1.5),
		NumberSequenceKeypoint.new(1, size * 2.2),
	})
	p.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	p.Speed = NumberRange.new(speed * 0.4, speed)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Lifetime = NumberRange.new(0.5, 1)
	p.Drag = 3
	p.Acceleration = Vector3.new(0, 6, 0)
	p.Rate = 0
	p.Parent = a
	p:Emit(count)
	local chunks = if noChunks then 0 else math.floor(count * Particles.ChunkShare)
	if chunks > 0 then
		local c = Instance.new("ParticleEmitter")
		c.Texture = sprite(Particles.Chunk)
		c.Color = ColorSequence.new(color)
		c.Size = NumberSequence.new(size * 0.35)
		c.Rotation = NumberRange.new(0, 360)
		c.RotSpeed = NumberRange.new(-360, 360)
		c.Speed = NumberRange.new(speed * 0.6, speed * 1.2)
		c.SpreadAngle = Vector2.new(70, 70)
		c.EmissionDirection = Enum.NormalId.Top
		c.Acceleration = Vector3.new(0, -Particles.ChunkGravity, 0)
		c.Lifetime = NumberRange.new(0.6, 1.1)
		c.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.8, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		c.Rate = 0
		c.Parent = a
		c:Emit(chunks)
	end
	task.delay(1.5, function()
		a:Destroy()
	end)
end

local function stars(at: Vector3)
	local a = Instance.new("Attachment")
	a.WorldPosition = at
	a.Parent = workspace.Terrain
	local p = Instance.new("ParticleEmitter")
	p.Texture = sprite(Particles.Star)
	p.Rotation = NumberRange.new(-20, 20)
	p.RotSpeed = NumberRange.new(-120, 120)
	p.Color = ColorSequence.new(C.gold, C.text)
	p.LightEmission = 0.6
	p.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.4),
		NumberSequenceKeypoint.new(0.2, 1.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	p.Speed = NumberRange.new(25, 45)
	p.SpreadAngle = Vector2.new(180, 180)
	p.Lifetime = NumberRange.new(0.3, 0.5)
	p.Rate = 0
	p.Parent = a
	p:Emit(14)
	task.delay(1, function()
		a:Destroy()
	end)
end

---------------------------------------------------------------- big text

-- a shout mid-screen in one of the callout slots (Shared.Ui.HudSpec): it slams in big, holds, then goes
local shouts: { [string]: GuiObject } = {}
local function announce(slot: string, word: string, color: string)
	local old = shouts[slot]
	if old then
		old:Destroy() -- a new shout takes the slot over
	end
	local obj = Style.mount(gui, HudSpec.callout(slot, Style.upper(word), color, Style.touch()))
	shouts[slot] = obj
	local scale = Instance.new("UIScale")
	scale.Scale = Callouts.SlamFrom
	scale.Parent = obj
	TweenService
		:Create(scale, TweenInfo.new(Callouts.SlamTime, Enum.EasingStyle.Back), { Scale = 1 })
		:Play()
	task.delay(Callouts.ShoutSeconds, function()
		if shouts[slot] == obj then
			shouts[slot] = nil
		end
		obj:Destroy()
	end)
end

local function worldText(at: Vector3, text: string, color: Color3, textSize: number?)
	local anchor = Instance.new("Attachment")
	anchor.WorldPosition = at + Vector3.new(0, 4, 0)
	anchor.Parent = workspace.Terrain
	local bb = Instance.new("BillboardGui")
	bb.Adornee = anchor
	bb.AlwaysOnTop = true
	local k = Style.billboardScale()
	local size = math.floor((textSize or Callouts.LandingSize) * k + 0.5)
	bb.Size = UDim2.fromOffset(size * 8, size * 2)
	bb.Parent = playerGui
	local l = Style.label(bb, text, size, F.display, color)
	l.AutoLocalize = false
	l.Size = UDim2.fromScale(1, 1)
	Style.outline(l, 2)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = l
	TweenService:Create(scale, TweenInfo.new(0.25, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService
		:Create(
			bb,
			TweenInfo.new(1.6, Enum.EasingStyle.Quad),
			{ StudsOffset = Vector3.new(0, 8, 0) }
		)
		:Play()
	task.delay(1.1, function()
		TweenService:Create(l, TweenInfo.new(0.5), { TextTransparency = 1 }):Play()
		local s = l:FindFirstChildOfClass("UIStroke")
		if s then
			TweenService:Create(s, TweenInfo.new(0.5), { Transparency = 1 }):Play()
		end
	end)
	task.delay(1.7, function()
		bb:Destroy()
		anchor:Destroy()
	end)
end

---------------------------------------------------------------- the payoff: pull-back, tracking, combo meter

-- the camera pulled back for a moment, and turned toward whoever is flying (after the shake)
local pull = { at = -math.huge, track = nil :: BasePart?, trackUntil = 0 }
local pullParams = RaycastParams.new()
pullParams.FilterType = Enum.RaycastFilterType.Exclude

local function pullBack()
	local now = os.clock()
	-- a pull already easing out starts again from where it is
	if now - pull.at > Feel.Pull.In then
		pull.at = now
	end
	camera.FieldOfView = math.min(Feel.Pull.FovMax, camera.FieldOfView + Feel.Pull.Fov)
end

-- who a hit at `at` sent flying: the knocked-down person nearest it
local function flyer(at: Vector3): BasePart?
	local npcs = workspace:FindFirstChild("Npcs")
	local best, bestD = nil, Feel.Track.Reach
	for _, m in (if npcs then npcs:GetChildren() else {}) do
		local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
		if r then
			local d = (r.Position - at).Magnitude
			if d < bestD then
				best, bestD = r, d
			end
		end
	end
	return best
end

RunService:BindToRenderStep("RoyfPull", Enum.RenderPriority.Camera.Value + 3, function()
	if Drive.view.firstPerson then
		return
	end
	local P = Feel.Pull
	local t = os.clock() - pull.at
	local k = 0
	if t < P.In then
		k = t / P.In
	elseif t < P.In + P.Hold then
		k = 1
	elseif t < P.In + P.Hold + P.Out then
		k = 1 - (t - P.In - P.Hold) / P.Out
	end
	local cf = camera.CFrame
	-- turn toward the one flying while they'd leave the view
	local r = pull.track
	if r and r.Parent and os.clock() < pull.trackUntil then
		local to = r.Position - cf.Position
		if to.Magnitude > 1 then
			local look = cf.LookVector
			local angle = math.deg(math.acos(math.clamp(look:Dot(to.Unit), -1, 1)))
			local half = camera.FieldOfView * Feel.Track.Edge
			if angle > half then
				local turn = math.min((angle - half) * Feel.Track.Share, Feel.Track.MaxAngle)
				local axis = look:Cross(to.Unit)
				if axis.Magnitude > 1e-3 then
					cf = CFrame.fromAxisAngle(axis.Unit, math.rad(turn)) * cf.Rotation + cf.Position
				end
			end
		end
	elseif r then
		pull.track = nil
	end
	if k > 0 then
		k = k * k * (3 - 2 * k)
		local want = -cf.LookVector * P.Back + Vector3.yAxis * P.Up
		-- never through a wall or a roof
		local character = player.Character
		pullParams.FilterDescendantsInstances = { character, Drive.view.car } :: { Instance }
		local hit = workspace:Raycast(cf.Position, want, pullParams)
		local reach = if hit then math.max(0, hit.Distance - P.WallGap) / want.Magnitude else 1
		cf += want * (k * reach)
	end
	camera.CFrame = cf
end)

-- the combo meter (Shared.Ui.HudSpec.comboMeter): hits, multiplier, the money so far and the time left
local combo =
	{ count = 0, cash = 0, last = -math.huge, obj = nil :: GuiObject?, refs = {} :: Style.Refs }

local function cashOut()
	if combo.count >= Feel.ComboFrom and combo.cash > 0 then
		announce(
			"gain",
			Loc.text("ComboCashed", { n = combo.count, pay = Style.money(combo.cash) }),
			"y"
		)
		play("Cash", nil, 1.1)
	end
	combo.count, combo.cash = 0, 0
	if combo.obj then
		combo.obj:Destroy()
		combo.obj, combo.refs = nil, {}
	end
end

local function comboHit(count: number, pay: number)
	if count <= 1 or count < combo.count then
		cashOut()
	end
	combo.count = count
	combo.cash += pay
	combo.last = os.clock()
	if count < Feel.ComboFrom then
		return
	end
	local mult = Impact.comboMultiplier(count, Economy.ComboStep, Economy.ComboMax)
	local hits = Style.upper(Loc.text("Combo", { n = count }))
	local multText = string.format("x%.1f", mult)
	local cash = "+" .. Style.money(combo.cash)
	if not combo.obj then
		combo.obj =
			Style.mount(gui, HudSpec.comboMeter(hits, multText, cash, Style.touch()), combo.refs)
	end
	Style.setText(combo.refs.Hits, hits)
	Style.setText(combo.refs.Mult, multText)
	Style.setBar(combo.refs.Left, 100, cash)
end

RunService.RenderStepped:Connect(function()
	if combo.count == 0 then
		return
	end
	local left = 1 - (os.clock() - combo.last) / Economy.ComboWindow
	if left <= 0 then
		cashOut()
	elseif combo.refs.Left then
		Style.setBar(combo.refs.Left, left * 100, "+" .. Style.money(combo.cash))
	end
end)

---------------------------------------------------------------- events

local function onFx(kind: string, at: Vector3, a: number, b: number, userId: number)
	local mine = userId == player.UserId
	local near = (at - camera.CFrame.Position).Magnitude
	if kind == "Hit" then
		local strength = math.clamp(a, 0, 1)
		local loud = Feel.VolumeMin + (Feel.VolumeMax - Feel.VolumeMin) * strength
		play("Thud", at, 1.1 - 0.3 * strength, loud)
		if strength > Feel.BoomFrom then
			play("Boom", at, 1.2, Feel.BoomVolume * strength)
		end
		play("Boink", at)
		if math.random() < 0.55 then
			play("Squeal", at)
		end
		local puff = Particles.HitPuff
		burst(
			at,
			Color3.fromRGB(puff[1], puff[2], puff[3]),
			10 + math.floor(strength * 20),
			20 + 40 * strength,
			1.2,
			not Particles.HitChunks
		)
		stars(at + Vector3.new(0, 2, 0))
		-- the one hit screams; a few people round them scream as they run (the server sends them running)
		if math.random() < 0.8 then
			play("Scream", at)
		end
		local npcs = workspace:FindFirstChild("Npcs")
		local voices = 0
		for _, m in (if npcs then npcs:GetChildren() else {}) do
			if voices >= CrowdConfig.React.ScreamVoices then
				break
			end
			local r = m:FindFirstChild("HumanoidRootPart") :: BasePart?
			local d = r and (r.Position - at).Magnitude
			if
				r
				and d
				and d > 3
				and d < CrowdConfig.React.FleeRadius
				and not m:GetAttribute("Down")
			then
				voices += 1
				task.delay(0.15 + math.random() * 0.5, play, "Panic", r.Position)
			end
		end
		if mine then
			shake(0.25 + 0.5 * strength)
			impactFlash(strength)
			if strength >= Feel.Track.TrackStrength then
				pull.track = flyer(at)
				pull.trackUntil = os.clock() + Feel.Track.Seconds
			end
			if strength >= Feel.PullStrength then
				pullBack()
			end
			task.delay(0.12, play, "Cash", nil, 1 + math.min(b, 8) * 0.06)
			-- a cheer or DEMOLISHED! has the middle of the screen: the till and the sting still say it
			if b >= 2 and not Style.stageBusy() then
				local i = math.min(b, #COMBO_WORDS)
				local word = COMBO_WORDS[i]
				announce(
					"combo",
					if word ~= ""
						then Loc.text("ComboWord", { n = b, word = Loc.source(word) })
						else Loc.text("Combo", { n = b }),
					COMBO_COLORS[i]
				)
				play("Sting", nil, 0.9 + math.min(b, 10) * 0.05)
			end
		elseif near < 120 then
			shake(0.1)
		end
	elseif kind == "Honk" then
		play("Honk", at)
	elseif kind == "Dodge" then
		play("Yelp", at)
	elseif kind == "Paid" or kind == "Wreck" then
		-- the hitter's own money, where it happened
		local text = "+" .. Style.money(a)
		if kind == "Wreck" then
			text = Loc.text("WreckPaid", { pay = Style.money(a) })
		else
			comboHit(b, a)
		end
		worldText(at, Style.upper(text), C.money, Feel.PaidSize)
	elseif kind == "Land" then
		local studs = math.floor(a)
		local word, color = Loc.text("Studs", { n = studs }), C.text
		if studs >= 300 then
			word, color = Loc.text("StudsOrbit", { n = studs }), C.purple
		elseif studs >= 150 then
			word, color = Loc.text("StudsHomeRun", { n = studs }), C.gold
		elseif studs >= 80 then
			color = C.money
		end
		worldText(at, word, color)
		play("Whoosh", at, nil, if studs >= Feel.BigLaunch then 1.5 else 1)
	elseif kind == "Break" then
		local radius = b
		play("Crash", at, 1.05 - math.clamp(radius / 40, 0, 0.3))
		if a > 4 then
			play("Glass", at)
		end
		burst(at, Color3.fromRGB(190, 185, 175), 20 + math.min(a, 60), 25 + radius, 2.5)
		if mine and radius >= Feel.BigSmash then
			pullBack() -- a big smash (a cracked truck, the crate claimed)
		end
		shake(math.clamp((if mine then 0.35 else 0.15) * (1 - near / 300) + radius / 100, 0, 0.8))
	end
end

-- a whole building coming down (src/client/Collapse): the hit, then the storeys landing one after another
function Fx.feelCollapse(at: Vector3, mine: boolean, near: number)
	play("Boom", at)
	play("Crash", at, 0.8)
	play("Glass", at)
	if mine then
		shake(1)
		impactFlash(1)
		pullBack()
	else
		shake(math.clamp(0.5 * (1 - near / 500), 0, 0.5))
	end
	for _, wait in { 0.35, 0.85, 1.4 } do
		task.delay(wait, play, "Crash", at, 0.7 + math.random() * 0.15)
		task.delay(wait, shake, if mine then 0.3 else 0.1)
	end
end

-- the money shot, in the middle of the screen, with the till
function Fx.announceBig(word: string, amount: string)
	task.delay(Style.stage(Callouts.BigHold), function()
		announce("combo", Loc.source(word), "o")
		announce("studs", amount, "y")
		play("Sting", nil, 0.85)
		play("Cash", nil, 0.9)
	end)
end

function Fx.start()
	Net.waitFor("Fx").OnClientEvent:Connect(onFx)
	-- goal and purchase moments get the till
	Net.waitFor("Popup").OnClientEvent:Connect(function(_, kind)
		if kind == "goal" or kind == "big" then
			play("Cash", nil, 0.9)
		end
	end)
end

return Fx
