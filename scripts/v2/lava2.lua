-- Lava spills that are fair, cheap and recoverable.
--
-- When a dig breaches a lava pocket (the pool materialises), the floor beside
-- it cracks and glows and the cave rumbles for 3 s. Then lava creeps out one
-- ring every half second, each ring glowing for a beat before it turns, and
-- stops for good after 8 to 12 tiles (a hard cap: a bounded BFS, never a
-- flood fill). Walls, supports and rock stop it.
--
-- Cleanup: what the lava covered is remembered tile by tile (the floor tile
-- and any ore). An offshore pump working on the spill drains it (real lava,
-- which a foundry turns into molten metal); as it drains, tiles come back in
-- reverse order with their ore. Left alone, a spill cools after 10 minutes
-- into floor with half its ore.
local mirror = require("scripts.lib.mirror")
local planets = require("scripts.planets")
local hash = require("scripts.lib.hash")
local support_table = require("scripts.lib.support_table")

local lava2 = {}

local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local WARN_TICKS = 180
local STEP_TICKS = 30
local TILE_VOLUME = 4000      -- lava units one spilled tile holds
local COOL_TICKS = 10 * 60 * 60
local S_BUDGET = 180

local function spills()
    storage.lava2 = storage.lava2 or {}
    return storage.lava2
end

local function is_lava(name) return name == "lava" or name == "lava-hot" end

local function draw_cracks(surface, x, y, a)
    return rendering.draw_sprite { sprite = "diggy-lava-cracks", surface = surface, target = { x + 0.5, y + 0.5 },
        render_layer = "decorative", tint = { a, a, a, a } }
end

local function blocked(surface, x, y)
    local tile = surface.get_tile(x, y)
    if not tile.valid then return true end
    local n = tile.name
    if n == "out-of-map" or is_lava(n) or n:find("water") then return true end
    if n == "diggy-oasis-flagstone" then return true end -- the ancients' floor is permanent
    for _, e in pairs(surface.find_entities_filtered { area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } } }) do
        if e.type == "wall" or e.type == "gate" or support_table.rows[e.name]
            or (e.type == "simple-entity" and e.name:find("^diggy%-")) then
            return true
        end
    end
    return false
end

