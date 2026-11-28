--!strict
-- Pure sums for the HUD's menu tiles (numbers in Config/HudLayout): where tile i sits, in layout px from the left
-- group's top left. Computer: a block of Columns under the cash. Touch: one row after the cash.

local HudLayout = {}

type Config = {
	CashRow: number,
	MenuTop: number,
	Tile: number,
	Columns: number,
	GapX: number,
	GapY: number,
	RowGap: number,
	RowCashGap: number,
}

-- tile i's top left (i from 1); cashWidth is the cash row's width (touch rows start after it)
function HudLayout.slot(i: number, touch: boolean, cashWidth: number, cfg: Config): (number, number)
	if touch then
		return cashWidth + cfg.RowCashGap + (i - 1) * (cfg.Tile + cfg.RowGap), 0
	end
	local col = (i - 1) % cfg.Columns
	local row = (i - 1) // cfg.Columns
	return col * (cfg.Tile + cfg.GapX), cfg.CashRow + cfg.MenuTop + row * (cfg.Tile + cfg.GapY)
end

-- the bottom of the menu block (the last row's tile edge), layout px from the group's top
function HudLayout.blockBottom(count: number, cfg: Config): number
	local rows = math.ceil(count / cfg.Columns)
	return cfg.CashRow + cfg.MenuTop + rows * cfg.Tile + (rows - 1) * cfg.GapY
end

return HudLayout
