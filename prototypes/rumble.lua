-- The sound of something digging its way up (scripts/rumbles.lua). Space
-- Age has a real distant rumble; the base game gets a muffled cave-in.
local variations
if mods["space-age"] then
    variations = {}
    for i = 1, 3 do
        variations[i] = { filename = "__space-age__/sound/world/semi-persistent/distant-rumble-" .. i .. ".ogg", volume = 1 }
    end
else
    variations = {
        { filename = "__base__/sound/explosions/large-concrete-explosion-1.ogg", volume = 0.5 },
        { filename = "__base__/sound/explosions/large-concrete-explosion-2.ogg", volume = 0.5 },
    }
end
data:extend({ {
    type = "sound", name = "diggy-rumble", category = "game-effect",
    variations = variations, audible_distance_modifier = 2,
} })
