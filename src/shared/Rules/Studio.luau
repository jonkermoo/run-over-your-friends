--!strict
-- Whether Config/Studio's switches act: only in Roblox Studio, never on a live server.

local Studio = {}

type Config = { FreshProfile: boolean }

-- a join starts from an empty profile with no passes (see Config/Studio FreshProfile)
function Studio.fresh(inStudio: boolean, config: Config): boolean
	return inStudio and config.FreshProfile
end

-- A pass that doesn't exist yet (id 0) is switched on and off for free by its key: only in Studio, and not on
-- a fresh-profile test
function Studio.passToggle(inStudio: boolean, config: Config): boolean
	return inStudio and not config.FreshProfile
end

-- whether a pass the account really owns is granted on join: always on a live server, not on a fresh-profile test
function Studio.grantsOwned(inStudio: boolean, config: Config): boolean
	return not Studio.fresh(inStudio, config)
end

-- whether saved data is loaded and saved: always on a live server, not on a fresh-profile test
function Studio.usesStore(inStudio: boolean, config: Config): boolean
	return not Studio.fresh(inStudio, config)
end

return Studio
