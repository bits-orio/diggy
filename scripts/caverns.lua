-- Caverns (ADR 0006): a dig's seed-keyed roll can breach a tunnel that snakes
-- outward, sometimes ending in a room with a depth-gated personality. Carved
-- tiles materialize veins and chart, but per-tile spawn/treasure rolls are
-- skipped — the room's contents are the sole source of its danger and loot.
local hash = require("scripts.lib.hash")
local mirror = require("scripts.lib.mirror")
local world = require("scripts.world")
local treasure = require("scripts.treasure")
local dig_spawner = require("scripts.dig_spawner")
local collapse = require("scripts.collapse")
local pop_text = require("scripts.pop_text")
local oasis = require("scripts.v2.oasis")
local planets = require("scripts.planets")

local caverns = {}
oasis.caverns = caverns -- the oasis steps its guard pockets through caverns.guard_step


function caverns.on_init()
    storage.cavern_rooms = storage.cavern_rooms or {}
    storage.cavern_worms = storage.cavern_worms or {}
    storage.cavern_countdowns = storage.cavern_countdowns or {}
    storage.next_cavern_id = storage.next_cavern_id or 1
end

-- No collapse can trigger inside a room while its worms live — and none
-- while its countdown runs: the countdown IS the grace period, and its
-- expiry (sparse_collapse, live re-checked) is the only judge of that
-- ceiling. Without this, placing one wall mid-countdown re-evaluated the
-- room straight into 2.5-second pendings, stealing the time.
collapse.protection_check = function(surface, x, y)
    for _, room in pairs(storage.cavern_rooms or {}) do
        if room.protected and room.surface_index == surface.index then
            local dx, dy = x - room.cx, y - room.cy
            if room.kind == "sanctuary" then
                -- Exactly the flagstone disc (a 2x2 cell counts if any of its tiles is in it)
                local r2 = room.radius * room.radius
                if (dx * dx + dy * dy <= r2) or ((dx + 1) ^ 2 + dy * dy <= r2) or (dx * dx + (dy + 1) ^ 2 <= r2)
                    or ((dx + 1) ^ 2 + (dy + 1) ^ 2 <= r2) then
                    return true
                end
            elseif dx * dx + dy * dy <= (room.radius + 2) * (room.radius + 2) then
                return true
            end
        end
    end
    for _, cd in pairs(storage.cavern_countdowns or {}) do
        if cd.surface_index == surface.index then
            local r = cd.radius or 16
            local dx, dy = x - cd.cx, y - cd.cy
            if dx * dx + dy * dy <= r * r then
                return true
            end
        end
    end
    return false
end

-- Hash stream ids (keep unique across all dig modules).
local S_TRIGGER, S_DIR, S_LEN, S_TURN = 40, 41, 42, 43
local S_ROOM, S_RADIUS, S_TYPE, S_CONTENT = 44, 45, 46, 47

local MIN_DEPTH = 30 -- never breach a cavern right at the carve-out
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

-- Room personalities by minimum depth; weights picked per seed-keyed roll.
local ROOM_TYPES = {
    { kind = "empty", min_depth = 0, weight = 50 },
    { kind = "nest", min_depth = 75, weight = 30 },
    { kind = "hoard", min_depth = 140, weight = 15 },
    { kind = "sanctuary", min_depth = 180, weight = 8 },
}

