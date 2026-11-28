--!strict
-- The HUD's menu tiles (Rules/HudLayout, Config/HudLayout, Config/Layout): the computer block ends where the
-- design has it, and on a phone the row stays in the top bar, clear of the thumbstick. Called from tests/run.

local Cfg = require("../src/shared/Config/HudLayout")
local LayoutCfg = require("../src/shared/Config/Layout")
local HudLayout = require("../src/shared/Rules/HudLayout")
local Layout = require("../src/shared/Rules/Layout")

return function(check: (string, boolean) -> ())
	-- 7 tiles at most (the TUTORIAL tile comes back after a "No thanks")
	local bottom = Cfg.Left[2] + HudLayout.blockBottom(6, Cfg)
	check(
		"hud: the computer menu block ends near y 392 of the 720 screen",
		math.abs(bottom + 58 - 392) <= 4
	)
	local x6, y6 = HudLayout.slot(6, false, 0, Cfg)
	check("hud: tile 6 is the second column, third row", x6 == Cfg.Tile + Cfg.GapX and y6 > 0)
	-- phone (844 x 390 screen, 332 GUI px under a 58 top bar): the row ends inside the screen and right of the
	-- top bar's own buttons (TopbarInset starts about 206 real px in)
	local s = Layout.scale(844, 332, LayoutCfg)
	local cashWidth = Cfg.Coin + Cfg.CashGap + 170
	local x7 = HudLayout.slot(7, true, cashWidth, Cfg)
	local right = 206 + (x7 + Cfg.Tile) * s
	check("hud: the phone row of 7 tiles fits an 844 px phone", right <= 844)
	local _, yRow = HudLayout.slot(3, true, cashWidth, Cfg)
	check("hud: the phone row is one row", yRow == 0)
end
