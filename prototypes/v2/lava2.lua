-- Lava spill warning art and sounds.
data:extend({
    {
        type = "sprite", name = "diggy-lava-cracks",
        filename = "__diggy__/graphics/v2/lava/cracks.png",
        width = 128, height = 128, scale = 0.5, blend_mode = "additive", flags = { "no-crop" },
    },
    {
        type = "sound", name = "diggy-lava-rumble",
        variations = {
            { filename = "__base__/sound/fight/old/huge-explosion.ogg", volume = 0.0 },
        },
    },
})
if mods["space-age"] then
    data.raw.sound["diggy-lava-rumble"].variations = {
        { filename = "__space-age__/sound/world/semi-persistent/distant-rumble-1.ogg", volume = 1.0 },
        { filename = "__space-age__/sound/world/semi-persistent/distant-rumble-2.ogg", volume = 1.0 },
        { filename = "__space-age__/sound/world/semi-persistent/distant-rumble-3.ogg", volume = 1.0 },
    }
    data:extend({ {
        type = "sound", name = "diggy-lava-hiss",
        variations = {
            { filename = "__space-age__/sound/world/tiles/lava-1.ogg", volume = 0.9 },
            { filename = "__space-age__/sound/world/tiles/lava-2.ogg", volume = 0.9 },
            { filename = "__space-age__/sound/world/tiles/lava-3.ogg", volume = 0.9 },
        },
    } })
end
