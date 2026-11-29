--!strict
-- When centre-screen cards that nobody asked for (daily streak, Starter Pack) may open: never over a road
-- someone is driving down, never one straight after another, never in the first minute, and never while the
-- tutorial offer or a tutorial step is up (Rules/Popups, src/client/Popups).

return table.freeze({
	StoppedMph = 3, -- at or under this, with no throttle held, a driver counts as stopped...
	StoppedSeconds = 3, -- ...once it has lasted this long (a pause mid-turn is shorter)
	MovingMph = 8, -- a card still open when the car gets up to this goes away for good (it never comes back mid-drive)
	ShopReturnSeconds = 300, -- a shop card driven away from waits this long, then comes back once at a stop
	FirstSeconds = 60, -- no card in a player's first seconds after joining
	GapSeconds = 90, -- after one card is answered, the next waits this long
	ReturnSeconds = 300, -- a card closed with its X comes back after this long (unless it was answered meanwhile)
	-- the tutorial offer's answer is sent again if the server hasn't taken it after AnswerWait seconds
	AnswerTries = 3,
	AnswerWait = 1,
	StudsToMph = 0.6818, -- a character's speed (studs a second) in mph, to judge "still" on foot
	SteerDead = 0.02, -- road-wheel angle (radians) under which the wheel counts as straight
})
