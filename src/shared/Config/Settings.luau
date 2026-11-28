--!strict
-- The SETTINGS key in the HUD menu and its sheet (client/Settings; laid out in Shared.Ui.SheetSpec): music, show
-- UI and who can ride in my car (Config/Riders).

return table.freeze({
	PadKey = "ButtonSelect", -- the gamepad's View / Select button opens and closes it
	-- the words on the ride choices, in Config/Riders Modes order
	RideWords = table.freeze({ "Everyone", "Friends", "Nobody" }),
})
