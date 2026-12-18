-- A sanctuary room is an oasis blessed by the ancients.
-- caverns.lua carves the room and registers it as protected for good; this
-- module sizes and dresses it. Everything here runs once, when the oasis is
-- breached (generation time); the only runtime handler is the rare ambience.
--
--   * size grows with depth (the reward for dangerous ground): four tiers,
--     radius 18..44, shrine kept compact in the middle, the rest open floor;
--   * floor: a pool at the centre, a ring of moss, then ancient flagstones to
--     the very edge. The flagstone IS the protected area: no collapse on it,
--     the tile cannot be mined or covered, and nothing needs pillars there;
--   * a carved basin with four pump slips (an offshore pump fits at N, E, S, W),
--     monoliths hugging it, broken columns at the rim;
--   * one golden reliquary with seed-keyed, tier-scaled loot of raised quality;
--   * from tier 2 on, guards sit in pockets of rock around the hall (caverns.lua
--     builds them from oasis.guard_plan; they are ordinary enemies).
--
--   oasis.build(surface, cx, cy, radius, seed)   called by caverns for sanctuaries
--   oasis.carve(world, surface, cx, cy, radius, force)   bulk carve of the hall
--   oasis.tier(cx, cy), oasis.radius(seed, cx, cy), oasis.fits(...), oasis.guard_plan(...)
-- Filming scenes live in oasis_demo.lua.
local hash = require("scripts.lib.hash")
local mirror = require("scripts.lib.mirror")
local planets = require("scripts.planets")
local collapse = require("scripts.collapse")
local ore_veins = require("scripts.ore_veins")

local oasis = {}
local OASIS_BUS
local ORE_PER_TICK = 150

oasis.TILE = "diggy-oasis-flagstone"
oasis.MONOLITH = "diggy-oasis-monolith"
oasis.COLUMN = "diggy-oasis-column"
oasis.CHEST = "diggy-oasis-reliquary"
local S_MOSS, S_PROP, S_SIZE = 190, 192, 193
local S_GUARD, S_LOOT = 194, 200 -- 200..299 loot streams

collapse.SPARED_NAMES[oasis.MONOLITH] = true
collapse.SPARED_NAMES[oasis.COLUMN] = true

-- Depth is distance from spawn, the measure rooms, nests and treasure use.
-- r: hall radius range; types/count: chest item types and per-type count;
-- quality: weighted; guards: pockets around the rim (count, pocket radius,
-- spawners and worms per pocket).
oasis.TIERS = {
    { min = 180, r = { 18, 22 }, types = { 2, 4 }, count = { 1, 4 },
        quality = { { "uncommon", 6 }, { "rare", 4 } },
        guards = { n = 0 } },
    { min = 350, r = { 23, 29 }, types = { 3, 5 }, count = { 2, 8 },
        quality = { { "uncommon", 1 }, { "rare", 6 }, { "epic", 3 } },
        guards = { n = 2, r = 3, spawners = 1, worms = 2 } },
    { min = 600, r = { 30, 36 }, types = { 4, 6 }, count = { 5, 18 },
        quality = { { "rare", 3 }, { "epic", 6 }, { "legendary", 1 } },
        guards = { n = 4, r = 4, spawners = 2, worms = 3 } },
    { min = 900, r = { 37, 44 }, types = { 6, 8 }, count = { 14, 40 },
        quality = { { "epic", 55 }, { "legendary", 45 } },
        guards = { n = 6, r = 4, spawners = 2, worms = 4 } },
}
oasis.force_tier = nil -- demos pin a tier at any depth
oasis.legacy = false -- the round-1 layout, for before/after films

function oasis.tier(cx, cy)
    if oasis.force_tier then return oasis.force_tier end
    local depth = math.sqrt(cx * cx + cy * cy)
    local t = 1
    for i, tier in ipairs(oasis.TIERS) do
        if depth >= tier.min then t = i end
    end
    return t
end

function oasis.available()
    return prototypes.tile[oasis.TILE] ~= nil and prototypes.entity[oasis.MONOLITH] ~= nil
        and prototypes.entity[oasis.CHEST] ~= nil
