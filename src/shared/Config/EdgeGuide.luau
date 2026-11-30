--!strict
-- The "the crowds are this way" hint (client/Drive, client/Hud): shown while driving near the island's edge or
-- the coast and not heading back toward the town; an arrow points at the town. Studs.

return table.freeze({
	Town = { 0, 0 }, -- where the arrow points (the spawn plaza in the middle of town)
	WarnInset = 520, -- closer than this to the island's edge...
	WarnCoast = 160, -- ...or to the west coast (the sea)...
	Heading = 0.35, -- ...and the car's nose points at the town less than this (dot product): show it
})
