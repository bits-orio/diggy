-- Fulgora skylights. The ceiling holes are never drawn; only
-- the daylight they let in: a dappled pool on the floor and a slanted shaft
-- with drifting dust (both additive). Sprites: dev/spikes/space-age-v2/gen_light.py.
data:extend({
    {
        type = "sprite", name = "diggy-sunpool",
        filename = "__diggy__/graphics/v2/skylight/sunpool.png",
        width = 512, height = 512, scale = 0.5, blend_mode = "additive", flags = { "no-crop" },
    },
    {
        type = "animation", name = "diggy-sunshaft",
        filename = "__diggy__/graphics/v2/skylight/shaft.png",
        width = 256, height = 640, line_length = 4, frame_count = 16,
        scale = 0.5, blend_mode = "additive", animation_speed = 0.12,
    },
})

-- Lightning needs a planet with lightning properties: Nauvis gets Fulgora's,
-- with no natural strikes (skylights.lua strikes by script, only in its
-- Fulgora region's skylights).
if mods["space-age"] then
    local fulgora = data.raw.planet["fulgora"]
    local nauvis = data.raw.planet["nauvis"]
    if fulgora and nauvis and fulgora.lightning_properties and not nauvis.lightning_properties then
        nauvis.lightning_properties = table.deepcopy(fulgora.lightning_properties)
        nauvis.lightning_properties.lightnings_per_chunk_per_tick = 0
        -- Only skylights ever strike: no "not protected" warning on every building
        nauvis.lightning_properties.lightning_warning_icon = { filename = "__core__/graphics/empty.png", size = 64 }
    end
end
