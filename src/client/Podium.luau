--!strict
-- The contest podium: when a contest event ends (server/EventService, Podium message) the top 3 stand on
-- steps of a podium, 1st in the middle and tallest, with their avatar head, score and prize, a fanfare, and
-- your own place under it. Waits its turn for the middle of the screen (Style.stage); NICE! closes it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Callouts = require(ReplicatedStorage.Shared.Config.Callouts)
local Net = require(ReplicatedStorage.Shared.Net)
local Loc = require(ReplicatedStorage.Shared.Loc)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Sfx = require(script.Parent.Sfx)
local Style = require(script.Parent.Style)

local Podium = {}

local gui = Style.gui("Podium", 7) -- over the settings key (client/Settings draws at 6)

type Entry = { id: number, name: string, score: number, prize: number }
type Result = {
	title: string,
	unit: string,
	top: { Entry },
	place: number,
	score: number,
	prize: number,
}

local function headshot(id: number): string
	if id <= 0 then
		return "" -- Studio test players have no avatar
	end
	local ok, url = pcall(function()
		return Players:GetUserThumbnailAsync(
			id,
			Enum.ThumbnailType.HeadShot,
			Enum.ThumbnailSize.Size150x150
		)
	end)
	return if ok then url else ""
end

-- the pop-up (Shared.Ui.PopSpec.podium), built for this result; the game isn't dimmed behind it
local function show(r: Result)
	local top: { PopSpec.PodiumEntry } = {}
	for i = 1, math.min(#r.top, 3) do
		local e = r.top[i]
		top[i] = {
			name = e.name,
			score = Style.upper(Loc.resolve(Loc.amount(e.score, r.unit))),
			prize = "+" .. Style.money(e.prize),
		}
	end
	local places = {}
	for i = 1, 3 do
		places[i] = Style.upper(Loc.resolve(Loc.ordinal(i)))
	end
	local you: string
	if r.place == 0 then
		you = Loc.text("PodiumNone")
	elseif r.place <= #r.top then
		you = Loc.text("PodiumCame", { place = Loc.ordinal(r.place), prize = Style.money(r.prize) })
	else
		you = Loc.text("PodiumYou", {
			place = Loc.ordinal(r.place),
			amount = Loc.amount(r.score, r.unit),
			prize = Style.money(r.prize),
		})
	end
	local modal = Style.modal(
		gui,
		PopSpec.podium({
			title = Style.upper(Loc.text("PodiumTitle", { event = Loc.src(r.title) })),
			places = places,
			top = top,
			you = Style.upper(you),
			youColor = if r.place > 0 then "y" else "p",
			nice = Style.upper(Loc.source("NICE!")),
		}),
		"Podium",
		false
	)
	for i, e in r.top do
		local slot = modal.refs["Head" .. i]
		if slot then
			-- the picture in an ink frame one art pixel wide
			slot.BackgroundColor3 = Style.colors.ink
			slot.BackgroundTransparency = 0
			local head = Instance.new("ImageLabel")
			head.Name = "Picture"
			head.BackgroundColor3 = Style.colors.ink
			head.BorderSizePixel = 0
			head.Position = UDim2.fromOffset(3, 3)
			head.Size = UDim2.new(1, -6, 1, -6)
			head.Parent = slot
			task.spawn(function()
				head.Image = headshot(e.id)
			end)
		end
	end
	modal.cover.Visible = true
	Sfx.play("Fanfare")
	local t0 = os.clock()
	local closed = false
	Style.onTap(modal.refs.Main :: GuiButton, function()
		closed = true
	end)
	while not closed and os.clock() - t0 < Callouts.PodiumHold do
		task.wait(0.1)
	end
	modal.destroy()
end

function Podium.start()
	Net.waitFor("Podium").OnClientEvent:Connect(function(r: Result)
		if typeof(r) ~= "table" or typeof(r.top) ~= "table" or #r.top == 0 then
			return
		end
		task.delay(Style.stage(Callouts.PodiumHold), show, r)
	end)
end

return Podium
