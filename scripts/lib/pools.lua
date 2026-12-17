-- Liquid tiles that act as "water" for Diggy (pools, mirror code 1, no ore,
-- no rubble): Nauvis water plus each Space Age planet's surface liquid.
local pools = {}

local PATTERNS = { "water", "lava", "oil%-ocean", "ammoniacal%-ocean", "gleba%-deep%-lake", "wetland%-" }

function pools.is_pool(name)
    for _, p in pairs(PATTERNS) do
        if name:find(p) then return true end
    end
    return false
end

return pools