end

-- Radius of an oasis, seed-keyed within its depth tier.
function oasis.radius(seed, cx, cy)
    local r = oasis.TIERS[oasis.tier(cx, cy)].r
    return hash.range(seed, cx, cy, S_SIZE, r[1], r[2])
end

-- Largest hall (plus guard pockets and a wall of rock) any tier can ask for.
local function footprint(radius, tier)
    local g = oasis.TIERS[tier].guards
    return radius + (g.n > 0 and (g.r * 2 + 4) or 0)
end

-- Can an oasis of this radius open here? Not within another oasis (halls,
-- guard rings and an 8 tile wall of rock apart) and not over more than 15% of
-- already open ground (a hall is a fresh breach, never a stamp over an old
-- cave or a neighbouring room). Big halls open only on deeper, emptier ground,
-- so they stay rare: the sanctuary roll itself is 8 in 103 of rooms.
function oasis.fits(surface, cx, cy, radius)
    local mine = footprint(radius, oasis.tier(cx, cy))
    for _, o in pairs(storage.oasis_rooms or {}) do
        if o.surface_index == surface.index then
            local dx, dy = cx + 0.5 - o.x, cy + 0.5 - o.y
            local reach = mine + (o.reach or o.r) + 8
            if dx * dx + dy * dy < reach * reach then return false end
        end
    end
    local open = surface.count_tiles_filtered { position = { cx + 0.5, cy + 0.5 }, radius = radius,
        name = "out-of-map", invert = true }
    return open <= 0.15 * math.pi * radius * radius
end

-- Pockets of rock around the hall for guards (tier 2 and up): seed-keyed
-- angles, each 3 tiles of rock beyond the rim.
function oasis.guard_plan(cx, cy, radius, seed)
    local g = oasis.TIERS[oasis.tier(cx, cy)].guards
    local plan = {}
    if g.n == 0 then return plan end
    local base = hash.roll(seed, cx, cy, S_GUARD) * 2 * math.pi
    for k = 1, g.n do
        local a = base + (k - 1) * 2 * math.pi / g.n + (hash.roll(seed, cx, cy, S_GUARD + k) - 0.5) * 0.5
        local d = radius + 3 + g.r + 0.5
        plan[#plan + 1] = { x = math.floor(cx + math.cos(a) * d), y = math.floor(cy + math.sin(a) * d),
            r = g.r, spawners = g.spawners, worms = g.worms }
    end
    return plan
end

-- ── generation ────────────────────────────────────────────────────────────
local function stamp(label, prof, extra)
    prof.stop()
    log { "", "OASIS_GEN ", label, " ", extra or "", " ", prof }
end

