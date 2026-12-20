-- Wall tiers past stone. Space Age only; the base game keeps
-- the stone wall. Each tier is a real `wall` (connects, gates, circuit) that
-- holds the ceiling better than the one before (rows in
-- scripts/lib/support_table.lua), unlocked by that planet's science pack and
-- made from that planet's materials plus one wall of the tier below, so the
-- ladder is a quest: stone -> Vulcanus -> Fulgora -> Gleba -> Aquilo -> beyond.
-- Pictures: Blender renders (dev media: diggy-space-age-v2/walls/blender),
-- described by the generated graphics/v2/walls/<tier>/sprites.lua.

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

if not mods["space-age"] then return end

local GFX = "__diggy__/graphics/v2/walls/"

local BASE_PACKS = { "automation-science-pack", "logistic-science-pack", "chemical-science-pack" }
local function packs(list)
    local out = {}
    for _, p in pairs(list) do out[#out + 1] = { p, 1 } end
    return out
end
local function with(base, extra)
    local out = {}
    for _, p in pairs(base) do out[#out + 1] = p end
    for _, p in pairs(extra) do out[#out + 1] = p end
    return out
end
local INNER = with(BASE_PACKS, { "space-science-pack", "metallurgic-science-pack" })
local LATE = with(BASE_PACKS, { "production-science-pack", "utility-science-pack", "space-science-pack",
    "metallurgic-science-pack", "electromagnetic-science-pack", "agricultural-science-pack", "cryogenic-science-pack" })

-- strength/spacing text mirrors the rows in scripts/lib/support_table.lua
-- and the measured calm pillar spacings (design.md in the walls media folder).
local TIERS = {
    {
        key = "tungsten", previous = "stone-wall", hp = 900,
        support = "2.5", spacing = 5, reach = 1,
        recipe = { category = "metallurgy", energy = 4, ingredients = {
            { type = "item", name = "tungsten-plate", amount = 3 }, { type = "item", name = "steel-plate", amount = 2 } } },
        tech = { prerequisites = { "metallurgic-science-pack" }, count = 400, time = 30, packs = INNER },
        resistances = {
            { type = "physical", decrease = 6, percent = 35 }, { type = "impact", decrease = 50, percent = 70 },
            { type = "explosion", decrease = 15, percent = 40 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 80 }, { type = "laser", percent = 75 } },
    },
    {
        key = "holmium", previous = "diggy-wall-tungsten", hp = 1300,
        support = "3.5", spacing = 6, reach = 2,
        recipe = { category = "electromagnetics", energy = 6, ingredients = {
            { type = "item", name = "holmium-plate", amount = 4 }, { type = "item", name = "superconductor", amount = 2 } } },
        tech = { prerequisites = { "electromagnetic-science-pack" }, count = 600, time = 45,
            packs = with(INNER, { "electromagnetic-science-pack" }) },
        resistances = {
            { type = "physical", decrease = 8, percent = 40 }, { type = "impact", decrease = 60, percent = 75 },
            { type = "explosion", decrease = 20, percent = 45 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 80 }, { type = "laser", percent = 80 }, { type = "electric", decrease = 20, percent = 80 } },
    },
    {
        key = "carbon", previous = "diggy-wall-holmium", hp = 1800,
        support = "5", spacing = 7, reach = 3,
        recipe = { category = "organic", energy = 8, ingredients = {
            { type = "item", name = "carbon-fiber", amount = 4 }, { type = "item", name = "bioflux", amount = 2 } } },
        tech = { prerequisites = { "agricultural-science-pack", "carbon-fiber" }, count = 800, time = 45,
            packs = with(INNER, { "electromagnetic-science-pack", "agricultural-science-pack" }) },
        resistances = {
            { type = "physical", decrease = 12, percent = 50 }, { type = "impact", decrease = 70, percent = 80 },
            { type = "explosion", decrease = 25, percent = 50 }, { type = "fire", percent = 90 },
            { type = "acid", decrease = 15, percent = 90 }, { type = "laser", percent = 80 }, { type = "poison", percent = 100 } },
    },
    {
        key = "cryo", previous = "diggy-wall-carbon", hp = 2500,
        support = "8.5", spacing = 9, reach = 4,
        recipe = { category = "cryogenics", energy = 10, ingredients = {
            { type = "item", name = "lithium-plate", amount = 4 },
            { type = "fluid", name = "fluoroketone-cold", amount = 20 } },
            results_extra = { { type = "fluid", name = "fluoroketone-hot", amount = 10 } } },
        tech = { prerequisites = { "cryogenic-science-pack" }, count = 1000, time = 60, packs = LATE },
        resistances = {
            { type = "physical", decrease = 15, percent = 55 }, { type = "impact", decrease = 80, percent = 85 },
            { type = "explosion", decrease = 30, percent = 55 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 90 }, { type = "laser", percent = 85 }, { type = "electric", decrease = 20, percent = 60 } },
    },
    {
        key = "promethium", previous = "diggy-wall-cryo", hp = 4000,
        support = "13.5", spacing = 12, reach = 6,
        recipe = { category = "electromagnetics", energy = 15, ingredients = {
            { type = "item", name = "promethium-asteroid-chunk", amount = 3 }, { type = "item", name = "quantum-processor", amount = 1 } } },
        tech = { prerequisites = { "promethium-science-pack" }, count = 2000, time = 60,
            packs = with(LATE, { "promethium-science-pack" }) },
        resistances = {
            { type = "physical", decrease = 20, percent = 65 }, { type = "impact", decrease = 100, percent = 90 },
            { type = "explosion", decrease = 40, percent = 65 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 95 }, { type = "laser", percent = 90 }, { type = "electric", decrease = 30, percent = 80 },
            { type = "poison", percent = 100 } },
    },
}

local function variations(dir, e, extra)
    local layer = {
        filename = dir .. e.file, priority = "extra-high", width = e.width, height = e.height,
        variation_count = e.count, line_length = e.count, shift = e.shift, scale = 0.5,
    }
    for k, v in pairs(extra or {}) do layer[k] = v end
    return layer
end

local function picture(dir, entry)
    local layers = {}
    if entry.shadow then layers[#layers + 1] = variations(dir, entry.shadow, { draw_as_shadow = true }) end
    layers[#layers + 1] = variations(dir, entry.main)
    if entry.glow then layers[#layers + 1] = variations(dir, entry.glow, { draw_as_glow = true, blend_mode = "additive" }) end
    return { layers = layers }
end

local function four_way(dir, entry)
    local sheets = {}
    for _, ps in pairs({ "shadow", "main", "glow" }) do
        local e = entry[ps]
        if e then
            local s = { filename = dir .. e.file, priority = "extra-high", width = e.width, height = e.height, frames = 4, shift = e.shift, scale = 0.5 }
            if ps == "shadow" then s.draw_as_shadow = true end
            if ps == "glow" then s.draw_as_glow = true; s.blend_mode = "additive" end
            sheets[#sheets + 1] = s
        end
    end
    return { sheets = sheets }
end

local KINDS = { "single", "straight_vertical", "straight_horizontal", "corner_right_down", "corner_left_down",
    "t_up", "ending_right", "ending_left" }

local stone = data.raw.wall["stone-wall"]
local prev_name = "stone-wall"
for i, t in ipairs(TIERS) do
    local name = "diggy-wall-" .. t.key
    local dir = GFX .. t.key .. "/"
    -- A tier whose renders are not installed yet is skipped (and so is the
    -- rest of the ladder above it)
    local ok, S = pcall(require, "graphics.v2.walls." .. t.key .. ".sprites")
    if not ok then break end
    local icon = { { icon = dir .. "icon.png", icon_size = 64 } }
    local description = { "diggy.wall-description", { "diggy.wall-blurb-" .. t.key },
        t.support, tostring(t.reach), tostring(t.spacing) }

    local wall = table.deepcopy(stone)
    wall.name = name
    wall.localised_description = description
    wall.icon = nil
    wall.icons = icon
    wall.minable = { mining_time = 0.3 + 0.1 * i, result = name }
    wall.max_health = t.hp
    wall.resistances = t.resistances
    wall.visual_merge_group = 100 + i -- each tier joins only its own kind
    wall.fast_replaceable_group = "wall"
    wall.next_upgrade = nil
    local pictures = {}
    for _, kind in pairs(KINDS) do pictures[kind] = picture(dir, S[kind]) end
    local fill = S.filling.main
    pictures.filling = variations(dir, fill)
    pictures.water_connection_patch = four_way(dir, S.water)
    pictures.gate_connection_patch = four_way(dir, S.gate)
    wall.pictures = pictures
    -- The gate diodes sit on the taller tiers' crowns
    for _, d in pairs({ "wall_diode_green", "wall_diode_red" }) do
        if wall[d] and wall[d].sheet then wall[d].sheet.shift = util.by_pixel(-1, -23 - 4 * i) end
    end
    if S.remnants then
        local e = S.remnants.main
        local rem = {
            type = "corpse", name = name .. "-remnants", 
            icons = icon, hidden_in_factoriopedia = true,
            flags = { "placeable-neutral", "not-on-map" },
            subgroup = "defensive-structure-remnants", order = "a-b-" .. i,
            selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } }, tile_width = 1, tile_height = 1,
            selectable_in_game = false, time_before_removed = 60 * 60 * 15,
            expires = false, final_render_layer = "remnants", remove_on_tile_placement = false,
            animation = {},
        }
        for v = 0, e.count - 1 do
            rem.animation[#rem.animation + 1] = {
                filename = dir .. e.file, width = e.width, height = e.height, x = v * e.width,
                frame_count = 1, direction_count = 1, shift = e.shift, scale = 0.5,
            }
        end
        data:extend({ rem })
        wall.corpse = rem.name
    end

    local ingredients = { { type = "item", name = t.previous, amount = 1 } }
    for _, ing in pairs(t.recipe.ingredients) do ingredients[#ingredients + 1] = ing end
    local results = { { type = "item", name = name, amount = 1 } }
    for _, r in pairs(t.recipe.results_extra or {}) do results[#results + 1] = r end

    data:extend({
        wall,
        {
            type = "item", name = name, localised_description = description,
            icons = icon, subgroup = "defensive-structure", order = "a[stone-wall]-b[diggy-" .. i .. "-" .. t.key .. "]",
            place_result = name, stack_size = 100,
            inventory_move_sound = data.raw.item["stone-wall"].inventory_move_sound,
            pick_sound = data.raw.item["stone-wall"].pick_sound,
            drop_sound = data.raw.item["stone-wall"].drop_sound,
        },
        {
            type = "recipe", name = name, enabled = false,
            categories = { t.recipe.category }, energy_required = t.recipe.energy,
            ingredients = ingredients, results = results, main_product = name,
            allow_productivity = false,
        },
        {
            type = "technology", name = name,
            localised_description = { "diggy.wall-tech-description", t.support, tostring(t.spacing),
                i == 1 and { "entity-name.stone-wall" } or { "entity-name.diggy-wall-" .. TIERS[i - 1].key } },
            icons = { { icon = dir .. "technology.png", icon_size = 256 } },
            effects = { { type = "unlock-recipe", recipe = name } },
            -- One tier at a time: each wall needs the research of the one below
            -- (the first needs the vanilla stone wall's), so no tier is skipped
            prerequisites = with(t.tech.prerequisites, { i > 1 and ("diggy-wall-" .. TIERS[i - 1].key) or "stone-wall" }),
            unit = { count = t.tech.count, time = t.tech.time, ingredients = packs(t.tech.packs) },
            order = "d-a-" .. i,
        },
    })
    -- Upgrade planner walks the ladder.
    local prev = data.raw.wall[prev_name]
    if prev then prev.next_upgrade = name end
    prev_name = name
end
