--!strict
-- Player profiles: money, owned vehicles, one-time rewards. Saved with DataStores; if a load fails,
-- that player plays on session-only data and nothing is written for them.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Impact = require(ReplicatedStorage.Shared.Rules.Impact)
local Onboarding = require(ReplicatedStorage.Shared.Config.Onboarding)
local OnboardingRules = require(ReplicatedStorage.Shared.Rules.Onboarding)
local Net = require(ReplicatedStorage.Shared.Net)
local PaintRules = require(ReplicatedStorage.Shared.Rules.Paints)
local RiderRules = require(ReplicatedStorage.Shared.Rules.Riders)
local RidersConfig = require(ReplicatedStorage.Shared.Config.Riders)
local StudioConfig = require(ReplicatedStorage.Shared.Config.Studio)
local StudioRules = require(ReplicatedStorage.Shared.Rules.Studio)
local UpgradeRules = require(ReplicatedStorage.Shared.Rules.Upgrades)
local Vehicles = require(ReplicatedStorage.Shared.Config.Vehicles)

export type Profile = {
	money: number, -- fractional; rounded only for display
	owned: { [string]: boolean },
	groupClaimed: boolean,
	roadsterPassPaid: boolean,
	tutorial: number, -- Config/Onboarding Steps
	offer: number, -- the first-join tutorial offer's answer (Config/Onboarding Offer)
	bonusPaid: boolean, -- the tutorial's finish bonus was paid (Config/Onboarding FinishBonus)
	quests: { [string]: any }, -- Hourly/Daily goal sets, checked by QuestService
	stats: { [string]: any }, -- leaderboard numbers, checked by LeaderboardService
	receipts: { [string]: boolean }, -- Robux purchase ids already granted
	bought: { [string]: boolean }, -- one-time products already bought
	paint: { [string]: string }, -- vehicle id -> paint id (Config/Paints); missing = Factory
	paints: { [string]: boolean }, -- paid paint colours
	daily: { day: number, streak: number }?, -- last UTC day the login streak was collected, checked by DailyService
	sale: { day: number, id: string? }?, -- this player's car of the day and the UTC day it was picked, by DailyService
	rookieDone: boolean, -- rookie pay (Config/Economy) has ended for good: they could afford the RookieUntil car
	invited: { [string]: boolean }, -- user ids of friends this player was paid for inviting (Config/Social)
	welcomed: boolean, -- got the welcome bonus for joining from an invite
	musicOff: boolean, -- turned the background music off (client/Music)
	rideMode: string, -- who may ride in this player's car (Config/Riders Modes); old saves have none = Default
	starterDealEnds: number, -- os.time the Starter Pack discount ends; 0 = not started (Config/Products)
	playSeconds: number, -- seconds played in all sessions, counted up to the last save (analytics)
	mastery: { [string]: number }, -- vehicle id -> mastery points (Config/Upgrades)
	upgrades: { [string]: { [string]: boolean } }, -- vehicle id -> bought upgrade ("1"-"3") -> switched on
	decal: { [string]: string }, -- vehicle id -> decal id on it; missing = none
	challenges: { [string]: any }, -- daily/weekly challenge progress and unopened chests, checked by ChallengeService
	trialAt: number, -- os.time the last Roadster free trial started; 0 = never (Config/Trial)
	trialConverted: boolean, -- the car or its pass was bought after that trial (logged once, analytics)
	progress: { [string]: number }, -- vehicle id -> highest NextCarProgress milestone logged (analytics)
}

local ROOKIE_PRICE = Vehicles.ById[Economy.RookieUntil].price

local Data = {}

-- no store at all on a fresh-profile Studio test (Config/Studio): every join starts empty and nothing is saved
local store: DataStore? = nil
if StudioRules.usesStore(RunService:IsStudio(), StudioConfig) then
	pcall(function()
		store = DataStoreService:GetDataStore("Profiles_v1")
	end)
end

