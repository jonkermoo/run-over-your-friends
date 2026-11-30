--!strict
-- The payoff on screen (client/Fx): the money a hit pays floats up where it happened, sounds grow with the
-- hit, and a combo shows a meter over the speed with its money, cashed out when it ends. The camera is left
-- alone (a pull-back and turn toward the flyer were removed 2026-11-30: the user found them a nuisance).
-- Studs, seconds, layout px.

return table.freeze({
	PaidSize = 30, -- the "+$" over a hit (world text, Callouts.LandingSize is the launch text's)
	BigLaunch = 80, -- studs: a launch this far plays its whoosh louder
	-- a hit's thud is louder and deeper the harder it is: volume times VolumeMin..VolumeMax
	VolumeMin = 0.75,
	VolumeMax = 1.6,
	-- a hit at least BoomFrom strong (0-1) adds a low boom, at BoomVolume times its strength
	BoomFrom = 0.7,
	BoomVolume = 0.35,
	-- the combo meter (Shared.Ui.HudSpec.comboMeter): from the 2nd hit; it cashes out (its total floats up
	-- mid-screen) once the combo's window (Config/Economy ComboWindow) runs out
	ComboFrom = 2,
})
