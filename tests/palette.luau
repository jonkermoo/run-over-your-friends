--!strict
-- The UI palette (Config/Palette): every colour a valid 0xRRGGBB, every key and tile with all its shades, the
-- recipe's shares inside 0..1 and its sizes on the 3 px art grid. Called from tests/run.

local Palette = require("../src/shared/Config/Palette")

return function(check: (string, boolean) -> ())
	local function colour(n: any): boolean
		return type(n) == "number" and math.floor(n) == n and n >= 0 and n <= 0xffffff
	end
	local valid = true
	for _, n in Palette.Colours do
		valid = valid and colour(n)
	end
	for _, n in Palette.Text do
		valid = valid and colour(n)
	end
	for _, n in Palette.BarFills do
		valid = valid and colour(n)
	end
	check("palette: every colour is 0xRRGGBB", valid)
	local keys, count = true, 0
	for _, k in Palette.Keys do
		count += 1
		keys = keys and #k == 4 and colour(k[1]) and colour(k[2]) and colour(k[3]) and colour(k[4])
	end
	check("palette: 7 key colours, each with face, lip, light and text", keys and count == 7)
	local tiles = true
	for _, t in Palette.Tiles do
		tiles = tiles and #t == 3 and colour(t[1]) and colour(t[2]) and colour(t[3])
	end
	check("palette: every tile has face, lip and text", tiles)
	local shares = true
	for _, k in
		{
			"PanelTopAlpha",
			"HeaderLight",
			"WellShadeAlpha",
			"ShadowAlpha",
			"DotsAlpha",
			"BarShine",
			"BarShade",
			"SwatchShine",
			"SwatchShade",
			"Dim",
		}
	do
		local v = (Palette :: any)[k]
		shares = shares and type(v) == "number" and v >= 0 and v <= 1
	end
	check("palette: recipe shares between 0 and 1", shares)
	local grid = true
	for _, k in
		{
			"Border",
			"Step",
			"HighBand",
			"Lip",
			"PanelTop",
			"PanelBand",
			"WellShade",
			"Shadow",
			"Dots",
			"Bulb",
		}
	do
		local v = (Palette :: any)[k]
		grid = grid and type(v) == "number" and v % 3 == 0
	end
	check("palette: box sizes sit on the 3 px art grid", grid)
	check(
		"palette: the capitals sit inside the line box",
		Palette.FontCapTop > 0
			and Palette.FontCapTop < Palette.FontCapBottom
			and Palette.FontCapBottom < 1
	)
end
