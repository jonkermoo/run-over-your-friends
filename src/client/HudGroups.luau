--!strict
-- The driving HUD's fixed groups, built into the Hud gui from the kit trees in Shared.Ui.HudSpec:
-- - the cash (a coin and the number) and the menu keys: a column under the cash on a computer, one row after it
--   on a touch screen (Roblox's thumbstick takes the left 40 % from a third of the way down)
-- - the right column: a stack of panels (tutorial key, job card, car card, next car + pinned goals + gift), each
--   owned by another module that hands its part of the model to HudGroups.right. The column is rebuilt only when
--   its shape changes; numbers and words are updated in place.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local HudSpec = require(ReplicatedStorage.Shared.Ui.HudSpec)
local Kit = require(ReplicatedStorage.Shared.Ui.Kit)
local LayoutConfig = require(ReplicatedStorage.Shared.Config.Layout)
local LayoutRules = require(ReplicatedStorage.Shared.Rules.Layout)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Style = require(script.Parent.Style)

local HudGroups = {}

-- show a red badge on a menu key's corner (nil hides it); set once the HUD is built
HudGroups.badge = function(_id: string, _text: string?) end
-- the key the guide should point at for a menu key (set once the HUD is built)
HudGroups.reach = function(key: GuiObject?): GuiObject?
	return key
end

-- touch screens get the one-row menu (Roblox's thumbstick and action buttons need the rest)
function HudGroups.touch(): boolean
	return UserInputService.TouchEnabled
end

export type Groups = {
	cash: GuiObject,
	cashText: GuiObject,
	cashScale: UIScale,
	item: (item: HudSpec.MenuItem, order: number) -> TextButton,
	slot: (name: string, order: number) -> GuiObject,
	show: (id: string, on: boolean) -> (),
	badge: (id: string, text: string?) -> (),
	relayout: () -> (),
}

---------------------------------------------------------------------------------------------------------------
-- the right column

type Model = HudSpec.Right
local model: Model = { touch = false, room = 400, goals = {} }
local holder: Frame? = nil
local refs: Style.Refs = {}
local builtShape = ""
local taps: { [string]: () -> () } = {}
local hovers: { [string]: (over: boolean) -> () } = {}
local rightShown = true
local dirty = true
local jet = false -- the touch buttons are in their two-arc layout (the column must end higher)

local function lineCount(text: string?, cols: number): number
	return if text then #Kit.wrap(Style.upper(text), cols) else 0
end

-- everything about the model that changes the column's layout (not its numbers)
local function shapeOf(m: Model): string
	local parts = { tostring(m.touch), tostring(math.floor(m.room)), tostring(Style.scale()) }
	table.insert(parts, if m.tutorial then "T" else "-")
	table.insert(
		parts,
		if m.job
			then `J{lineCount(m.job.text, 14)}{lineCount(m.job.reward, 21)}{m.job.skip == true}{m.job.done == true}`
			else "-"
	)
	local car = m.car
	if car then
		local keys = {}
		for _, k in car.keys or {} do
			table.insert(keys, (k.key or "") .. ":" .. tostring(k.pictures or 0))
		end
		table.insert(
			parts,
			`C{car.line ~= nil}{#car.meters}{table.concat(keys, ",")}{lineCount(car.hint, 21)}`
		)
	else
		table.insert(parts, "-")
	end
	local next = m.next
	table.insert(parts, if next then `N{next.ready}{Kit.len(next.name) > 10}{next.color}` else "-")
	for _, g in m.goals do
		table.insert(parts, `G{lineCount(g.text, 18)}{g.icon}`)
	end
	table.insert(parts, if m.gift then `F{m.gift.ready}` else "-")
	table.insert(parts, `O{lineCount(m.note, 21)}`)
	return table.concat(parts, "|")
end

local function setText(name: string, text: string?)
	local obj = refs[name]
	if obj and text then
		Style.setText(obj, text)
	end
end

-- write the model's words and numbers onto the built pieces
local function apply(m: Model)
	if m.job then
		local lines = Kit.wrap(Style.upper(m.job.text), 14)
		setText("JobTitle", m.job.title)
		setText("JobHead", lines[1])
		setText("JobText", table.concat(lines, " ", 2))
		setText("JobReward", m.job.reward)
		if refs.JobBar then
			Style.setBar(refs.JobBar, m.job.value, m.job.label)
		end
	end
	local car = m.car
	if car then
		setText("CarTitle", car.title)
		setText("CarLine", car.line)
		setText("CarHint", car.hint)
		for i, meter in car.meters do
			local bar = refs["Meter" .. i]
			if bar then
				Style.setBar(bar, meter.value, meter.label)
				Style.setBarStyle(bar, meter.style or "y")
			end
		end
		for i, k in car.keys or {} do
			setText("CarKey" .. i, k.label)
		end
	end
	local next = m.next
	if next then
		setText("NextName", next.name)
		setText("NextToGo", next.toGo)
		if refs.NextBar then
			-- with no room for the "to go" line (a touch screen showing a long goal) the bar says it
			Style.setBar(refs.NextBar, next.value, if refs.NextToGo then next.label else next.toGo)
		end
	end
	for i, g in m.goals do
		setText("GoalText" .. i, g.text)
		local bar = refs["GoalBar" .. i]
		if bar then
			Style.setBar(bar, g.value, g.label)
			Style.setBarStyle(bar, g.style or "o")
		end
	end
	if m.gift and refs.GiftKey then
		Style.setKeyText(refs.GiftKey, m.gift.text)
	end
	setText("GiftNote", m.note)
end

-- an invisible button over a built piece
local function tapArea(over: GuiObject, name: string): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = ""
	b.BackgroundTransparency = 1
	b.Size = UDim2.fromScale(1, 1)
	b.ZIndex = 50
	b.Parent = over
	return b
end

local function rebuild(gui: ScreenGui, m: Model)
	if holder then
		holder:Destroy()
	end
	refs = {}
	local f = Instance.new("Frame")
	f.Name = "RightGroup"
	f.BackgroundTransparency = 1
	f.Size = UDim2.fromOffset(HudSpec.RightWidth, 0)
	f.Visible = rightShown
	f.Parent = gui
	holder = f
	local ox, oy = HudSpec.rightOrigin(m.touch, Style.scale())
	Style.pin(f, 1, 0, ox, oy)
	local tall = 0
	for _, panel in HudSpec.right(m) do
		Style.build(f, panel, refs)
		tall = math.max(tall, panel.y + panel.h)
	end
	f.Size = UDim2.fromOffset(HudSpec.RightWidth, tall) -- pointers keep off it (Style.keepClear)
	-- taps: the tutorial and gift keys are buttons themselves; the next car and each goal get an area over them
	for name, action in taps do
		local obj = refs[name]
		if obj and obj:IsA("GuiButton") then
			Style.onTap(obj, action)
		end
	end
	local main = refs.MainPanel
	if main and m.next then
		local toGo = refs.NextToGo or refs.NextBar or refs.NextBuy
		local area = tapArea(main, "NextCar")
		local bottom = if toGo then toGo.Position.Y.Offset + toGo.Size.Y.Offset + 6 else 100
		area.Size = UDim2.new(1, 0, 0, bottom)
		if taps.NextCar then
			area.Activated:Connect(taps.NextCar)
		end
	end
	for i in m.goals do
		local text, bar = refs["GoalText" .. i], refs["GoalBar" .. i]
		local hover = hovers["Goal" .. i]
		if main and text and bar and hover then
			local area = tapArea(main, "Goal" .. i)
			area.Position = UDim2.fromOffset(0, text.Position.Y.Offset - 3)
			area.Size = UDim2.new(
				1,
				0,
				0,
				bar.Position.Y.Offset + bar.Size.Y.Offset - text.Position.Y.Offset + 6
			)
			area.MouseEnter:Connect(function()
				hover(true)
			end)
			area.MouseLeave:Connect(function()
				hover(false)
			end)
			if taps["Goal" .. i] then
				area.Activated:Connect(taps["Goal" .. i])
			end
		end
	end
end

-- Roblox's jump button: its centre in layout px on this gui, read from its TouchGui when it's there, else where
-- Roblox puts it on a screen this size
function HudGroups.jump(gui: ScreenGui): (number, number)
	local s = Style.scale()
	local playerGui = gui.Parent
	local tg = playerGui and playerGui:FindFirstChild("TouchGui")
	local jb = tg and tg:FindFirstChild("JumpButton", true)
	if jb and jb:IsA("GuiObject") and jb.AbsoluteSize.X > 0 then
		local at = jb.AbsolutePosition - gui.AbsolutePosition
		local x, y = at.X + jb.AbsoluteSize.X / 2, at.Y + jb.AbsoluteSize.Y / 2
		-- only trusted where a jump button belongs: the screen's bottom-right quarter
		if x > gui.AbsoluteSize.X / 2 and y > gui.AbsoluteSize.Y / 2 then
			return x / s, y / s
		end
	end
	local size = gui.AbsoluteSize
	local x, y = LayoutRules.jumpButton(size.X, size.Y, LayoutConfig)
	return x / s, y / s
end

local Right = {}
HudGroups.right = Right

-- set one part of the column's model: "tutorial", "job", "car", "next", "goals", "gift" or "note"
-- A part held back for a calm first screen (Rules/Onboarding.shows) is kept in `wanted` and shown when its
-- time comes.
local wanted: { [string]: any } = {}
local gated: { [string]: boolean? } = { goals = true, next = true, gift = true }
local joined = os.clock()
local partShown: { [string]: boolean } = {}
local function showsNow(part: string): boolean
	local player = Players.LocalPlayer
	return OnboardingRules.shows(
		part,
		(player:GetAttribute("Money") or 0) :: number,
		os.clock() - joined,
		(player:GetAttribute("Tutorial") or 0) :: number,
		Onboarding.FirstScreen,
		Onboarding
	)
end
-- the player folded the column's own panels away (the key beside it, HudSpec.rightFold)
local foldable = { goals = true, next = true, gift = true, note = true }
local rightFolded = false
local function applyPart(part: string)
	local value = wanted[part]
	if (gated[part] and not showsNow(part)) or (rightFolded and foldable[part]) then
		value = nil
	end
	(model :: any)[part] = if part == "goals" then value or {} else value
	dirty = true
end
function Right.set(part: string, value: any)
	wanted[part] = value
	applyPart(part)
end
-- once a held-back part's time has come it stays (money spent in the garage doesn't hide the panel again)
task.spawn(function()
	while true do
		task.wait(Onboarding.FirstScreenCheck)
		for _, part in { "goals", "next", "gift" } do
			if not partShown[part] and showsNow(part) then
				partShown[part] = true
				gated[part] = nil
				applyPart(part)
			end
		end
	end
end)

-- what a tap on a piece does: "TutorialButton", "GiftKey", "NextCar" or "Goal<i>"
function Right.onTap(name: string, action: () -> ())
	taps[name] = action
	builtShape = ""
end

-- called with true / false as the mouse enters / leaves goal i's row
function Right.onHover(i: number, action: (over: boolean) -> ())
	hovers["Goal" .. i] = action
	builtShape = ""
end

-- a built piece by name (nil while its section isn't showing)
function Right.ref(name: string): any
	return refs[name]
end

function Right.show(on: boolean)
	rightShown = on
	if holder then
		holder.Visible = on
	end
end

-- the touch buttons are in their two-arc layout (a jet car): the column ends higher
function Right.setJet(on: boolean)
	if jet ~= on then
		jet = on
		dirty = true
	end
end

---------------------------------------------------------------------------------------------------------------

function HudGroups.build(gui: ScreenGui): Groups
	local touch = HudGroups.touch()
	model.touch = touch

	local refsCash: Style.Refs = {}
	local cash = Style.mount(gui, HudSpec.cash("$0", touch, Style.scale()), refsCash)
	local cashScale = Instance.new("UIScale")
	cashScale.Parent = cash

	-- the menu: every item is built once and placed by its order among the visible ones
	local menu = Instance.new("Frame")
	menu.Name = "Menu"
	menu.BackgroundTransparency = 1
	menu.Parent = gui
	-- Roblox's top bar is in real px: at another UI scale the pieces under it sit at another layout height
	local function placeTop()
		local scale = Style.scale()
		local ox, oy = HudSpec.menuOrigin(touch, scale)
		Style.pin(menu, 0, 0, ox, oy)
		local c = HudSpec.cash("", touch, scale)
		Style.pin(cash, 0, 0, c.x, c.y)
	end
	placeTop()
	Style.onLayout(placeTop)
	local items: { GuiObject } = {}
	local byId: { [string]: GuiObject } = {}
	local badges: { [string]: GuiObject } = {}

	local function relayout()
		local shown = 0
		for _, it in items do
			if it.Visible then
				local x, y = HudSpec.menuSlot(shown, touch)
				it.Position = UDim2.fromOffset(x, y)
				shown += 1
			end
		end
		local lx, ly = HudSpec.menuSlot(math.max(shown - 1, 0), touch)
		menu.Size =
			UDim2.fromOffset(lx + (if touch then HudSpec.MenuKey else 288), ly + HudSpec.MenuKey)
	end

	local function add(obj: GuiObject, order: number)
		obj.LayoutOrder = order
		table.insert(items, obj)
		table.sort(items, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		obj:GetPropertyChangedSignal("Visible"):Connect(relayout)
		relayout()
	end

	-- On a touch screen the row is folded into one key (it sits where a thumb rests while driving, and its keys
	-- are small): a tap opens the row, and picking a key folds it again. `want` is whether each item should
	-- show while the row is open.
	local want: { [GuiObject]: boolean } = {}
	local folded = touch
	local foldKey: TextButton? = nil
	local foldBadge: GuiObject? = nil
	local function applyFold()
		for obj, on in want do
			obj.Visible = on and not folded
		end
		if foldKey then
			Style.setKeyIcon(foldKey, if folded then "plus" else "minus")
		end
		if foldBadge then
			local any = false
			for _, b in badges do
				any = any or b.Visible
			end
			foldBadge.Visible = folded and any
		end
	end
	local function setFolded(on: boolean)
		if touch and folded ~= on then
			folded = on
			applyFold()
		end
	end
	if touch then
		local r: Style.Refs = {}
		local obj = Style.build(
			menu,
			HudSpec.menuItem({ id = "Fold", icon = "plus", label = "" }, touch),
			r
		)
		foldKey = r.FoldButton :: TextButton
		foldBadge = r.Badge
		r.Badge.Visible = false
		add(obj, 0)
		Style.onTap(r.FoldButton :: TextButton, function()
			setFolded(not folded)
		end)
	end
	-- the key the guide should point at for a menu key: the fold key while the row is folded
	HudGroups.reach = function(key: GuiObject?): GuiObject?
		return if folded and foldKey and key and key:IsDescendantOf(menu) then foldKey else key
	end

	local function item(spec: HudSpec.MenuItem, order: number): TextButton
		local r: Style.Refs = {}
		local obj = Style.build(menu, HudSpec.menuItem(spec, touch), r)
		local key = r[spec.id .. "Button"] :: TextButton
		badges[spec.id] = r.Badge
		byId[spec.id] = obj
		r.Badge.Visible = false
		want[obj] = true
		obj.Visible = not folded
		add(obj, order)
		-- a key picked: the row folds away again
		key.Activated:Connect(function()
			setFolded(true)
		end)
		return key
	end

	-- show or hide a menu item; the others close up
	local function show(id: string, on: boolean)
		local obj = byId[id]
		if obj then
			want[obj] = on
			obj.Visible = on and not folded
		end
	end

	-- an empty slot in the menu for a key drawn by another gui (the SETTINGS key stays up while the UI is hidden,
	-- so client/Settings draws it in its own gui and keeps it over this slot)
	local function slot(name: string, order: number): GuiObject
		local s = Instance.new("Frame")
		s.Name = name
		s.BackgroundTransparency = 1
		s.Size = UDim2.fromOffset(if touch then HudSpec.MenuKey else 288, HudSpec.MenuKey)
		s.Parent = menu
		byId[string.gsub(name, "Slot$", "")] = s
		want[s] = true
		s.Visible = not folded
		add(s, order)
		return s
	end

	-- show a red badge on a menu key's corner (nil hides it)
	local function badge(id: string, text: string?)
		local b = badges[id]
		if b then
			b.Visible = text ~= nil
			if text then
				Style.setChip(b, text)
			end
			applyFold()
		end
	end
	HudGroups.badge = badge

	-- the key that folds the column's own panels away and back; it shows only while there is something to fold
	local foldNode = HudSpec.rightFold(touch, Style.scale())
	local foldRefs: Style.Refs = {}
	local rightFoldKey = Style.mount(gui, foldNode, foldRefs)
	Style.onLayout(function()
		local n = HudSpec.rightFold(touch, Style.scale())
		Style.pin(rightFoldKey, 1, 0, n.x, n.y)
	end)
	Style.onTap(rightFoldKey :: GuiButton, function()
		rightFolded = not rightFolded
		Style.setKeyIcon(rightFoldKey, if rightFolded then "plus" else "minus")
		for part in foldable do
			applyPart(part)
		end
	end)
	local function somethingToFold(): boolean
		for part in foldable do
			local value = wanted[part]
			local has = if part == "goals" then value ~= nil and #value > 0 else value ~= nil
			if has and not (gated[part] and not showsNow(part)) then
				return true
			end
		end
		return false
	end

	-- the right column: rebuilt when its shape changes, updated in place otherwise
	RunService.RenderStepped:Connect(function()
		rightFoldKey.Visible = rightShown and somethingToFold()
		local _, h = Style.screen()
		local _, top = HudSpec.rightOrigin(touch, Style.scale())
		local room
		if touch then
			local _, jy = HudGroups.jump(gui)
			room = HudSpec.touchTop(jet, jy) - top
		else
			room = h - top - 18
		end
		if math.abs(room - model.room) >= 3 then
			model.room = room
			dirty = true
		end
		if not dirty then
			return
		end
		dirty = false
		local shape = shapeOf(model)
		if shape ~= builtShape then
			builtShape = shape
			rebuild(gui, model)
		end
		apply(model)
	end)

	return {
		cash = cash,
		cashText = refsCash.Amount,
		cashScale = cashScale,
		item = item,
		slot = slot,
		show = show,
		badge = badge,
		relayout = relayout,
	}
end

return HudGroups
