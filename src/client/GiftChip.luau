--!strict
-- The play-time gift tile at the bottom of the HUD's right column (the left middle is the phone thumbstick's): a
-- countdown to the next gift as its name, "Open!" once it can be claimed (a tap opens the goals sheet,
-- where client/GiftRows claims it), and after the last gift the first-day "come back tomorrow" line, else nothing. GiftService publishes
-- GiftStart and GiftsClaimed; DailyService publishes TomorrowDay and TomorrowPays.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.Gifts)
local HudLayout = require(ReplicatedStorage.Shared.Config.HudLayout)
local Gifts = require(ReplicatedStorage.Shared.Rules.Gifts)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Goals = require(script.Parent.Goals)
local Hud = require(script.Parent.Hud)
local Style = require(script.Parent.Style)

local C = Style.colors
local player = Players.LocalPlayer

local GiftChip = {}

local function clock(seconds: number): string
	local s = math.ceil(seconds)
	return string.format("%d:%02d", s // 60, s % 60)
end

function GiftChip.start()
	local hud = player:WaitForChild("PlayerGui"):WaitForChild("Hud") :: ScreenGui

	-- a purple gift tile at the bottom of the HUD's right column (client/HudGroups), its timer as its name;
	-- a red "!" and "Open!" once a gift is ready
	local right = hud:WaitForChild("RightGroup")
	local holder = Instance.new("Frame")
	holder.Name = "GiftChip"
	holder.BackgroundTransparency = 1
	holder.LayoutOrder = 10
	holder.Size = UDim2.fromOffset(
		HudLayout.RightWidth,
		HudLayout.Tile + HudLayout.GiftGap + HudLayout.NameDrop
	)
	holder.Visible = false
	holder.Parent = right
	local chip = Style.tile(holder, C.purple, "gift", "")
	chip.Name = "Tile"
	chip.AnchorPoint = Vector2.new(1, 0)
	chip.Position = UDim2.new(1, 0, 0, HudLayout.GiftGap)
	local title = chip:FindFirstChild("Name") :: TextLabel
	title.AutoLocalize = false
	title.Size = UDim2.fromOffset(HudLayout.Tile * 2, HudLayout.TileName + 4)
	local box = chip:FindFirstChild("Icon") :: ImageLabel
	local badge = Style.badge(chip, "!")
	badge.Visible = false
	-- the come-back-tomorrow line after the last gift: a small toast left of the tile
	local sub = Style.title(holder, "", HudLayout.TrackText)
	sub.AutoLocalize = false
	sub.TextXAlignment = Enum.TextXAlignment.Right
	sub.AnchorPoint = Vector2.new(1, 0)
	sub.Position = UDim2.new(1, -(HudLayout.Tile + 12), 0, HudLayout.GiftGap)
	sub.Size = UDim2.new(1, -(HudLayout.Tile + 12), 0, HudLayout.Tile)
	sub.TextWrapped = true
	local bounce = Instance.new("UIScale")
	bounce.Parent = box
	local pulse = TweenService:Create(
		bounce,
		TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.2 }
	)

	local ready = false
	local function refresh()
		local start = player:GetAttribute("GiftStart")
		local claimed = player:GetAttribute("GiftsClaimed")
		if typeof(start) ~= "number" or typeof(claimed) ~= "number" or Style.sheetOpen() then
			holder.Visible = false
			return
		end
		local index = Gifts.nextIndex(claimed, Config.Minutes)
		local wasReady = ready
		ready = false
		if index then
			local played = workspace:GetServerTimeNow() - start
			ready = Gifts.open(index, played, Config.Minutes, 0)
			title.Text = if ready
				then Loc.text("GiftReady")
				else clock(Gifts.wait(index, played, Config.Minutes))
			sub.Text = ""
			chip.Visible = true
		else
			local pay = player:GetAttribute("TomorrowPays")
			if typeof(pay) ~= "number" then
				holder.Visible = false
				return
			end
			title.Text = ""
			sub.Text = Loc.text(
				"TomorrowPays",
				{ n = player:GetAttribute("TomorrowDay") or 2, pay = Style.money(pay) }
			)
			chip.Visible = false
		end
		holder.Visible = true
		badge.Visible = ready
		if ready ~= wasReady then
			if ready then
				pulse:Play()
			else
				pulse:Cancel()
				bounce.Scale = 1
			end
		end
	end

	-- the gifts are claimed in the goals sheet (client/GiftRows)
	Style.onTap(chip, function()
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
