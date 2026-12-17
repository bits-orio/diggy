-- One sound per planet region, made of Space Age's own
-- semi-persistent and tile sounds, so each region of the cave sounds like
-- its planet (scripts/v2/ambience.lua plays them near the player).
if not mods["space-age"] then return end

local function vars(path, n, volume)
    local t = {}
    for i = 1, n do
        t[#t + 1] = { filename = "__space-age__/sound/world/" .. path .. "-" .. i .. ".ogg", volume = volume }
    end
    return t
end

local function join(...)
    local out = {}
    for _, list in pairs({ ... }) do
        for _, v in pairs(list) do out[#out + 1] = v end
    end
    return out
end

local REGIONS = {
    vulcanus = join(vars("semi-persistent/distant-rumble", 3, 1.0), vars("semi-persistent/distant-flames", 5, 1.0),
        vars("tiles/magma", 10, 0.8)),
    gleba = join(vars("tiles/insects-deep-mud", 8, 0.9), vars("tiles/night-frogs", 10, 0.8),
        vars("tiles/night-insects", 10, 0.7)),
    fulgora = join(vars("semi-persistent/distant-thunder", 4, 1.0), vars("semi-persistent/sand-wind-gust", 5, 0.8)),
    aquilo = join(vars("semi-persistent/ice-cracks", 5, 1.0), vars("semi-persistent/cold-wind-gust", 5, 0.8)),
}

for region, variations in pairs(REGIONS) do
    data:extend({ {
        type = "sound",
        name = "diggy-amb-" .. region,
        category = "environment",
        variations = variations,
        audible_distance_modifier = 0.6,
    } })
end
