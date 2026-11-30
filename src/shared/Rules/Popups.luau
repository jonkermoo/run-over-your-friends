--!strict
-- Whether a card nobody asked for may open now (Config/Popups). Pure, so Lune tests it.

local Popups = {}

export type Config = {
	StoppedMph: number,
	StoppedSeconds: number,
	MovingMph: number,
	GapSeconds: number,
	FirstSeconds: number,
}

-- Still: stopped with nothing held. In a car: at most StoppedMph, no throttle and no steering (a player turning
-- round slowly is not stopped). On foot: barely moving (walkMph is the character's own speed), so a card never
-- lands on someone running or just teleported mid-move.
function Popups.isStill(
	driving: boolean,
	mph: number,
	throttle: number,
	cfg: Config,
	steering: boolean?,
	walkMph: number?
): boolean
	if not driving then
		return (walkMph or 0) <= cfg.StoppedMph
	end
	return mph <= cfg.StoppedMph and throttle == 0 and not steering
end

function Popups.isMoving(driving: boolean, mph: number, cfg: Config): boolean
	return driving and mph >= cfg.MovingMph
end

-- stillSince: when the player last became still, nil while they aren't. closedAt: when the last card was answered.
function Popups.mayOpen(now: number, stillSince: number?, closedAt: number?, cfg: Config): boolean
	if stillSince == nil or now - stillSince < cfg.StoppedSeconds then
		return false
	end
	return closedAt == nil or now - closedAt >= cfg.GapSeconds
end

-- A card the player drove away from: a shop card (Starter Pack, Trial Over) comes back once, later; any other
-- card, and a shop card driven away from a second time, is gone for the session.
function Popups.comesBack(shop: boolean, timesDropped: number): boolean
	return shop and timesDropped <= 1
end

-- The daily streak card (client/Streak): it is asked for while today's reward waits and the tutorial is over,
-- and every way out of it collects ("collect" the key, "close" the X, "enter", "pad" B, "drop" driving off), so
-- once it has been up it is never asked for again that day.
function Popups.streakWanted(ready: boolean, tutorialDone: boolean): boolean
	return ready and tutorialDone
end
local STREAK_EXITS = { collect = true, close = true, enter = true, pad = true, drop = true }
function Popups.streakCollects(exit: string): boolean
	return STREAK_EXITS[exit] == true
end

-- What the queue does with its front card this tick.
export type State = {
	now: number,
	joinedAt: number,
	stillSince: number?,
	closedAt: number?,
	moving: boolean, -- driving at MovingMph or more
	busy: boolean, -- a menu, another card or a big title is up: nothing opens over it
	tutorial: boolean, -- the tutorial offer is up or unanswered, or a tutorial step is running
	eventRule: boolean?, -- an event card is showing its rule (the countdown and the first seconds, client/EventBanner)
	sheet: boolean, -- the player opened a menu sheet
	open: boolean, -- the front card is the one on screen
	stillOpen: boolean, -- ...and it hasn't been answered or closed
}

-- "open": show it. "closed": it was answered, take it off. "drop": the player drove off, it is gone for good.
-- "hide": a menu, the tutorial or an event's rule took the screen, it waits. nil: nothing.
function Popups.next(s: State, cfg: Config): string?
	if s.open then
		if not s.stillOpen then
			return "closed"
		elseif s.moving then
			return "drop"
		elseif s.sheet or s.tutorial or s.eventRule then
			return "hide"
		end
		return nil
	end
	if s.busy or s.tutorial or s.eventRule or s.moving or s.now - s.joinedAt < cfg.FirstSeconds then
		return nil
	end
	return if Popups.mayOpen(s.now, s.stillSince, s.closedAt, cfg) then "open" else nil
end

return Popups
