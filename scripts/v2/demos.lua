-- Self-contained demo scenes for the v2 features
-- (remote interface diggy-v2). Each builds around fixed map spots so takes
-- can be re-filmed; collapses are switched off while a scene is built.
local devtools = require("scripts.v2.devtools")
local skylights = require("scripts.v2.skylights")
local planets = require("scripts.planets")
local chute = require("scripts.chute")
local mirror = require("scripts.lib.mirror")
local function require_mirror() return mirror end

local demos = {}

local function surface1() return game.surfaces["nauvis"] end

local function clear_enemies(surface, pos, r)
    for _, e in pairs(surface.find_entities_filtered { position = pos, radius = r, force = "enemy" }) do e.destroy() end
end

local function power(surface, pos)
    local p = surface.create_entity { name = "electric-energy-interface", position = pos, force = "player" }
    if p then p.power_production = 1e9; p.electric_buffer_size = 1e9 end
    surface.create_entity { name = "substation", position = { pos[1] + 2, pos[2] }, force = "player" }
end

-- The first point along a ray from the origin where the region changes.
local function border_on_ray(surface, a, from_region, to_region)
    local seed = surface.map_gen_settings.seed % 65536
    local last
    for d = planets.core_min() - 10, planets.core_max() + 175 do
        local x, y = math.cos(a) * d, math.sin(a) * d
        local r = planets.region_at(x, y, seed)
        if last == from_region and r == to_region then return { x = x, y = y } end
        last = r
    end
end

-- Regions: an open band where two regions meet, both floors and rocks in view.
function demos.regions(player, variant)
    local surface = surface1()
    local pairs_ = { ["vulcanus-aquilo"] = { "vulcanus", "aquilo" }, ["aquilo-fulgora"] = { "aquilo", "fulgora" },
        ["fulgora-gleba"] = { "fulgora", "gleba" }, ["gleba-vulcanus"] = { "gleba", "vulcanus" } }
    local pr = pairs_[variant or "vulcanus-aquilo"] or pairs_["vulcanus-aquilo"]
    local seed = surface.map_gen_settings.seed % 65536
    -- walk a circle just outside the Nauvis core and find where pr[1] turns into pr[2]
    local R = 120 + planets.core_shift()
    local n = math.floor(6 * R)
    local spot
    for k = 0, n - 1 do
        local a1, a2 = k / n * 2 * math.pi, (k + 1) / n * 2 * math.pi
        local r1 = planets.region_at(math.cos(a1) * R, math.sin(a1) * R, seed)
        local r2 = planets.region_at(math.cos(a2) * R, math.sin(a2) * R, seed)
        if (r1 == pr[1] and r2 == pr[2]) or (r1 == pr[2] and r2 == pr[1]) then
            spot = { x = math.floor(math.cos(a1) * R), y = math.floor(math.sin(a1) * R) }
            break
        end
    end
    if not spot then return nil end
    devtools.open_blob(surface, spot.x, spot.y, 22)
    clear_enemies(surface, spot, 60)
    player.teleport({ spot.x, spot.y }, surface)
    return spot
end

-- Fulgora skylight: a pocket around a hidden hole, a storm, lightning rods.
function demos.skylights(player, variant)
    local surface = surface1()
    local s = remote.call("diggy-v2", "skylight_spot_near", surface.index, 140 + planets.core_shift(), 0)
    if not s then return nil end
    devtools.open_blob(surface, s.x, s.y, 13)
    clear_enemies(surface, s, 60)
    skylights.on_dig(surface, s.x, s.y)
    if variant == "pair" then
        -- a second skylight, joined by a tunnel through dark cave
        local s2 = remote.call("diggy-v2", "skylight_spot_near", surface.index, s.x, s.y, s.x, s.y)
        if s2 then
            devtools.open_blob(surface, s2.x, s2.y, 9)
            devtools.open_path(surface, s.x, s.y, s2.x, s2.y, 7)
            skylights.on_dig(surface, s2.x, s2.y)
            clear_enemies(surface, s2, 60)
            for k = 1, 6 do
                local t = k / 7
                surface.create_entity { name = "small-electric-pole", position = { s.x + (s2.x - s.x) * t + 2, s.y + (s2.y - s.y) * t + 2 }, force = "player" }
            end
            player.teleport({ (s.x + s2.x) / 2, (s.y + s2.y) / 2 }, surface)
            skylights.force_storm(90)
            return { x = s.x, y = s.y, x2 = s2.x, y2 = s2.y }
        end
    end
    if variant == "rods" then
        surface.create_entity { name = "lightning-collector", position = { s.x + 1.5, s.y + 1.5 }, force = "player" }
        surface.create_entity { name = "lightning-rod", position = { s.x - 2, s.y - 1 }, force = "player" }
        surface.create_entity { name = "accumulator", position = { s.x + 6, s.y + 1 }, force = "player" }
        surface.create_entity { name = "medium-electric-pole", position = { s.x + 4, s.y + 2 }, force = "player" }
    end
    if variant ~= "quiet" then skylights.force_storm(60) end
    player.teleport({ s.x + 8, s.y + 6 }, surface)
    return { x = s.x, y = s.y, r = s.r }
