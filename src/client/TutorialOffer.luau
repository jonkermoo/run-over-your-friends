--!strict
-- The first-join tutorial offer: a pop-up (Shared.Ui.PopSpec.tutorial) on a dimmed screen: what you do in the
-- game as three tiles, the finish bonus, a big START TUTORIAL and a small NO THANKS. It shows while the player
-- attribute "TutorialOffer" is set (by server/Onboarding: a new player, or the join after one "No thanks") and
-- holds every other pop-up back until it's answered (Popups.addBusy). Also the START TUTORIAL key at the top of
-- the HUD's right column (named TutorialButton), shown while "TutorialTab" is set: it starts the tutorial again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local Loc = require(ReplicatedStorage.Shared.Loc)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local Rules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Pad = require(script.Parent.Pad)
local PopSpec = require(ReplicatedStorage.Shared.Ui.PopSpec)
local Popups = require(script.Parent.Popups)
local PopupsConfig = require(ReplicatedStorage.Shared.Config.Popups)
local Style = require(script.Parent.Style)

local TutorialOffer = {}

local player = Players.LocalPlayer

local gui = Style.gui("TutorialOffer", 20) -- over the HUD, its sheets and the other cards
gui.Enabled = false

-- the pop-up (Shared.Ui.PopSpec.tutorial); its dimmed cover takes every click, so nothing behind can be pressed
local startWord = Style.upper(Loc.source("START TUTORIAL"))
local modal = Style.modal(
	gui,
	PopSpec.tutorial({
		title = Style.upper(Loc.source("LEARN TO WRECK THE CITY")),
		tiles = {
			{ icon = "person", label = Style.upper(Loc.source("HIT PEOPLE")) },
			{ icon = "boom", label = Style.upper(Loc.source("SMASH STUFF")) },
			{ icon = "up", label = Style.upper(Loc.source("TUNE CARS")) },
		},
		line = Style.upper(Loc.source("FINISH IT AND GET")),
		bonus = "+" .. Style.money(Onboarding.FinishBonus),
		start = startWord,
		startSize = Style.keySize(startWord, 384, { 24, 18, 12 }),
		no = Style.upper(Loc.source("NO THANKS")),
	}),
	"OfferCard"
)
local card = modal.cover
local start = modal.refs.Main :: GuiButton
start.Name = "StartTutorial"
local no = modal.refs.Quiet :: GuiButton
no.Name = "NoThanks"

local shownWhere: string? = nil -- the offer on screen now ("First" / "Again"), nil when hidden
local answered = false
local pending = false -- an answer is on its way: no other card opens until the server has taken it

function TutorialOffer.isOpen(): boolean
	return gui.Enabled
end

local function hide()
	gui.Enabled = false
	card.Visible = false
	shownWhere = nil
end

local function show(where: string, again: boolean?)
	if shownWhere == where then
		return
	end
	shownWhere = where
	answered = false
	gui.Enabled = true
	modal.place()
	card.Visible = true
	if not again then
		Net.waitFor("TutorialOffer"):FireServer("Shown")
	end
end

local function answer(action: string)
	if answered or not shownWhere then
		return
	end
	answered = true
	pending = true
	local where = shownWhere
	hide()
	-- the server clears the "TutorialOffer" attribute when it takes the answer; if it is still there (a dropped
	-- message), say it again, and if that fails too the card comes back
	task.spawn(function()
		for _ = 1, PopupsConfig.AnswerTries do
			Net.waitFor("TutorialOffer"):FireServer(action)
			task.wait(PopupsConfig.AnswerWait)
			local now = player:GetAttribute("TutorialOffer")
			if
				not Rules.answerPending(true, if typeof(now) == "string" then now else nil, where)
			then
				pending = false
				return
			end
		end
		pending = false
		answered = false
		show(where :: string, true)
	end)
end

-- X: away without an answer; it comes back after a while if still unanswered (Config/Popups ReturnSeconds)
local snoozedUntil = 0
Style.onTap(modal.refs.Close :: GuiButton, function()
	local where = shownWhere
	hide()
	snoozedUntil = os.clock() + PopupsConfig.ReturnSeconds
	task.delay(PopupsConfig.ReturnSeconds, function()
		local now = player:GetAttribute("TutorialOffer")
		if where and now == where and not shownWhere and not answered then
			show(where, true)
		end
	end)
end)

local function refresh()
	if os.clock() < snoozedUntil then
		return
	end
	local where = player:GetAttribute("TutorialOffer")
	if typeof(where) == "string" then
		show(where)
	else
		hide()
	end
end

-- after a "No thanks": a START TUTORIAL key at the top of the HUD's right column (client/HudGroups)
local function bindTab()
	local right = require(script.Parent.HudGroups).right
	local function showTab()
		right.set(
			"tutorial",
			if player:GetAttribute("TutorialTab") == true
				then { title = "NEW HERE?", button = "START TUTORIAL" }
				else nil
		)
	end
	player:GetAttributeChangedSignal("TutorialTab"):Connect(showTab)
	showTab()
	right.onTap("TutorialButton", function()
		if player:GetAttribute("TutorialTab") == true then
			right.set("tutorial", nil)
			Net.waitFor("TutorialOffer"):FireServer("Restart")
		end
	end)
end

function TutorialOffer.start()
	hide()
	Style.onTap(start, function()
		answer("Start")
	end)
	Style.onTap(no, function()
		answer("Decline")
	end)
	-- gamepad: it opens on START TUTORIAL; B does nothing here, so the answer is always a real press
	Pad.menu(card, {
		first = function()
			return start
		end,
		close = function() end,
	})
	Popups.addBusy(TutorialOffer.isOpen)
	Popups.addTutorial(function()
		return pending or TutorialOffer.isOpen()
	end)
	player:GetAttributeChangedSignal("TutorialOffer"):Connect(refresh)
	refresh()
	task.spawn(bindTab)
end

return TutorialOffer