-- Carving delegates to world.carve_tile (entity removal + void→floor + vein),
-- records each tile for frontier advance, and separately records tiles that
-- actually OPENED (void→floor) — only those owe ceiling debt; overlap with
-- already-open space must never double-charge (it once stacked cells to 9+,
-- beyond any pillar's reach).
local function carve_tile(surface, x, y, force, carved, skip_vein, opened)
    if world.carve_tile(surface, x, y, force, skip_vein) and opened then
        opened[#opened + 1] = { x, y }
    end
    carved[#carved + 1] = { x, y }
end

local function carve_disc(surface, cx, cy, radius, force, carved, skip_vein, opened)
    for x = cx - radius, cx + radius do
        for y = cy - radius, cy + radius do
            local dx, dy = x - cx, y - cy
            if dx * dx + dy * dy <= radius * radius then
                carve_tile(surface, x, y, force, carved, skip_vein, opened)
            end
        end
    end
end

-- Spawn `count` worms scattered across the room; returns their unit_numbers.
-- Every non-sanctuary room keeps at least one guardian — its death is what
-- arms the ceiling, so an unguarded pre-collapse can never greet a breach.
local function spawn_worms(surface, cx, cy, radius, seed, count)
    local tier = dig_spawner.tier_for(game.forces.enemy.get_evolution_factor(surface))
    local center = { cx + 0.5, cy + 0.5 }
    local worm_ids = {}
    for i = 1, count do
        local target = {
            cx + 0.5 + hash.range(seed, cx, cy, S_CONTENT + 50 + i, -radius + 2, radius - 2),
            cy + 0.5 + hash.range(seed, cx, cy, S_CONTENT + 60 + i, -radius + 2, radius - 2),
        }
        local spot = surface.find_non_colliding_position(tier.worm, target, 4, 0.5)
            or surface.find_non_colliding_position(tier.worm, center, radius, 0.5)
        if spot then
            local worm = surface.create_entity { name = tier.worm, position = spot, force = "enemy" }
            if worm then worm_ids[#worm_ids + 1] = worm.unit_number end
        end
    end
    return worm_ids
end

local function guarded_count(base)
    return math.max(1, math.floor(base * settings.global["diggy-cavern-worm-multiplier"].value + 0.5))
end

local function populate_nest(surface, cx, cy, radius, seed)
    local center = { cx + 0.5, cy + 0.5 }
    local spawners = hash.range(seed, cx, cy, S_CONTENT, 1, 2)
    for i = 1, spawners do
        local kind = hash.roll(seed, cx, cy, S_CONTENT + 10 + i) < 0.6 and "biter-spawner" or "spitter-spawner"
        local spot = surface.find_non_colliding_position(kind, center, radius, 0.5)
        if spot then surface.create_entity { name = kind, position = spot, force = "enemy" } end
    end
    return spawn_worms(surface, cx, cy, radius, seed, guarded_count(hash.range(seed, cx, cy, S_CONTENT + 20, 2, 4)))
end

local function populate_hoard(surface, cx, cy, radius, seed, depth)
    for i = 1, hash.range(seed, cx, cy, S_CONTENT, 2, 4) do
        local x = cx + hash.range(seed, cx, cy, S_CONTENT + 30 + i, -radius + 2, radius - 2)
        local y = cy + hash.range(seed, cx, cy, S_CONTENT + 40 + i, -radius + 2, radius - 2)
        treasure.spawn_chest(surface, x, y, depth)
    end
end

-- A derelict ship sealed in rock; its chest holds a star chart
-- that unlocks a planet discovery for whoever opens it (control.lua).
local function populate_derelict(surface, cx, cy, radius)
    surface.create_entity { name = "crash-site-spaceship", position = { cx, cy - 1 }, force = "neutral" }
    for i, n in pairs({ "crash-site-spaceship-wreck-big-1", "crash-site-spaceship-wreck-medium-1", "crash-site-spaceship-wreck-medium-2" }) do
        local a = i * 2.1
        local pos = surface.find_non_colliding_position(n, { cx + math.cos(a) * (radius - 3), cy + math.sin(a) * (radius - 3) }, 3, 0.5)
        if pos then surface.create_entity { name = n, position = pos, force = "neutral" } end
    end
    local pos = surface.find_non_colliding_position("crash-site-chest-1", { cx - 3, cy + 4 }, 4, 0.5)
    local chest = pos and surface.create_entity { name = "crash-site-chest-1", position = pos, force = "neutral" }
    if chest then
        chest.insert { name = "processing-unit", count = 20 }
        storage.derelict_charts = storage.derelict_charts or {}
        storage.derelict_charts[chest.unit_number] = "planet-discovery-vulcanus"
    end
end

local function populate_sanctuary(surface, cx, cy, radius, seed)
    -- An oasis blessed by the ancients (flagstones, basin,
    -- monoliths, glow); the old grass-and-pool look without the art.
    if oasis.available() then return oasis.build(surface, cx, cy, radius, seed) end
    local tiles = {}
    for x = cx - radius, cx + radius do
        for y = cy - radius, cy + radius do
            local dx, dy = x - cx, y - cy
            local d2 = dx * dx + dy * dy
            if d2 <= radius * radius then
                local name
                if d2 <= 9 then
                    name = "water"
                else
                    name = "grass-" .. hash.range(seed, x, y, S_CONTENT, 1, 4)
                end
                tiles[#tiles + 1] = { name = name, position = { x, y } }
            end
        end
    end
    surface.set_tiles(tiles)
    mirror.set_tiles(surface, tiles)
    -- Place fish directly on the pool tiles; find_non_colliding from land
    -- tends to fail for water-bound entities.
    for _, offset in pairs({ { 0.5, 0.5 }, { -0.5, -0.5 }, { 1.5, -0.5 } }) do
        surface.create_entity { name = "fish", position = { cx + offset[1], cy + offset[2] } }
    end
end

-- Arm a room: its ceiling debt was already loaded at breach (suppressed by
-- the worms' protection), so arming just EVALUATES the live stress map —
-- pillars placed any time since the breach have been subtracting honestly,
-- and a pre-pillared room simply holds. No stress dump happens here.
local function arm_room(room)
    local surface = game.surfaces[room.surface_index]
    if not surface or not surface.valid then return end
    room.protected = false

    local hot = collapse.hot_cells(surface, room.cx, room.cy, room.radius + 2)
    if #hot == 0 then return end

    local force = game.forces[room.force_index] or game.forces.player
    local at_tick = game.tick + settings.global["diggy-cavern-countdown"].value * 60
    -- Every failing cell gets the standard telegraph (box + live countdown),
    -- the same UX as 2.5s collapse pendings.
    for _, cell in pairs(hot) do
        cell.telegraph = collapse.telegraph(surface, cell.x, cell.y, at_tick)
    end
    storage.cavern_countdowns[#storage.cavern_countdowns + 1] = {
        surface_index = room.surface_index,
        cells = hot,
        at_tick = at_tick,
        force_index = force.index,
        cx = room.cx,
        cy = room.cy,
        radius = room.radius + 2, -- protection covers the same disc that armed
    }
    -- Sweep the room so its warning triangles render NOW — interior cells
    -- of a big room may never have been near a dig, so nothing else has
    -- evaluated them yet. The countdown protection (just registered)
    -- suppresses triggers; this paints markers only.
    collapse.evaluate_around(surface, { x = room.cx, y = room.cy }, room.radius + 4)
    force.print({ "diggy.cavern-armed" })
end

-- The guards of an oasis pocket: ordinary spawners and worms,
-- stronger with depth (the evolution ladder, floored by depth like the dig
-- spawns), planet-flavoured where the planet has nests. Fulgora has no enemies.
local GUARD -- spec of the pocket being made: { spawners = n, worms = n }
local function populate_guard(surface, cx, cy, radius, seed, depth)
    local evolution = math.max(game.forces.enemy.get_evolution_factor(surface), math.min(depth / 1500, 0.9))
    local planet = planets.threat_tier(surface, evolution, cx, cy)
    if planet == false or (planet and planet.no_nest) then return {} end -- Fulgora: no nests, no guards
    local tier = dig_spawner.tier_for(evolution)
    local center = { cx + 0.5, cy + 0.5 }
    for i = 1, GUARD.spawners do
        local a = (planet and planet.nest1) or "biter-spawner"
        local b = (planet and planet.nest2) or "spitter-spawner"
        local name = hash.roll(seed, cx, cy, S_CONTENT + 10 + i) < 0.6 and a or b
        local proto = prototypes.entity[name]
        if proto and proto.type == "unit-spawner" then
            local spot = surface.find_non_colliding_position(name, center, radius, 0.5)
            local nest = spot and surface.create_entity { name = name, position = spot, force = "enemy" }
            if nest and planet and planet.frozen then require("scripts.ice").freeze(nest) end
        end
    end
    return spawn_worms(surface, cx, cy, radius, seed, math.max(1, GUARD.worms))
end

-- Returns radius, opened_count. A "room" that overlaps mostly already-open
-- space (re-trigger over a hall, old cavern) opens nothing — skip contents,
-- registration and debt entirely; there is no new room there.
-- caverns.debug_room (tests, filming) forces a room kind, and optionally its radius.
local FORCE_KIND
local FORCE_RADIUS
local function make_room(surface, cx, cy, seed, force, carved)
    local radius = FORCE_RADIUS or hash.range(seed, cx, cy, S_RADIUS, 6, 14)
    local depth = math.sqrt(cx * cx + cy * cy)

    local pool, total = {}, 0
    for _, room in pairs(ROOM_TYPES) do
        if depth >= room.min_depth then
            pool[#pool + 1] = room
            total = total + room.weight
        end
    end
    local roll = hash.roll(seed, cx, cy, S_TYPE) * total
    local picked = pool[#pool]
    for _, room in pairs(pool) do
        roll = roll - room.weight
        if roll <= 0 then
            picked = room
            break
        end
    end

    if FORCE_KIND then
        for _, r in pairs(ROOM_TYPES) do
            if r.kind == FORCE_KIND then picked = r end
        end
        if FORCE_KIND == "derelict" then picked = { kind = "derelict" } end
        if FORCE_KIND == "guard" then picked = { kind = "guard" } end
    end

    -- An oasis is a big hall (oasis.radius), and only opens
    -- on fresh rock away from other oases; otherwise it is an ordinary room.
    if picked.kind == "sanctuary" and oasis.available() then
        if FORCE_KIND or oasis.fits(surface, cx, cy, oasis.radius(seed, cx, cy)) then
            radius = FORCE_RADIUS or oasis.radius(seed, cx, cy)
        else
            picked = ROOM_TYPES[1]
        end
    end

    -- Sanctuaries replace terrain, so veins would end up under water; skip them.
    local room_tiles, opened = {}, {}
    if picked.kind == "sanctuary" and oasis.available() then
        -- Bulk carve (one entity query, only the rim feeds the frontier)
        local rim, voids = oasis.carve(world, surface, cx, cy, radius, force)
        room_tiles = rim
        for i = 1, voids do opened[i] = true end
    else
        carve_disc(surface, cx, cy, radius, force, room_tiles, picked.kind == "sanctuary", opened)
    end
    for _, t in pairs(room_tiles) do carved[#carved + 1] = t end
    if #opened < 10 then
        return radius, #opened
    end


    local worm_ids, decor = {}, nil
    if picked.kind == "nest" then
        worm_ids = populate_nest(surface, cx, cy, radius, seed)
    elseif picked.kind == "hoard" then
        populate_hoard(surface, cx, cy, radius, seed, depth)
        worm_ids = spawn_worms(surface, cx, cy, radius, seed, guarded_count(1))
    elseif picked.kind == "sanctuary" then
        decor = populate_sanctuary(surface, cx, cy, radius, seed)
    elseif picked.kind == "guard" then
        worm_ids = populate_guard(surface, cx, cy, radius, seed, depth)
    elseif picked.kind == "derelict" then
        populate_derelict(surface, cx, cy, radius)
        worm_ids = spawn_worms(surface, cx, cy, radius, seed, guarded_count(1))
    else
        worm_ids = spawn_worms(surface, cx, cy, radius, seed, guarded_count(1))
    end

    -- A sanctuary is registered as a room that stays protected for good, so
    -- protection_check covers it (otherwise the first wall inside would arm it).
    if picked.kind == "sanctuary" then
        local id = storage.next_cavern_id
        storage.next_cavern_id = id + 1
        storage.cavern_rooms[id] = {
            id = id, surface_index = surface.index, cx = cx, cy = cy, radius = radius,
            force_index = force and force.index or game.forces.player.index,
            worms = 0, protected = true, kind = "sanctuary", decor = decor,
        }
    end
    -- Sanctuaries are truly stable; every other room owes the ceiling its
    -- due — immediately if nothing guards it, or once its last worm dies.
    if picked.kind ~= "sanctuary" then
        local id = storage.next_cavern_id
        storage.next_cavern_id = id + 1
        local room = {
            id = id,
            surface_index = surface.index,
            cx = cx,
            cy = cy,
            radius = radius,
            force_index = force and force.index or game.forces.player.index,
            worms = #worm_ids,
            protected = #worm_ids > 0,
        }
        storage.cavern_rooms[id] = room
        for _, unit in pairs(worm_ids) do
            storage.cavern_worms[unit] = id
        end
        if not room.protected then
            arm_room(room)
            storage.cavern_rooms[id] = nil
        end
    end
    -- Guards sit in pockets of rock around the hall (tier 2 and up).
    -- They are made one per tick from a storage queue (caverns.guard_step), so the
    -- breach tick stays cheap; the rock around the hall is already walled meanwhile.
    if picked.kind == "sanctuary" and oasis.available() then
        local plan = oasis.guard_plan(cx, cy, radius, seed)
        if #plan > 0 then
            storage.oasis_guards = storage.oasis_guards or {}
            for _, g in pairs(plan) do
                storage.oasis_guards[#storage.oasis_guards + 1] = { surface_index = surface.index, seed = seed,
                    force_index = force and force.index or nil, g = g }
            end
            oasis.wake("oasis-guards")
        end
    end
    return radius, #opened
end

-- A guarding worm died: when the last one falls, the room arms.
function caverns.on_worm_died(entity)
    local id = storage.cavern_worms and storage.cavern_worms[entity.unit_number]
    if not id then return end
    storage.cavern_worms[entity.unit_number] = nil
    local room = storage.cavern_rooms[id]
    if not room or not room.protected then return end
    room.worms = room.worms - 1
    if room.worms <= 0 then
        arm_room(room)
        storage.cavern_rooms[id] = nil
    end
end

-- Countdown display: a rip-style pop text (rise + wobble) at the failing
-- cavern on every number, shifting orange to red as zero approaches.
function caverns.on_heartbeat()
    local countdowns = storage.cavern_countdowns
    if not countdowns or #countdowns == 0 then return end
    local now = game.tick
    for i = #countdowns, 1, -1 do
        local cd = countdowns[i]
        local surface = game.surfaces[cd.surface_index]
        if not surface or not surface.valid then
            for _, cell in pairs(cd.cells) do collapse.untelegraph(cell.telegraph) end
            table.remove(countdowns, i)
        elseif cd.at_tick <= now then
            for _, cell in pairs(cd.cells) do collapse.untelegraph(cell.telegraph) end
            table.remove(countdowns, i)
            local force = game.forces[cd.force_index]
            local rocks = collapse.sparse_collapse(surface, cd.cells, force, surface.map_gen_settings.seed)
            if rocks > 0 then
                pop_text.spawn(surface, { x = cd.cx + 0.5, y = cd.cy + 0.5 },
                    { "diggy.cavern-collapse-pop" }, { r = 1, g = 0.1, b = 0.1 }, force)
            else
                -- The players shored it up in time.
                pop_text.spawn(surface, { x = cd.cx + 0.5, y = cd.cy + 0.5 },
                    { "diggy.cavern-held-pop" }, { r = 0.3, g = 1, b = 0.3 }, force)
                if force then force.print({ "diggy.cavern-held" }) end
            end
        else
            -- floor, not ceil: the announced number must match the integer
            -- part the per-cell telegraph timers display all second long
            -- (ceil ran a visible second ahead of them).
            local secs = math.floor((cd.at_tick - now) / 60)
            if secs >= 1 and secs ~= cd.last_secs then
                cd.last_secs = secs
                local force = game.forces[cd.force_index]
                local heat = 1 - math.min(secs, 15) / 15
                pop_text.spawn(surface, { x = cd.cx + 0.5, y = cd.cy + 0.5 },
                    { "diggy.cavern-countdown-pop", secs },
                    { r = 1, g = 0.65 * (1 - heat), b = 0.05 }, force)
            end
        end
    end
end

-- Force a room of a given kind (tests and filming; see the diggy-dev mod).
function caverns.debug_room(surface, cx, cy, kind, force, radius) -- radius
    local carved = {}
    FORCE_KIND, FORCE_RADIUS = kind, radius
    radius = make_room(surface, cx, cy, surface.map_gen_settings.seed, force, carved)
    FORCE_KIND, FORCE_RADIUS = nil, nil
    world.advance_frontier(surface, carved)
    return radius
end

-- Make the next queued guard pocket (one per tick).
function caverns.guard_step()
    local q = storage.oasis_guards
    local job = q and table.remove(q, 1)
    if not job then
        oasis.sleep("oasis-guards")
        return
    end
    local surface = game.surfaces[job.surface_index]
    if not (surface and surface.valid) then return end
    local g = job.g
    local prof = helpers.create_profiler()
    local fresh = surface.count_tiles_filtered { position = { g.x + 0.5, g.y + 0.5 }, radius = g.r + 2,
        name = "out-of-map", invert = true }
    if fresh <= 6 then
        local saved_kind, saved_radius, saved_guard = FORCE_KIND, FORCE_RADIUS, GUARD
        FORCE_KIND, FORCE_RADIUS, GUARD = "guard", g.r, g
        local carved = {}
        make_room(surface, g.x, g.y, job.seed, job.force_index and game.forces[job.force_index] or nil, carved)
        FORCE_KIND, FORCE_RADIUS, GUARD = saved_kind, saved_radius, saved_guard
        world.advance_frontier(surface, carved)
    end
    prof.stop()
    log { "", "OASIS_GEN guard_pocket left=", #q, " ", prof }
end

function caverns.on_dig(dig)
    local position = dig.position
    local x, y = math.floor(position.x), math.floor(position.y)
    if x * x + y * y < MIN_DEPTH * MIN_DEPTH then return end

    local surface = dig.surface
    local seed = surface.map_gen_settings.seed
    if hash.roll(seed, x, y, S_TRIGGER) >= settings.global["diggy-cavern-chance"].value then
        return
    end

    local force = dig.force
    local dir = DIRS[hash.range(seed, x, y, S_DIR, 1, 4)]
    local length = hash.range(seed, x, y, S_LEN, 12, 40)
    local cx, cy = x, y
    local min_x, min_y, max_x, max_y = x, y, x, y
    local carved = {}
    local opened = {}

    for step = 1, length do
        cx, cy = cx + dir[1], cy + dir[2]
        -- 3-wide swath: the tile plus both perpendicular neighbours.
        carve_tile(surface, cx, cy, force, carved, nil, opened)
        carve_tile(surface, cx + dir[2], cy + dir[1], force, carved, nil, opened)
        carve_tile(surface, cx - dir[2], cy - dir[1], force, carved, nil, opened)
        min_x, min_y = math.min(min_x, cx), math.min(min_y, cy)
        max_x, max_y = math.max(max_x, cx), math.max(max_y, cy)
        -- Snake: reconsider heading every few steps.
        if step % 3 == 0 then
            local turn = hash.roll(seed, cx, cy, S_TURN)
            if turn < 0.25 then
                dir = { dir[2], dir[1] }
            elseif turn < 0.5 then
                dir = { -dir[2], -dir[1] }
            end
        end
    end

    local radius, room_opened = 0, 0
    if hash.roll(seed, cx, cy, S_ROOM) < 0.4 then
        radius, room_opened = make_room(surface, cx, cy, seed, force, carved)
        min_x, min_y = math.min(min_x, cx - radius), math.min(min_y, cy - radius)
        max_x, max_y = math.max(max_x, cx + radius), math.max(max_y, cy + radius)
    end

    -- Wall off every void tile touching the carved space — the cavern gets
    -- its own frontier instead of bleeding into blackness.
    world.advance_frontier(surface, carved)

    -- Announce only when something actually opened: a tunnel that snaked
    -- entirely through already-open space exposed nothing and says nothing.
    local total_opened = #opened + room_opened
    if force and total_opened >= 6 then
        force.chart(surface, { { min_x - 2, min_y - 2 }, { max_x + 2, max_y + 2 } })
        force.print({ room_opened >= 10 and "diggy.cavern-room-breached" or "diggy.cavern-breached" })
    end
end

return caverns
