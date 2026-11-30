--!strict
-- Why money came in: every payment that isn't a hit, a smash, a wreck or a jump (those float their "+$" at
-- the hit, client/Fx) names its source under the cash counter (Net Earned, client/Hud), e.g. "+$250 GIFT".
-- Payments from one source close together are added up on one line.

return table.freeze({
	Labels = table.freeze({
		Gift = "GIFT",
		Streak = "DAILY STREAK",
		Goal = "GOAL",
		Challenge = "CHALLENGE",
		ServerGoal = "SERVER GOAL",
		Tutorial = "TUTORIAL",
		Event = "EVENT PRIZE",
		CashDrop = "CASH DROP",
		Truck = "MONEY TRUCK",
		Giant = "GIANT",
		Friends = "FRIENDS",
		Store = "STORE",
		Group = "GROUP REWARD",
		Pass = "PASS BONUS",
	}) :: { [string]: string },
	Hold = 2.6, -- seconds a line stays under the cash
	MergeWithin = 2.6, -- seconds: another payment from the same source joins the line shown
	Lines = 2, -- the most lines under the cash at once (the oldest goes first)
})
