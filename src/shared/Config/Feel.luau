--!strict
-- The payoff on screen (client/Fx): the money a hit pays floats up where it happened, a big launch or smash
-- pulls the camera back for a moment and turns it a little toward whoever is flying, sounds grow with the
-- hit, and a combo shows a meter over the speed with its money, cashed out when it ends. Studs, seconds,
-- layout px.

return table.freeze({
	PaidSize = 30, -- the "+$" over a hit (world text, Callouts.LandingSize is the launch text's)
	-- a launch at least BigLaunch studs, or a building coming down, pulls the camera back: Back studs behind
	-- and Up above, easing out over In, holding Hold, easing back over Out; FOV widens by Fov
	BigLaunch = 80,
	PullStrength = 0.55, -- a hit at least this strong (0-1) pulls back as it lands, before they've flown
	-- FovMax: the widest it goes; WallGap: studs kept from a wall or roof behind the camera
	Pull = table.freeze({
		Back = 14,
		Up = 6,
		In = 0.2,
		Hold = 0.5,
		Out = 0.6,
		Fov = 10,
		FovMax = 110,
		WallGap = 1.5,
	}),
	BigSmash = 20, -- studs: a break this wide that you caused (a cracked truck, the crate) pulls back too
	-- a hit at least BoomFrom strong (0-1) adds a low boom, at BoomVolume times its strength
	BoomFrom = 0.7,
	BoomVolume = 0.35,
	-- after a hit as strong as TrackStrength (0-1), the camera turns up to Share of the way toward the one
	-- flying, never more than MaxAngle degrees, for Seconds (only while they'd leave the view)
	-- Reach: studs from the hit to look for who flew; Edge: share of the FOV off the middle where turning starts
	Track = table.freeze({
		TrackStrength = 0.35,
		Share = 0.35,
		MaxAngle = 20,
		Seconds = 1.4,
		Reach = 10,
		Edge = 0.4,
	}),
	-- a hit's thud is louder and deeper the harder it is: volume times VolumeMin..VolumeMax
	VolumeMin = 0.75,
	VolumeMax = 1.6,
	-- the combo meter (Shared.Ui.HudSpec.comboMeter): from the 2nd hit; it cashes out (its total floats up
	-- mid-screen) once the combo's window (Config/Economy ComboWindow) runs out
	ComboFrom = 2,
	CashOutHold = 1.4,
})
