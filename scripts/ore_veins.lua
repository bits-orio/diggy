-- Ore veins materialize at dig time (ADR 0004): when a cover entity dies, the
-- tile's vein membership is computed from simplex noise seeded by the surface's
-- map seed — deterministic, so re-digging a collapsed area or comparing MTS
-- team worlds always yields identical veins. Veins never exist until dug.
--
-- The map's resource sliders (map creation: frequency, size, richness per
-- resource) shape the veins, read from the base planet's own surface so
-- every MTS team world gets the same: richness scales the amount; size and
-- frequency both scale how much of the rock an ore takes (vein width), and
-- frequency also packs the veins closer together. For oil, frequency x size
-- scales how much of the rock is oil field. All at 100% gives the veins
-- Diggy always had. The startup setting "diggy-mixed-ore" mixes the ores:
-- a vein tile then holds a seed-keyed pick of every ore that reaches it.
--
-- On the Nauvis surface the planet regions carry Nauvis's crude oil (where
-- the region has no wells of its own) and uranium: the Oil and Uranium
-- processing researches need both mined, and on a map whose Nauvis core is
-- small (Diggy 0.4.0) neither would otherwise exist anywhere.
local Simplex = require("scripts.lib.simplex")
local hash = require("scripts.lib.hash")
local planets = require("scripts.planets")
local pools = require("scripts.lib.pools")
local ore_visibility = require("scripts.ore_visibility")
local recycling_hints = require("scripts.recycling_hints")

local ore_veins = {}
local place_find -- defined below materialize

-- Hash stream ids (keep unique across all dig modules).
local S_OIL_WELL, S_MIX = 90, 96
local MIXED = settings.startup["diggy-mixed-ore"].value

local CARVE_RADIUS = settings.startup["diggy-carve-out-radius"].value
local TENDRIL_SCALE = 1 / 40

-- Oil fields: broad blobs (scale 1/60) holding sparse individual wells.
local OIL = {
    seed = 1600,
    field_scale = 1 / 60,
    field_threshold = 0.55,
    cell = 5, -- one well candidate per 5x5 tile cell
    min_depth = 120,
    -- Yield per well: (base + per_dist x distance) x (1 + distance / 400), in
    -- the engine's units (300000 = 100%). Three times the 0.4.x values (Dec
    -- 2026): 96% at 120 tiles, 135% at 200, 260% at 400.
    base = 150000,
    per_dist = 600,
}

-- The well candidate is the hash-champion of its cell: guaranteed spacing
-- with zero order-dependent checks (a "no well nearby?" entity scan would
-- depend on dig order and break cross-team determinism, ADR 0005).
local function cell_champion(seed, cx, cy)
    local best_x, best_y, best = cx, cy, -1
    for ix = cx, cx + OIL.cell - 1 do
        for iy = cy, cy + OIL.cell - 1 do
            local r = hash.roll(seed, ix, iy, S_OIL_WELL)
            if r > best then best, best_x, best_y = r, ix, iy end
        end
    end
    return best_x, best_y, best
end

local function is_well_champion(seed, tx, ty)
    local cx, cy = math.floor(tx / OIL.cell) * OIL.cell, math.floor(ty / OIL.cell) * OIL.cell
    local bx, by, own = cell_champion(seed, cx, cy)
    if bx ~= tx or by ~= ty then return false end
    -- Champions at cell borders can still touch a neighbouring cell's
    -- champion; the weaker of the pair yields (deterministic tie-break).
    for dx = -1, 1 do
        for dy = -1, 1 do
            if dx ~= 0 or dy ~= 0 then
                local nx, ny, theirs = cell_champion(seed, cx + dx * OIL.cell, cy + dy * OIL.cell)
                if math.abs(nx - tx) <= 2 and math.abs(ny - ty) <= 2 and theirs > own then
                    return false
                end
            end
        end
    end
    return true
end

