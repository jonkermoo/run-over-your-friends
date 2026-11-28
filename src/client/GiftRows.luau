--!strict
-- The goals sheet's PLAY GIFTS section (client/Goals builds it): one row per play-time gift (Config/Gifts) with
-- its prize and a tick once claimed, CLAIM once it has opened (the server checks the time), or a countdown.
-- The HUD gift chip (client/GiftChip) opens the goals sheet to here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Gifts)
local Paints = require(ReplicatedStorage.Shared.Config.Paints)
local Gifts = require(ReplicatedStorage.Shared.Rules.Gifts)
local Loc = require(ReplicatedStorage.Shared.Loc)
local SheetSpec = require(ReplicatedStorage.Shared.Ui.SheetSpec)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer

local GiftRows = {}
GiftRows.changed = nil :: (() -> ())? -- set by client/Goals: rebuild when a gift opens or is claimed

local function progress(): (number?, number)
	local start = player:GetAttribute("GiftStart")
	local claimed = player:GetAttribute("GiftsClaimed")
	if typeof(start) ~= "number" then
		return nil, 0
	end
	return workspace:GetServerTimeNow() - start, if typeof(claimed) == "number" then claimed else 0
end

-- changes when a gift opens or is claimed
function GiftRows.key(): string
	local played, claimed = progress()
	local index = Gifts.nextIndex(claimed, Config.Minutes)
	local open = played ~= nil and index ~= nil and Gifts.open(index, played, Config.Minutes, 0)
	return `{claimed}/{open}`
end

-- a gift is waiting to be claimed
function GiftRows.ready(): boolean
	return string.sub(GiftRows.key(), -4) == "true"
end

local function clock(seconds: number): string
	local s = math.ceil(seconds)
	return string.format("%d:%02d", s // 60, s % 60)
end

local function prizeText(i: number): string
	local p = Config.Prizes[i]
	if p.paint then
		local paint = Paints.ById[p.paint]
		return Loc.text("GiftPaint", { paint = Loc.src(paint and paint.name or p.paint) })
	end
	return Style.money(p.cash)
end

-- The GIFTS tab's rows (Shared.Ui.SheetSpec.goals): one per gift with its prize; CLAIMED, a CLAIM key on the one
-- that is ready (its id is "ClaimGift"), or the time left as a chip. nil before the server has sent the start.
function GiftRows.section(): SheetSpec.GoalSection?
	local played, claimed = progress()
	if not played then
		return nil
	end
	local rows: { SheetSpec.GoalRow } = {}
	local nextIndex = Gifts.nextIndex(claimed, Config.Minutes)
	for i, minute in Config.Minutes do
		local row: SheetSpec.GoalRow = {
			id = "Gift" .. i,
			icon = "gift",
			kind = "p",
			text = Style.upper(Loc.text("GiftNext", { m = minute }) .. ": " .. prizeText(i)),
		}
		if i <= claimed then
			row.kind = "own"
			row.icon = "check"
			row.chip = Style.upper(Loc.source("Claimed"))
		elseif i == nextIndex and Gifts.open(i, played, Config.Minutes, 0) then
			row.id = "ClaimGift"
			row.kind = "o"
			row.key = Style.upper(Loc.source("Claim"))
			row.keyStyle = "g"
		else
			row.chip = clock(Gifts.wait(i, played, Config.Minutes))
		end
		table.insert(rows, row)
	end
	return { head = Style.upper(Loc.source("Play gifts")), rows = rows }
end

local lastKey = ""
function GiftRows.tick()
	local key = GiftRows.key()
	if key ~= lastKey then
		lastKey = key
		if GiftRows.changed then
			GiftRows.changed()
		end
	end
end

function GiftRows.start()
	task.spawn(function()
		while true do
			GiftRows.tick()
			task.wait(0.5)
		end
	end)
end

return GiftRows