local profiles: { [Player]: Profile } = {}
local loadFailed: { [Player]: boolean } = {}
local saving: { [Player]: boolean } = {}
local inFlight = 0
local playCounted: { [Player]: number } = {} -- os.clock up to which play time is in profile.playSeconds

-- add the play time since it was last counted
local function countPlay(player: Player, p: Profile)
	local since = playCounted[player]
	if since then
		local t = os.clock()
		p.playSeconds += t - since
		playCounted[player] = t
	end
end

local function default(): Profile
	return {
		money = Economy.StartMoney,
		owned = { [Vehicles.Starter] = true },
		groupClaimed = false,
		roadsterPassPaid = false,
		tutorial = 1,
		offer = Onboarding.Offer.New,
		bonusPaid = false,
		quests = {},
		stats = {},
		receipts = {},
		bought = {},
		paint = {},
		paints = {},
		rookieDone = false,
		invited = {},
		welcomed = false,
		musicOff = false,
		rideMode = RidersConfig.Default,
		starterDealEnds = 0,
		playSeconds = 0,
		mastery = {},
		upgrades = {},
		decal = {},
		challenges = {},
		trialAt = 0,
		trialConverted = false,
		progress = {},
	}
end

local publishListeners: { (Player, Profile) -> () } = {}

-- called after every money or garage change (analytics: progress toward the next car)
function Data.onPublish(listener: (Player, Profile) -> ())
	table.insert(publishListeners, listener)
end

local function publish(player: Player, profile: Profile)
	-- every money or garage change passes here: once rookie pay is over it stays over, even after spending
	if
		not profile.rookieDone
		and Impact.rookieOver(profile.owned, profile.money, false, Vehicles.ById, ROOKIE_PRICE)
	then
		profile.rookieDone = true
	end
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
		local m = Instance.new("IntValue")
		m.Name = "Money"
		m.Parent = stats
	end
	((stats :: Instance):FindFirstChild("Money") :: IntValue).Value = math.floor(profile.money)
	player:SetAttribute("Money", profile.money)
	local owned = {}
	for id in profile.owned do
		table.insert(owned, id)
	end
	player:SetAttribute("Owned", table.concat(owned, ","))
	player:SetAttribute("GroupClaimed", profile.groupClaimed)
	player:SetAttribute("MusicOff", profile.musicOff)
	player:SetAttribute("RideMode", profile.rideMode)
	player:SetAttribute("StarterDealEnds", profile.starterDealEnds)
	player:SetAttribute("Tutorial", profile.tutorial)
	local bought = {}
	for key, yes in profile.bought do
		if yes then
			table.insert(bought, key)
		end
	end
	player:SetAttribute("Bought", table.concat(bought, ","))
	player:SetAttribute("Paint", PaintRules.encode(profile.paint))
	local paints = {}
	for id in profile.paints do
		table.insert(paints, id)
	end
	table.sort(paints)
	player:SetAttribute("Paints", table.concat(paints, ","))
	player:SetAttribute("Mastery", HttpService:JSONEncode(profile.mastery))
	player:SetAttribute("Upgrades", HttpService:JSONEncode(profile.upgrades))
	player:SetAttribute("Decals", HttpService:JSONEncode(profile.decal))
	player:SetAttribute("TrialAt", profile.trialAt)
	for _, listener in publishListeners do
		task.spawn(listener, player, profile)
	end
end

function Data.get(player: Player): Profile?
	return profiles[player]
end

-- seconds played in all sessions, this one included
function Data.playSeconds(player: Player): number
	local p = profiles[player]
	if not p then
		return 0
	end
	countPlay(player, p)
	return p.playSeconds
end

function Data.changed(player: Player)
	local p = profiles[player]
	if p then
		publish(player, p)
	end
end

local earnListeners: { (Player, number) -> () } = {}

-- called whenever money is earned by playing (not goal rewards or purchases)
function Data.onEarn(listener: (Player, number) -> ())
	table.insert(earnListeners, listener)
