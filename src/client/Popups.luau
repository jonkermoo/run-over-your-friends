--!strict
-- One queue for the centre-screen cards nobody asked for (daily streak, Starter Pack): the front one opens
-- once the player has stopped and no menu is open, the next waits a while after it is answered, and a card
-- still up when the car gets going goes away and comes back at the next stop (Config/Popups). Cards the
-- player opens themselves, and the tutorial's, don't come through here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cfg = require(ReplicatedStorage.Shared.Config.Popups)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Rules = require(ReplicatedStorage.Shared.Rules.Popups)
local Drive = require(script.Parent.Drive)
local Style = require(script.Parent.Style)

local Popups = {}

local player = Players.LocalPlayer

type Entry = {
	id: string,
	order: number,
	show: () -> (),
	hide: () -> (),
	isOpen: () -> boolean,
	open: boolean,
	dropped: (() -> ())?,
	shop: boolean,
	drops: number,
}

local TICK = 0.2

local queue: { Entry } = {}
local busyChecks: { () -> boolean } = {}
local stillSince: number? = nil
local closedAt: number? = nil
local snoozed: { [string]: boolean } = {} -- closed with X, waiting to come back

-- ask for a card; a lower order goes first. Asking again for one already waiting does nothing.
function Popups.want(
	id: string,
	order: number,
	show: () -> (),
	hide: () -> (),
	isOpen: () -> boolean,
	dropped: (() -> ())?, -- run when the player drives off from it: it is gone, and this is its last word
	shop: boolean?, -- a shop card: driven away from, it comes back once after Config/Popups ShopReturnSeconds
	drops: number?
)
	if snoozed[id] then
		return
	end
	for _, e in queue do
		if e.id == id then
			return
		end
	end
	table.insert(queue, {
		id = id,
		order = order,
		show = show,
		hide = hide,
		isOpen = isOpen,
		open = false,
		dropped = dropped,
		shop = shop == true,
		drops = drops or 0,
	})
	-- a card already on screen stays at the front
	table.sort(queue, function(a, b)
		if a.open ~= b.open then
			return a.open
		end
		return a.order < b.order
	end)
end

-- the card isn't needed any more (collected elsewhere): takes it off the screen if it's up
function Popups.drop(id: string)
	snoozed[id] = nil
	for i, e in queue do
		if e.id == id then
			table.remove(queue, i)
			if e.open then
				e.hide()
				closedAt = os.clock() -- it was on screen: the next card waits its gap, like after any other
			end
			return
		end
	end
end

-- the player closed the card with its X: it goes now and comes back after ReturnSeconds (at a stop, like any
-- card), unless it was dropped meanwhile
function Popups.snooze(id: string)
	for i, e in queue do
		if e.id == id then
			table.remove(queue, i)
			if e.open then
				e.hide()
				closedAt = os.clock()
			end
			snoozed[id] = true
			task.delay(Cfg.ReturnSeconds, function()
				if snoozed[id] then
					snoozed[id] = nil
					Popups.want(e.id, e.order, e.show, e.hide, e.isOpen, e.dropped, e.shop, e.drops)
				end
			end)
			return
		end
	end
end

-- something else is on screen that a card shouldn't open over (the garage, the store...)
function Popups.addBusy(check: () -> boolean)
	table.insert(busyChecks, check)
end

local function isBusy(): boolean
	for _, check in busyChecks do
		if check() then
			return true
		end
	end
	return false
end

-- a menu or card is open over the game (client/Track: what a player was doing when they left)
function Popups.busy(): boolean
	return isBusy()
end

-- the tutorial has the screen: its offer is up or unanswered, or one of its steps is running
local tutorialChecks: { () -> boolean } = {}
function Popups.addTutorial(check: () -> boolean)
	table.insert(tutorialChecks, check)
end
local function inTutorial(): boolean
	-- a started tutorial (an unanswered offer whose card is closed holds nothing back: Rules/Onboarding)
	if
		not player:GetAttribute("DataReady")
		or not OnboardingRules.tutorialOver(
			player:GetAttribute("Tutorial"),
			player:GetAttribute("TutorialOffer"),
			Onboarding
		)
	then
		return true
	end
	for _, check in tutorialChecks do
		if check() then
			return true
		end
	end
	return false
end

-- an event card is showing its rule (client/EventBanner sets RuleUp on its screen): cards wait until it folds
local function eventRuleUp(): boolean
	local banner = player:FindFirstChild("PlayerGui")
		and player.PlayerGui:FindFirstChild("EventBanner")
	return banner ~= nil and banner:GetAttribute("RuleUp") == true
end

local joinedAt = os.clock()
local function tick()
	local now = os.clock()
	local s = Drive.state
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local walkMph = if root then root.AssemblyLinearVelocity.Magnitude * Cfg.StudsToMph else 0
	local steering = math.abs(Drive.view.steer) > Cfg.SteerDead
	if Rules.isStill(s.driving, s.speedMph, s.throttle, Cfg, steering, walkMph) then
		stillSince = stillSince or now
	else
		stillSince = nil
	end
	local head = queue[1]
	if not head then
		return
	end
	local what = Rules.next({
		now = now,
		joinedAt = joinedAt,
		stillSince = stillSince,
		closedAt = closedAt,
		moving = Rules.isMoving(s.driving, s.speedMph, Cfg),
		busy = isBusy(),
		tutorial = inTutorial(),
		eventRule = eventRuleUp(),
		sheet = Style.sheetOpen(),
		open = head.open,
		stillOpen = head.open and head.isOpen(),
	}, Cfg)
	if what == "open" then
		head.open = true
		head.show()
	elseif what == "closed" then
		table.remove(queue, 1)
		closedAt = now
	elseif what == "drop" then
		-- driving off: it never comes back at the next stop
		table.remove(queue, 1)
		head.open = false
		head.hide()
		closedAt = now
		head.drops += 1
		if Rules.comesBack(head.shop, head.drops) then
			task.delay(Cfg.ShopReturnSeconds, function()
				Popups.want(
					head.id,
					head.order,
					head.show,
					head.hide,
					head.isOpen,
					head.dropped,
					true,
					head.drops
				)
			end)
		elseif head.dropped then
			head.dropped()
		end
	elseif what == "hide" then
		head.open = false
		head.hide()
	end
end

function Popups.start()
	task.spawn(function()
		while true do
			task.wait(TICK)
			tick()
		end
	end)
end

return Popups