end

-- Vulcanus lava: a gallery with an ore patch and a furnace line east of a
-- hidden pocket; variant "setup" stops before the breach.
function demos.lava(player, variant)
    local surface = surface1()
    local c = border_on_ray(surface, math.pi, nil, "vulcanus") or { x = -100 - planets.core_shift(), y = 0 }
    c = { x = math.floor(c.x) - 24, y = math.floor(c.y) }
    storage.lava_suppress = true -- natural pockets the carve uncovers stay put
    devtools.open_blob(surface, c.x, c.y, 14)
    storage.lava_suppress = nil
    clear_enemies(surface, c, 60)
    -- a clean stage: natural lava inside the gallery turns to floor
    local fix = {}
    for _, t in pairs(surface.find_tiles_filtered { area = { { c.x - 16, c.y - 16 }, { c.x + 16, c.y + 16 } }, name = { "lava", "lava-hot" } }) do
        fix[#fix + 1] = { name = planets.floor(surface, surface.map_gen_settings.seed, t.position.x, t.position.y), position = t.position }
    end
    surface.set_tiles(fix, true, false, false)
    require_mirror().set_tiles(surface, fix)
    -- ore east of the pocket, furnaces and a belt beyond it
    for dx = -3, 4 do
        for dy = -3, 3 do
            surface.create_entity { name = "iron-ore", position = { c.x + dx + 0.5, c.y + dy + 0.5 }, amount = 900 }
        end
    end
    for i = 0, 3 do
        surface.create_entity { name = "stone-furnace", position = { c.x - 2 + i * 2, c.y - 6 }, force = "player" }
    end
    for i = 0, 8 do
        surface.create_entity { name = "transport-belt", position = { c.x - 3.5 + i, c.y + 5.5 }, direction = defines.direction.east, force = "player" }
    end
    surface.create_entity { name = "burner-mining-drill", position = { c.x + 1, c.y + 1 }, force = "player" }
    surface.create_entity { name = "stone-wall", position = { c.x + 6.5, c.y - 0.5 }, force = "player" }
    surface.create_entity { name = "stone-wall", position = { c.x + 6.5, c.y + 0.5 }, force = "player" }
    surface.create_entity { name = "stone-wall", position = { c.x + 6.5, c.y + 1.5 }, force = "player" }
    player.teleport({ c.x - 1, c.y + 1 }, surface)
    storage.demo_lava = c
    if variant ~= "setup" then
        remote.call("diggy-v2", "lava_pocket", surface.index, c.x - 4, c.y, 6)
    end
    return c
end

-- Pump the spill out: an offshore pump on the lava edge, piped into tanks.
local SOURCE = { -- offshore pump: lava tile relative to the pump, by direction
    [defines.direction.north] = { 0, -1 }, [defines.direction.east] = { 1, 0 },
    [defines.direction.south] = { 0, 1 }, [defines.direction.west] = { -1, 0 },
}
function demos.lava_pump(player)
    local surface = surface1()
    local c = storage.demo_lava
    if not c then return nil end
    local lava = surface.find_tiles_filtered { area = { { c.x - 14, c.y - 14 }, { c.x + 14, c.y + 14 } }, name = "lava" }
    -- prefer edge tiles on the east side (towards the ore)
    table.sort(lava, function(a, b) return a.position.x > b.position.x end)
    for _, t in pairs(lava) do
        for dir, off in pairs(SOURCE) do
            local pos = { t.position.x - off[1] + 0.5, t.position.y - off[2] + 0.5 }
            if surface.can_place_entity { name = "offshore-pump", position = pos, direction = dir, force = "player" } then
                local pump = surface.create_entity { name = "offshore-pump", position = pos, direction = dir, force = "player" }
                if pump and pump.get_fluid_source_fluid() == "lava" then
                    -- pipes run away from the lava, then a tank row
                    local vx, vy = -off[1], -off[2]
                    local last
                    for k = 1, 3 do
                        last = surface.create_entity { name = "pipe", position = { pos[1] + vx * k, pos[2] + vy * k }, force = "player" }
                    end
                    local placed = 0
                    for dx = -3, 3 do
                        for dy = -3, 3 do
                            if placed < 2 then
                                local tp = { pos[1] + vx * 5 + dx, pos[2] + vy * 5 + dy }
                                if surface.can_place_entity { name = "storage-tank", position = tp, force = "player" } then
                                    local tank = surface.create_entity { name = "storage-tank", position = tp, force = "player" }
                                    if tank and #(tank.fluidbox_neighbours[1] or {}) > 0 then
                                        placed = placed + 1
                                    elseif tank then
                                        tank.destroy()
                                    end
                                end
                            end
                        end
                    end
                    return { x = pos[1], y = pos[2], dir = dir, tanks = placed }
                elseif pump then
                    pump.destroy()
                end
            end
        end
    end
end

-- Noise: two drill lines on ore, one with efficiency modules.
function demos.noise(player, variant)
    local surface = surface1()
    if player then player.mod_settings["diggy-noise-ripples"] = { value = true } end -- the film shows them
    local c = { x = 24, y = 24 }
    devtools.open_blob(surface, c.x, c.y, 16)
    clear_enemies(surface, c, 60)
    for dx = -9, 9 do
        for dy = -7, 7 do
            surface.create_entity { name = "iron-ore", position = { c.x + dx + 0.5, c.y + dy + 0.5 }, amount = 5000 }
        end
    end
    power(surface, { c.x - 1, c.y })
    for row = 0, 1 do
        for i = 0, 3 do
            local d = surface.create_entity { name = "electric-mining-drill", position = { c.x - 7.5 + i * 4, c.y - 4.5 + row * 9 },
                direction = defines.direction.south, force = "player" }
            if d and row == 1 then
                d.get_module_inventory().insert { name = "efficiency-module-3", count = 3 }
            end
            local chest = d and surface.create_entity { name = "wooden-chest", position = d.drop_position, force = "player" }
        end
    end
    surface.create_entity { name = "substation", position = { c.x - 3, c.y - 2 }, force = "player" }
    surface.create_entity { name = "substation", position = { c.x - 3, c.y + 2 }, force = "player" }
    surface.create_entity { name = "substation", position = { c.x + 5, c.y }, force = "player" }
    player.teleport({ c.x + 2, c.y + 0.5 }, surface)
    remote.call("diggy-v2", "noise_rescan")
    storage.noise_gain_boost = variant == "fast" and 0.6 or nil
    return c
end

-- A ring tunnel at radius R through all four regions, for a flyover.
function demos.ring(player, radius, width)
    local surface = surface1()
    local R = radius or 110 + planets.core_shift()
    local pts = {}
    local n = 96
    for k = 0, n do
        local a = k / n * 2 * math.pi
        pts[#pts + 1] = { x = math.cos(a) * R, y = math.sin(a) * R }
    end
    storage.lava_suppress = true
    for k = 1, n do
        devtools.open_path(surface, pts[k].x, pts[k].y, pts[k + 1].x, pts[k + 1].y, width or 9)
    end
    -- a wider chamber every eighth of the way
    for k = 1, n, 12 do devtools.open_blob(surface, pts[k].x, pts[k].y, 10) end
    storage.lava_suppress = nil
    for _, e in pairs(surface.find_entities_filtered { force = "enemy", area = { { -R - 40, -R - 40 }, { R + 40, R + 40 } } }) do
        e.destroy()
    end
    return #pts
end

-- Fly the camera around the ring (cutscene controller), from the south.
function demos.flyover(player, radius, seconds)
    local R = radius or 110 + planets.core_shift()
    local wps = {}
    local n = 16
    local per = math.floor((seconds or 48) * 60 / n)
    for k = 1, n do
        local a = math.pi / 2 - k / n * 2 * math.pi
        wps[#wps + 1] = { position = { math.cos(a) * R, math.sin(a) * R }, transition_time = per, time_to_wait = 0, zoom = 0.55 }
    end
    player.teleport({ 0, R })
    player.set_controller { type = defines.controllers.cutscene, waypoints = wps, start_position = { 0, R }, start_zoom = 0.55, final_transition_time = 60 }
end

-- A stress world for the profiler: five halls (core plus one per planet
-- region), each packed with fuelled burner drills and stone furnaces on a
-- 4-tile grid between cryo-wall pillars, and a working rocket chute. Then
-- remote bus_profile(ticks) charges script time to each module.
function demos.perf(player)
    local surface = surface1()
    local seed = surface.map_gen_settings.seed % 65536
    local wall = prototypes.entity["diggy-wall-cryo"] and "diggy-wall-cryo" or "stone-wall"
    storage.lava_suppress = true
    local spots = { { -40, 40 } }
    local R = 115 + planets.core_shift()
    for k = 0, 3 do
        local a = k * math.pi / 2
        spots[#spots + 1] = { math.floor(math.cos(a) * R), math.floor(math.sin(a) * R) }
    end
    local out = { machines = 0, walls = 0, halls = {} }
    for i, s in pairs(spots) do
        devtools.open_blob(surface, s[1], s[2], 22)
        clear_enemies(surface, { x = s[1], y = s[2] }, 70)
        out.halls[#out.halls + 1] = planets.region_at(s[1], s[2], seed) or "?"
        for gx = -20, 20, 4 do
            for gy = -20, 20, 4 do
                local bx, by = s[1] + gx, s[2] + gy
                if surface.can_place_entity { name = wall, position = { bx + 0.5, by + 0.5 }, force = "player" } then
                    surface.create_entity { name = wall, position = { bx + 0.5, by + 0.5 }, force = "player" }
                    out.walls = out.walls + 1
                end
                local pos = { bx + 2, by + 2 } -- 2x2: centred on a tile corner
                local drill = ((gx + gy) / 4) % 2 == 0
                local name = drill and "burner-mining-drill" or "stone-furnace"
                if surface.can_place_entity { name = name, position = pos, force = "player" } then
                    if drill then
                        for ox = 1, 2 do
                            for oy = 1, 2 do
                                surface.create_entity { name = "iron-ore", position = { bx + ox + 0.5, by + oy + 0.5 }, amount = 100000 }
                            end
                        end
                    end
                    local m = surface.create_entity { name = name, position = pos, force = "player",
                        direction = defines.direction.east }
                    if m then
                        m.insert { name = "coal", count = 50 }
                        if not drill then m.insert { name = "iron-ore", count = 50 } end
                        out.machines = out.machines + 1
                    end
                end
            end
        end
    end
    -- a chute with its anchors and animations
    devtools.open_blob(surface, -40, -40, 15)
    out.chute = prototypes.entity[chute.PLACER] and chute.open(surface, { x = -40, y = -40 }, player.force, false) and true or false
    storage.lava_suppress = nil
    if remote.interfaces["diggy-v2"].noise_rescan then remote.call("diggy-v2", "noise_rescan") end
    player.teleport({ -40, 40 }, surface)
    log("DEMO_PERF " .. serpent.line(out))
    return out
end

function demos.register(bus)
    bus.remote("demo_ring", function(pi, r, w) return demos.ring(game.get_player(pi), r, w) end)
    bus.remote("flyover", function(pi, r, s) return demos.flyover(game.get_player(pi), r, s) end)
    bus.remote("demo_regions", function(pi, v) return demos.regions(game.get_player(pi), v) end)
    bus.remote("demo_skylights", function(pi, v) return demos.skylights(game.get_player(pi), v) end)
    bus.remote("demo_lava", function(pi, v) return demos.lava(game.get_player(pi), v) end)
    bus.remote("demo_lava_pump", function(pi) return demos.lava_pump(game.get_player(pi)) end)
    bus.remote("demo_perf", function(pi) return demos.perf(game.get_player(pi)) end)
    bus.remote("demo_noise", function(pi, v) return demos.noise(game.get_player(pi), v) end)
end

return demos
