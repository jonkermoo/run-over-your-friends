--!strict
-- The end card when an event you took part in ends (server/EventService, Net EventResult): your place and the
-- top 3 when it was a contest, what you earned in it line by line and in all, and a clock to the next event.
-- Waits its turn for the middle of the screen (Style.stage); NICE! closes it, or it goes after Config/Events
-- Result.Hold seconds. The game isn't dimmed behind it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.Events)
local Net = require(ReplicatedStorage.Shared.Net)
local Loc = require(ReplicatedStorage.Shared.Loc)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Sfx = require(script.Parent.Sfx)
local Style = require(script.Parent.Style)

local EventEnd = {}

local gui = Style.gui("EventEnd", 7)

type Line = { label: string, amount: number, count: number }
type Result = {
	key: string,
	title: string,
	place: number,
	count: number,
	score: number,
	unit: string,
	top: { { name: string, score: number } },
	lines: { Line },
	total: number,
	nextKey: string?,
	nextAt: number?,
}

local titleOf: { [string]: string } = {}
for _, e in Config.List do
	titleOf[e.key] = e.title
end

local function fmt(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function nextLine(r: Result): string
	local key, at = r.nextKey, r.nextAt
	if not (key and at and titleOf[key]) then
		return ""
	end
	local left = at - workspace:GetServerTimeNow()
	if left <= 0 then
		return Style.upper(Loc.text("EndLive", { event = Loc.src(titleOf[key]) }))
	end
	return Style.upper(
		Loc.text(
			"EndNext",
			{ event = Loc.src(titleOf[key]), time = fmt(at - workspace:GetServerTimeNow()) }
		)
	)
end

local function show(r: Result)
	local top: { PopSpec.EndRow } = {}
	for i, e in r.top do
		table.insert(top, {
			left = Style.upper(Loc.resolve(Loc.ordinal(i))) .. "  " .. string.sub(e.name, 1, 20),
			right = Style.upper(Loc.resolve(Loc.amount(e.score, r.unit))),
		})
	end
	local lines: { PopSpec.EndRow } = {}
	for _, l in r.lines do
		local label = Style.upper(Loc.source(l.label))
		if l.count > 1 then
			label ..= " x" .. l.count
		end
		table.insert(lines, { left = label, right = "+" .. Style.money(l.amount) })
	end
	local headline = if r.place > 0 and r.count > 0
		then Loc.text("EndPlace", { place = Loc.ordinal(r.place), count = r.count })
		else Loc.source("WELL PLAYED!")
	local modal = Style.modal(
		gui,
		PopSpec.eventEnd({
			title = Style.upper(Loc.text("PodiumTitle", { event = Loc.src(r.title) })),
			headline = Style.upper(headline),
			top = top,
			lines = lines,
			total = "+" .. Style.money(r.total),
			totalLabel = Style.upper(Loc.source("TOTAL")),
			next = nextLine(r),
			nice = Style.upper(Loc.source("NICE!")),
		}),
		"EventEnd",
		false
	)
	modal.cover.Visible = true
	Sfx.play("Fanfare")
	local t0 = os.clock()
	local closed = false
	Style.onTap(modal.refs.Main :: GuiButton, function()
		closed = true
	end)
	while not closed and os.clock() - t0 < Config.Result.Hold do
		Style.setText(modal.refs.Next, nextLine(r))
		task.wait(0.25)
	end
	modal.destroy()
end

function EventEnd.start()
	Net.waitFor("EventResult").OnClientEvent:Connect(function(r: Result)
		if typeof(r) ~= "table" or typeof(r.lines) ~= "table" or typeof(r.top) ~= "table" then
			return
		end
		task.delay(Style.stage(Config.Result.Hold), show, r)
	end)
end

return EventEnd
