--!strict
-- Server events: one every 1-5 minutes, announced ahead, running for a short while. The longer the wait, the
-- bigger the event (Tiers; Rules/Events picks the next one and its wait).
-- A contest event keeps a score per player while it runs (Rules/Contest) and pays the top 3 and everyone
-- who took part when it ends. stat: "Breaks" (building pieces), "Launch" (studs, best one), "Hits" or "Stunt" (one jump's
-- pay, best one), "Damage" (the Boss Truck). pay: "places" (the default: ContestPrizes) or "share" (a pot split
-- by score, Rules/Contest.shares).

export type Contest = {
	stat: "Breaks" | "Launch" | "Hits" | "Stunt" | "Damage",
	mode: "add" | "max",
	unit: string,
	pay: ("places" | "share")?,
}
export type Event = {
	key: string,
	title: string,
	text: string,
	color: string,
	tier: number, -- index into Tiers
	duration: number?, -- seconds; else its tier's
	contest: Contest?,
	-- where it happens, for the finder's beacon and arrow and the JOIN button (server/EventService.spot):
	-- "giant" (the giant), "prop" (the truck or the crate), "crowd" (a crowd gathered near players, `crowd`
	-- people), "ramp" (the jump ramp nearest a player), "town" (a downtown crossing near a player)
	where: "giant" | "prop" | "crowd" | "ramp" | "town",
	crowd: number?,
	mark: string, -- the finder plate's word
}
export type Tier = {
	key: string,
	name: string, -- on the NEXT EVENT sign
	color: string, -- Style.colors
	weight: number, -- how often this tier comes next
	gap: { number }, -- seconds from one event's end to the next one's start (warning included), min and max
	duration: number,
}

