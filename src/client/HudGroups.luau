--!strict
-- The driving HUD's groups (numbers in Config/HudLayout, sums in Rules/HudLayout), built into the Hud gui:
-- - LeftGroup: the cash (coin and a green stroked number) and the menu tiles. On a computer the tiles are a 2 x 3
--   block under the cash; on a touch screen they are one row after the cash in Roblox's top bar, out of the
--   thumbstick's area.
-- - RightGroup: a column for the next car (client/NextCar), the pinned goals (client/PinnedGoals) and the gift
--   tile (client/GiftChip), under the player list on a computer and under the menu row on a touch screen.
-- - Toasts: bottom left, for gains and messages (client/Hud).

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Cfg = require(ReplicatedStorage.Shared.Config.HudLayout)
local Rules = require(ReplicatedStorage.Shared.Rules.HudLayout)
local Style = require(script.Parent.Style)

local C, F = Style.colors, Style.fonts

local HudGroups = {}

-- touch screens get the one-row menu (Roblox's thumbstick and action buttons need the rest)
function HudGroups.touch(): boolean
	return UserInputService.TouchEnabled
end

export type Groups = {
	left: Frame,
	cash: Frame,
	cashLabel: TextLabel,
	cashScale: UIScale,
	menu: Frame,
	right: Frame,
	toasts: Frame,
	tile: (name: string, color: Color3, icon: string, label: string, order: number) -> TextButton,
	slot: (name: string, order: number) -> TextButton,
	relayout: () -> (),
}

function HudGroups.build(gui: ScreenGui): Groups
	local left = Instance.new("Frame")
	left.Name = "LeftGroup"
	left.BackgroundTransparency = 1
	left.Size = UDim2.fromOffset(0, 0)
	left.Parent = gui

	-- the cash: a coin and the number, green with an ink stroke and an ink copy just under it
	local cash = Instance.new("Frame")
	cash.Name = "Cash"
	cash.BackgroundTransparency = 1
	cash.Size = UDim2.fromOffset(Cfg.Coin, Cfg.CashRow)
	cash.Parent = left
	local cashScale = Instance.new("UIScale")
	cashScale.Parent = cash
	local coin = Style.icon(cash, "coin", Cfg.Coin)
	coin.Name = "Coin"
	coin.AnchorPoint = Vector2.new(0, 0.5)
	coin.Position = UDim2.fromScale(0, 0.5)
	local x = Cfg.Coin + Cfg.CashGap
	local drop = Style.label(cash, "$0", Cfg.CashText, F.display, C.ink)
	drop.Name = "CashDrop"
	drop.AutoLocalize = false
	drop.TextXAlignment = Enum.TextXAlignment.Left
	drop.Position = UDim2.fromOffset(x, Cfg.CashDrop)
	drop.Size = UDim2.new(1, -x, 1, 0)
	Style.outline(drop)
	local label = Style.label(cash, "$0", Cfg.CashText, F.display, C.money)
	label.Name = "Amount"
	label.AutoLocalize = false
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Position = UDim2.fromOffset(x, 0)
	label.Size = UDim2.new(1, -x, 1, 0)
	label.ZIndex = drop.ZIndex + 1
	Style.outline(label)

	local menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.BackgroundTransparency = 1
	menu.Size = UDim2.fromOffset(0, 0)
	menu.Parent = left

	local right = Instance.new("Frame")
	right.Name = "RightGroup"
	right.BackgroundTransparency = 1
	right.AnchorPoint = Vector2.new(1, 0)
	right.Size = UDim2.fromOffset(Cfg.RightWidth, 0)
	right.AutomaticSize = Enum.AutomaticSize.Y
	right.Parent = gui
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Vertical
	list.HorizontalAlignment = Enum.HorizontalAlignment.Right
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, Cfg.RightGap)
	list.Parent = right

	local toasts = Instance.new("Frame")
	toasts.Name = "Toasts"
	toasts.BackgroundTransparency = 1
	toasts.AnchorPoint = Vector2.new(0, 1)
	toasts.Position = UDim2.new(0, Cfg.Toasts[1], 1, -Cfg.Toasts[2])
	toasts.Size = UDim2.fromOffset(600, 0)
	toasts.Parent = gui

	local tiles: { TextButton } = {}

	local function relayout()
		local touch = HudGroups.touch()
		local s = Style.scale()
		local cashWidth = Cfg.Coin + Cfg.CashGap + label.TextBounds.X / s + 8
		cash.Size = UDim2.fromOffset(cashWidth, Cfg.CashRow)
		local shown = 0
		for _, t in tiles do
			if t.Visible then
				shown += 1
				local tx, ty = Rules.slot(shown, touch, cashWidth, Cfg)
				t.Position = UDim2.fromOffset(tx, ty)
			end
			local name = t:FindFirstChild("Name") :: GuiObject?
			if name then
				name.Visible = not touch
			end
		end
		if touch then
			-- in the top bar's free part, after Roblox's own buttons; the cash sits level with the tiles
			local bar = GuiService.TopbarInset
			local inset = GuiService:GetGuiInset()
			local lx = if bar.Width > 0 then bar.Min.X / s + Cfg.RowLeftSpare else Cfg.Left[1]
			local barMid = if bar.Height > 0 then (bar.Min.Y + bar.Height / 2) else inset.Y / 2
			local ly = (barMid - inset.Y) / s - Cfg.Tile / 2
			left.Position = UDim2.fromOffset(lx, ly)
			cash.Position = UDim2.fromOffset(0, (Cfg.Tile - Cfg.CashRow) / 2)
			menu.Position = UDim2.fromOffset(0, 0)
			right.Position = UDim2.new(1, -Cfg.RightInset, 0, ly + Cfg.Tile + Cfg.RightTopTouch)
		else
			left.Position = UDim2.fromOffset(Cfg.Left[1], Cfg.Left[2])
			cash.Position = UDim2.fromOffset(0, 0)
			menu.Position = UDim2.fromOffset(0, 0)
			right.Position = UDim2.new(1, -Cfg.RightInset, 0, Cfg.RightTop)
		end
	end

	local function tile(
		name: string,
		color: Color3,
		icon: string,
		text: string,
		order: number
	): TextButton
		local t = Style.tile(menu, color, icon, text)
		t.Name = name
		t.LayoutOrder = order
		table.insert(tiles, t)
		table.sort(tiles, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		t:GetPropertyChangedSignal("Visible"):Connect(relayout)
		relayout()
		return t
	end

	-- an empty slot in the menu for a tile drawn by another gui (the SETTINGS tile stays up while the UI is hidden,
	-- so client/Settings draws it in its own gui and keeps it over this slot)
	local function slot(name: string, order: number): TextButton
		local t = Instance.new("TextButton")
		t.Name = name
		t.Text = ""
		t.Active = false
		t.Selectable = false
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromOffset(Cfg.Tile, Cfg.Tile)
		t.LayoutOrder = order
		t.Parent = menu
		table.insert(tiles, t)
		table.sort(tiles, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		relayout()
		return t
	end

	label:GetPropertyChangedSignal("Text"):Connect(function()
		drop.Text = label.Text
	end)
	label:GetPropertyChangedSignal("TextBounds"):Connect(relayout)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(relayout)
	local fit = gui:FindFirstChild("ScreenFit") :: UIScale?
	if fit then
		fit:GetPropertyChangedSignal("Scale"):Connect(relayout)
	end
	relayout()

	return {
		left = left,
		cash = cash,
		cashLabel = label,
		cashScale = cashScale,
		menu = menu,
		right = right,
		toasts = toasts,
		tile = tile,
		slot = slot,
		relayout = relayout,
	}
end

return HudGroups
