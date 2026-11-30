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
}
