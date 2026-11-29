--!strict
-- The driving HUD (src/client/Hud, Rules/DriveHud): when the controls card is open and how the speed's row of
-- segments fills. The pieces' positions and sizes are in Shared.Ui.HudSpec.

return table.freeze({
	-- the controls card is open for this many drives each time you join, then it folds into a KEYS chip...
	OpenDrives = 3,
	-- ...and for this many when you had already finished the tutorial before joining
	OpenDrivesReturning = 1,
	ToggleKey = "K", -- opens and folds the card (a KeyCode name)
	GarageKey = "B", -- opens and closes the garage on a keyboard (shown beside GARAGE in the menu)

	-- the speed's row of segments: all lit at the car's top speed (topSpeed x SpeedFull, in the speed's own unit)
	SpeedSegments = 16,
	SpeedFull = 2.237,
})