return table.freeze({
	-- quick small events after short gaps, contests in the middle, the big ones after the longest waits. Retuned
	-- 2026-11-30 (user): the big ones (Money Truck, Boss Truck, Giant) come more often; quick events and
	-- contests are shorter, as are their gaps
	Tiers = table.freeze({
		table.freeze({
			key = "Quick",
			name = "QUICK",
			color = "green",
			weight = 30,
			gap = table.freeze({ 45, 90 }),
			duration = 45,
		}),
		table.freeze({
			key = "Contest",
			name = "CONTEST",
			color = "blue",
			weight = 30,
			gap = table.freeze({ 90, 150 }),
			duration = 60,
		}),
		table.freeze({
			key = "Big",
			name = "BIG EVENT",
			color = "gold",
			weight = 40,
			gap = table.freeze({ 150, 240 }),
			duration = 150,
		}),
	}) :: { Tier },
	TitleSeconds = 3.6, -- the big title is up this long (fade included); queued cards like the daily streak wait for it
	-- a new server's first event starts this long after the server boots (not after a player joins; its tier
	-- follows). A player who reaches the tutorial's event step brings the next one forward (EventService.hurry)
	FirstAfter = 180,
	WarnSeconds = 20, -- the banner counts down before it starts (part of the gap)
	-- an event won early (the crate claimed, the truck cracked, the boss beaten) ends this many seconds later
	EndLinger = 6,
	-- a hitter's car weight (kg) when its vehicle isn't in Config/Vehicles (Money Truck knocks, Boss Truck damage)
	HitterWeight = 1500,
	-- every new event payout (Money Truck, Cash Drop, Boss Truck) is its number below times this, then the
	-- player's money passes (Passes.moneyMultiplier). One number to retune them against hit pay.
	PayScale = 0.5,
	List = table.freeze({
		table.freeze({
			key = "LowGravity",
			title = "LOW GRAVITY",
			text = "Everything floats. Launches go to the moon.",
			color = "purple",
			tier = 1,
			where = "crowd",
			crowd = 14,
			mark = "FLOAT",
		}),
		table.freeze({
			key = "WreckingSpree",
			title = "WRECKING SPREE",
			text = "Smash the most building pieces. Top 3 win big!",
			color = "orange",
			tier = 2,
			where = "town",
			mark = "SPREE",
			contest = table.freeze({ stat = "Breaks", mode = "add", unit = "pieces" }),
		}),
		table.freeze({
			key = "GoldenRush",
			title = "GOLDEN RUSH",
			text = "Golden people are worth 10x. Find them!",
			color = "gold",
			tier = 1,
			where = "crowd",
			crowd = 14,
			mark = "GOLD",
		}),
		table.freeze({
			key = "FlingFest",
			title = "FLING FEST",
			text = "Launch someone the farthest. Top 3 win big!",
			color = "blue",
			tier = 2,
			where = "crowd",
			crowd = 16,
			mark = "FLING",
			contest = table.freeze({ stat = "Launch", mode = "max", unit = "studs" }),
		}),
		table.freeze({
			key = "Giant",
			title = "GIANT IN TOWN",
			text = "A giant walks downtown. Hit it 5 times to topple it!",
			color = "red",
			tier = 3,
			where = "giant",
			mark = "GIANT",
		}),
		table.freeze({
			key = "Rampage",
			title = "RAMPAGE",
			text = "Run over the most people. Top 3 win big!",
			color = "pink",
			tier = 2,
			where = "crowd",
			crowd = 16,
			mark = "RAMPAGE",
			contest = table.freeze({ stat = "Hits", mode = "add", unit = "hits" }),
		}),
		table.freeze({
			key = "Stampede",
			title = "STAMPEDE",
			text = "Crowds flood the streets and every hit pays double.",
			color = "green",
			tier = 1,
			where = "crowd",
			crowd = 12,
			mark = "CROWD",
		}),
		table.freeze({
			key = "AirShow",
			title = "AIR SHOW",
			text = "Land the best jump. Top 3 win big!",
			color = "red",
			tier = 2,
			where = "ramp",
			mark = "RAMP",
			contest = table.freeze({ stat = "Stunt", mode = "max", unit = "points" }),
		}),
		table.freeze({
			key = "CashDrop",
			title = "CASH DROP",
			text = "A crate of cash is falling. First car to touch it wins!",
			color = "green",
			tier = 1,
			where = "prop",
			mark = "CASH",
		}),
		table.freeze({
			key = "MoneyTruck",
			title = "MONEY TRUCK",
			text = "Ram the armoured truck for cash. Crack it open for the jackpot!",
			color = "gold",
			tier = 3,
			where = "prop",
			mark = "TRUCK",
		}),
		table.freeze({
			key = "BossTruck",
			title = "BOSS TRUCK",
			text = "A monster truck runs wild. Wreck it together and split the pot!",
			color = "red",
			tier = 3,
			where = "prop",
			mark = "BOSS",
			contest = table.freeze({
				stat = "Damage",
				mode = "add",
				unit = "points",
				pay = "share",
			}),
		}),
	}),
	LowGravityScale = 0.35,
	GoldenCount = 8,
	GoldenMultiplier = 10,
	GoldenRespawnChance = 0.25,
	GiantScale = 5,
	GiantHits = 5,
	GiantHitPay = 750,
	GiantToppleBonus = 2500,
	-- the giant is stood on the real (colliding) ground under its spawn spot: a ray from Up studs over the
	-- spot (clear of kerbs, under lamps and trees) to Down studs below it; the feet start GiantSpawnLift over it
	GiantGroundProbe = table.freeze({ Up = 6, Down = 60 }),
	GiantSpawnLift = 0.5,
	GiantWalkSpeed = 24, -- studs/s; its walk animation slows to match its size (Rules/Crowd.walkAnimSpeed)
	-- finding the giant from anywhere (client/GiantFinder): a light column over it and a pointer on the
	-- screen edge with the distance. Colour: Config/Crowd Tags.Giant.
	GiantFinder = table.freeze({
		BeamHeight = 900, -- studs above the giant's head
		BeamGap = 12, -- studs of clear air between the top of its head and the column's foot
		BeamWidth = 10, -- studs
		BeamMinPixels = 6, -- added on screen, so it stays a few pixels wide from across the map
		BeamTransparency = 0.15,
		BeamCore = 0.35, -- the white middle stripe, as a share of the width
		HideWithin = 90, -- studs: closer than this the pointer hides and the name tag takes over
		EdgeMargin = 70, -- layout px kept clear at the screen edge
		AboveHead = 40, -- layout px: the on-screen marker sits this far above the giant's head
		PlateWidth = 120, -- layout px
		PlateHeight = 66,
		Pointer = 22, -- layout px: the room the pointer takes past the plate's edge
		PointerImage = 36, -- layout px: the pointer image's box (the wedge fills about two thirds of it)
		ClearGap = 10, -- layout px kept between the plate and the controls card or speedometer (Rules/Clear)
		ScanSeconds = 0.5, -- how often to look for the giant in the crowd
		Unit = "m", -- distance label: one stud is one of these
	}),
	-- Studio only: set this workspace attribute to an event key (e.g. "Giant") to start that event now
	StudioStartAttribute = "StartEvent",
	StampedeExtraNpcs = 25,
	StampedeMultiplier = 2,
	-- contests: places 1, 2, 3, then everyone else who scored at least once
	ContestPrizes = table.freeze({ 2500, 1500, 1000 }),
	ContestTakePart = 250,
	ContestFullField = 4, -- with fewer taking part, the top-3 prizes shrink in step (Rules/Contest.prizes)
	ContestShown = 3, -- standings sent to each player (the banner shows the leader and you)
	ContestSendSeconds = 1, -- standings to each player this often while one runs
	ContestMinLaunch = 10, -- studs: shorter flings don't count for Fling Fest

	-- the event vehicles (server/EventProps, client/EventProps) drive the road network (Rules/Route): in the lane
	-- right of the centre line, corners rounded this much. Speeds in studs/s, sizes in studs.
	RouteLane = 11,
	RouteCorner = 32,
	RouteStraight = 3, -- straight on at a crossing is this many times likelier than each turn
	RouteAhead = 4, -- crossings kept planned ahead of the vehicle
	RouteGrowMax = 64, -- crossings added to a route at most in one go (a dead end stops it sooner)
	-- it starts on a crossing this far from a player picked at random, so everyone has a way to go
	StartFrom = table.freeze({ 200, 550 }),
	CrashSpeed = 9, -- m/s: a hit counts at this closing speed, with the hitter driving into it at least this fast
	CrashReach = 10, -- studs of slack on the server's check, past both vehicles' sizes
	HitGap = 1, -- seconds between counted hits from one player
	Bounce = 0.45, -- the hitter's car bounces back with this share of its speed
	BounceUp = 18, -- studs/s up
	-- the health bar over an event vehicle, as wide as its name needs (layout px; studs over its roof)
	HpBar = table.freeze({ Pad = 16, MinWidth = 90, Height = 14, Above = 6, Text = 15, Count = 11 }),

	-- both trucks (server/EventProps): steered on the server, sent to every screen Tick seconds apart and drawn
	-- Delay seconds behind (client/EventProps). Off the road (chasing, knocked, heading back) they turn at most
	-- TurnRate rad/s and speed up or slow at Accel studs/s each second; heading back to the road at BackSpeed.
	-- Anything within SmashReach studs of the truck's box while it moves at SmashSpeed or more is smashed:
	-- props, traffic, people (thrown at NpcThrow times its speed, NpcUp up) and, off the road, walls.
	Truck = table.freeze({
		Tick = 0.1,
		Delay = 0.2,
		TurnRate = 1.6,
		Accel = 40,
		BackSpeed = 40,
		SkidDecel = 70, -- studs/s each second it slows after a knock lands
		SmashSpeed = 6,
		SmashReach = 2,
		NpcThrow = 1.4,
		NpcUp = 50,
		-- a player run over: thrown at least Push studs/s along its way (Carry times its speed if more) and Up,
		-- for Seconds without control; not within AfterHit seconds of hitting it, nor more than once every Gap
		RunOver = table.freeze({
			Push = 90,
			Up = 60,
			Carry = 1.5,
			Seconds = 1.6,
			AfterHit = 1.5,
			Gap = 2,
		}),
	}),

	-- Money Truck (tier 3): an armoured van about a lane wide drives a route; every hit pays, the last cracks it
	MoneyTruck = table.freeze({
		-- the armoured bank van (ReplicatedStorage.VehicleModels; tools/blender/export_bank_van.py), its armour
		-- (Paint) and gold band and vault doors (Trim) coloured here
		Vehicle = "BankVan",
		Scale = 1.6, -- times Game.VehicleScale: about as wide as a lane
		Paint = table.freeze({ 52, 78, 60 }), -- armour green
		Trim = table.freeze({ 255, 196, 40 }), -- gold
		Speed = 40,
		Hits = 6, -- to crack it with one player in the server...
		HitsPerPlayer = 2, -- ...plus this many for each other player...
		HitsMax = 16, -- ...up to this
		HitPay = 900, -- to the hitter, each hit but the last
		Jackpot = 8000, -- to whoever cracks it
		-- every hit but the last knocks it flying like a hit car (Rules/Events.knockSpeed, Config/PlayerHits caps):
		-- Weight kg against the hitter's (that ratio clamped RatioMin-RatioMax, as a car hitting a car), Lift up per
		-- 1 along the ground, never faster than MaxSpeed studs/s. Each screen throws its copy as a real body
		-- spinning about Flips turns in the air; it skids to a stop (Truck.SkidDecel) and drives back to the road,
		-- smashing what's in its way. No hits count until it's stopped.
		Knock = table.freeze({
			Weight = 1500,
			RatioMin = 0.25,
			RatioMax = 4,
			Scale = 1.5,
			MaxSpeed = 160,
			Lift = 1.2,
			Flips = 1,
		}),
		Mark = "TRUCK", -- the screen-edge pointer's word
	}),
	-- Cash Drop (tier 1): a crate parachutes onto a street; the first car to touch it after it lands wins
	CashDrop = table.freeze({
		Value = 2500,
		FallSeconds = 12,
		FallHeight = 320, -- studs above the street it starts at
		Radius = 16, -- studs from the crate's middle to a player to claim it
		From = table.freeze({ 180, 450 }), -- studs from a player picked at random (sized for the 2600-radius island)
		CrateSize = 10, -- studs: the airdrop crate (ServerStorage.EventModels.Airdrop, tools/blender/export_airdrop.py)
		RingSize = 46, -- the landing ring on the street
		Mark = "CASH",
	}),
	-- Boss Truck (tier 3): a huge monster truck roams the roads and runs players over; hit it to wear it down, the
	-- pot is split by damage
	BossTruck = table.freeze({
		Vehicle = "Monster",
		Scale = 2.4, -- times Game.VehicleScale
		Paint = table.freeze({ 200, 30, 30 }),
		Speed = 44,
		ChaseRange = 1600, -- studs: on the road it turns toward the nearest player this close, else roams
		-- a player within Sight studs (out of the safe zone) and it leaves the road for them at ChaseSpeed,
		-- smashing through anything; it gives up past LoseRange or after ChaseMax seconds, drives back to the
		-- road and won't chase again for ChaseRest seconds
		Sight = 220,
		LoseRange = 420,
		ChaseSpeed = 62,
		ChaseMax = 14,
		ChaseRest = 5,
		-- a hit knocks it a little (as MoneyTruck.Knock; it's far heavier)
		Knock = table.freeze({
			Weight = 6000,
			RatioMin = 0.25,
			RatioMax = 4,
			Scale = 0.6,
			MaxSpeed = 55,
			Lift = 0.7,
			Flips = 0,
		}),
		Hp = 240, -- with one player in the server...
		HpPerPlayer = 140, -- ...plus this for each other player
		-- one hit's damage: Damage at DamageSpeed m/s closing speed in a WeightRef kg car, in step with speed
		-- and the square root of weight, between DamageMin and DamageMax
		Damage = 20,
		DamageSpeed = 25,
		WeightRef = 1500,
		DamageMin = 6,
		DamageMax = 60,
		Pot = 20000, -- split by damage done when it's beaten...
		FailShare = 0.4, -- ...or this share of it when time runs out first
		MinShare = 500, -- anyone who hit it gets at least this
		Mark = "BOSS",
	}),
	-- where a live event happens (server/EventService.spot, the EventSpot attribute): the finder's beacon and
	-- arrow point there and JOIN lands near it. Picked near a player as the event starts. Studs, seconds.
	Spot = table.freeze({
		GiantFrom = table.freeze({ 150, 450 }), -- the giant starts on a road this far from a player picked at random
		CrowdFrom = table.freeze({ 120, 320 }), -- a "crowd" event's people gather on a road this far from a player...
		CrowdRadius = 35, -- ...standing about within this of the spot...
		CrowdStay = 18, -- ...for this long before they wander; they gather again every Regather seconds
		Regather = 20,
		-- ...unless even those are further than the crowd's radius times RallyOpenAfter: then they stand on the
		-- ground right at the spot (out of town, where there's no pavement)
		RallyOpenAfter = 3,
		RallyNearest = 4, -- a crowd gathered where no pavement is near uses the nearest this many crossings
		RampFrom = 700, -- "ramp": the nearest jump ramp this close to the player (else a "town" spot)
		TownFrom = table.freeze({ 120, 400 }), -- "town": a downtown crossing this far from the player
		SendSeconds = 0.5, -- the EventSpot attribute is refreshed this often (the truck and the giant move)
		RoadStep = 60, -- event spots and JOIN landings are picked from points this far apart along every road
		-- "town": downtown only when a crossing there is within TownFrom's far end times this, else a road spot
		TownSlack = 1.5,
	}),
	-- JOIN (the event card's button, Net JoinEvent, server/TeleportService.toEvent): a free teleport, no
	-- cooldown, to a road spot Min-Max studs from the live event's spot, facing it; the button hides within
	-- HideWithin studs. One ask every Gap seconds.
	-- On the card: OnWay seconds of "ON YOUR WAY..." after a press, a refusal shown for Refused seconds, and an
	-- answer counts as JOIN's for AnswerWithin seconds after it. Tries: landing spots looked at, at most; Size:
	-- the room (studs) a player on foot needs.
	Join = table.freeze({
		Min = 140,
		Max = 260,
		HideWithin = 280,
		Gap = 3,
		Clear = 30,
		OnWay = 2,
		Refused = 2.5,
		AnswerWithin = 8,
		Tries = 40,
		Size = 6,
	}),
	-- a new player's first event (server/EventService): someone with under NewSeconds of play in all, After to
	-- Before seconds into their session, with nothing live or due, gets one of Keys brought forward (the
	-- tutorial's event step brings one of these forward too)
	Starter = table.freeze({
		After = 150,
		Before = 300,
		NewSeconds = 900,
		Keys = table.freeze({ "Stampede", "GoldenRush" }),
	}),
	-- the end card (client/EventEnd): your place, what you earned line by line, and the next event. It stays
	-- Hold seconds unless closed.
	Result = table.freeze({ Hold = 9 }),
	-- the event card under the sign (client/EventBanner, Shared.Ui.HudSpec.eventCard): the rule, the way and
	-- distance, JOIN and the standings. Layout px.
	-- RuleSeconds: after an event starts the rule stays this long, then the card folds to one row (the way, JOIN
	-- and a contest's lines once someone scores)
	Card = table.freeze({ RuleSeconds = 8 }),
})
