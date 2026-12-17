-- Film the W2 spike: Diggy's real engine on Space Age planets. The player is
-- moved to the planet; digging goes through player.mine_entity, so every
-- dig runs Diggy's own pipeline (frontier, veins, caverns, spawns, stress).
-- Same remote interface as the mock mod ("mocks": still / film) so mock.sh
-- drives it unchanged.
local R = settings.startup["diggy-carve-out-radius"].value

local function player() return game.players[1] end

local function goto_planet(name)
    local p = game.planets[name]
    local s = p.surface or p.create_surface()
    s.request_to_generate_chunks({ 0, 0 }, 4)
    s.force_generate_chunk_requests()
    s.always_day = true
    s.show_clouds = false
    local pl = player()
    if pl.surface ~= s then
        local pos = s.find_non_colliding_position("character", { -4, 0 }, 10, 0.5) or { -4, 0 }
        pl.teleport(pos, s)
    end
    -- Filming must never stop on a defeat screen.
    if pl.character then pl.character.destructible = false end
    return s
end

local function shot(s, center, w, h, zoom, path, daytime)
    game.take_screenshot {
        player = player(), surface = s, position = center,
        resolution = { math.floor(w * 32 * zoom), math.floor(h * 32 * zoom) },
        zoom = zoom, path = path, show_entity_info = true, daytime = daytime or 0,
        hide_clouds = true, hide_fog = true, force_render = true, anti_alias = true, quality = 92,
    }
end

local function mine_tile(s, x, y)
    local pl = player()
    for _, e in pairs(s.find_entities_filtered { area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } }, type = "simple-entity" }) do
        if e.valid and e.name:find("^diggy%-") then
            pl.mine_entity(e, true)
            return true
        end
    end
    return false
end

