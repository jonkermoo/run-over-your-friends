--!strict
-- Switches that only ever act in Roblox Studio (Rules/Studio decides; a live server ignores this file).

return table.freeze({
	-- A test join is a true new player: saved data is not loaded or saved, and passes the tester's account
	-- owns are not granted, so the first screen, the tutorial and the first prices are what a stranger gets.
	-- Turn it off to test with your own saved profile and passes.
	FreshProfile = true,
})
