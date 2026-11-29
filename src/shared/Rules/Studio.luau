--!strict
-- Whether Config/Studio's switches act: only in Roblox Studio, never on a live server.

local Studio = {}

type Config = { FreshProfile: boolean }

-- a join starts from an empty profile with no passes (see Config/Studio FreshProfile)
function Studio.fresh(inStudio: boolean, config: Config): boolean
	return inStudio and config.FreshProfile
end

return Studio
