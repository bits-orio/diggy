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
        -- Hostiles come only from digging: no demolisher territories
        -- (scripts/demolishers.lua wakes demolishers with their own homes).
        mgs.territory_settings = nil
    end
end

-- No storms reach a Diggy Fulgora except through skylights.
-- The lightning properties stay (execute_lightning needs them); only the
-- natural strike rate goes to zero. Strikes are scripted in scripts/v2/skylights.lua.
local fulgora = PLANET_CAVES and data.raw.planet["fulgora"]
if fulgora and fulgora.lightning_properties then
    fulgora.lightning_properties.lightnings_per_chunk_per_tick = 0
end