-- The dig plan: a corridor east from the carve-out, then a wide hall.
local function plan()
    local tiles = {}
    for x = R - 3, R + 26 do
        for y = -1, 1 do tiles[#tiles + 1] = { x, y } end
    end
    for x = R + 27, R + 41 do
        for y = -7, 7 do tiles[#tiles + 1] = { x, y } end
    end
    return tiles
end

local SCENES = {}

for _, planet in pairs({ "vulcanus", "fulgora", "gleba", "aquilo", "diggy-subterra" }) do
    SCENES["real_spawn_" .. planet] = {
        still = function()
            local s = goto_planet(planet)
            return s, { { 0, 0 }, 44, 30, 0.75 }
        end,
    }
    SCENES["real_dig_" .. planet] = {
        film = function()
            local s = goto_planet(planet)
            return { surface = s, plan = plan(), i = 1, walls = false }
        end,
        step = function(c, t)
            local s = c.surface
            -- Dig about two tiles every three ticks; retry tiles whose rock
            -- has not been revealed yet (the frontier moves with the digs).
            if t > 30 and t % 3 == 0 then
                for _ = 1, 2 do
                    local p = c.plan[c.i]
                    if not p then break end
                    mine_tile(s, p[1], p[2])
                    c.i = c.i + 1
                end
            end
            -- Halfway through the hall, pillars go in (raise_built, so
            -- Diggy's support handlers see them).
            if not c.walls and c.i > #c.plan - 60 then
                c.walls = true
                for x = R + 29, R + 41, 4 do
                    for y = -6, 6, 4 do
                        if s.can_place_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" } then
                            s.create_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player", raise_built = true }
                        end
                    end
                end
            end
            return c.done_at > 0 and t > c.done_at
        end,
        view = { R + 20, 0 }, w = 84, h = 40, zoom = 0.55, max = 2100,
    }
end

-- R1 on the real engine (Nauvis): corridor, chute, pillared hall, a silo
-- refused in the spawn cave, then accepted under the chute and launched.
SCENES.real_chute_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        local cx = R + 22
        local tiles = {}
        for x = R - 3, cx - 10 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        local hall = {}
        for x = cx - 10, cx + 10 do
            for y = -10, 10 do
                local d = math.sqrt((x - cx) ^ 2 + y ^ 2)
                if d <= 10 then hall[#hall + 1] = { x, y, d } end
            end
        end
        return { surface = s, plan = tiles, hall = hall, i = 1, cx = cx, phase = "corridor", inner = {} }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "corridor" and t > 30 and t % 3 == 0 then
            for _ = 1, 2 do
                local p = c.plan[c.i]
                if not p then c.phase = "hall"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "hall" and t % 2 == 0 then
            -- Dig outward from the corridor: mine whatever hall tile has rock
            -- now, keep void tiles for later, drop tiles that are open.
            local mined, keep = 0, {}
            for _, p in pairs(c.hall) do
                if mined < 4 and mine_tile(s, p[1], p[2]) then
                    mined = mined + 1
                    if (p[1] - c.cx) % 4 == 2 and p[2] % 4 == 2 then
                        local w = s.create_entity { name = "stone-wall", position = { p[1] + 0.5, p[2] + 0.5 }, force = "player", raise_built = true }
                        if w and p[3] <= 5 then c.inner[#c.inner + 1] = w end
                    end
                elseif s.get_tile(p[1], p[2]).name == "out-of-map" then
                    keep[#keep + 1] = p
                elseif #s.find_entities_filtered { area = { { p[1] + 0.05, p[2] + 0.05 }, { p[1] + 0.95, p[2] + 0.95 } }, type = "simple-entity" } > 0 then
                    keep[#keep + 1] = p
                end
            end
            c.hall = keep
            if #keep == 0 or t > c.phase_t + 2400 then c.phase = "refuse"; c.phase_t = t end
        elseif c.phase == "refuse" and t == c.phase_t + 30 then
            s.create_entity { name = "rocket-silo", position = { -2.5, 0.5 }, force = "player", raise_built = true }
        elseif c.phase == "refuse" and t == c.phase_t + 210 then
            remote.call("diggy-dev", "open_chute", s.index, c.cx, 0)
            c.phase = "unpillar"; c.phase_t = t
        elseif c.phase == "unpillar" and t > c.phase_t + 90 and t % 20 == 0 then
            local w = table.remove(c.inner)
            if w and w.valid then player().mine_entity(w, true) end
            if #c.inner == 0 then c.phase = "accept"; c.phase_t = t end
        elseif c.phase == "accept" and t == c.phase_t + 150 then
            c.silo = s.create_entity { name = "rocket-silo", position = { c.cx + 0.5, 0.5 }, force = "player", raise_built = true }
            if c.silo and c.silo.valid then c.silo.rocket_parts = c.silo.prototype.rocket_parts_required end
            local e = s.create_entity { name = "electric-energy-interface", position = { c.cx - 8, 8 }, force = "player" }
            if e then e.electric_buffer_size = 1e10; e.power_production = 1e9 end
            s.create_entity { name = "substation", position = { c.cx - 5, 7 }, force = "player" }
            c.phase = "launch"
        elseif c.phase == "launch" and c.silo and c.silo.valid and t % 10 == 0 and not c.launched then
            local ok, res = pcall(function() return c.silo.launch_rocket() end)
            if ok and res then c.launched = t end
        end
        c.recording = not (c.phase == "launch" and not c.launched)
        if c.launched and c.done_at == 0 then c.done_at = t + 420 end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { R + 14, 0 }, w = 70, h = 34, zoom = 0.6, max = 6000,
}

-- Probe: a demolisher released into a dug Vulcanus hall, real engine.
SCENES.real_demolisher_vulcanus = {
    film = function()
        local s = goto_planet("vulcanus")
        return { surface = s, plan = plan(), i = 1, phase = "dig" }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 4 do
                local p = c.plan[c.i]
                if not p then c.phase = "spawn"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "spawn" and t == c.phase_t + 20 then
            local ok, err = pcall(function()
                c.demo = s.create_entity { name = "small-demolisher", position = { R + 34, 0 }, force = "enemy" }
            end)
            log("PROBE demolisher spawn ok=" .. tostring(ok) .. " " .. tostring(err))
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and (t - c.phase_t) % 120 == 0 then
            local segs = s.count_entities_filtered { type = { "segmented-unit", "segment" }, area = { { -200, -200 }, { 200, 200 } } }
            local rocks = s.count_entities_filtered { name = "diggy-rock-vulcanus", area = { { R + 10, -30 }, { R + 70, 30 } } }
            local rubble = s.count_entities_filtered { name = "diggy-rubble", area = { { -200, -200 }, { 200, 200 } } }
            log(string.format("PROBE t=%d demolisher_valid=%s segments=%d hall_rocks=%d rubble=%d", t, tostring(c.demo and c.demo.valid), segs, rocks, rubble))
        end
        if c.phase == "watch" and t > c.phase_t + 1500 then return true end
        return false
    end,
    view = { R + 22, 0 }, w = 90, h = 50, zoom = 0.5, max = 4000,
}

-- Probe: a pentapod raid on a pillared Gleba hall, real engine with B1.
SCENES.real_pentapods_gleba = {
    film = function()
        local s = goto_planet("gleba")
        s.peaceful_mode = false
        return { surface = s, plan = plan(), i = 1, phase = "dig" }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 4 do
                local p = c.plan[c.i]
                if not p then c.phase = "pillars"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "pillars" and t == c.phase_t + 2 then
            for x = R + 28, R + 41, 3 do
                for y = -6, 6, 3 do
                    if s.can_place_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" } then
                        s.create_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player", raise_built = true }
                    end
                end
            end
            c.phase = "raid"; c.phase_t = t
        elseif c.phase == "raid" and t == c.phase_t + 120 then
            for i, n in pairs({ "big-stomper-pentapod", "medium-strafer-pentapod", "medium-strafer-pentapod", "small-wriggler-pentapod", "small-wriggler-pentapod" }) do
                local pos = s.find_non_colliding_position(n, { R + 46, -4 + i * 2 }, 8, 0.5)
                if pos then
                    local u = s.create_entity { name = n, position = pos, force = "enemy" }
                    if u and u.commandable then
                        u.commandable.set_command { type = defines.command.attack_area, destination = { R + 34, 0 }, radius = 10, distraction = defines.distraction.by_anything }
                    end
                end
            end
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and (t - c.phase_t) % 120 == 0 then
            local walls = s.count_entities_filtered { name = "stone-wall", area = { { R + 26, -10 }, { R + 44, 10 } } }
            local pods = s.count_entities_filtered { type = { "spider-unit", "unit" }, force = "enemy", area = { { -100, -100 }, { 200, 100 } } }
            local rubble = s.count_entities_filtered { name = "diggy-rubble", area = { { R + 20, -20 }, { R + 50, 20 } } }
            log(string.format("PROBE gleba t=%d pillars=%d enemies=%d rubble=%d", t, walls, pods, rubble))
        end
        return c.phase == "watch" and t > c.phase_t + 1500
    end,
    view = { R + 22, 0 }, w = 80, h = 40, zoom = 0.55, max = 4000,
}

-- Probe: dig past the peaceful radius on Gleba; dig spawns are planet-themed.
SCENES.real_deep_gleba = {
    film = function()
        local s = goto_planet("gleba")
        s.peaceful_mode = true
        local tiles = {}
        for x = R - 3, 115 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1 }
    end,
    step = function(c, t)
        local s = c.surface
        if t > 10 and t % 2 == 0 then
            for _ = 1, 3 do
                local p = c.plan[c.i]
                if not p then break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        end
        if c.i > #c.plan and not c.logged then
            c.logged = true
            local counts = {}
            for _, e in pairs(s.find_entities_filtered { force = "enemy", area = { { 0, -40 }, { 140, 40 } } }) do
                counts[e.name] = (counts[e.name] or 0) + 1
            end
            log("PROBE deep gleba spawns " .. serpent.line(counts))
        end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { 88, 0 }, w = 64, h = 30, zoom = 0.7, max = 3000,
}

-- C1 on the real engine: a sanctuary, then one wall placed inside it.
for _, variant in pairs({ "bug", "fix" }) do
    SCENES["real_sanctuary_" .. variant] = {
        film = function()
            local s = game.surfaces.nauvis
            remote.call("diggy-dev", "sanctuary_fix", variant == "fix")
            local tiles = {}
            for x = R - 3, R + 14 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
            return { surface = s, plan = tiles, i = 1, phase = "dig", label = variant }
        end,
        step = function(c, t)
            local s = c.surface
            if c.phase == "dig" and t > 10 and t % 2 == 0 then
                for _ = 1, 3 do
                    local p = c.plan[c.i]
                    if not p then c.phase = "room"; c.phase_t = t; break end
                    mine_tile(s, p[1], p[2]); c.i = c.i + 1
                end
            elseif c.phase == "room" and t == c.phase_t + 10 then
                c.radius = remote.call("diggy-dev", "debug_room", s.index, R + 26, 0, "sanctuary")
                rendering.draw_text { surface = s, target = { R + 26, -(c.radius or 10) - 4 }, text = c.label == "fix" and "With the C1 fix" or "Shipped 0.3.1 rules", scale = 3, color = c.label == "fix" and { r = 0.6, g = 1, b = 0.6 } or { r = 1, g = 0.5, b = 0.4 }, alignment = "center" }
                c.phase = "wall"; c.phase_t = t
            elseif c.phase == "wall" and t == c.phase_t + 150 then
                local pos = s.find_non_colliding_position("stone-wall", { R + 22.5, 3.5 }, 4, 1) or { R + 22.5, 3.5 }
                s.create_entity { name = "stone-wall", position = pos, force = "player", raise_built = true }
                rendering.draw_text { surface = s, target = { pos.x or pos[1], (pos.y or pos[2]) + 1.5 }, text = "one wall placed", scale = 2, color = { r = 1, g = 1, b = 1 }, alignment = "center", time_to_live = 400 }
                c.phase = "watch"; c.phase_t = t
            elseif c.phase == "watch" and t > c.phase_t + 1200 then
                local rubble = s.count_entities_filtered { name = "diggy-rubble", area = { { R + 8, -20 }, { R + 44, 20 } } }
                log("PROBE sanctuary " .. c.label .. " rubble=" .. rubble)
                return true
            end
            return false
        end,
        view = { R + 18, 0 }, w = 64, h = 36, zoom = 0.6, max = 2500,
    }
end

-- U3 on the real engine: a chute in a Fulgora hall is a skylight; storms
-- strike only there. A rod under rock in the corridor never gets a hit.
SCENES.real_skylight_fulgora = {
    film = function()
        local s = goto_planet("fulgora")
        return { surface = s, plan = plan(), i = 1, phase = "dig", hits = 0 }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 4 do
                local p = c.plan[c.i]
                if not p then c.phase = "build"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "build" and t == c.phase_t + 2 then
            for x = R + 28, R + 41, 4 do
                for y = -6, 6, 4 do
                    local dx = x - (R + 34)
                    if dx * dx + y * y > 36 and s.can_place_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" } then
                        s.create_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player", raise_built = true }
                    end
                end
            end
            remote.call("diggy-dev", "open_chute", s.index, R + 34, 0)
            s.create_entity { name = "lightning-rod", position = { R + 33, -2 }, force = "player" }
            s.create_entity { name = "lightning-rod", position = { R + 36, 2 }, force = "player" }
            s.create_entity { name = "accumulator", position = { R + 31, 3 }, force = "player" }
            c.under = s.create_entity { name = "lightning-rod", position = { R + 8, 0 }, force = "player" }
            rendering.draw_text { surface = s, target = { R + 34, -9 }, text = "Skylight: open to the storm", scale = 2.5, color = { r = 0.6, g = 0.8, b = 1 }, alignment = "center" }
            rendering.draw_text { surface = s, target = { R + 8, -4 }, text = "Rod under rock", scale = 2, color = { r = 1, g = 0.8, b = 0.5 }, alignment = "center" }
            c.phase = "storm"; c.phase_t = t
        elseif c.phase == "storm" and t > c.phase_t + 900 then
            return true
        end
        return false
    end,
    view = { R + 22, 0 }, w = 64, h = 30, zoom = 0.7, max = 3000, daytime = 0.45,
}

-- Q2 on the real engine: an Aquilo hall held by ice pillars; a hot heat
-- pipe creeps in, the pillars melt, Diggy judges the ceiling.
SCENES.real_ice_aquilo = {
    film = function()
        local s = goto_planet("aquilo")
        return { surface = s, plan = plan(), i = 1, phase = "dig", pipe = 0 }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" then
            -- Pillars go in as the hall opens, so it never armed unsupported.
            if t % 2 == 0 then
                for _ = 1, 3 do
                    local p = c.plan[c.i]
                    if not p then c.phase = "heat"; c.phase_t = t; break end
                    mine_tile(s, p[1], p[2]); c.i = c.i + 1
                    if p[1] >= R + 27 and (p[1] - R - 27) % 3 == 1 and (p[2] + 7) % 3 == 1 then
                        local pos = { p[1] + 0.5, p[2] + 0.5 }
                        if s.can_place_entity { name = "diggy-ice-pillar", position = pos, force = "player" } then
                            s.create_entity { name = "diggy-ice-pillar", position = pos, force = "player", raise_built = true }
                        end
                    end
                end
            end
        elseif c.phase == "heat" and t == c.phase_t + 60 then
            local hi = s.create_entity { name = "heat-interface", position = { R + 18.5, 0.5 }, force = "player" }
            if hi then hi.temperature = 900 end
            rendering.draw_text { surface = s, target = { R + 18, -4 }, text = "Hot heat pipe goes in", scale = 2.2, color = { r = 1, g = 0.6, b = 0.3 }, alignment = "center" }
            rendering.draw_text { surface = s, target = { R + 34, -10 }, text = "Hall held up by ice pillars", scale = 2.2, color = { r = 0.6, g = 0.85, b = 1 }, alignment = "center" }
            c.phase = "pipe"; c.phase_t = t
        elseif c.phase == "pipe" and t % 12 == 0 and c.pipe < 22 then
            c.pipe = c.pipe + 1
            s.create_entity { name = "heat-pipe", position = { R + 18.5 + c.pipe, 0.5 }, force = "player" }
        elseif c.phase == "pipe" and c.pipe >= 22 and t > c.phase_t + 1500 then
            return true
        end
        return false
    end,
    view = { R + 22, 0 }, w = 64, h = 30, zoom = 0.7, max = 4000,
}

-- V2 on the real engine: dig toward a lava pocket; when the frontier
-- reaches it, lava floods the gallery until the wall dam.
SCENES.real_lava_vulcanus = {
    film = function()
        local s = goto_planet("vulcanus")
        local pool = remote.call("diggy-dev", "find_pool", s.index, R + 30, 0, 40)
        log("PROBE lava pool at " .. serpent.line(pool))
        local px, py = pool[1], pool[2]
        local a, b = {}, {}
        for x = R - 3, px do for y = -1, 1 do a[#a + 1] = { x, y } end end
        local step = py >= 0 and 1 or -1
        for y = 2 * step, py - step, step do for x = px - 1, px + 1 do b[#b + 1] = { x, y } end end
        return { surface = s, plan = a, plan2 = b, i = 1, j = 1, phase = "dig", px = px, py = py }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 3 do
                local p = c.plan[c.i]
                if not p then c.phase = "build"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "build" and t == c.phase_t + 2 then
            for y = -1, 1 do
                s.create_entity { name = "stone-wall", position = { R + 6.5, y + 0.5 }, force = "player", raise_built = true }
            end
            for x = R + 8, c.px - 2 do
                s.create_entity { name = "transport-belt", position = { x + 0.5, 1.5 }, direction = defines.direction.west, force = "player" }
            end
            for x = R + 10, c.px - 4, 6 do
                s.create_entity { name = "iron-chest", position = { x + 0.5, -0.5 }, force = "player" }
            end
            rendering.draw_text { surface = s, target = { R + 6.5, -4 }, text = "Wall dam", scale = 2.2, color = { r = 0.7, g = 1, b = 0.7 }, alignment = "center" }
            c.phase = "approach"; c.phase_t = t
        elseif c.phase == "approach" and t > c.phase_t + 60 and t % 4 == 0 then
            for _ = 1, 2 do
                local p = c.plan2[c.j]
                if not p then c.phase = "watch"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.j = c.j + 1
            end
        elseif c.phase == "watch" and t > c.phase_t + 900 then
            return true
        end
        return false
    end,
    view = { R + 22, 6 }, w = 66, h = 40, zoom = 0.65, max = 4000,
}

-- G2 on the real engine: two Gleba tunnels; the bare one grows back, the
-- paved and lit one stays open.
SCENES.real_regrowth_gleba = {
    film = function()
        local s = goto_planet("gleba")
        local tiles = {}
        for x = R - 3, R + 40 do
            for _, y in pairs({ -7, -6, -5, 5, 6, 7 }) do tiles[#tiles + 1] = { x, y } end
        end
        return { surface = s, plan = tiles, i = 1, phase = "dig" }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 6 do
                local p = c.plan[c.i]
                if not p then c.phase = "pave"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "pave" and t == c.phase_t + 2 then
            local tiles = {}
            for x = R + 2, R + 40 do for y = 5, 7 do tiles[#tiles + 1] = { name = "stone-path", position = { x, y } } end end
            s.set_tiles(tiles, true, false, true, true)
            for x = R + 4, R + 40, 7 do
                s.create_entity { name = "small-lamp", position = { x + 0.5, 6.5 }, force = "player" }
            end
            rendering.draw_text { surface = s, target = { R + 22, -11 }, text = "Bare tunnel: the living rock grows back", scale = 2.4, color = { r = 1, g = 0.6, b = 0.6 }, alignment = "center" }
            rendering.draw_text { surface = s, target = { R + 22, 10 }, text = "Paved and lit: stays open", scale = 2.4, color = { r = 0.6, g = 1, b = 0.6 }, alignment = "center" }
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and t > c.phase_t + 1200 then
            return true
        end
        return false
    end,
    view = { R + 18, 0 }, w = 64, h = 28, zoom = 0.7, max = 4000, daytime = 0.3,
}

-- Q3 on the real engine: dig deep on Aquilo, nests roll frozen in the ice;
-- bring heat to one and it wakes.
SCENES.real_frozen_aquilo = {
    film = function()
        local s = goto_planet("aquilo")
        -- Q3 is about nests, not ceilings: a long bare gallery would cave
        -- in and crush the frozen nests before the heat arrives.
        remote.call("diggy-dev", "set_collapse_enabled", false)
        local tiles = {}
        for x = R - 3, 64 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        for x = 65, 118 do for y = -4, 4 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1, phase = "dig", view = { 90, 0 } }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 4 do
                local p = c.plan[c.i]
                if not p then c.phase = "find"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
            c.recording = c.i > #c.plan - 120
        elseif c.phase == "find" then
            local nests = s.find_entities_filtered { type = "unit-spawner", area = { { 60, -40 }, { 130, 40 } } }
            log("PROBE frozen nests=" .. #nests)
            c.recording = true
            if #nests == 0 then return true end
            local n = nests[1]
            c.nest = n
            c.view = { n.position.x - 6, n.position.y }
            s.create_entity { name = "gun-turret", position = { n.position.x - 14, 0.5 }, force = "player" }.insert { name = "piercing-rounds-magazine", count = 100 }
            rendering.draw_text { surface = s, target = { n.position.x, n.position.y - 6 }, text = "Brood frozen in the ice", scale = 2.4, color = { r = 0.6, g = 0.85, b = 1 }, alignment = "center" }
            c.phase = "heat"; c.phase_t = t
        elseif c.phase == "heat" and t == c.phase_t + 120 then
            local pos = s.find_non_colliding_position("heat-interface", { c.nest.position.x - 6, c.nest.position.y }, 8, 1)
            local hi = pos and s.create_entity { name = "heat-interface", position = pos, force = "player" }
            if hi then hi.temperature = 900 end
            rendering.draw_text { surface = s, target = { c.nest.position.x - 6, c.nest.position.y + 4 }, text = "Heat arrives", scale = 2.2, color = { r = 1, g = 0.6, b = 0.3 }, alignment = "center" }
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and t > c.phase_t + 700 then
            return true
        end
        return false
    end,
    view = { 90, 0 }, w = 56, h = 30, zoom = 0.75, max = 4000,
}

-- P4 on the real engine: two identical halls, supports every 7 tiles;
-- stone walls (reach 4) in the north hall, tungsten struts (reach 7) south.
SCENES.real_struts_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        remote.call("diggy-dev", "set_collapse_enabled", false)
        local tiles = {}
        for x = R - 3, R + 26 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        for _, sign in pairs({ 1, -1 }) do
            for y = 2, 7 do for x = R + 24, R + 26 do tiles[#tiles + 1] = { x, y * sign } end end
            for y = 8, 20 do for x = R + 16, R + 34 do tiles[#tiles + 1] = { x, y * sign } end end
        end
        return { surface = s, plan = tiles, i = 1, phase = "dig" }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 8 do
                local p = c.plan[c.i]
                if not p then c.phase = "measure"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
            if c.i == 9 then
                rendering.draw_text { surface = s, target = { R + 25, -23 }, text = "Stone walls every 6 tiles (reach 4)", scale = 2.2, color = { r = 1, g = 0.7, b = 0.5 }, alignment = "center" }
                rendering.draw_text { surface = s, target = { R + 25, 23 }, text = "Tungsten struts every 6 tiles (reach 7)", scale = 2.2, color = { r = 0.6, g = 0.8, b = 1 }, alignment = "center" }
            end
        elseif c.phase == "measure" and t == c.phase_t + 2 then
            for x = R + 19, R + 31, 6 do
                for _, y in pairs({ 11, 17 }) do
                    for _, pair in pairs({ { -y, "stone-wall" }, { y, "diggy-tungsten-strut" } }) do
                        local pos = { x + 0.5, pair[1] + 0.5 }
                        if s.can_place_entity { name = pair[2], position = pos, force = "player" } then
                            s.create_entity { name = pair[2], position = pos, force = "player", raise_built = true }
                        end
                    end
                end
            end
        elseif c.phase == "measure" and t == c.phase_t + 20 then
            local north = remote.call("diggy-v1", "debug_max_stress", s.index, R + 16, -20, R + 34, -9)
            local south = remote.call("diggy-v1", "debug_max_stress", s.index, R + 16, 9, R + 34, 20)
            log(string.format("PROBE struts max stress: stone-wall hall %.2f, strut hall %.2f (threshold 3.57)", north or -1, south or -1))
            rendering.draw_text { surface = s, target = { R + 25, -21.5 }, text = string.format("peak stress %.2f", north or -1), scale = 1.8, color = { r = 1, g = 1, b = 1 }, alignment = "center" }
            rendering.draw_text { surface = s, target = { R + 25, 21.5 }, text = string.format("peak stress %.2f", south or -1), scale = 1.8, color = { r = 1, g = 1, b = 1 }, alignment = "center" }
            remote.call("diggy-dev", "set_collapse_enabled", true)
            remote.call("diggy-dev", "evaluate", s.index, R + 25, -14, 10)
            remote.call("diggy-dev", "evaluate", s.index, R + 25, 14, 10)
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and t > c.phase_t + 700 then
            return true
        end
        return false
    end,
    view = { R + 22, 0 }, w = 50, h = 50, zoom = 0.65, max = 3000,
}

-- M1 on the real engine with MTS: two teams' Vulcanus variants, the same
-- digs on each, compared tile by tile and entity by entity.
SCENES.real_mts_vulcanus = {
    film = function()
        local names = { "mts-vulcanus-1", "mts-vulcanus-2" }
        local surfs = {}
        for _, n in pairs(names) do
            local p = game.planets[n]
            log("PROBE mts planet " .. n .. " exists=" .. tostring(p ~= nil))
            if p then
                local s = p.surface or p.create_surface()
                s.request_to_generate_chunks({ 0, 0 }, 4)
                s.force_generate_chunk_requests()
                s.always_day = true
                surfs[#surfs + 1] = s
            end
        end
        local tiles = plan()
        return { surface = surfs[1], surfs = surfs, plan = tiles, i = 1, k = 1, phase = "dig" }
    end,
    step = function(c, t)
        if #c.surfs < 2 then return true end
        local s = c.surfs[c.k]
        local pl = player()
        if c.phase == "dig" then
            if pl.surface ~= s then
                pl.teleport(s.find_non_colliding_position("character", { -4, 0 }, 10, 0.5) or { -4, 0 }, s)
                if pl.character then pl.character.destructible = false end
                pl.clear_items_inside()
                c.surface = s
            end
            if t % 2 == 0 then
                for _ = 1, 6 do
                    local p = c.plan[c.i]
                    if not p then
                        if c.k == 1 then c.k = 2; c.i = 1; pl.clear_items_inside() else c.phase = "compare"; c.phase_t = t end
                        break
                    end
                    mine_tile(s, p[1], p[2]); c.i = c.i + 1
                end
            end
        elseif c.phase == "compare" and t == c.phase_t + 600 then
            local sig = {}
            for k, surf in pairs(c.surfs) do
                local counts, tiles = {}, {}
                for _, e in pairs(surf.find_entities_filtered { area = { { -20, -20 }, { 70, 20 } } }) do
                    if e.type ~= "character" and e.type ~= "explosion" and e.name ~= "item-on-ground" then counts[e.name] = (counts[e.name] or 0) + 1 end
                end
                for _, tl in pairs(surf.find_tiles_filtered { area = { { -20, -20 }, { 70, 20 } } }) do
                    tiles[tl.name] = (tiles[tl.name] or 0) + 1
                end
                sig[k] = serpent.line(counts, { sortkeys = true }) .. " | " .. serpent.line(tiles, { sortkeys = true })
                shot(surf, { R + 14, 0 }, 80, 36, 0.5, "shots/real_mts_vulcanus-" .. k .. ".png")
                log("PROBE mts seed " .. surf.name .. " = " .. surf.map_gen_settings.seed)
            end
            log("PROBE mts identical=" .. tostring(sig[1] == sig[2]))
            log("PROBE mts team1 " .. sig[1]:sub(1, 400))
            log("PROBE mts team2 " .. sig[2]:sub(1, 400))
            c.surface = c.surfs[2]
            return true
        end
        return false
    end,
    view = { R + 14, 0 }, w = 80, h = 36, zoom = 0.5, max = 3000,
}

-- W3 on the real engine: planet regions inside the Nauvis cave. Four
-- corridors dug from spawn cross into Vulcanus (W), Fulgora (E), Gleba (S)
-- and Aquilo (N) rock beyond 60 tiles.
SCENES.real_regions_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        remote.call("diggy-dev", "regions", true)
        local tiles = {}
        for d = R - 3, 100 do
            if d == 21 then for x = -1, 8 do for y = -21, -19 do tiles[#tiles + 1] = { x, y } end end end
            for w = -1, 1 do
                tiles[#tiles + 1] = { d, w }
                tiles[#tiles + 1] = { -d, w }
                tiles[#tiles + 1] = { w, d }
                tiles[#tiles + 1] = { w + (d > 20 and 7 or 0), -d }
            end
        end
        return { surface = s, plan = tiles, i = 1 }
    end,
    step = function(c, t)
        local s = c.surface
        if t > 10 and t % 2 == 0 then
            for _ = 1, 10 do
                local p = c.plan[c.i]
                if not p then break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        end
        if c.i > #c.plan and not c.labelled then
            c.labelled = true
            for _, l in pairs({ { 0, -112, "AQUILO" }, { 0, 112, "GLEBA" }, { -112, 0, "VULCANUS" }, { 112, 0, "FULGORA" }, { 0, -18, "NAUVIS core" } }) do
                rendering.draw_text { surface = s, target = { l[1], l[2] }, text = l[3], scale = 9, color = { r = 1, g = 0.8, b = 0.5 }, alignment = "center", vertical_alignment = "middle" }
            end
            rendering.draw_circle { surface = s, target = { 0, 0 }, radius = 60, width = 4, color = { r = 1, g = 1, b = 1, a = 0.5 } }
        end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { 0, 0 }, w = 240, h = 240, zoom = 0.18, max = 3000,
}

-- G4 on the real engine: red seams show in Gleba walls; digging one can
-- hatch a brood. Ordinary dig spawns are off so every hatchling is a seam's.
SCENES.real_seams_gleba = {
    film = function()
        local s = goto_planet("gleba")
        s.peaceful_mode = true
        remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0)
        remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0)
        local tiles = {}
        for x = R - 3, 130 do for y = -2, 2 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1, view = { 60, 0 } }
    end,
    step = function(c, t)
        local s = c.surface
        if t % 3 == 0 then
            for _ = 1, 4 do
                local p = c.plan[c.i]
                if not p then break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
                c.view = { math.max(60, p[1] - 20), 0 }
            end
        end
        if c.i > #c.plan and not c.logged then
            c.logged = true
            local counts = {}
            for _, e in pairs(s.find_entities_filtered { force = "enemy", type = { "unit", "spider-unit" }, area = { { 0, -40 }, { 160, 40 } } }) do
                counts[e.name] = (counts[e.name] or 0) + 1
            end
            log("PROBE seams " .. serpent.line(counts) .. " seam tiles=" .. s.count_tiles_filtered { name = "lowland-red-infection", area = { { 0, -10 }, { 140, 10 } } })
        end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { 60, 0 }, w = 64, h = 26, zoom = 0.7, max = 4000,
}

-- P1 on the real engine: a derelict room; opening its chest reads the star
-- chart and researches Planet discovery: Vulcanus.
SCENES.real_derelict_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        if player().character then player().character.destructible = false end
        local tiles = {}
        for x = R - 3, R + 14 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1, phase = "dig" }
    end,
    step = function(c, t)
        local s = c.surface
        local pl = player()
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 3 do
                local p = c.plan[c.i]
                if not p then c.phase = "room"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "room" and t == c.phase_t + 10 then
            remote.call("diggy-dev", "debug_room", s.index, R + 26, 0, "derelict")
            rendering.draw_text { surface = s, target = { R + 26, -15 }, text = "A derelict ship sealed in the rock", scale = 2.4, color = { r = 1, g = 0.85, b = 0.4 }, alignment = "center" }
            c.phase = "open"; c.phase_t = t
        elseif c.phase == "open" and t == c.phase_t + 150 then
            local chest = s.find_entities_filtered { name = "crash-site-chest-1", area = { { R + 10, -16 }, { R + 42, 16 } } }[1]
            c.before = pl.force.technologies["planet-discovery-vulcanus"].researched
            c.chest = chest
            if chest then
                pl.teleport(s.find_non_colliding_position("character", chest.position, 4, 0.5) or chest.position, s)
                pl.opened = chest
            end
            c.phase = "check"; c.phase_t = t
        elseif c.phase == "check" and t == c.phase_t + 5 then
            local after = pl.force.technologies["planet-discovery-vulcanus"].researched
            log("PROBE derelict chest=" .. tostring(c.chest ~= nil) .. " opened=" .. tostring(pl.opened ~= nil) .. " vulcanus discovery before=" .. tostring(c.before) .. " after=" .. tostring(after))
            if c.chest and c.chest.valid then
                rendering.draw_text { surface = s, target = { c.chest.position.x, c.chest.position.y + 2 }, text = after and "Star chart: Planet discovery Vulcanus researched" or "(no chart)", scale = 2.2, color = { r = 0.6, g = 1, b = 0.6 }, alignment = "center" }
            end
            c.phase = "watch"; c.phase_t = t
        elseif c.phase == "watch" and t > c.phase_t + 240 then
            return true
        end
        return false
    end,
    view = { R + 14, 0 }, w = 56, h = 34, zoom = 0.75, max = 3000,
}

-- E3 on the real engine: seismic charges ring a nest room; detonating them
-- brings the ceiling down on the nest.
SCENES.real_seismic_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        if player().character then player().character.destructible = false end
        local tiles = {}
        for x = R - 3, R + 12 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1, phase = "dig", cx = R + 26 }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            for _ = 1, 3 do
                local p = c.plan[c.i]
                if not p then c.phase = "room"; c.phase_t = t; break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
        elseif c.phase == "room" and t == c.phase_t + 10 then
            c.radius = remote.call("diggy-dev", "debug_room", s.index, c.cx, 0, "nest")
            c.charges = {}
            for k = 0, 5 do
                local a = k * math.pi / 3
                local pos = s.find_non_colliding_position("diggy-seismic-charge", { c.cx + math.cos(a) * (c.radius - 3), math.sin(a) * (c.radius - 3) }, 3, 0.5)
                if pos then c.charges[#c.charges + 1] = s.create_entity { name = "diggy-seismic-charge", position = pos, force = "player" } end
            end
            c.before = s.count_entities_filtered { force = "enemy", type = { "unit-spawner", "turret" }, area = { { c.cx - 20, -20 }, { c.cx + 20, 20 } } }
            rendering.draw_text { surface = s, target = { c.cx, -(c.radius + 4) }, text = "Seismic charges around a nest room", scale = 2.4, color = { r = 1, g = 0.6, b = 0.3 }, alignment = "center" }
            c.phase = "boom"; c.phase_t = t
        elseif c.phase == "boom" and t > c.phase_t + 120 and t % 8 == 0 then
            local ch = table.remove(c.charges)
            if ch and ch.valid then ch.die() end
            if #c.charges == 0 then c.phase = "watch"; c.phase_t = t end
        elseif c.phase == "watch" and t == c.phase_t + 120 then
            local after = s.count_entities_filtered { force = "enemy", type = { "unit-spawner", "turret" }, area = { { c.cx - 20, -20 }, { c.cx + 20, 20 } } }
            log("PROBE seismic nests+worms before=" .. tostring(c.before) .. " after=" .. after)
        elseif c.phase == "watch" and t > c.phase_t + 300 then
            return true
        end
        return false
    end,
    view = { R + 18, 0 }, w = 56, h = 36, zoom = 0.75, max = 3000,
}

-- R2 on the real engine: a launch shakes the cave; the weakly pillared
-- side gallery gives way, the chute hall stands.
SCENES.real_tremor_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        if player().character then player().character.destructible = false end
        remote.call("diggy-dev", "set_collapse_enabled", false)
        local cx = R + 22
        local tiles = {}
        for x = R - 3, cx - 10 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
        for x = cx - 10, cx + 10 do for y = -10, 10 do if (x - cx) ^ 2 + y * y <= 100 then tiles[#tiles + 1] = { x, y } end end end
        for x = cx + 11, cx + 34 do for y = -4, 4 do tiles[#tiles + 1] = { x, y } end end
        return { surface = s, plan = tiles, i = 1, phase = "dig", cx = cx }
    end,
    step = function(c, t)
        local s = c.surface
        if c.phase == "dig" and t % 2 == 0 then
            local mined, keep = 0, {}
            for _, p in pairs(c.plan) do
                if mined < 8 and mine_tile(s, p[1], p[2]) then
                    mined = mined + 1
                elseif s.get_tile(p[1], p[2]).name == "out-of-map" or #s.find_entities_filtered { area = { { p[1] + 0.05, p[2] + 0.05 }, { p[1] + 0.95, p[2] + 0.95 } }, type = "simple-entity" } > 0 then
                    keep[#keep + 1] = p
                end
            end
            c.plan = keep
            if #keep == 0 or t > 900 then c.phase = "build"; c.phase_t = t end
        elseif c.phase == "build" and t == c.phase_t + 2 then
            remote.call("diggy-dev", "open_chute", s.index, c.cx, 0)
            for x = c.cx - 9, c.cx + 9, 4 do
                for y = -9, 9, 4 do
                    local d = (x - c.cx) ^ 2 + y * y
                    if d > 36 and d < 100 and s.can_place_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" } then
                        s.create_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player", raise_built = true }
                    end
                end
            end
            for x = c.cx + 13, c.cx + 34, 5 do
                for _, y in pairs({ -3, 3 }) do
                    if s.can_place_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" } then
                        s.create_entity { name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player", raise_built = true }
                    end
                end
            end
            c.silo = s.create_entity { name = "rocket-silo", position = { c.cx + 0.5, 0.5 }, force = "player", raise_built = true }
            c.silo.rocket_parts = c.silo.prototype.rocket_parts_required
            local e = s.create_entity { name = "electric-energy-interface", position = { c.cx - 7, 7 }, force = "player" }
            if e then e.electric_buffer_size = 1e10; e.power_production = 1e9 end
            s.create_entity { name = "substation", position = { c.cx - 5, 5 }, force = "player" }
            rendering.draw_text { surface = s, target = { c.cx + 24, -8 }, text = "Side gallery: pillars every 5", scale = 2, color = { r = 1, g = 0.8, b = 0.5 }, alignment = "center" }
            c.phase = "settle"; c.phase_t = t
        elseif c.phase == "settle" and t == c.phase_t + 30 then
            local gal = remote.call("diggy-v1", "debug_max_stress", s.index, c.cx + 12, -4, c.cx + 34, 4)
            log(string.format("PROBE tremor gallery peak stress %.2f (tremor threshold 3.3, collapse 3.57)", gal or -1))
            remote.call("diggy-dev", "set_collapse_enabled", true)
            c.phase = "launch"
        elseif c.phase == "launch" and c.silo.valid and t % 10 == 0 and not c.launched then
            local ok, res = pcall(function() return c.silo.launch_rocket() end)
            if ok and res then c.launched = t end
        end
        c.recording = not (c.phase == "launch" and not c.launched)
        if c.launched and c.done_at == 0 then c.done_at = t + 400 end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { R + 32, 0 }, w = 70, h = 34, zoom = 0.65, max = 5000,
}

-- C2 on the real engine: a room arms; a wall-ghost grid goes down and
-- "bots" build one ghost every 20 ticks. Shipped rules vs ghost pause.
for _, variant in pairs({ "before", "after" }) do
    SCENES["real_countdown_" .. variant] = {
        film = function()
            local s = game.surfaces.nauvis
            if player().character then player().character.destructible = false end
            remote.call("diggy-dev", "ghost_pause", variant == "after")
            local tiles = {}
            for x = R - 3, R + 12 do for y = -1, 1 do tiles[#tiles + 1] = { x, y } end end
            return { surface = s, plan = tiles, i = 1, phase = "dig", cx = R + 27, label = variant }
        end,
        step = function(c, t)
            local s = c.surface
            if c.phase == "dig" and t % 2 == 0 then
                for _ = 1, 3 do
                    local p = c.plan[c.i]
                    if not p then c.phase = "room"; c.phase_t = t; break end
                    mine_tile(s, p[1], p[2]); c.i = c.i + 1
                end
            elseif c.phase == "room" and t == c.phase_t + 10 then
                c.radius = remote.call("diggy-dev", "debug_room", s.index, c.cx, 0, "empty")
                rendering.draw_text { surface = s, target = { c.cx, -(c.radius + 4) }, text = c.label == "after" and "With C2: countdown pauses for pending supports" or "Shipped rules: the countdown does not wait", scale = 2.2, color = c.label == "after" and { r = 0.6, g = 1, b = 0.6 } or { r = 1, g = 0.5, b = 0.4 }, alignment = "center" }
                c.phase = "arm"; c.phase_t = t
            elseif c.phase == "arm" and t == c.phase_t + 30 then
                for _, w in pairs(s.find_entities_filtered { type = "turret", force = "enemy", area = { { c.cx - 20, -20 }, { c.cx + 20, 20 } } }) do w.die() end
                c.phase = "ghosts"; c.phase_t = t
            elseif c.phase == "ghosts" and t == c.phase_t + 20 then
                c.ghosts = {}
                for x = c.cx - c.radius + 2, c.cx + c.radius - 2, 4 do
                    for y = -c.radius + 2, c.radius - 2, 4 do
                        if (x - c.cx) ^ 2 + y * y <= (c.radius - 2) ^ 2 then
                            local g = s.create_entity { name = "entity-ghost", inner_name = "stone-wall", position = { x + 0.5, y + 0.5 }, force = "player" }
                            if g then c.ghosts[#c.ghosts + 1] = g end
                        end
                    end
                end
                log("PROBE countdown " .. c.label .. " ghosts=" .. #c.ghosts .. " radius=" .. tostring(c.radius))
                c.phase = "build"; c.phase_t = t
            elseif c.phase == "build" and t % 90 == 0 then
                local g = table.remove(c.ghosts, 1)
                if g and g.valid then g.revive { raise_revive = true } end
                if #c.ghosts == 0 then c.phase = "watch"; c.phase_t = t end
            elseif c.phase == "watch" and t > c.phase_t + 1200 then
                local rubble = s.count_entities_filtered { name = "diggy-rubble", area = { { c.cx - 20, -20 }, { c.cx + 20, 20 } } }
                log("PROBE countdown " .. c.label .. " rubble=" .. rubble)
                return true
            end
            return false
        end,
        view = { R + 22, 0 }, w = 56, h = 38, zoom = 0.75, max = 4000,
    }
end

-- C3 on the real engine: a 700-tile corridor; dig spawns counted by depth
-- band, with and without the depth floor on evolution.
for _, variant in pairs({ "before", "after" }) do
    SCENES["real_depth_" .. variant] = {
        film = function()
            local s = game.surfaces.nauvis
            s.peaceful_mode = true
            if player().character then player().character.destructible = false end
            remote.call("diggy-dev", "depth_floor", variant == "after")
            local spots = {}
            for x = 80, 700, 2 do for y = -60, 60, 30 do spots[#spots + 1] = { x, y } end end
            return { surface = s, spots = spots, plan = spots, i = 1, label = variant, view = { 620, 0 } }
        end,
        step = function(c, t)
            local s = c.surface
            -- One real dig per spot: floor, a frontier rock, mined through
            -- Diggy's normal pipeline, so the spawn roll runs at that depth.
            for _ = 1, 8 do
                local p = c.spots[c.i]
                if not p then break end
                s.request_to_generate_chunks({ p[1], p[2] }, 1)
                s.force_generate_chunk_requests()
                s.set_tiles({ { name = "dirt-3", position = p } }, true, false, false)
                local r = s.create_entity { name = "diggy-rock", position = { p[1] + 0.5, p[2] + 0.5 } }
                if r then player().mine_entity(r, true) end
                c.i = c.i + 1
            end
            if player().get_main_inventory() then player().get_main_inventory().clear() end
            if c.i > #c.spots and not c.logged then
                c.logged = true
                for _, band in pairs({ { 65, 300 }, { 300, 660 }, { 660, 720 } }) do
                    local counts = {}
                    for _, e in pairs(s.find_entities_filtered { force = "enemy", area = { { band[1], -80 }, { band[2], 80 } } }) do
                        counts[e.name] = (counts[e.name] or 0) + 1
                    end
                    log("PROBE depth " .. c.label .. " " .. band[1] .. "-" .. band[2] .. " " .. serpent.line(counts, { sortkeys = true }))
                end
                c.done_at = t + 30
            end
            return c.done_at > 0 and t > c.done_at
        end,
        view = { 620, 0 }, w = 100, h = 40, zoom = 0.5, max = 4000,
    }
end

-- V3 check: do Vulcanus nest rolls spawn demolishers on real digs?
SCENES.real_depth_vulcanus = {
    film = function()
        local s = goto_planet("vulcanus")
        s.peaceful_mode = true
        local spots = {}
        for x = 80, 400, 2 do for y = -60, 60, 30 do spots[#spots + 1] = { x, y } end end
        return { surface = s, spots = spots, plan = spots, i = 1, view = { 200, 0 } }
    end,
    step = function(c, t)
        local s = c.surface
        for _ = 1, 8 do
            local p = c.spots[c.i]
            if not p then break end
            s.request_to_generate_chunks({ p[1], p[2] }, 1)
            s.force_generate_chunk_requests()
            s.set_tiles({ { name = "volcanic-ash-flats", position = p } }, true, false, false)
            local r = s.create_entity { name = "diggy-rock-vulcanus", position = { p[1] + 0.5, p[2] + 0.5 } }
            if r then player().mine_entity(r, true) end
            c.i = c.i + 1
        end
        if player().get_main_inventory() then player().get_main_inventory().clear() end
        if c.i > #c.spots and not c.logged then
            c.logged = true
            local counts = {}
            for _, e in pairs(s.find_entities_filtered { force = "enemy", area = { { 60, -100 }, { 420, 100 } } }) do
                if e.type ~= "segment" then counts[e.name] = (counts[e.name] or 0) + 1 end
            end
            log("PROBE vulcanus deep spawns " .. serpent.line(counts, { sortkeys = true }) .. " digs=" .. #c.spots)
            c.done_at = t + 30
        end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { 200, 0 }, w = 100, h = 40, zoom = 0.5, max = 4000,
}

-- W4 on the real engine: planets as depth rings (Expanse style).
SCENES.real_rings_nauvis = {
    film = function()
        local s = game.surfaces.nauvis
        remote.call("diggy-dev", "regions", "rings")
        local tiles = {}
        for d = R - 3, 175 do
            for w = -1, 1 do tiles[#tiles + 1] = { d, w } end
        end
        return { surface = s, plan = tiles, i = 1, view = { 95, 0 } }
    end,
    step = function(c, t)
        local s = c.surface
        if t > 10 and t % 2 == 0 then
            for _ = 1, 6 do
                local p = c.plan[c.i]
                if not p then break end
                mine_tile(s, p[1], p[2]); c.i = c.i + 1
            end
            if player().get_main_inventory() then player().get_main_inventory().clear() end
        end
        if c.i > #c.plan and not c.labelled then
            c.labelled = true
            for _, l in pairs({ { 30, "NAUVIS" }, { 75, "VULCANUS" }, { 105, "FULGORA" }, { 135, "GLEBA" }, { 165, "AQUILO" } }) do
                rendering.draw_text { surface = s, target = { l[1], -9 }, text = l[2], scale = 4, color = { r = 1, g = 0.8, b = 0.5 }, alignment = "center" }
            end
            for _, r in pairs({ 60, 90, 120, 150 }) do
                rendering.draw_line { surface = s, from = { r, -14 }, to = { r, 14 }, color = { r = 1, g = 1, b = 1, a = 0.6 }, width = 3 }
            end
        end
        return c.done_at > 0 and t > c.done_at
    end,
    view = { 92, 0 }, w = 186, h = 40, zoom = 0.33, max = 3000,
}

-- W2 progression check: dig on each planet, count research-trigger finds,
-- mine one of each, and report which trigger technologies completed.
local TRIGGERS = {
    vulcanus = { ["tungsten-carbide"] = { "big-volcanic-rock", "huge-volcanic-rock" }, ["calcite-processing"] = { "calcite" } },
    fulgora = { ["recycling"] = { "fulgoran-ruin-vault" } },
    gleba = { ["agriculture"] = { "iron-stromatolite" }, ["heating-tower"] = { "copper-stromatolite" }, ["yumako"] = { "yumako-tree" }, ["jellynut"] = { "jellystem" } },
    aquilo = { ["lithium-processing"] = { "lithium-iceberg-big" } },
}
local function research_prereqs(force, name, seen)
    seen = seen or {}
    local tech = force.technologies[name]
    if not tech or seen[name] then return end
    seen[name] = true
    for pname, pre in pairs(tech.prerequisites) do
        research_prereqs(force, pname, seen)
        pre.researched = true
    end
end
for planet, triggers in pairs(TRIGGERS) do
    SCENES["real_finds_" .. planet] = {
        film = function()
            local s = goto_planet(planet)
            s.peaceful_mode = true
            -- About research triggers, not ceilings: a bare 5-wide gallery
            -- would cave in and crush the finds.
            remote.call("diggy-dev", "set_collapse_enabled", false)
            local force = player().force
            local tiles = {}
            for x = R - 3, 200 do for y = -2, 2 do tiles[#tiles + 1] = { x, y } end end
            return { surface = s, plan = tiles, i = 1, view = { 150, 0 } }
        end,
        step = function(c, t)
            local s = c.surface
            local pl = player()
            if t % 2 == 0 then
                for _ = 1, 10 do
                    local p = c.plan[c.i]
                    if not p then break end
                    mine_tile(s, p[1], p[2]); c.i = c.i + 1
                end
                if pl.get_main_inventory() then pl.get_main_inventory().clear() end
            end
            if c.i > #c.plan and not c.logged then
                c.logged = true
                local out = {}
                local order = {}
                for tech in pairs(triggers) do order[#order + 1] = tech end
                table.sort(order)
                for _, tech in pairs(order) do
                    local names = triggers[tech]
                    research_prereqs(pl.force, tech)
                    local found = s.find_entities_filtered { name = names, area = { { -20, -20 }, { 220, 20 } } }
                    local before = pl.force.technologies[tech].researched
                    if found[1] then
                        pl.teleport(s.find_non_colliding_position("character", found[1].position, 6, 0.5) or found[1].position, s)
                        pl.mine_entity(found[1], true)
                    end
                    out[#out + 1] = string.format("%s: %d found, researched %s->%s", tech, #found, tostring(before), tostring(pl.force.technologies[tech].researched))
                end
                log("PROBE finds " .. planet .. " | " .. table.concat(out, " | "))
                c.done_at = t + 60
            end
            return c.done_at > 0 and t > c.done_at
        end,
        view = { 150, 0 }, w = 100, h = 30, zoom = 0.5, max = 4000,
    }
end

local function still(name)
    log("MOCK_STILL_START " .. name)
    local s, v = SCENES[name].still()
    shot(s, v[1], v[2], v[3], v[4], "shots/" .. name .. ".png")
    log("MOCK_BUILT " .. name)
    return true
end

local function film(name)
    local sc = SCENES[name]
    local ctx = sc.film()
    ctx.done_at = 0
    storage.film = { name = name, t = 0, frame = 0, ctx = ctx }
    log("MOCK_FILM_START " .. name)
    return true
end

script.on_event(defines.events.on_tick, function()
    local f = storage.film
    if not f then return end
    local sc = SCENES[f.name]
    local c = f.ctx
    if c.phase == nil and c.i > #c.plan and c.done_at == 0 then c.done_at = f.t + 300 end
    local done = sc.step(c, f.t)
    if f.t % 2 == 0 and c.recording ~= false then
        shot(c.surface, c.view or sc.view, sc.w, sc.h, sc.zoom, string.format("frames/%s/f%05d.png", f.name, f.frame), sc.daytime)
        f.frame = f.frame + 1
    end
    f.t = f.t + 1
    if done or f.t > sc.max then
        log("MOCK_DONE " .. f.name .. " frames=" .. f.frame)
        storage.film = nil
    end
end)

remote.add_interface("mocks", { still = still, film = film })