end

function Data.addMoney(player: Player, amount: number)
	local p = profiles[player]
	if p and amount == amount then
		p.money = math.max(0, p.money + amount)
		publish(player, p)
		if amount > 0 then
			for _, listener in earnListeners do
				task.spawn(listener, player, amount)
			end
		end
	end
end

-- name why money just came in (Config/Earnings Labels key; Net Earned), next to the payment, with what was
-- paid. toasted: a toast already says what it was for and how much; the cash counter then names it only when
-- that toast can't show yet (a sheet or pop-up covers the screen), so nothing is said twice at once.
function Data.earned(player: Player, source: string, amount: number, toasted: boolean)
	if amount >= 1 and amount == amount then
		Net.remote("Earned"):FireClient(player, source, math.floor(amount + 0.5), toasted)
	end
end

-- Session lock: a saved profile carries { job, at } for the server using it. Another server waits for it
-- (or for it to go stale) before loading, so two servers never write over each other's progress.
local LOCK_STALE = 150 -- seconds without a save before a lock counts as abandoned (autosave refreshes it)

local function withLock(p: Profile, release: boolean): string
	local copy = table.clone(p) :: any
	copy.lock = if release then nil else { job = game.JobId, at = os.time() }
	return HttpService:JSONEncode(copy)
end

local function save(player: Player, release: boolean?): boolean
	local p = profiles[player]
	if not (store and p) or loadFailed[player] or saving[player] then
		return false
	end
	saving[player] = true
	inFlight += 1
	countPlay(player, p)
	local blob = withLock(p, release == true)
	local ok, err = pcall(function()
		(store :: DataStore):SetAsync("u" .. player.UserId, blob)
	end)
	if not ok then
		warn("save failed for", player.UserId, err)
	end
	inFlight -= 1
	saving[player] = nil
	return ok
end

-- save once any save already in flight for this player is done (a leave mid-autosave still saves and
-- lets go of the lock). Counted in inFlight while waiting, so shutdown waits for it too.
local function saveWhenFree(player: Player, release: boolean?): boolean
	inFlight += 1
	while saving[player] do
		task.wait(0.1)
	end
	inFlight -= 1
	return save(player, release) -- no yield since the loop, so nothing else can have started a save
end

-- save right away (after a Robux purchase); true when the profile is safely stored, or when this
-- server has no DataStore at all (Studio, unpublished), where everything is session-only anyway
function Data.saveNow(player: Player): boolean
	if not store or not profiles[player] then
		return store == nil and profiles[player] ~= nil
	end
	if loadFailed[player] then
		return false
	end
	return saveWhenFree(player)
end

