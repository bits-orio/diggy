-- Solar panels in the sun of a lit Fulgora skylight give 5x: a panel built
-- there becomes the skylit copy, one standing there when the skylight lights
-- turns too, and one out of the sun stays as it is.
local M = {}

local function panel(surface, x, y)
    return surface.create_entity { name = "solar-panel", position = { x, y }, force = "player", raise_built = true }
end

local function find_panel(surface, at)
    return surface.find_entities_filtered { type = "solar-panel", position = at, radius = 1, limit = 1 }[1]
end

function M.run(surface, check)
    local copy = prototypes.entity["diggy-skylit-solar-panel"]
    local base = prototypes.entity["solar-panel"]
    check("skylit panel: 5x the output", copy ~= nil
        and math.abs(copy.get_max_energy_production() - 5 * base.get_max_energy_production()) < 1,
        serpent.line { copy = copy and copy.get_max_energy_production(), base = base.get_max_energy_production() })
    local s = remote.call("diggy-v2", "skylight_spot_near", 1, 700, 220)
    check("skylit panel: a skylight spot in the Fulgora region", s ~= nil, "none")
    if not s then return end
    remote.call("diggy-v2", "open_blob", 1, s.x, s.y, 16)
    local before = panel(surface, s.x, s.y)
    local dark = panel(surface, s.x + 12, s.y)
    check("skylit panel: normal before the skylight lights", before and before.name == "solar-panel", before and before.name)
    remote.call("diggy-v2", "light_near", 1, s.x, s.y)
    local lit = find_panel(surface, { s.x, s.y })
    check("skylit panel: turns when the skylight lights", lit and lit.name == "diggy-skylit-solar-panel", lit and lit.name)
    -- The swap replaces the built panel within the build event: look it up.
    panel(surface, s.x + 1, s.y + 3)
    local built = find_panel(surface, { s.x + 1, s.y + 3 })
    check("skylit panel: built in the sun", built and built.name == "diggy-skylit-solar-panel", built and built.name)
    local far = find_panel(surface, { s.x + 12, s.y })
    check("skylit panel: out of the sun stays normal", far and far.name == "solar-panel", far and far.name)
    local mined = lit and lit.prototype.mineable_properties.products[1].name
    check("skylit panel: mines back into a solar panel", mined == "solar-panel", mined)
end

return M
