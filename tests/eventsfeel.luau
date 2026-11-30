--!strict
-- Events findable and near players (Rules/Events near, joinOrder, starterDue, addLine; Config/Events), called
-- from tests/run.

local Config = require("../src/shared/Config/Events")
local Earnings = require("../src/shared/Config/Earnings")
local Net = require("../src/shared/Net")
local Onboarding = require("../src/shared/Config/Onboarding")
local Rules = require("../src/shared/Rules/Events")
local OnboardingRules = require("../src/shared/Rules/Onboarding")
local PopupRules = require("../src/shared/Rules/Popups")
local TrialConfig = require("../src/shared/Config/Trial")
local TrialRules = require("../src/shared/Rules/Trial")

return function(check: (string, boolean) -> ())
	-- every event says where it happens and has a word for the finder's plate
	do
		local ok = true
		for _, e in Config.List do
			local where = e.where
			ok = ok
				and (where == "giant" or where == "prop" or where == "crowd" or where == "ramp" or where == "town")
				and type(e.mark) == "string"
				and #e.mark > 0
				and #e.mark <= 8
				and (where ~= "crowd" or (e.crowd or 0) > 0)
		end
		check("events: each has a spot kind, a plate word and (crowds) a crowd size", ok)
	end
	check(
		"events: the island's distances (cash drop and truck start within 600 studs)",
		Config.CashDrop.From[2] <= 600
			and Config.StartFrom[2] <= 600
			and Config.Spot.GiantFrom[2] <= 600
	)
	check(
		"events: JOIN lands a fair way off and hides once you're there",
		Config.Join.Min >= 100
			and Config.Join.Max > Config.Join.Min
			and Config.Join.HideWithin >= Config.Join.Max
	)
	check(
		"events: new remotes named in Net",
		Net.Messages.JoinEvent ~= nil
			and Net.Messages.EventResult ~= nil
			and Net.Messages.Earned ~= nil
			and Net.Messages.TutorialCrowd ~= nil
	)
	do
		local ok = true
		for _, key in Config.Starter.Keys do
			local found = false
			for _, e in Config.List do
				found = found or (e.key == key and e.contest == nil)
			end
			ok = ok and found
		end
		check("events: a new player's first events are real, easy (no contest) ones", ok)
	end
	check(
		"events: the first event comes in a new player's first 3-5 minutes",
		Config.Starter.After >= 120
			and Config.Starter.Before <= 300
			and Config.Starter.After < Config.Starter.Before
	)

	-- near: inside the band when it can be, else the one nearest the band
	local pts = { { x = 50, z = 0 }, { x = 300, z = 0 }, { x = 0, z = 900 } }
	check("events: near picks inside the band", Rules.near(pts, 0, 0, 200, 400, 0.5) == 2)
	check(
		"events: near falls back to the nearest the band",
		Rules.near(pts, 0, 0, 1000, 1100, 0.5) == 3
	)
	check("events: near of nothing", Rules.near({}, 0, 0, 1, 2, 0.5) == nil)

	-- JOIN: the band first (middle first), then further out, closer than Min only last
	local order = Rules.joinOrder({
		{ x = 20, z = 0 },
		{ x = 400, z = 0 },
		{ x = 200, z = 0 },
		{ x = 150, z = 0 },
	}, 0, 0, 140, 260)
	check(
		"events: JOIN order (band by middle, then outer, inner last)",
		order[1] == 3 and order[2] == 4 and order[3] == 2 and order[4] == 1
	)

	local S = Config.Starter
	check("events: starter due in the window", Rules.starterDue(200, S.After + 1, false, S))
	check("events: starter not twice", not Rules.starterDue(200, S.After + 1, true, S))
	check("events: starter not too early", not Rules.starterDue(10, S.After - 1, false, S))
	check(
		"events: starter not for an old player",
		not Rules.starterDue(S.NewSeconds + 500, S.After + 1, false, S)
	)

	local lines: { Rules.Line } = {}
	Rules.addLine(lines, "TRUCK HITS", 450)
	Rules.addLine(lines, "JACKPOT", 4000)
	Rules.addLine(lines, "TRUCK HITS", 450)
	check(
		"events: payout lines add up by label",
		#lines == 2
			and lines[1].amount == 900
			and lines[1].count == 2
			and Rules.total(lines) == 4900
	)

	-- every reason money is named for has a label
	for _, key in
		{
			"Gift",
			"Streak",
			"Goal",
			"Challenge",
			"ServerGoal",
			"Tutorial",
			"Event",
			"CashDrop",
			"Truck",
			"Giant",
		}
	do
		check("earnings: a label for " .. key, type(Earnings.Labels[key]) == "string")
	end
	check(
		"tutorial: the HIT crowd is small and ahead",
		Onboarding.HitCrowd.Count <= 10 and Onboarding.HitCrowd.Ahead > 0
	)

	-- goals and events: held back only in a started tutorial, never for someone who hasn't answered the offer
	local S2 = Onboarding.Steps
	check(
		"tutorial: an unanswered offer shows goals and events",
		OnboardingRules.guidedPast(S2.Hits, S2.Event, "First", Onboarding)
			and OnboardingRules.guidedPast(S2.Hits, S2.Goal, "First", Onboarding)
	)
	check(
		"tutorial: a started tutorial holds them until their step",
		not OnboardingRules.guidedPast(S2.Hits, S2.Event, nil, Onboarding)
			and OnboardingRules.guidedPast(S2.Event, S2.Event, nil, Onboarding)
			and OnboardingRules.guidedPast(S2.Done, S2.Goal, nil, Onboarding)
	)

	-- a player who never answers the offer (it waits as "First", the steps stuck early) gets everything that
	-- waits for the tutorial: the event sign, goals, the streak card, the starter pack, the challenge nudge,
	-- pinned goals, the SURE? confirm (all through Rules/Onboarding.tutorialOver) and the Roadster trial
	do
		local step, offer = S2.Hits, "First"
		local over = OnboardingRules.tutorialOver(step, offer, Onboarding)
		check("never answered: the tutorial counts as over", over)
		check(
			"never answered: event sign and goals show",
			OnboardingRules.guidedPast(step, S2.Event, offer, Onboarding)
				and OnboardingRules.guidedPast(step, S2.Goal, offer, Onboarding)
		)
		check("never answered: the streak card is wanted", PopupRules.streakWanted(true, over))
		check("never answered: the Roadster trial can start", TrialRules.problem({
			tutorialDone = over,
			ownsCar = false,
			lastAt = 0,
			now = 1000,
			active = false,
		}, TrialConfig) == nil)
		check(
			"a started tutorial still holds them back (and the moment at join before the offer arrives)",
			not OnboardingRules.tutorialOver(S2.Hits, nil, Onboarding)
				and not OnboardingRules.tutorialOver(S2.Spawn, nil, Onboarding)
		)
		check("done or declined: over", OnboardingRules.tutorialOver(S2.Done, nil, Onboarding))
		-- the garage opens by itself only for a started tutorial's first step, on foot, nothing on screen
		check(
			"garage fallback: a started tutorial on foot",
			OnboardingRules.garageFallback(S2.Spawn, nil, false, false, Onboarding)
		)
		check(
			"garage fallback: never over the offer, for a never-answered player, in a car or later",
			not OnboardingRules.garageFallback(S2.Spawn, "First", false, false, Onboarding)
				and not OnboardingRules.garageFallback(S2.Spawn, nil, false, true, Onboarding)
				and not OnboardingRules.garageFallback(S2.Spawn, nil, true, false, Onboarding)
				and not OnboardingRules.garageFallback(S2.Hits, nil, false, false, Onboarding)
		)
		check(
			"before the data loads (no step yet): not over",
			not OnboardingRules.tutorialOver(nil, "First", Onboarding)
		)
	end
end