-- How much of the rock is oil field, by the oil sliders' product
-- (frequency x size): the field-noise threshold that covers that share,
-- measured over 48000 samples (12.3% of the rock at 1, threshold 0.55).
local OIL_AREA = {
    { 1 / 6, 0.800 }, { 1 / 4, 0.749 }, { 1 / 3, 0.705 }, { 1 / 2, 0.644 }, { 1, 0.550 },
    { 2, 0.372 }, { 3, 0.191 }, { 4, 0.013 }, { 6, -0.358 },
}
local function oil_threshold(area)
    if area == 1 then return OIL.field_threshold end
    if area <= OIL_AREA[1][1] then return OIL_AREA[1][2] end
    for i = 2, #OIL_AREA do
        local a, b = OIL_AREA[i - 1], OIL_AREA[i]
        if area <= b[1] then
            local f = (math.log(area) - math.log(a[1])) / (math.log(b[1]) - math.log(a[1]))
            return a[2] + (b[2] - a[2]) * f
        end
    end
    return OIL_AREA[#OIL_AREA][2]
end

-- The map's sliders, per autoplace-control name: read once per planet from
-- its own surface (the one the map was created with) and kept in storage, so
-- every peer and every team world reads the same values.
local DEFAULT = { frequency = 1, size = 1, richness = 1 }
local function controls(surface)
    storage.ore_controls = storage.ore_controls or {}
    local base = planets.base(surface)
    local src = base and game.surfaces[base]
    if not (src and src.valid) then src = surface end
    local c = storage.ore_controls[src.name]
    if not c then
        c = {}
        for name, v in pairs(src.map_gen_settings.autoplace_controls or {}) do
            c[name] = { frequency = tonumber(v.frequency) or 1, size = tonumber(v.size) or 1, richness = tonumber(v.richness) or 1 }
        end
        storage.ore_controls[src.name] = c
    end
    return c
end
local function control(all, name)
    local test = storage.ore_controls_test
    return (test and test[name]) or all[name] or DEFAULT
end
ore_veins.controls = controls

-- Rarest first, so deep tendrils aren't shadowed by common ores.
local ORES = {
    { name = "uranium-ore", seed = 1500, width = 0.022, min_depth = 250, base = 300, per_dist = 2 },
    { name = "iron-ore", seed = 1100, width = 0.055, min_depth = CARVE_RADIUS + 4, base = 500, per_dist = 3.5 },
    { name = "copper-ore", seed = 1200, width = 0.050, min_depth = 40, base = 350, per_dist = 2.5 },
    { name = "coal", seed = 1300, width = 0.050, min_depth = CARVE_RADIUS + 4, base = 350, per_dist = 2 },
    { name = "stone", seed = 1400, width = 0.040, min_depth = 40, base = 300, per_dist = 2 },
}

local URANIUM = ORES[1]
local MAX_WIDTH = 0.6 -- however high the sliders, some rock stays rock

-- A planet region on the Nauvis surface also holds Nauvis's uranium, rarest
-- first like everywhere (built once per region theme).
local with_uranium = {}
local function region_ores(theme)
    local list = with_uranium[theme]
    if not list then
        list = { URANIUM }
        for _, ore in pairs(theme.ores or {}) do list[#list + 1] = ore end
        with_uranium[theme] = list
    end
    return list
end

-- What digging a tile uncovers, without creating it: kind ("well" or
-- "ore"), entity name and amount, or nil for plain floor. Pure in the map
-- seed, the tile, the sliders and the mixed-ore setting.
function ore_veins.pick(surface, tile_x, tile_y)
    local x, y = tile_x + 0.5, tile_y + 0.5
    local distance = math.sqrt(x * x + y * y)
    local seed = surface.map_gen_settings.seed
    local theme = planets.theme(surface, tile_x, tile_y)
    local on_nauvis = planets.base(surface) == "nauvis"
    local region = on_nauvis and theme and theme ~= planets.THEMES.nauvis
    local well_name, well_control = "crude-oil", "crude-oil"
    local ore_list = ORES
    if theme and theme.ores then
        well_name, well_control = theme.well, theme.well_control
        ore_list = region and region_ores(theme) or theme.ores
        if region and not well_name then well_name, well_control = "crude-oil", "crude-oil" end
    end
    local all = controls(surface)

    -- Oil is not a tendril: a broad field noise marks oil regions, and sparse
    -- seed-keyed wells scatter inside them in 2D (contour-following made
    -- wells line up in adjacent rows). Richness is its own scale — oil
    -- doesn't get the solid-ore 4x.
    if well_name and distance > OIL.min_depth then
        local c = control(all, well_control or well_name)
        local area = c.frequency * c.size
        if area > 0 and c.richness > 0 then
            local field = Simplex.d2(x * OIL.field_scale, y * OIL.field_scale, seed + OIL.seed)
            if field > oil_threshold(area)
                and is_well_champion(seed, math.floor(x), math.floor(y)) then
                local amount = math.floor((OIL.base + distance * OIL.per_dist) * (1 + distance / 400))
                if c.richness ~= 1 then amount = math.max(1, math.floor(amount * c.richness)) end
                return "well", well_name, amount
            end
        end
    end

    -- Depth pays off twice: tendrils fatten (up to ~3.5x base width) and
    -- richness grows super-linearly, so deep veins are wide and dense. The
    -- flat 2x keeps a digging-constrained economy fed (every ore tile costs
    -- digs to even reach).
    local width_mult = math.min(1 + distance / 350, 3.5)
    local richness_mult = (1 + distance / 400) * 2

    local mixed = MIXED
    if storage.ore_mixed_test ~= nil then mixed = storage.ore_mixed_test end
    local hit, reach, weights, total = false, nil, nil, 0
    for _, ore in pairs(ore_list) do
        if distance > ore.min_depth then
            local c = control(all, ore.control or ore.name)
            if c.size > 0 and c.frequency > 0 and c.richness > 0 then
                local width = ore.width * width_mult
                if c.size ~= 1 or c.frequency ~= 1 then width = math.min(MAX_WIDTH, width * c.size * c.frequency) end
                local scale = c.frequency == 1 and TENDRIL_SCALE or TENDRIL_SCALE * c.frequency
                local noise = Simplex.d2(x * scale, y * scale, seed + ore.seed)
                local inside = math.abs(noise) < width
                if inside and not mixed then
                    return "ore", ore.name, ore_veins.ore_amount(ore, distance, c.richness, richness_mult)
                end
                if mixed then
                    hit = hit or inside
                    reach = reach or {}
                    weights = weights or {}
                    reach[#reach + 1], weights[#weights + 1] = ore, width
                    total = total + width
                end
            end
        end
    end
    if hit then
        -- Mixed: any vein here makes it ore; which ore is a pick weighted
        -- by how much of the rock each ore takes at this depth
        local roll = hash.roll(seed, math.floor(x), math.floor(y), S_MIX) * total
        for i, ore in ipairs(reach) do
            roll = roll - weights[i]
            if roll <= 0 or i == #reach then
                return "ore", ore.name, ore_veins.ore_amount(ore, distance, control(all, ore.control or ore.name).richness, richness_mult)
            end
        end
    end
    return nil
end

function ore_veins.ore_amount(ore, distance, richness, richness_mult)
    local amount = math.floor((ore.base + distance * ore.per_dist) * richness_mult)
    if richness ~= 1 then amount = math.max(1, math.floor(amount * richness)) end
    return amount
end

-- First exposure of a vein: floating text for the player who dug it, never
-- chat (a busy team's chat filled with notices). Wells are scattered, so a
-- field-sized radius for them, or every well would announce itself.
local function announce(player, surface, kind, name, created)
    if not (player and player.valid) then return end
    if not settings.get_player_settings(player)["diggy-vein-notices"].value then return end
    local x, y = created.position.x, created.position.y
    if surface.count_entities_filtered { name = name, position = { x, y }, radius = kind == "well" and 12 or 1.6 } > 1 then return end
    player.create_local_flying_text {
        text = { "diggy.vein-discovered", "[entity=" .. name .. "]", created.localised_name },
        surface = surface, position = { x, y - 0.5 }, color = { 1, 0.9, 0.3 }, time_to_live = 150,
    }
end

-- Materialize the vein (if any) at a tile, for manual digs and for
-- cavern-carved tiles alike. `player` (optional, the digger) sees the notice.
function ore_veins.materialize(surface, tile_x, tile_y, player)
    local tile = surface.get_tile(tile_x, tile_y)
    if not tile.valid or pools.is_pool(tile.name) then
        return
    end
    local kind, name, amount = ore_veins.pick(surface, tile_x, tile_y)
    if kind then
        local x, y = tile_x + 0.5, tile_y + 0.5
        local created = surface.create_entity { name = name, position = { x, y }, amount = amount }
        if not created then return end
        ore_visibility.reveal(name)
        announce(player, surface, kind, name, created)
        return
    end
    local theme = planets.theme(surface, tile_x, tile_y)
    if theme and theme.finds then place_find(surface, theme, tile_x, tile_y, surface.map_gen_settings.seed) end
end

-- Starter deposits follow the richness slider of their ore too.
function ore_veins.starter_amount(surface, theme, name, amount)
    local c = control(controls(surface), (theme and theme.controls and theme.controls[name]) or name)
    if c.richness == 1 then return amount end
    return math.max(1, math.floor(amount * c.richness))
end

-- Planet "finds" keep Space Age research triggers reachable (mine a
-- volcanic rock, a vault, a stromatolite, a plant, an iceberg). Rolled on
-- opened floor that got no vein; seed-keyed like everything else.
local S_FIND = 95
function place_find(surface, theme, x, y, seed)
    for i, f in pairs(theme.finds or {}) do
        if prototypes.entity[f.name] and hash.roll(seed, x, y, S_FIND + i) < f.chance then
            -- Big finds (a vault) sit embedded in the rock around the tile.
            local pos = f.embed and { x + 0.5, y + 0.5 } or surface.find_non_colliding_position(f.name, { x + 0.5, y + 0.5 }, 2, 0.5)
            local found = pos and surface.create_entity { name = f.name, position = pos }
            if found and f.name == "fulgoran-ruin-vault" then recycling_hints.on_vault(surface, found) end
            return
        end
    end
end
ore_veins.place_find = place_find

-- Only a player's own dig shows a notice; ore an enemy or a machine uncovers
-- is placed all the same, quietly.
function ore_veins.on_dig(dig)
    local player = dig.player_index and game.get_player(dig.player_index) or nil
    ore_veins.materialize(dig.surface, math.floor(dig.position.x), math.floor(dig.position.y), player)
end

return ore_veins
