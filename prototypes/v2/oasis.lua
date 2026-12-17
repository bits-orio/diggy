-- Sanctuaries become oases blessed by the ancients. Their
-- floor is a plaza of worn flagstones with gold-inlaid sigils and moss in the
-- joints; monoliths with glowing runes and broken columns stand around a
-- carved basin at the pool. All art is rendered in Blender (media folder
-- oasis/blender: tiles.py, props.py, post.py, transitions.py).
local G = "__diggy__/graphics/v2/oasis/"
local S = require("prototypes.v2.oasis-sprites")

-- ── the floor ─────────────────────────────────────────────────────────────
-- Built on refined concrete's tile so the edge pieces, water and void
-- transitions follow vanilla conventions; the curb overlay is recoloured to
-- gilded sandstone and the masks are vanilla's. Not minable, not placeable.
local tile = table.deepcopy(data.raw.tile["refined-concrete"])
tile.name = "diggy-oasis-flagstone"
tile.order = "z[diggy]-o[oasis]"
tile.minable = nil
tile.placeable_by = nil
tile.can_be_part_of_blueprint = false
tile.allows_being_covered = false -- v4: no concrete, landfill or other tile goes over it
tile.check_collision_with_entities = true
tile.default_cover_tile = nil
tile.layer = 21
tile.walking_speed_modifier = 1.3
tile.decorative_removal_probability = 1
tile.map_color = { r = 176, g = 146, b = 92 }
tile.icon = G .. "flagstone-icon.png"
tile.icon_size = 64
tile.icons = nil
local tv = tile.variants
tv.material_background = { picture = G .. "flagstone.png", count = 8, scale = 0.5 }
tv.material_light = { picture = G .. "flagstone-light.png", count = 8, scale = 0.5 }
local ov = tv.transition.overlay_layout
for part, file in pairs({ inner_corner = "inner-corner", outer_corner = "outer-corner", side = "side",
    u_transition = "u", o_transition = "o" }) do
    ov[part].spritesheet = G .. "flagstone-" .. file .. ".png"
end
data:extend({ tile })

-- ── props ─────────────────────────────────────────────────────────────────
local GLOW_SEQ = { 1, 2, 3, 4, 5, 6, 7, 8, 8, 8, 7, 6, 5, 4, 3, 2, 1, 1, 1, 1 }
local SPEED = 0.12

local function layer(file, d, extra)
    local l = { filename = G .. file, width = d.width, height = d.height, shift = d.shift, scale = 0.5,
        animation_speed = SPEED }
    for k, v in pairs(extra or {}) do l[k] = v end
    return l
end

