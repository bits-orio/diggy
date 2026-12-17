-- The rocket chute, a 19x19 megastructure round the cut in
-- the cave ceiling. A rocket silo may stand only in its 13x13 opening
-- (scripts/chute.lua). Art: dev/spikes/space-age-v2/blender/chute.py, sprite
-- sizes and shifts generated into prototypes/v2/chute-sprites.lua.
--
-- Entities (all built and removed together by scripts/chute.lua):
--   diggy-rocket-chute-placer  what the item places: full 19x19 collision, so
--                              the cursor shows red/green like any building;
--                              swapped for the real chute on build
--   diggy-rocket-chute         the structure: back sprite + shadow, no
--                              collision (the silo stands inside its box)
--   diggy-rocket-chute-rim-*   invisible blockers on the 3-tile rim: nothing
--                              can be built there, characters walk across
--   diggy-rocket-chute-anchor  invisible rock anchors: ceiling supports
local S = require("prototypes.v2.chute-sprites")

local HALF = 9.5   -- footprint 19x19
local OPEN = 6.5   -- opening 13x13

local function sprite(key, extra)
    local s = S[key]
    local t = {
        filename = s.filename, width = s.width, height = s.height,
        shift = s.shift, scale = s.scale, priority = "high",
    }
    for k, v in pairs(extra or {}) do t[k] = v end
    return t
end

local function anim(key, speed, extra)
    local s = S[key]
    local t = sprite(key, extra)
    t.frame_count = s.frame_count
    t.line_length = s.line_length
    t.animation_speed = speed
    return t
end

local picture = { layers = { sprite("back"), sprite("shadow", { draw_as_shadow = true }) } }
local full_picture = { layers = { sprite("back"), sprite("front"), sprite("shadow", { draw_as_shadow = true }) } }

local icon = { icon = S.icon.filename, icon_size = 64 }

local function hidden_entity(name, box, mask, extra)
    local e = {
        type = "simple-entity-with-owner",
        name = name,
        localised_name = { "entity-name.diggy-rocket-chute" },
        icon = icon.icon, icon_size = 64,
        flags = { "placeable-neutral", "player-creation", "not-on-map", "not-blueprintable", "not-deconstructable", "not-rotatable", "no-copy-paste" },
        hidden = true,
        collision_box = box,
        collision_mask = mask,
        selectable_in_game = false,
        allow_copy_paste = false,
        max_health = 8000,
        render_layer = "object",
        picture = { filename = "__core__/graphics/empty.png", width = 1, height = 1 },
        remove_decoratives = "false",
    }
    for k, v in pairs(extra or {}) do e[k] = v end
    return e
end

-- Blocks buildings, not characters (no "player" layer): the rim is walkable.
local RIM_MASK = { layers = { item = true, meltable = true, object = true, water_tile = true, is_object = true, is_lower_object = true } }
local e = 0.02

