--!strict
-- The play-time gift row at the bottom of the HUD's right column (client/HudGroups): a grey key counting down to
-- the next gift, an orange OPEN GIFT! once it can be claimed (a tap opens the goals sheet, where client/GiftRows
-- claims it), and after the last gift the first-day "come back tomorrow" line, else nothing. GiftService
-- publishes GiftStart and GiftsClaimed; DailyService publishes TomorrowDay and TomorrowPays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Gifts)
local Gifts = require(ReplicatedStorage.Shared.Rules.Gifts)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Goals = require(script.Parent.Goals)
local Hud = require(script.Parent.Hud)
local HudGroups = require(script.Parent.HudGroups)
local Style = require(script.Parent.Style)

local player = Players.LocalPlayer

local GiftChip = {}

local function clock(seconds: number): string
	local s = math.ceil(seconds)
	return string.format("%d:%02d", s // 60, s % 60)
end

function GiftChip.start()
	local right = HudGroups.right
	local shown = ""
	local function set(gift: { text: string, ready: boolean }?, note: string?)
		local key = (if gift then gift.text .. tostring(gift.ready) else "") .. "|" .. (note or "")
		if key ~= shown then
			shown = key
			right.set("gift", gift)
			right.set("note", note)
		end
	end
	local function refresh()
		local start = player:GetAttribute("GiftStart")
		local claimed = player:GetAttribute("GiftsClaimed")
		if typeof(start) ~= "number" or typeof(claimed) ~= "number" then
			set(nil, nil)
			return
		end
		local index = Gifts.nextIndex(claimed, Config.Minutes)
		if index then
			local played = workspace:GetServerTimeNow() - start
			if Gifts.open(index, played, Config.Minutes, 0) then
				set({ text = Loc.source("OPEN GIFT!"), ready = true }, nil)
			else
				local wait = clock(Gifts.wait(index, played, Config.Minutes))
				set({ text = Loc.text("GiftIn", { time = wait }), ready = false }, nil)
			end
		else
			local pay = player:GetAttribute("TomorrowPays")
			if typeof(pay) ~= "number" then
				set(nil, nil)
				return
			end
			set(
				nil,
				Loc.text(
					"TomorrowPays",
					{ n = player:GetAttribute("TomorrowDay") or 2, pay = Style.money(pay) }
				)
			)
		end
	end

	-- the gifts are claimed in the goals sheet (client/GiftRows)
	right.onTap("GiftKey", function()
		Hud.closeSheets()
		Goals.openGifts()
	end)
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.25)
		end
	end)
end

return GiftChip