-- One animated variation: the prop and its shadow held still, the rune glow
-- breathing slowly (additive, and drawn as glow so it lights up the dark).
local function variation(name)
    local d = S[name]
    local layers = {
        layer(name .. ".png", d.main, { repeat_count = #GLOW_SEQ }),
        layer(name .. "-shadow.png", d.shadow, { repeat_count = #GLOW_SEQ, draw_as_shadow = true }),
    }
    if d.glow then
        layers[#layers + 1] = layer(name .. "-glow.png", d.glow, {
            frame_count = 8, line_length = 8, frame_sequence = GLOW_SEQ,
            blend_mode = "additive", draw_as_glow = true,
        })
    end
    return { layers = layers }
end

local function prop(name, size, variants)
    local anims = {}
    for _, v in pairs(variants) do anims[#anims + 1] = variation(v) end
    return {
        type = "simple-entity-with-owner",
        name = name,
        localised_description = { "diggy.oasis-prop-description" },
        icon = G .. "flagstone-icon.png",
        icon_size = 64,
        flags = { "placeable-neutral", "not-blueprintable", "not-deconstructable", "not-rotatable", "not-flammable",
            "not-upgradable", "no-copy-paste" },
        hidden = true,
        max_health = 100000,
        resistances = {
            { type = "physical", percent = 100 }, { type = "explosion", percent = 100 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 100 }, { type = "impact", percent = 100 }, { type = "laser", percent = 100 },
            { type = "electric", percent = 100 }, { type = "poison", percent = 100 },
        },
        collision_box = { { -size, -size }, { size, size } },
        selection_box = { { -size - 0.1, -size - 0.1 }, { size + 0.1, size + 0.1 } },
        render_layer = "object",
        random_variation_on_create = true,
        animations = anims,
        map_color = { r = 0.55, g = 0.85, b = 0.75 },
    }
end

data:extend({
    prop("diggy-oasis-monolith", 0.85, { "monolith-1", "monolith-2" }),
    prop("diggy-oasis-column", 0.7, { "column-1", "column-2" }),
})

-- ── the reliquary: the oasis's golden loot chest ──────────────────────────
-- Indestructible and not minable (the script also sets destructible=false);
-- once emptied it stays as part of the shrine.
local rq = S["reliquary"]
data:extend({
    {
        type = "container",
        name = "diggy-oasis-reliquary",
        icon = G .. "reliquary-icon.png",
        icon_size = 64,
        flags = { "placeable-neutral", "not-blueprintable", "not-deconstructable", "not-rotatable", "not-flammable",
            "not-upgradable", "no-copy-paste" },
        hidden = true,
        max_health = 100000,
        resistances = {
            { type = "physical", percent = 100 }, { type = "explosion", percent = 100 }, { type = "fire", percent = 100 },
            { type = "acid", percent = 100 }, { type = "impact", percent = 100 }, { type = "laser", percent = 100 },
            { type = "electric", percent = 100 }, { type = "poison", percent = 100 },
        },
        collision_box = { { -0.45, -0.3 }, { 0.45, 0.3 } },
        selection_box = { { -0.55, -0.45 }, { 0.55, 0.4 } },
        inventory_size = 16,
        open_sound = { filename = "__base__/sound/metallic-chest-open.ogg", volume = 0.6 },
        close_sound = { filename = "__base__/sound/metallic-chest-close.ogg", volume = 0.6 },
        picture = {
            layers = {
                { filename = G .. "reliquary.png", width = rq.main.width, height = rq.main.height, shift = rq.main.shift, scale = 0.5 },
                { filename = G .. "reliquary-shadow.png", width = rq.shadow.width, height = rq.shadow.height, shift = rq.shadow.shift,
                    scale = 0.5, draw_as_shadow = true },
                { filename = G .. "reliquary-glow.png", width = rq.glow.width, height = rq.glow.height, shift = rq.glow.shift, scale = 0.5,
                    x = rq.glow.width * 6, blend_mode = "additive", draw_as_glow = true },
            },
        },
        map_color = { r = 0.95, g = 0.75, b = 0.3 },
    },
})

-- ── the basin around the pool: script-drawn (it has no footprint) ─────────
local b = S["basin"]
data:extend({
    { type = "sprite", name = "diggy-oasis-basin", filename = G .. "basin.png", width = b.main.width,
        height = b.main.height, shift = b.main.shift, scale = 0.5 },
    { type = "sprite", name = "diggy-oasis-basin-shadow", filename = G .. "basin-shadow.png", width = b.shadow.width,
        height = b.shadow.height, shift = b.shadow.shift, scale = 0.5 },
    { type = "animation", name = "diggy-oasis-basin-glow", filename = G .. "basin-glow.png", width = b.glow.width,
        height = b.glow.height, shift = b.glow.shift, scale = 0.5, frame_count = 8, line_length = 8,
        frame_sequence = GLOW_SEQ, blend_mode = "additive", draw_as_glow = true },
})

-- ── ambience: water lapping in the basin ──────────────────────────────────
local laps = {}
for i = 1, 10 do laps[i] = { filename = "__base__/sound/world/water/waterlap-" .. i .. ".ogg", volume = 1.0 } end
data:extend({
    { type = "sound", name = "diggy-oasis-water", variations = laps, audible_distance_modifier = 1.0 },
})
-- ...and birds: an oasis is alive, even underground
local birds = {}
for i = 1, 6 do birds[i] = { filename = "__base__/sound/world/day/world-tree-birds-day-" .. i .. ".ogg", volume = 0.55 } end
data:extend({
    { type = "sound", name = "diggy-oasis-birds", variations = birds, audible_distance_modifier = 1.0 },
})