-- A lava pocket materialised under a dig: arm a spill from its rim.
function lava2.on_pool(surface, tiles)
    if #tiles == 0 or storage.lava_suppress then return end
    local seed = surface.map_gen_settings.seed % 65536
    local p0 = tiles[1].position
    local budget = 8 + math.floor(hash.roll(seed, p0[1], p0[2], S_BUDGET) * 5) -- 8..12
    -- Seed tiles: open floor next to the pocket.
    local front, seen, warn = {}, {}, {}
    for _, t in pairs(tiles) do seen[t.position[1] .. "," .. t.position[2]] = true end
    for _, t in pairs(tiles) do
        for _, d in pairs(DIRS) do
            local x, y = t.position[1] + d[1], t.position[2] + d[2]
            local k = x .. "," .. y
            if not seen[k] then
                seen[k] = true
                if not blocked(surface, x, y) then
                    front[#front + 1] = { x, y }
                    warn[#warn + 1] = draw_cracks(surface, x, y, 0.4).id
                end
            end
        end
    end
    if #front == 0 then return end
    surface.play_sound { path = "diggy-lava-rumble", position = { p0[1], p0[2] }, volume_modifier = 1 }
    local c = { p0[1] + 0.5, p0[2] - 1.5 }
    local label = rendering.draw_text { text = { "diggy.lava-breach" }, surface = surface, target = c, color = { 1, 0.5, 0.1 },
        scale = 2.2, alignment = "center", only_in_alt_mode = false }
    spills()[#spills() + 1] = {
        surface_index = surface.index, phase = "warn", next_tick = game.tick + WARN_TICKS,
        front = front, seen = seen, budget = budget, flooded = {}, ids = warn, label = label.id,
        volume = 0, t0 = game.tick,
    }
end

local function flood_tile(surface, s, x, y)
    local tile = surface.get_tile(x, y)
    local rec = { x = x, y = y, tile = tile.name, ores = {} }
    for _, r in pairs(surface.find_entities_filtered { type = "resource", area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } } }) do
        rec.ores[#rec.ores + 1] = { name = r.name, amount = r.amount }
        r.destroy()
    end
    for _, e in pairs(surface.find_entities_filtered { area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } } }) do
        if e.valid then
            if e.type == "character" then
                local dry = surface.find_non_colliding_position("character", e.position, 8, 0.5)
                if dry then e.teleport(dry) end
            elseif e.health and e.type ~= "resource" then
                e.die()
            elseif e.type == "item-entity" or e.type == "corpse" then
                e.destroy()
            end
        end
    end
    s.flooded[#s.flooded + 1] = rec
    s.volume = s.volume + TILE_VOLUME
    return { name = "lava", position = { x, y } }
end

local function clear_ids(s)
    for _, id in pairs(s.ids or {}) do
        local o = rendering.get_object_by_id(id)
        if o then o.destroy() end
    end
    s.ids = {}
end

local function step(s, surface)
    -- 1. the glowing front turns to lava
    local tiles = {}
    for _, p in pairs(s.front) do
        if s.budget > 0 and not blocked(surface, p[1], p[2]) then
            tiles[#tiles + 1] = flood_tile(surface, s, p[1], p[2])
            s.budget = s.budget - 1
        end
    end
    clear_ids(s)
    if #tiles > 0 then
        surface.set_tiles(tiles, true, false, false)
        mirror.set_tiles(surface, tiles)
        if helpers.is_valid_sound_path("diggy-lava-hiss") then
            surface.play_sound { path = "diggy-lava-hiss", position = tiles[1].position }
        end
        for i, t in pairs(tiles) do
            if i % 3 == 1 then
                surface.create_entity { name = "fire-flame", position = { t.position[1] + 0.5, t.position[2] + 0.5 } }
            end
        end
    end
    -- 2. the next ring starts to glow (bounded by the remaining budget)
    local nxt = {}
    if s.budget > 0 then
        for _, t in pairs(tiles) do
            for _, d in pairs(DIRS) do
                local x, y = t.position[1] + d[1], t.position[2] + d[2]
                local k = x .. "," .. y
                if not s.seen[k] and #nxt < s.budget then
                    s.seen[k] = true
                    if not blocked(surface, x, y) then
                        nxt[#nxt + 1] = { x, y }
                        s.ids[#s.ids + 1] = draw_cracks(surface, x, y, 0.75).id
                    end
                end
            end
        end
    end
    s.front = nxt
    if #nxt == 0 then
        s.phase = "done"
        s.done_tick = game.tick
        s.seen = nil
        local o = rendering.get_object_by_id(s.label)
        if o then o.destroy() end
        log("DIGGY_V2 lava spill stopped: " .. #s.flooded .. " tiles")
    end
end

-- Give back a flooded tile (with its ore, scaled): the one farthest from
-- the pumps' intakes, so a pump keeps its lava until the spill is gone.
local function restore_last(surface, s, ore_factor, sources)
    local pick = #s.flooded
    if sources and #sources > 0 then
        local best = -1
        for i, r in pairs(s.flooded) do
            local dmin = math.huge
            for _, src in pairs(sources) do
                local d = (r.x - src.x) ^ 2 + (r.y - src.y) ^ 2
                if d < dmin then dmin = d end
            end
            if dmin > best then best, pick = dmin, i end
        end
    end
    local rec = table.remove(s.flooded, pick)
    if not rec then return end
    local floor = rec.tile
    if is_lava(floor) then floor = planets.floor(surface, surface.map_gen_settings.seed, rec.x, rec.y) end
    local t = { { name = floor, position = { rec.x, rec.y } } }
    surface.set_tiles(t, true, false, false)
    mirror.set_tiles(surface, t)
    for _, o in pairs(rec.ores) do
        local amount = math.floor(o.amount * ore_factor)
        if amount > 0 then
            surface.create_entity { name = o.name, position = { rec.x + 0.5, rec.y + 0.5 }, amount = amount }
        end
    end
end

local function bbox(s)
    local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
    for _, r in pairs(s.flooded) do
        x1, y1 = math.min(x1, r.x), math.min(y1, r.y)
        x2, y2 = math.max(x2, r.x), math.max(y2, r.y)
    end
    return { { x1 - 2, y1 - 2 }, { x2 + 3, y2 + 3 } }
end

local function drain(s, surface)
    if #s.flooded == 0 then return true end
    -- What pumps on the spill actually moved (per tick, sampled once a second)
    local pumped, sources = 0, {}
    for _, p in pairs(surface.find_entities_filtered { type = "offshore-pump", area = bbox(s) }) do
        if p.get_fluid_source_fluid() == "lava" then
            pumped = pumped + p.pumped_last_tick * 60
            sources[#sources + 1] = p.get_fluid_source_tile()
        end
    end
    if pumped > 0 then
        s.volume = s.volume - pumped
        while #s.flooded > 0 and s.volume <= (#s.flooded - 1) * TILE_VOLUME do
            restore_last(surface, s, 1, sources)
        end
        s.done_tick = game.tick -- pumping resets the cooling clock
    elseif game.tick - s.done_tick >= COOL_TICKS then
        while #s.flooded > 0 do restore_last(surface, s, 0.5) end
    end
    return #s.flooded == 0
end

local function on_step(event)
    local list = spills()
    for i = #list, 1, -1 do
        local s = list[i]
        local surface = game.surfaces[s.surface_index]
        if not (surface and surface.valid) then
            table.remove(list, i)
        elseif s.phase == "warn" then
            -- The warning cracks pulse while the cave rumbles
            local a = 0.35 + 0.35 * math.abs(math.sin(event.tick / 8))
            for _, id in pairs(s.ids) do
                local o = rendering.get_object_by_id(id)
                if o then o.color = { a, a, a, a } end
            end
            if event.tick >= s.next_tick then
                s.phase = "flow"
                s.next_tick = event.tick
            end
        elseif s.phase == "flow" and event.tick >= s.next_tick then
            step(s, surface)
            s.next_tick = event.tick + STEP_TICKS
        end
    end
end

local function on_drain()
    local list = spills()
    for i = #list, 1, -1 do
        local s = list[i]
        local surface = game.surfaces[s.surface_index]
        if s.phase == "done" and surface and surface.valid and drain(s, surface) then
            log("DIGGY_V2 lava spill cleared")
            table.remove(list, i)
        end
    end
end

function lava2.register(bus)
    bus.nth(5, on_step)
    bus.nth(60, on_drain)
    -- Demo/test: make a lava pocket of n tiles at x,y (as a dig would reveal it).
    bus.remote("lava_pocket", function(surface_index, x, y, n)
        local surface = game.surfaces[surface_index]
        local tiles, q, seen = {}, { { x, y } }, {}
        while #q > 0 and #tiles < (n or 6) do
            local p = table.remove(q, 1)
            local k = p[1] .. "," .. p[2]
            if not seen[k] then
                seen[k] = true
                tiles[#tiles + 1] = { name = "lava", position = p }
                for _, d in pairs(DIRS) do q[#q + 1] = { p[1] + d[1], p[2] + d[2] } end
            end
        end
        for _, t in pairs(tiles) do
            for _, e in pairs(surface.find_entities_filtered { area = { { t.position[1], t.position[2] }, { t.position[1] + 1, t.position[2] + 1 } } }) do
                if e.type ~= "character" then e.destroy() end
            end
        end
        surface.set_tiles(tiles, true, false, false)
        mirror.set_tiles(surface, tiles)
        lava2.on_pool(surface, tiles)
    end)
    bus.remote("lava_spills", function()
        local out = {}
        for _, s in pairs(spills()) do out[#out + 1] = { phase = s.phase, flooded = #s.flooded, volume = s.volume } end
        return out
    end)
end

return lava2