data:extend({
    {
        type = "simple-entity-with-owner",
        name = "diggy-rocket-chute",
        icon = icon.icon, icon_size = 64,
        -- Blueprintable: scripts/chute.lua turns it into the placer in the
        -- blueprint, so a planned chute gets the placer's full collision.
        flags = { "placeable-player", "player-creation", "not-rotatable" },
        placeable_by = { item = "diggy-rocket-chute", count = 1 },
        minable = { mining_time = 4, result = "diggy-rocket-chute" },
        max_health = 8000,
        resistances = { { type = "impact", percent = 80 }, { type = "fire", percent = 80 }, { type = "explosion", percent = 50 } },
        collision_box = { { -HALF + 0.1, -HALF + 0.1 }, { HALF - 0.1, HALF - 0.1 } },
        collision_mask = { layers = {} },
        selection_box = { { -HALF, -HALF }, { HALF, HALF } },
        selection_priority = 30, -- the silo inside wins the cursor
        render_layer = "lower-object",
        picture = picture,
        map_color = { r = 0.45, g = 0.42, b = 0.36 },
        friendly_map_color = { r = 0.62, g = 0.55, b = 0.38 },
        corpse = "big-remnants",
        dying_explosion = "big-explosion",
        remove_decoratives = "true",
    },
    {
        type = "simple-entity-with-owner",
        name = "diggy-rocket-chute-placer",
        localised_name = { "entity-name.diggy-rocket-chute" },
        icon = icon.icon, icon_size = 64,
        flags = { "placeable-player", "player-creation", "not-rotatable" },
        placeable_by = { item = "diggy-rocket-chute", count = 1 },
        minable = { mining_time = 1, result = "diggy-rocket-chute" },
        max_health = 8000,
        collision_box = { { -HALF + 0.1, -HALF + 0.1 }, { HALF - 0.1, HALF - 0.1 } },
        selection_box = { { -HALF, -HALF }, { HALF, HALF } },
        render_layer = "lower-object",
        picture = full_picture,
        map_color = { r = 0.45, g = 0.42, b = 0.36 },
        remove_decoratives = "true",
        hidden_in_factoriopedia = true,
    },
    hidden_entity("diggy-rocket-chute-rim-ns", { { -HALF + e, -1.5 + e }, { HALF - e, 1.5 - e } }, RIM_MASK),
    hidden_entity("diggy-rocket-chute-rim-we", { { -1.5 + e, -OPEN + e }, { 1.5 - e, OPEN - e } }, RIM_MASK),
    hidden_entity("diggy-rocket-chute-anchor", { { -0.1, -0.1 }, { 0.1, 0.1 } }, { layers = {} }),
    {
        type = "item",
        name = "diggy-rocket-chute",
        icons = { { icon = icon.icon, icon_size = 64 } },
        subgroup = data.raw["item-subgroup"]["space-interactors"] and "space-interactors" or "space-related",
        order = "a[rocket-silo]-a[diggy-rocket-chute]",
        place_result = "diggy-rocket-chute-placer",
        stack_size = 1,
        weight = 1000000,
    },
    {
        type = "recipe",
        name = "diggy-rocket-chute",
        enabled = false,
        energy_required = 60,
        ingredients = {
            { type = "item", name = "concrete", amount = 500 },
            { type = "item", name = "steel-plate", amount = 300 },
            { type = "item", name = "electric-engine-unit", amount = 50 },
            { type = "item", name = "advanced-circuit", amount = 50 },
            { type = "item", name = "pipe", amount = 100 },
            { type = "item", name = "small-lamp", amount = 20 },
        },
        results = { { type = "item", name = "diggy-rocket-chute", amount = 1 } },
        requester_paste_multiplier = 1,
    },
    {
        type = "sprite",
        name = "diggy-chute-front",
        layers = { sprite("front") },
    },
    {
        type = "sound",
        name = "diggy-chute-alarm",
        filename = "__base__/sound/silo-alarm-short.ogg",
        volume = 0.9,
        audible_distance_modifier = 2,
    },
    {
        type = "sound",
        name = "diggy-chute-doors",
        filename = "__base__/sound/silo-doors.ogg",
        volume = 1.0,
        audible_distance_modifier = 2,
    },
    {
        type = "sound",
        name = "diggy-chute-rumble",
        variations = {
            { filename = "__base__/sound/fight/large-explosion-1.ogg", volume = 0.9 },
            { filename = "__base__/sound/fight/large-explosion-2.ogg", volume = 0.9 },
        },
        audible_distance_modifier = 2,
    },
    {
        type = "sound",
        name = "diggy-chute-debris",
        variations = {
            { filename = "__base__/sound/car-stone-impact-1.ogg", volume = 0.6 },
            { filename = "__base__/sound/car-stone-impact-2.ogg", volume = 0.6 },
            { filename = "__base__/sound/car-stone-impact-3.ogg", volume = 0.6 },
            { filename = "__base__/sound/car-stone-impact-4.ogg", volume = 0.6 },
            { filename = "__base__/sound/car-stone-impact-5.ogg", volume = 0.6 },
        },
    },
    {
        type = "sound",
        name = "diggy-chute-lock",
        filename = "__base__/sound/silo-clamps-off.ogg",
        volume = 0.9,
        audible_distance_modifier = 1.5,
    },
    {
        type = "sound",
        name = "diggy-chute-hum",
        filename = "__base__/sound/rocket-silo-working-1.ogg",
        volume = 0.5,
        audible_distance_modifier = 0.7,
    },
    {
        type = "sound",
        name = "diggy-chute-winch",
        filename = "__base__/sound/silo-accents/silo-metal-rotate.ogg",
        volume = 0.45,
        audible_distance_modifier = 0.6,
    },
})

-- Moving parts: one animation per winch drum and beacon dome; the light
-- shaft with its dust motes (additive glow over everything).
local anims = {}
for key, s in pairs(S) do
    local group = key:match("^anim%-(.+)$")
    if group then
        local speed = group:find("^beacon") and 0.25 or 0.3
        anims[#anims + 1] = { type = "animation", name = "diggy-chute-" .. group, layers = { anim(key, speed) } }
    end
end
if S.haze then
    data:extend({ { type = "sprite", name = "diggy-chute-haze", layers = { sprite("haze", { blend_mode = "additive" }) } } })
end
if S.sunpool then
    data:extend({ { type = "sprite", name = "diggy-chute-sunpool", layers = { sprite("sunpool", { blend_mode = "additive" }) } } })
end
if S.shaft then
    anims[#anims + 1] = {
        type = "animation", name = "diggy-chute-shaft",
        layers = { anim("shaft", 0.12, { blend_mode = "additive", draw_as_glow = false }) },
    }
end
data:extend(anims)

-- The build key, seen by script: a silo dropped over a chute's rim is blocked
-- by the engine ("in the way"); this lets the script name the real rule.
data:extend({ {
    type = "custom-input",
    name = "diggy-chute-build",
    key_sequence = "",
    linked_game_control = "build",
} })

-- The research: needed before the rocket silo, base game or Space Age.
local silo_tech = data.raw.technology["rocket-silo"]
local prereqs, ingredients = {}, {
    { "automation-science-pack", 1 }, { "logistic-science-pack", 1 }, { "chemical-science-pack", 1 },
}
if silo_tech then
    for _, p in pairs(silo_tech.prerequisites or {}) do
        if p ~= "diggy-rocket-chute" then prereqs[#prereqs + 1] = p end
    end
    if silo_tech.unit and silo_tech.unit.ingredients then
        ingredients = table.deepcopy(silo_tech.unit.ingredients)
    end
end
if #prereqs == 0 then prereqs = { "concrete" } end

data:extend({ {
    type = "technology",
    name = "diggy-rocket-chute",
    icon = S.technology.filename,
    icon_size = 256,
    effects = { { type = "unlock-recipe", recipe = "diggy-rocket-chute" } },
    prerequisites = prereqs,
    unit = { count = 500, ingredients = ingredients, time = 60 },
    order = "k-a-a",
} })

if silo_tech then
    silo_tech.prerequisites = silo_tech.prerequisites or {}
    table.insert(silo_tech.prerequisites, "diggy-rocket-chute")
end
