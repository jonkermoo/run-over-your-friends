--!strict
-- The UI palette (Config/Palette): one list of colours, every one a valid 0xRRGGBB, and the surface recipe's
-- shares inside 0..1. Called from tests/run.

local Palette = require("../src/shared/Config/Palette")

return function(check: (string, boolean) -> ())
	local count, valid = 0, true
	for _, n in Palette.Colours do
		count += 1
		valid = valid and math.floor(n) == n and n >= 0 and n <= 0xffffff
	end
	check("palette: every colour is 0xRRGGBB", valid)
	check("palette: 24 colours, no more", count == 24)
	local shares = true
	for _, k in
		{
			"TopLight",
			"TopEnd",
			"BandAt",
			"BandDark",
			"RingDark",
			"DropTransparency",
			"Chevron",
			"ChevronCard",
		}
	do
		local v = (Palette :: any)[k]
		shares = shares and type(v) == "number" and v >= 0 and v <= 1
	end
	check("palette: recipe shares between 0 and 1", shares and Palette.TopEnd < Palette.BandAt)
	check("palette: minimum text at least 18", Palette.TextMin >= 18)
end