-- Bulk carve of the hall: one entity query instead of one per tile, chunks
-- woken first. Returns the rim tiles (for the frontier) and the number of
-- tiles that were void. The floor itself is laid by build().
function oasis.carve(world, surface, cx, cy, radius, force)
    local prof = helpers.create_profiler()
    local r2 = radius * radius
    for kx = math.floor((cx - radius) / 32), math.floor((cx + radius) / 32) do
        for ky = math.floor((cy - radius) / 32), math.floor((cy + radius) / 32) do
            local nx = math.max(kx * 32, math.min(cx, kx * 32 + 31))
            local ny = math.max(ky * 32, math.min(cy, ky * 32 + 31))
            if (nx - cx) ^ 2 + (ny - cy) ^ 2 <= r2 then world.carve_tile(surface, nx, ny, force, true) end
        end
    end
    local voids = surface.count_tiles_filtered { position = { cx + 0.5, cy + 0.5 }, radius = radius, name = "out-of-map" }
    for _, e in pairs(surface.find_entities_filtered {
        area = { { cx - radius, cy - radius }, { cx + radius + 1, cy + radius + 1 } }, name = planets.wall_names() }) do
        local x, y = math.floor(e.position.x), math.floor(e.position.y)
        if (x - cx) ^ 2 + (y - cy) ^ 2 <= r2 then
            e.destroy() -- no event fires: tell the mirror
            mirror.set_rock(surface, { x = x, y = y }, false)
        end
    end
    local rim = {}
    for x = cx - radius, cx + radius do
        for y = cy - radius, cy + radius do
            local dx, dy = x - cx, y - cy
            if dx * dx + dy * dy <= r2 and ((dx + 1) ^ 2 + dy * dy > r2 or (dx - 1) ^ 2 + dy * dy > r2
                    or dx * dx + (dy + 1) ^ 2 > r2 or dx * dx + (dy - 1) ^ 2 > r2) then
                rim[#rim + 1] = { x, y }
            end
        end
    end
    stamp("carve", prof, "r=" .. radius .. " tiles=" .. math.floor(math.pi * r2) .. " rim=" .. #rim)
    return rim, voids
end

-- The basin sprite is drawn for a pool of radius 3.2; the pool is always full size now.
local function pool_radius(radius)
    if not oasis.legacy then return 3.2 end
    return radius >= 10 and 3.2 or 2.5
end

-- Pool, moss, then flagstones out to the carved edge: the flagstone tiles ARE
-- the oasis's protected area (the disc of radius `radius`).
local function tiles_for(surface, cx, cy, radius, seed)
    local tiles = {}
    local pr = pool_radius(radius)
    local moss_r = pr * 1.45
    for x = cx - radius, cx + radius do
        for y = cy - radius, cy + radius do
            local dx, dy = x - cx, y - cy
            local d2 = dx * dx + dy * dy
            if d2 <= radius * radius then
                local d = math.sqrt(d2)
                local name
                if d <= pr * 1.13 then -- under the basin's inner lip
                    name = "water"
                elseif d <= moss_r + hash.roll(seed, x, y, S_MOSS) * 0.9 then
                    name = "grass-" .. hash.range(seed, x, y, S_MOSS + 1, 1, 2)
                elseif oasis.legacy and d >= radius - 0.6 - hash.roll(seed, x, y, 191) * 1.3 then
                    name = planets.floor(surface, seed, x, y)
                else
                    name = oasis.TILE
                end
                tiles[#tiles + 1] = { name = name, position = { x, y } }
            end
        end
    end
    return tiles
end

local function draw(surface, ids, what)
    what.surface = surface
    local kind = what.kind
    what.kind = nil
    local obj = kind == "animation" and rendering.draw_animation(what) or rendering.draw_sprite(what)
    if obj then ids[#ids + 1] = obj.id end
end

local function light(surface, ids, pos, scale, color, intensity)
    local o = rendering.draw_light { sprite = "utility/light_medium", surface = surface, target = pos,
        scale = scale, color = color, intensity = intensity, minimum_darkness = 0 }
    if o then ids[#ids + 1] = o.id end
end

local function place_prop(surface, name, pos, ids)
    local spot = surface.find_non_colliding_position(name, pos, 2.5, 0.5)
    if not spot then return nil end
    local e = surface.create_entity { name = name, position = spot, force = "neutral" }
    if not e then return nil end
    e.destructible = false
    e.minable_flag = false
    e.operable = false
    -- The round-1 props held up the roof; now the whole oasis is protected and they are decoration
    if oasis.legacy then require("scripts.lib.mirror").support_added(e) end
    local teal = { r = 0.25, g = 1, b = 0.8 }
    if name == oasis.MONOLITH then
        light(surface, ids, { spot.x, spot.y - 1.5 }, 1.4, teal, 0.55)
    else
        light(surface, ids, { spot.x, spot.y - 0.6 }, 0.8, teal, 0.4)
    end
    return e
end

-- ── the reliquary's loot ──────────────────────────────────────────────────
-- {name, unit, cap, first tier, last tier}: count = tier count range * unit,
-- at most cap. Only items that exist in this game are used.
local LOOT = {
    { "speed-module", 1, 4, 1, 2 }, { "productivity-module", 1, 4, 1, 2 }, { "efficiency-module", 1, 4, 1, 2 },
    { "quality-module", 1, 4, 1, 2 },
    { "construction-robot", 2, 12, 1, 3 }, { "logistic-robot", 2, 12, 1, 3 },
    { "solar-panel", 2, 16, 1, 3 }, { "accumulator", 2, 16, 1, 3 },
    { "advanced-circuit", 5, 60, 1, 2 }, { "piercing-rounds-magazine", 5, 60, 1, 2 },
    { "laser-turret", 1, 4, 1, 3 }, { "electric-engine-unit", 2, 20, 1, 2 },
    { "speed-module-2", 1, 6, 2, 3 }, { "productivity-module-2", 1, 6, 2, 3 }, { "efficiency-module-2", 1, 6, 2, 3 },
    { "quality-module-2", 1, 6, 2, 3 },
    { "processing-unit", 3, 60, 2, 4 }, { "low-density-structure", 3, 60, 2, 4 },
    { "uranium-rounds-magazine", 5, 60, 2, 4 }, { "roboport", 1, 4, 2, 4 }, { "electric-furnace", 1, 6, 2, 3 },
    { "speed-module-3", 1, 8, 3, 4 }, { "productivity-module-3", 1, 8, 3, 4 }, { "efficiency-module-3", 1, 8, 3, 4 },
    { "quality-module-3", 1, 8, 3, 4 },
    { "beacon", 1, 4, 3, 4 }, { "assembling-machine-3", 1, 6, 3, 4 }, { "exoskeleton-equipment", 1, 2, 3, 4 },
    { "personal-roboport-equipment", 1, 3, 3, 4 }, { "rocket-control-unit", 3, 60, 4, 4 },
    { "battery-mk2-equipment", 1, 4, 3, 4 }, { "energy-shield-mk2-equipment", 1, 2, 3, 4 },
    { "construction-robot", 3, 40, 4, 4 }, { "logistic-robot", 3, 40, 4, 4 },
    { "solar-panel", 4, 48, 4, 4 }, { "accumulator", 4, 48, 4, 4 },
}

-- Fill the chest: seed-keyed (the chest's position keys the rolls), so every
-- MTS team world holds identical loot. Quality only where it exists.
function oasis.fill_chest(chest, seed, cx, cy, tier_index)
    local tier = oasis.TIERS[tier_index]
    local pool = {}
    for _, e in pairs(LOOT) do
        if e[4] <= tier_index and tier_index <= e[5] and prototypes.item[e[1]] then pool[#pool + 1] = e end
    end
    local quality_ok = prototypes.quality and prototypes.quality["rare"] ~= nil
    local want = hash.range(seed, cx, cy, S_LOOT, tier.types[1], tier.types[2])
    local total = 0
    for _, q in pairs(tier.quality) do total = total + q[2] end
    local given = {}
    local out = {}
    for i = 1, want do
        if #pool == 0 then break end
        local pick = hash.range(seed, cx, cy, S_LOOT + 10 + i, 1, #pool)
        local e = table.remove(pool, pick)
        local n = hash.range(seed, cx, cy, S_LOOT + 40 + i, tier.count[1], tier.count[2]) * e[2]
        n = math.min(n, e[3])
        if tier_index == 1 then n = math.min(n, 4) end -- tier 1: 1 to 4 of each
        local quality = "normal"
        if quality_ok then
            local roll = hash.roll(seed, cx, cy, S_LOOT + 70 + i) * total
            for _, q in pairs(tier.quality) do
                roll = roll - q[2]
                if roll <= 0 then quality = q[1] break end
            end
        else
            n = math.ceil(n * 1.5)
        end
        chest.insert { name = e[1], count = n, quality = quality ~= "normal" and quality or nil }
        out[#out + 1] = quality .. " " .. e[1] .. " x" .. n
        given[#given + 1] = e[1]
    end
    return out
end

-- Dress a freshly carved sanctuary room. Returns the room's decoration record.
function oasis.build(surface, cx, cy, radius, seed)
    local prof = helpers.create_profiler()
    local tier_index = oasis.tier(cx, cy)
    local tiles = tiles_for(surface, cx, cy, radius, seed)
    surface.set_tiles(tiles)
    stamp("set_tiles", prof)
    prof = helpers.create_profiler()
    mirror.set_tiles(surface, tiles)
    stamp("mirror", prof)
    prof = helpers.create_profiler()
    -- The carve skipped the veins (they would end up under water); lay them on
    -- the dry flagstones now, only in the outer band so the middle stays clear
    if not oasis.legacy then
        local band, list = radius * 0.78, {}
        for _, t in pairs(tiles) do
            local dx, dy = t.position[1] - cx, t.position[2] - cy
            if t.name == oasis.TILE and dx * dx + dy * dy > band * band then list[#list + 1] = t.position end
        end
        -- Materialising ore costs about 25 us a tile: spread it over ticks (a bounded
        -- storage queue; the stepper sleeps when it is empty)
        storage.oasis_ore = storage.oasis_ore or {}
        storage.oasis_ore[#storage.oasis_ore + 1] = { surface_index = surface.index, tiles = list, next = 1 }
        if OASIS_BUS then OASIS_BUS.wake("oasis-ore") end
    end
    stamp("tiles", prof, "tiles=" .. #tiles)
    prof = helpers.create_profiler()

    local ids, props = {}, {}
    local c = { cx + 0.5, cy + 0.5 }
    local pr = pool_radius(radius)
    local k = pr / 3.2
    draw(surface, ids, { sprite = "diggy-oasis-basin-shadow", target = c, x_scale = k, y_scale = k,
        tint = { r = 0, g = 0, b = 0, a = 0.55 }, render_layer = "lower-object" })
    draw(surface, ids, { sprite = "diggy-oasis-basin", target = c, x_scale = k, y_scale = k,
        render_layer = "lower-object-above-shadow" })
    draw(surface, ids, { kind = "animation", animation = "diggy-oasis-basin-glow", target = c, x_scale = k, y_scale = k,
        animation_speed = 0.12, render_layer = "lower-object-above-shadow" })
    light(surface, ids, c, pr * 1.6, { r = 1, g = 0.85, b = 0.55 }, 0.6)
    light(surface, ids, c, pr * 0.9, { r = 0.3, g = 0.9, b = 1 }, 0.5)

    -- Shrine: four monoliths hugging the basin (diagonals, so the four pump
    -- slips on the axes stay clear); broken columns stand at the rim, against
    -- the rock, more of them in bigger halls. Positions are seed-keyed.
    local slots = {}
    if oasis.legacy then
        slots = radius >= 9
            and { { 45, oasis.MONOLITH }, { 135, oasis.MONOLITH }, { 225, oasis.MONOLITH }, { 315, oasis.MONOLITH },
                { 0, oasis.COLUMN }, { 180, oasis.COLUMN }, { 90, oasis.COLUMN } }
            or { { 135, oasis.MONOLITH }, { 315, oasis.MONOLITH }, { 45, oasis.COLUMN } }
    else
        for _, a in pairs({ 45, 135, 225, 315 }) do slots[#slots + 1] = { a, oasis.MONOLITH } end
        local n = 3 + 2 * (tier_index - 1)
        local base = hash.roll(seed, cx, cy, S_PROP + 20) * 360
        for j = 1, n do slots[#slots + 1] = { base + (j - 1) * 360 / n, oasis.COLUMN, true } end
    end
    local ring = oasis.legacy and (pr * 1.35 + 1.4 + radius - 1.6) / 2 or (pr * 1.35 + 1.7)
    for i, slot in pairs(slots) do
        local keep = slot[2] == oasis.MONOLITH or hash.roll(seed, cx, cy, S_PROP + i) < 0.85
        if keep then
            local a = math.rad(slot[1] + (hash.roll(seed, cx, cy, S_PROP + 10 + i) - 0.5) * 16)
            local r = ring + (slot[2] == oasis.COLUMN and 0.6 or 0)
            if slot[3] then r = radius - 2.6 end
            local e = place_prop(surface, slot[2], { c[1] + math.cos(a) * r, c[2] + math.sin(a) * r }, ids)
            if e then props[#props + 1] = e.unit_number end
        end
    end
    -- The reliquary, on a seed-chosen diagonal just beyond the monoliths
    local chest_loot
    if not oasis.legacy then
        local a = math.rad(45 + 90 * hash.range(seed, cx, cy, S_PROP + 30, 0, 3))
        local px, py = math.floor(c[1] + math.cos(a) * (ring + 3.1)) + 0.5, math.floor(c[2] + math.sin(a) * (ring + 3.1)) + 0.5
        local spot = surface.find_non_colliding_position(oasis.CHEST, { px, py }, 3, 0.5)
        local chest = spot and surface.create_entity { name = oasis.CHEST, position = spot, force = "neutral" }
        if chest then
            chest.destructible = false
            chest.minable_flag = false
            light(surface, ids, { spot.x, spot.y - 0.3 }, 0.9, { r = 1, g = 0.8, b = 0.35 }, 0.5)
            chest_loot = oasis.fill_chest(chest, seed, cx, cy, tier_index)
            props[#props + 1] = chest.unit_number
            log("OASIS_LOOT tier=" .. tier_index .. " at " .. cx .. "," .. cy .. ": " .. table.concat(chest_loot, "; "))
        end
    end
    -- A few fish in the pool
    for _, o in pairs({ { 0.3, 0.2 }, { -0.8, -0.6 }, { 1.1, -0.9 } }) do
        surface.create_entity { name = "fish", position = { c[1] + o[1], c[2] + o[2] } }
    end
    storage.oasis_rooms = storage.oasis_rooms or {}
    table.insert(storage.oasis_rooms, { surface_index = surface.index, x = c[1], y = c[2], r = radius,
        reach = footprint(radius, tier_index), tier = tier_index })
    stamp("shrine", prof, "tier=" .. tier_index)
    return { render_ids = ids, props = props, loot = chest_loot }
end

-- Ambience: water laps in the basin and birdsong for anyone standing near
-- an oasis (a per-player sound, not game state). Rare tick, early exit.
local function ambience(event)
    local rooms = storage.oasis_rooms
    if not rooms or #rooms == 0 then return end
    local birds = (event.tick / 53) % 3 == 1
    for _, player in pairs(game.connected_players) do
        local p = player.position
        for _, o in pairs(rooms) do
            if o.surface_index == player.surface.index then
                local dx, dy = p.x - o.x, p.y - o.y
                local reach = (math.min(o.r, 24) + 14)
                if dx * dx + dy * dy < reach * reach then
                    player.play_sound { path = "diggy-oasis-water", position = { o.x, o.y } }
                    if birds then
                        player.play_sound { path = "diggy-oasis-birds", position = { o.x + 4, o.y - 3 } }
                    end
                end
            end
        end
    end
end

function oasis.wake(key) if OASIS_BUS then OASIS_BUS.wake(key) end end
function oasis.sleep(key) if OASIS_BUS then OASIS_BUS.sleep(key) end end

local function ore_step()
    local q = storage.oasis_ore
    local job = q and q[1]
    if not job then
        if OASIS_BUS then OASIS_BUS.sleep("oasis-ore") end
        return
    end
    local surface = game.surfaces[job.surface_index]
    local last = math.min(job.next + ORE_PER_TICK - 1, #job.tiles)
    if surface and surface.valid then
        for i = job.next, last do
            local p = job.tiles[i]
            ore_veins.materialize(surface, p[1], p[2])
        end
    end
    job.next = last + 1
    if job.next > #job.tiles then table.remove(q, 1) end
end

function oasis.register(bus)
    OASIS_BUS = bus
    bus.init(function()
        storage.oasis_rooms = storage.oasis_rooms or {}
    end)
    bus.tick(ore_step, "oasis-ore")
    bus.tick(function() oasis.caverns.guard_step() end, "oasis-guards")
    bus.nth(53, ambience)
    oasis.demo_register(bus) -- filming scenes: dormant (no tick handler) until a demo runs
end

require("scripts.v2.oasis_demo")(oasis)
return oasis
