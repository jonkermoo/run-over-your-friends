--!strict
-- The SETTINGS tile in the HUD menu and its panel (client/Settings): music, show UI and who can ride in
-- my car (Config/Riders). GUI pixels at desktop size (Style.fit scales them).

return table.freeze({
	PanelWidth = 680,
	Icon = 52, -- a row's icon
	Pad = 28, -- inside the panel's edges
	Header = 48, -- room for the title across the card's top edge
	RowHeight = 72, -- a toggle row
	RideRowHeight = 120, -- the ride row: words above, three choices below
	RowGap = 14,
	ChoiceWidth = 72, -- an ON / OFF button
	ChoiceHeight = 44,
	-- the words on the on / off choices are "On" and "Off"
	ChoiceGap = 6,
	PadKey = "ButtonSelect", -- the gamepad's View / Select button opens and closes it
	-- the words on the ride choices, in Config/Riders Modes order
	RideWords = table.freeze({ "Everyone", "Friends", "Nobody" }),
})
