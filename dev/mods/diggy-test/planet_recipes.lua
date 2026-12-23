-- Planet recipes on Nauvis (Space Age, setting on by default): what only
-- Vulcanus, Fulgora, Gleba or Aquilo could craft is craftable on Nauvis, where
-- the cave's planet regions are. Space-only recipes stay in space.
-- The conditions only limit which recipe a player can pick in a machine (a
-- recipe set by script crafts anywhere, measured), so the check is on them.
local M = {}

local ON_NAUVIS = { "foundry", "metallurgic-science-pack", "big-mining-drill", "turbo-transport-belt",
    "recycler", "electromagnetic-plant", "electromagnetic-science-pack", "biochamber",
    "agricultural-science-pack", "cryogenic-plant", "cryogenic-science-pack", "quantum-processor" }
local SPACE_ONLY = { "space-science-pack", "thruster-fuel" }

local function fits(surface, name)
    for _, c in pairs(prototypes.recipe[name].surface_conditions or {}) do
        local v = surface.get_property(c.property)
        if (c.min and v < c.min) or (c.max and v > c.max) then return false end
    end
    return true
end

local function recipe_checks(surface, check)
    local refused, allowed = {}, {}
    for _, name in pairs(ON_NAUVIS) do
        if not fits(surface, name) then refused[#refused + 1] = name end
    end
    for _, name in pairs(SPACE_ONLY) do
        if fits(surface, name) then allowed[#allowed + 1] = name end
    end
    check("planet recipes: craftable on Nauvis", #refused == 0, "refused: " .. table.concat(refused, ", "))
    check("planet recipes: space-only stays in space", #allowed == 0, "allowed: " .. table.concat(allowed, ", "))
end

function M.setup(surface, check)
    recipe_checks(surface, check)
end

return M
