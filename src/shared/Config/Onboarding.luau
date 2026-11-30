--!strict
-- First session: steps, goals, rewards and hint timings.

-- player attribute "Tutorial". Numbers never change meaning; retired ones are in Retired below.
local Steps = table.freeze({
	Spawn = 1,
	Hits = 2,
	Smash = 5,
	Goal = 6,
	Buy = 7,
	Event = 8,
	Garage = 10, -- the garage tour (added 2026-11-24): car page, upgrades, paint, decals, the next car
	Done = 99,
})

-- the first-join offer, saved per player as profile.offer (player attribute "TutorialOffer" while it waits for
-- an answer, "TutorialTab" while the menu strip's TUTORIAL tab shows)
local Offer = table.freeze({
	New = 0, -- never asked
	Accepted = 1, -- said yes (or was already part way through the tutorial before the offer existed)
	DeclinedOnce = 2, -- said no once: asked once more on a later join, and the TUTORIAL tab shows
	DeclinedTwice = 3, -- said no twice: only the TUTORIAL tab
	Old = 4, -- finished the tutorial before the offer existed: never asked, no tab
})

return table.freeze({
	Steps = Steps,
	Offer = Offer,
	-- since 2026-11-28 the event is the last step: the garage tour and the buy come first, so a new player has
	-- seen the garage and spent the bonus before being asked to wait for an event (before that the event came
	-- ahead of the tour: 2026-11-24, 2026-11-25). The tour still must not follow the smash step directly (it
	-- lost 65% of players there)
	Order = table.freeze({
		Steps.Spawn,
		Steps.Hits,
		Steps.Smash,
		Steps.Goal,
		Steps.Garage,
		Steps.Buy,
		Steps.Event,
	}),
	BonusAt = Steps.Garage, -- the finish bonus is paid as a player who said yes reaches this step
	-- saved steps no longer in Order, and where they go: 3 meant "save for the next car", 4 was "take a ramp"
	-- (removed 2026-11-20: a quarter of new players quit there)
	Retired = table.freeze({
		[3] = Steps.Done,
		[4] = Steps.Smash,
	}),
	-- the card's "TUTORIAL 1/5" tag and the "STEP 1 OF 5" banner count from this step; steps before it (the
	-- spawn, done for you) share number 1
	CountFrom = Steps.Hits,
	-- the banner's line under "STEP n OF m" when a step starts (no entry: no banner)
	StepTitles = table.freeze({
		[Steps.Hits] = "HIT PEOPLE WITH YOUR CAR",
		[Steps.Smash] = "SMASH A BUILDING",
		[Steps.Garage] = "TUNE YOUR CAR",
		[Steps.Goal] = "FINISH YOUR FIRST GOAL",
		[Steps.Buy] = "SPEND YOUR BONUS",
		[Steps.Event] = "JOIN AN EVENT",
	}),
	-- first step: the server puts a new player in the starter car on its own (ad players decide in seconds)
	AutoSpawnDelay = 1, -- seconds after the character and data are ready, so the character has landed
	AutoSpawnTries = 5, -- a spawn can fail (character not ready, blocked spot): tries this many times
	AutoSpawnRetry = 2, -- seconds between tries
	-- seconds after the data loads: still not in a car in a started tutorial's first step, the client opens the
	-- garage (Rules/Onboarding.garageFallback)...
	GarageFallback = 12,
	-- ...and keeps looking this long after that (the offer may still be up, then answered yes), opening it once
	GarageFallbackFor = 90,
	HitsGoal = 3,
	HitsReward = 125,
	SmashGoal = 5, -- building pieces
	-- the first goal: a few more hits, then a big CLAIM pop-up that claims itself if left alone
	GoalHits = 4,
	ClaimAutoAfter = 6, -- seconds the CLAIM pop-up waits for a press
	ClaimDelay = 0.6, -- seconds between the last hit and the pop-up, so the hit lands first
	-- paid when the step is done (or was done before you got to it), not when it's skipped
	Rewards = table.freeze({
		[Steps.Smash] = 75,
		[Steps.Goal] = 100,
		[Steps.Event] = 150,
	}),
	Cheers = table.freeze({
		[Steps.Smash] = "BUILDING SMASHED!",
		[Steps.Goal] = "FIRST GOAL CLAIMED!",
		[Steps.Event] = "YOU JOINED AN EVENT!",
	}),
	-- paid once, the first time the tutorial reaches BonusAt (the garage tour) or later after a yes: enough with the
	-- step rewards for the first real car (the Sedan, Config/Economy RookieUntil)
	FinishBonus = 1250,
	OfferDelay = 1, -- seconds after the data is ready before the offer shows, so the screen has settled
	-- the garage tour's pages, in order (client/Guide; analytics TutorialTour field 01)
	-- the garage tour: press GARAGE (Open), your car's page (Car), the car to buy next (NextCar); two pages since
	-- 2026-11-25 (the Upgrades, Paint and Decals pages are gone)
	TourPages = table.freeze({ "Open", "Car", "NextCar", "Done" }),
	SpawnCrowd = 12, -- NPCs that always hang around the spawn plaza
	-- a calm first screen: the HUD's right column fills in as a new player gets going (Rules/Onboarding.shows).
	-- Pinned goals come with the first money (the first hit pays), the next-car panel at NextCarMoney, the gift
	-- key GiftSeconds after joining; the event sign waits for the tutorial's event step (its last)
	FirstScreenCheck = 0.5, -- seconds between looks at whether a held-back piece may show
	FirstScreen = table.freeze({
		GoalsMoney = 1,
		NextCarMoney = 100,
		GiftSeconds = 120,
	}),
	-- the HIT arrow's target (client/Guide): the nearest person within HitRange studs that a ray from HitEyeHeight
	-- over the car reaches (the nearest HitLookMost are tried), looked for every HitLookEvery seconds
	HitRange = 150,
	HitEyeHeight = 3,
	HitLookMost = 8,
	HitLookEvery = 0.3,
	-- nobody in sight for After seconds at the HIT step (or the first goal's hits): the client asks for a crowd
	-- and Count people gather on the pavements Ahead studs in front of the car, within Radius, standing about
	-- for Stay seconds (put away Keep seconds later). At most one every Gap seconds (server/Onboarding).
	HitCrowd = table.freeze({
		After = 3,
		Count = 6,
		Ahead = 70,
		Radius = 35,
		Stay = 25,
		Keep = 20,
		Gap = 20,
	}),
	DoneHold = 2, -- seconds a step's done moment (check mark, STEP n DONE!) holds the card before the next step
	CompleteHold = 4, -- ...and the TUTORIAL COMPLETE moment at the end
	HintAfter = 20, -- seconds stuck on a step before the hint pulses
	SkipAfter = 10, -- seconds on a step before its SKIP button shows
	-- the event step waits for the next event (its card counts down the event's own clock). Only if none has
	-- come after this long (events switched off, a stuck schedule) does the step end itself
	EventWait = 600,
	-- markers: GUI pixels kept clear for the off-screen pointer (menu strip on top, speedometer below)
	EdgeMargins = table.freeze({ left = 70, top = 150, right = 70, bottom = 130 }),
	EdgeBox = 120, -- layout px: the edge pointer's size, kept off the controls card and speedometer (Rules/Clear)
	ClearGap = 10, -- layout px between it and them
	TabArrowDrop = 96, -- layout px the job card steps down while the arrow points at a menu tab above it
	BeaconHeight = 500, -- studs: the light column over a building
	BeaconWidth = 14,
	BeaconNear = 70, -- studs: closer than this the column thins out
	SmashMinHeight = 10, -- studs: shorter models in the Buildings folder are not smash targets
})
