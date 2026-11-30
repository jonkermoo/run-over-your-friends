-- Camera settings.
return {
	-- Keys that toggle the camera lock (Roblox's "shift lock"). Shift is the boost key,
	-- so the lock moves to Ctrl. Comma-separated Enum.KeyCode names.
	MouseLockKeys = "LeftControl,RightControl",
	-- How long to wait for the camera scripts before giving up (seconds).
	FindTimeout = 30,
	-- driving under a building's ceiling (a lobby, a shop): the chase camera comes in this close behind the car
	-- so it stays in the room, not in the slab above; a roof counts when a ray from the car straight up meets
	-- a building within `Ceiling` studs, looked at every `CheckEvery` seconds
	Indoor = { Zoom = 9, Ceiling = 30, CheckEvery = 0.2 },
	-- the field of view widens a little with speed, acceleration and flight (client/Drive), eased so a hit or a
	-- hard stop doesn't move the view (players found camera moves on hits a nuisance). Degrees added at full
	-- speed (`speedAt` m/s, curved by `speedCurve`), at full acceleration (`accelAt` m/s^2) and while flying;
	-- `ease` is how fast it follows, per second (was 14 / 5 / 6 degrees at 4 a second until 2026-11-30)
	Fov = {
		speed = 6,
		speedAt = 110,
		speedCurve = 0.75,
		accel = 1,
		accelAt = 15,
		fly = 3,
		ease = 1.2,
	},
}
