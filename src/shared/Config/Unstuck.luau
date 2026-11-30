--!strict
-- The unstuck reset (T, pad D-pad left, the phone's STUCK? button; Rules/Unstuck, server/UnstuckService,
-- src/client/Drive). The server puts the car on the nearest road point on land, upright and facing along the
-- road, from any distance (the sea included). The client offers it when the car is stuck and does it by itself
-- a little later. Studs and seconds unless noted.

return table.freeze({
	-- the road points it can land on: every road, connector and suburb street centre line, a point this often
	Step = 12,
	-- a point must stand on land this far inside the island's edge and east of the coast (never the sea, never
	-- the strip by the boundary walls)
	EdgeClear = 160,
	-- the ground under a point (a ray from RoadRay above it) must be between these heights: a road, not a roof
	-- or a pit
	GroundMin = -3,
	GroundMax = 6,
	RoadRay = 300,
	MaxTries = 120, -- points tried, nearest first, before it gives up (each needs room for the car)
	-- asked again within RepeatWindow seconds while still within RepeatRadius of the last landing: it was no
	-- good, so points within RepeatStep of it are skipped (never the same pit twice)
	RepeatWindow = 20,
	RepeatRadius = 40,
	RepeatStep = 90,
	StreamFrom = 300, -- a landing further than this away is streamed in around the player first...
	StreamTimeout = 3, -- ...waiting at most this long
	AskEvery = 0.5, -- the server takes one ask a player per this many seconds
	MphPerMs = 2.237, -- mph in one metre a second (client and server judge speed the same)
	Cooldown = 2, -- server: one reset per this many seconds (a press while it runs waits for it, never lost)
	MaxMph = 20, -- refused while the car really moves faster than this (unless at sea or on its side)
	FlipBelow = 0.8, -- up vector Y under this counts as on its side
	-- the client's stuck timer: throttle held while the car stays within StuckRadius studs of where it started
	-- (a car jittering against a wall still counts; 3 mph would leave it in about 1.2 s)...
	StuckRadius = 5,
	OfferSeconds = 3, -- ...this long: the HUD offers T / STUCK?...
	AutoSeconds = 6, -- ...this long: it resets by itself
	SeaSeconds = 3, -- off the island (in the sea or past the edge): it resets by itself after this
})
