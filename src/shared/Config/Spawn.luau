--!strict
-- Where players appear (server/MapBuilder SpawnLocations, server/StreetLife parked cars): on the south kerb of the
-- long east-west street just south of the spawn plaza (World.Map: the street's centre line is z 142 and it runs
-- straight from loop to loop), facing east down it. Ahead on the same kerb: parked cars to smash, then past the
-- crossing a kicker ramp and a crowd on its landing. The kerb lane is clear of traffic (it runs 11 studs off the
-- centre line). Studs, world x and z.

return table.freeze({
	Face = { 1, 0 }, -- east
	PadSize = 8,
	Pads = table.freeze({
		{ -95, 167 },
		{ -80, 167 },
		{ -65, 167 },
		{ -50, 167 },
		{ -35, 167 },
	}),
	Parked = table.freeze({ { 32, 167 }, { 50, 167 }, { 68, 167 }, { 86, 167 } }),
	Ramp = table.freeze({ at = { 196, 167 }, width = 12, height = 5, length = 24 }), -- `at` is its foot
	-- the crowd: people in this box (x0, z0, x1, z1) on the kerb and the sidewalk past the ramp's landing
	Crowd = table.freeze({ box = { 250, 158, 370, 186 }, n = 14 }),
})
