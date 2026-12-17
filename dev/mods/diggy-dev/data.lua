-- The rumble of a cave-in in the wall-tier demo halls (the collapse engine
-- itself plays no sound).
data:extend({ {
    type = "sound", name = "diggy-walls-cave-in", category = "game-effect",
    variations = {
        { filename = "__base__/sound/explosions/large-concrete-explosion-1.ogg", volume = 0.9 },
        { filename = "__base__/sound/explosions/large-concrete-explosion-2.ogg", volume = 0.9 },
        { filename = "__base__/sound/explosions/large-concrete-explosion-3.ogg", volume = 0.9 },
    },
    audible_distance_modifier = 3,
} })
