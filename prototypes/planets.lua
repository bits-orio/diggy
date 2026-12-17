-- Space Age planets. Per-planet frontier rock (diggy-rock wearing that
-- planet's rock sprites), used by the planet regions on a new Nauvis map and,
-- with the startup setting "Space Age planets as caves" on (the default), by
-- the planets themselves: their map gen leaves only flat, empty land for the
-- runtime void conversion. Turn it off to keep vanilla planets.
if not mods["space-age"] then return end
local PLANET_CAVES = settings.startup["diggy-planet-caves"].value

local function scale_picture(picture, factor, tint)
    for _, sprite in pairs(picture.layers or { picture }) do
        sprite.scale = (sprite.scale or 1) * factor
        if sprite.shift then
            sprite.shift = { (sprite.shift[1] or sprite.shift.x or 0) * factor, (sprite.shift[2] or sprite.shift.y or 0) * factor }
        end
        if tint and not sprite.draw_as_shadow then sprite.tint = tint end
    end
end

local ROCKS = {
    { planet = "vulcanus", source = "big-volcanic-rock", factor = 0.55, color = { r = 0.18, g = 0.13, b = 0.11 } },
    { planet = "fulgora", source = "big-fulgora-rock", factor = 0.65, color = { r = 0.25, g = 0.20, b = 0.22 } },
    { planet = "gleba", source = "big-sand-rock", factor = 0.65, color = { r = 0.30, g = 0.35, b = 0.20 }, tint = { r = 0.55, g = 0.75, b = 0.45 } },
    { planet = "aquilo", source = "lithium-iceberg-big", factor = 0.6, color = { r = 0.55, g = 0.65, b = 0.75 } },
}

for _, r in pairs(ROCKS) do
    local rock = table.deepcopy(data.raw["simple-entity"]["diggy-rock"])
    rock.name = "diggy-rock-" .. r.planet
    rock.localised_name = { "entity-name.diggy-rock" }
    local pics = table.deepcopy(data.raw["simple-entity"][r.source].pictures)
    if pics[1] then
        for _, p in pairs(pics) do scale_picture(p, r.factor, r.tint) end
    else
        scale_picture(pics, r.factor, r.tint)
    end
    rock.pictures = pics
    rock.map_color = r.color
    data:extend({ rock })

    local planet = PLANET_CAVES and data.raw.planet[r.planet]
    if planet and planet.map_gen_settings then
        local mgs = planet.map_gen_settings
        mgs.autoplace_settings = mgs.autoplace_settings or {}
        mgs.autoplace_settings.entity = { settings = {}, treat_missing_as_default = false }
        mgs.autoplace_settings.decorative = { settings = {}, treat_missing_as_default = false }
        mgs.cliff_settings = { name = "cliff", cliff_elevation_0 = 1024, cliff_elevation_interval = 10, richness = 0 }
    end
end

-- No storms reach a Diggy Fulgora except through skylights.
-- The lightning properties stay (execute_lightning needs them); only the
-- natural strike rate goes to zero. Strikes are scripted in scripts/v2/skylights.lua.
local fulgora = PLANET_CAVES and data.raw.planet["fulgora"]
if fulgora and fulgora.lightning_properties then
    fulgora.lightning_properties.lightnings_per_chunk_per_tick = 0
end

-- Ice pillars hold Aquilo ceilings like stone walls, but melt
-- when heat comes near (scripts/ice.lua). Sprite: Blender render.
data:extend({ {
    type = "simple-entity-with-owner",
    name = "diggy-ice-pillar",
    flags = { "placeable-neutral", "player-creation", "not-rotatable" },
    icon = "__base__/graphics/icons/wall.png",
    icon_size = 64,
    collision_box = { { -0.4, -0.4 }, { 0.4, 0.4 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    render_layer = "object",
    max_health = 350,
    picture = { filename = "__diggy__/graphics/ice-pillar.png", width = 102, height = 333, scale = 0.5, shift = { 0, -1.414 } },
} })

-- Tungsten-carbide strut, a support with +3 reach (7 instead of
-- 4), so pillars can stand much further apart. Sprite: Blender render.
data:extend({ {
    type = "simple-entity-with-owner",
    name = "diggy-tungsten-strut",
    flags = { "placeable-neutral", "player-creation", "not-rotatable" },
    icon = "__base__/graphics/icons/wall.png",
    icon_size = 64,
    collision_box = { { -0.4, -0.4 }, { 0.4, 0.4 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    render_layer = "object",
    max_health = 1500,
    picture = { filename = "__diggy__/graphics/tungsten-strut.png", width = 102, height = 333, scale = 0.5, shift = { 0, -1.414 } },
} })

-- Subterra, Diggy as its own planet next to Nauvis. Nauvis's map
-- gen (as Diggy already reshaped it: flat, empty), its own seed offset.
if PLANET_CAVES then
    local nauvis = data.raw.planet["nauvis"]
    local subterra = table.deepcopy(nauvis)
    subterra.name = "diggy-subterra"
    subterra.order = "a[nauvis]-b[subterra]"
    subterra.distance = 22
    subterra.orientation = 0.31
    subterra.magnitude = 0.8
    subterra.map_seed_offset = 4242
    subterra.icons = { { icon = nauvis.icon, icon_size = 64, tint = { r = 0.55, g = 0.42, b = 0.32 } } }
    subterra.icon = nil
    subterra.starmap_icons = { { icon = nauvis.starmap_icon, icon_size = nauvis.starmap_icon_size or 512, tint = { r = 0.6, g = 0.45, b = 0.33 } } }
    subterra.starmap_icon = nil
    data:extend({
        subterra,
        {
            type = "space-connection", name = "nauvis-diggy-subterra", subgroup = "planet-connections",
            from = "nauvis", to = "diggy-subterra", order = "a", length = 8000,
            icon = "__base__/graphics/icons/nauvis.png", icon_size = 64,
            asteroid_spawn_definitions = data.raw["space-connection"]["nauvis-vulcanus"].asteroid_spawn_definitions,
        },
    })
end

-- Seismic charge; when it dies the ceiling comes down around
-- it (control.lua). Sprite: Blender render.
data:extend({ {
    type = "simple-entity-with-owner",
    name = "diggy-seismic-charge",
    flags = { "placeable-neutral", "player-creation", "not-rotatable" },
    icon = "__base__/graphics/icons/land-mine.png",
    icon_size = 64,
    collision_box = { { -0.3, -0.3 }, { 0.3, 0.3 } },
    selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
    render_layer = "object",
    max_health = 50,
    picture = { filename = "__diggy__/graphics/seismic-charge.png", width = 90, height = 115, scale = 0.5, shift = { 0, -0.495 } },
} })