local function load(player: Player)
	local profile = default()
	if store then
		-- take the session lock; wait for another server to let go (up to ~20 s), then take it anyway
		local ok, decoded = false, nil
		for attempt = 1, 5 do
			local locked = false
			local loaded: any = nil
			ok = pcall(function()
				(store :: DataStore):UpdateAsync("u" .. player.UserId, function(old)
					local data = if typeof(old) == "string"
						then HttpService:JSONDecode(old)
						else nil
					if typeof(data) ~= "table" then
						data = {}
					end
					local lock = data.lock
					local fresh = typeof(lock) == "table"
						and lock.job ~= game.JobId
						and os.time() - (tonumber(lock.at) or 0) < LOCK_STALE
					if fresh and attempt < 5 then
						locked = true
						return nil -- leave it alone and try again shortly
					end
					data.lock = { job = game.JobId, at = os.time() }
					loaded = data
					return HttpService:JSONEncode(data)
				end)
			end)
			if not ok or not locked then
				decoded = loaded
				break
			end
			task.wait(5)
			if not player.Parent then
				return
			end
		end
		if not ok then
			loadFailed[player] = true
			warn("load failed, session-only data for", player.UserId)
		else
			if typeof(decoded) == "table" and decoded.money ~= nil then
				profile.money = tonumber(decoded.money) or profile.money
				profile.groupClaimed = decoded.groupClaimed == true
				profile.roadsterPassPaid = decoded.roadsterPassPaid == true
				profile.rookieDone = decoded.rookieDone == true
				profile.welcomed = decoded.welcomed == true
				profile.musicOff = decoded.musicOff == true
				profile.rideMode = RiderRules.mode(decoded.rideMode, RidersConfig)
				profile.starterDealEnds = tonumber(decoded.starterDealEnds) or 0
				profile.playSeconds = math.max(0, tonumber(decoded.playSeconds) or 0)
				profile.trialAt = math.max(0, tonumber(decoded.trialAt) or 0)
				profile.trialConverted = decoded.trialConverted == true
				if typeof(decoded.progress) == "table" then
					for id, pct in decoded.progress do
						if Vehicles.ById[id] and tonumber(pct) then
							profile.progress[id] = tonumber(pct) :: number
						end
					end
				end
				if typeof(decoded.invited) == "table" then
					for id, yes in decoded.invited do
						if yes == true and tonumber(id) then
							profile.invited[tostring(id)] = true
						end
					end
				end
				-- saves from before the tutorial skip it, and so do saves past its old end
				profile.tutorial =
					OnboardingRules.migrate(tonumber(decoded.tutorial) or 99, Onboarding)
				profile.offer =
					OnboardingRules.migrateOffer(decoded.offer, profile.tutorial, Onboarding)
				profile.bonusPaid = decoded.bonusPaid == true
				if typeof(decoded.quests) == "table" then
					profile.quests = decoded.quests
				end
				if typeof(decoded.challenges) == "table" then
					profile.challenges = decoded.challenges
				end
				if typeof(decoded.stats) == "table" then
					profile.stats = decoded.stats
				end
				if typeof(decoded.receipts) == "table" then
					profile.receipts = decoded.receipts
				end
				if typeof(decoded.bought) == "table" then
					profile.bought = decoded.bought
				end
				profile.paint, profile.paints = PaintRules.clean(decoded.paint, decoded.paints)
				profile.mastery, profile.upgrades, profile.decal =
					UpgradeRules.clean(decoded.mastery, decoded.upgrades, decoded.decal)
				local daily = decoded.daily
				if typeof(daily) == "table" and tonumber(daily.day) and tonumber(daily.streak) then
					profile.daily = {
						day = tonumber(daily.day) :: number,
						streak = tonumber(daily.streak) :: number,
					}
				end
				local sale = decoded.sale
				if typeof(sale) == "table" and tonumber(sale.day) then
					profile.sale = {
						day = tonumber(sale.day) :: number,
						id = if typeof(sale.id) == "string" then sale.id else nil,
					}
				end
				if typeof(decoded.owned) == "table" then
					for id, yes in decoded.owned do
						if yes == true and Vehicles.ById[id] then
							profile.owned[id] = true
						end
					end
				end
			end
		end
	else
		loadFailed[player] = true -- no DataStore access (unpublished place): session only
	end
	if player.Parent then
		profiles[player] = profile
		playCounted[player] = os.clock()
		publish(player, profile)
		player:SetAttribute("DataReady", true)
	end
end

function Data.start()
	Players.PlayerAdded:Connect(load)
	for _, p in Players:GetPlayers() do
		task.spawn(load, p)
	end
	Players.PlayerRemoving:Connect(function(player)
		saveWhenFree(player, true)
		profiles[player] = nil
		loadFailed[player] = nil
		playCounted[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Economy.AutosaveSeconds)
			for player in profiles do
				task.spawn(save, player)
			end
		end
	end)
	game:BindToClose(function()
		-- PlayerRemoving may already have taken the profiles; wait for every save in flight
		for player in profiles do
			task.spawn(saveWhenFree, player, true)
		end
		local deadline = os.clock() + 25
		task.wait(0.1)
		while inFlight > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return Data
