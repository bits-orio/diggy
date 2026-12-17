-- Oasis: demo scenes for filming and tests (dev only; it costs nothing
-- while no demo runs: the stepper is a bus.tick that sleeps when its queue is empty).
--   remote diggy-v2.demo_oasis(player_index, variant, arg)
--     nil | "tier" arg=1..4   an oasis of that tier (hall, shrine, guards) next to the player
--     "ba"                    old (round 1, radius 12) and new oasis side by side
--     "build"                 assemblers, belt, inserters, furnaces built from the cursor, collapses on
--     "pumps"                 four offshore pumps into pipes and tanks, one per side
--     "chest"                 an oasis of tier arg, the player opens its reliquary
--     "guards"                tier arg (default 3): the guards are killed one by one
--   4th argument: region name ("gleba", "vulcanus", "aquilo"): the oasis sits in that planet region
--     "edge"                  a tier-1 hall with an ordinary cave pocket overlapping its edge: build to the
--                             edge, concrete across the border, hot cells counted inside and outside
-- Steps live in storage.oasis_demo as plain data (op, due tick), so a saved game resumes a demo.
local hash = require("__diggy__.scripts.lib.hash")
local planets = require("__diggy__.scripts.planets")
local collapse = require("__diggy__.scripts.collapse")
local devtools = require("__diggy-dev__.scripts.devtools")

return function(oasis)
    local KEY = "oasis-demo"
    local BUS

    -- A spot of undug rock near (x0, y0): void within r.
    local function virgin_spot(surface, x0, y0, r, accept)
        for ring = 0, 24 do
            for k = 0, math.max(0, ring * 4 - 1) do
                local a = ring == 0 and 0 or k / (ring * 4) * 2 * math.pi
                local x = math.floor(x0 + math.cos(a) * ring * 6)
                local y = math.floor(y0 + math.sin(a) * ring * 6)
                local open = surface.count_tiles_filtered { position = { x, y }, radius = r + 3, name = "out-of-map", invert = true }
                if open == 0 and (not accept or accept(x, y)) then return x, y end
            end
        end
    end

    local function clear_enemies(surface, pos, r)
        for _, e in pairs(surface.find_entities_filtered { position = pos, radius = r, force = "enemy" }) do e.destroy() end
    end

    local function queue(steps)
        storage.oasis_demo = { steps = steps, next = 1 }
        if BUS then BUS.wake(KEY) end
    end

    -- Make an oasis of a tier (the tier is pinned at any depth). keep_guards: leave the enemies.
    local START = { vulcanus = { -1, 0 }, gleba = { 0, 1 }, aquilo = { 0, -1 }, fulgora = { 1, 0 } }
    local function make(player, tier, keep_guards, region)
        local surface = player.surface
        local p = player.position
        local t = oasis.TIERS[tier]
        local g = t.guards
        local reach = t.r[2] + (g.n > 0 and g.r * 2 + 4 or 0) + 3
        local seed = surface.map_gen_settings.seed
        local accept
        if region then
            accept = function(x, y)
                for _, d in pairs({ { 0, 0 }, { reach, 0 }, { -reach, 0 }, { 0, reach }, { 0, -reach } }) do
                    if planets.region_at(x + d[1], y + d[2], seed) ~= region then return false end
                end
                return true
            end
        end
        local dir = START[region or "fulgora"]
        local x, y = virgin_spot(surface, p.x + dir[1] * (70 + t.r[2]), p.y + dir[2] * (70 + t.r[2]), reach, accept)
        if not x then return nil end
        oasis.force_tier = tier
        local radius = oasis.caverns.debug_room(surface, x, y, "sanctuary", player.force, nil)
        oasis.force_tier = nil
        collapse.evaluate_around(surface, { x = x, y = y }, radius + 4)
        if not keep_guards then clear_enemies(surface, { x, y }, reach + 8) end
        player.force.chart(surface, { { x - reach, y - reach }, { x + reach, y + reach } })
        return { x = x, y = y, radius = radius, tier = tier }
    end

    local function chest_of(surface, o)
        return surface.find_entities_filtered { name = oasis.CHEST, position = { o.x + 0.5, o.y + 0.5 }, radius = o.radius, limit = 1 }[1]
    end

    local function contents(chest)
        local out = {}
        for _, it in pairs(chest.get_inventory(defines.inventory.chest).get_contents()) do
            out[#out + 1] = (it.quality or "normal") .. " " .. it.name .. " x" .. it.count
        end
        return out
    end

    function oasis.build_plan(x, y)
        local plan = {}
        local function add(item, dx, dy, dir) plan[#plan + 1] = { item = item, pos = { x + 0.5 + dx, y + 0.5 + dy }, dir = dir } end
        for i = -2, 2 do add("assembling-machine-2", i * 4, 9, nil) end
        for dx = -10, 10 do add("transport-belt", dx, 12, defines.direction.east) end
        for i = -2, 2 do add("inserter", i * 4, 11, defines.direction.south) end
        for i = -2, 2 do add("small-electric-pole", i * 4 + 2, 11, nil) end
        for i = -3, 3 do add("stone-furnace", 11, math.floor(i * 2.5), nil) end
        for i = -3, 3 do add("transport-belt", 13, math.floor(i * 2.5), defines.direction.north) end
        return plan
    end

    -- ── steps ───────────────────────────────────────────────────────────────
    local function pending_count(surface)
        local n = 0
        for _, pc in pairs(storage.pending_collapses or {}) do
            if pc.surface_index == surface.index then n = n + 1 end
        end
        return n
    end

    local function text(surface, pos, s, ttl, player)
        rendering.draw_text { text = s, surface = surface, target = pos, color = { r = 0.4, g = 1, b = 0.8 }, scale = 2.0,
            alignment = "center", time_to_live = ttl or 300, players = { player } }
    end

    local OPS = {}
    function OPS.tp(player, s) player.teleport(s.pos, player.surface) end
    function OPS.text(player, s) text(player.surface, s.pos, s.text, s.ttl, player) end
    function OPS.log(player, s) log("OASIS " .. s.text) end
    function OPS.place(player, s)
        local pp = player.position
        local home = s.home
        if home then
            local hx, hy = s.pos[1] - home[1], s.pos[2] - home[2]
            local at = hx * hx + hy * hy > 81 and { s.pos[1] - 4, s.pos[2] } or home
            if (pp.x - at[1]) ^ 2 + (pp.y - at[2]) ^ 2 > 1 then player.teleport(at, player.surface) end
        end
        player.cursor_stack.set_stack { name = s.item, count = 5 }
        if player.can_build_from_cursor { position = s.pos, direction = s.dir } then
            player.build_from_cursor { position = s.pos, direction = s.dir }
        else
            log("OASIS place blocked " .. s.item .. " at " .. serpent.line(s.pos))
        end
        player.clear_cursor()
    end
    function OPS.concrete(player, s)
        player.teleport({ s.pos[1] - 1.5, s.pos[2] - 2.5 }, player.surface)
        player.cursor_stack.set_stack { name = "concrete", count = 5 }
        local ok = player.can_build_from_cursor { position = s.pos }
        local on = player.surface.get_tile(math.floor(s.pos[1]), math.floor(s.pos[2])).name
        if ok then player.build_from_cursor { position = s.pos } end
        player.clear_cursor()
        local now = player.surface.get_tile(math.floor(s.pos[1]), math.floor(s.pos[2])).name
        log("OASIS concrete at " .. serpent.line(s.pos) .. " on " .. on .. " allowed=" .. tostring(ok) .. " tile_after=" .. now)
        rendering.draw_text { text = ok and "+" or "x", surface = player.surface, target = { s.pos[1], s.pos[2] - 0.6 },
            color = ok and { r = 0.5, g = 0.5, b = 0.5 } or { r = 1, g = 0.3, b = 0.2 }, scale = 1.6, alignment = "center",
            time_to_live = 1500, players = { player } }
    end
    function OPS.kill(player, s)
        local e = player.surface.find_entities_filtered { position = s.pos, radius = s.radius, force = "enemy", limit = 1,
            type = s.type }[1]
        if e then e.die(player.force) end
    end
    function OPS.count(player, s)
        log("OASIS guards enemies=" .. player.surface.count_entities_filtered { position = s.pos, radius = s.radius, force = "enemy" })
    end
    function OPS.hot(player, s)
        local surface = player.surface
        collapse.evaluate_around(surface, { x = s.x, y = s.y }, s.radius)
        -- warning markers in view: inside the flagstone disc vs outside it
        local inside, outside = 0, 0
        for key in pairs(storage.warn_renders or {}) do
            local si, cx, cy = key:match("^(%d+):(-?%d+),(-?%d+)$")
            if tonumber(si) == surface.index then
                local dx, dy = tonumber(cx) + 1 - s.cx, tonumber(cy) + 1 - s.cy
                if dx * dx + dy * dy <= s.R * s.R then inside = inside + 1
                elseif math.abs(tonumber(cx) - s.x) <= s.radius and math.abs(tonumber(cy) - s.y) <= s.radius then outside = outside + 1 end
            end
        end
        log("OASIS edge markers_inside=" .. inside .. " markers_outside=" .. outside .. " pending=" .. pending_count(surface))
    end
    function OPS.tanks(player, s)
        local surface = player.surface
        for _, side in pairs(s.sides) do
            local tank = surface.find_entities_filtered { name = "pipe", position = side.pos, radius = 0.4, limit = 1 }[1]
            local pump = surface.find_entities_filtered { name = "offshore-pump", position = side.pump, radius = 0.5, limit = 1 }[1]
            local water = tank and tank.get_fluid_count("water") or 0
            log("OASIS pump " .. side.name .. " exists=" .. tostring(pump ~= nil) .. " status=" .. tostring(pump and pump.status)
                .. " far_pipe_water=" .. string.format("%.0f", water))
        end
    end
    function OPS.open(player, s)
        local chest = chest_of(player.surface, s.o)
        if chest then player.opened = chest end
    end

    local function step()
        local d = storage.oasis_demo
        if not d then if BUS then BUS.sleep(KEY) end return end
        local player = game.get_player(d.player_index or 1)
        if not (player and player.valid) then storage.oasis_demo = nil return end
        local now = game.tick
        while true do
            local s = d.steps[d.next]
            if not s then
                storage.oasis_demo = nil
                if BUS then BUS.sleep(KEY) end
                return
            end
            if now < s.at then return end
            d.next = d.next + 1
            OPS[s.op](player, s)
            if s.op == "place" then return end -- one build per tick
        end
    end

    -- ── scenes ──────────────────────────────────────────────────────────────
    function oasis.demo_before_after(player, surface)
        local p = player.position
        local seed = surface.map_gen_settings.seed
        local function one_region(x, y)
            local want = planets.region_at(x, y, seed)
            for _, d in pairs({ { -32, 0 }, { 32, 0 }, { 0, 20 }, { 0, -20 }, { -20, 0 }, { 20, 0 } }) do
                if planets.region_at(x + d[1], y + d[2], seed) ~= want then return false end
            end
            return true
        end
        local x, y = virgin_spot(surface, p.x + 40, p.y, 55, one_region)
        if not x then return nil end
        local ox, nx = x - 20, x + 20
        oasis.legacy = true
        oasis.force_tier = 1
        oasis.caverns.debug_room(surface, ox, y, "sanctuary", player.force, 12)
        oasis.legacy = false
        oasis.caverns.debug_room(surface, nx, y, "sanctuary", player.force, 17)
        oasis.force_tier = nil
        collapse.evaluate_around(surface, { x = ox, y = y }, 16)
        collapse.evaluate_around(surface, { x = nx, y = y }, 21)
        clear_enemies(surface, { x, y }, 70)
        player.force.chart(surface, { { x - 45, y - 25 }, { x + 45, y + 25 } })
        player.teleport({ x + 0.5, y + 0.5 }, surface)
        return { x = x, y = y }
    end

    function oasis.demo(player, variant, arg, region)
        local surface = player.surface
        storage.oasis_demo = nil
        if player.character then player.character_running_speed_modifier = 0 end
        if variant == "ba" then return oasis.demo_before_after(player, surface) end
        local tier = tonumber(arg) or (variant == "guards" and 3) or 1
        local keep = variant == "guards" or variant == "tier"
        local o = make(player, tier, keep, region)
        if not o then return nil end
        local x, y = o.x, o.y
        local t0 = game.tick
        local steps = {}
        local function add(s) s.at = s.at or t0; steps[#steps + 1] = s end
        player.teleport({ x + 0.5, y + 6.5 }, surface)
        if variant == "build" then
            settings.global["diggy-collapse-enabled"] = { value = true }
            local at = t0 + 120
            for _, b in ipairs(oasis.build_plan(x, y)) do
                add { op = "place", item = b.item, pos = b.pos, dir = b.dir, at = at, home = { x + 0.5, y + 6.5 } }
                at = at + 9
            end
            add { op = "tp", pos = { x + 0.5, y + 6.5 }, at = at }
            add { op = "text", text = "Built in the open: no pillars, no collapse, no warnings", pos = { x + 0.5, y - 12 }, ttl = 400, at = at + 300 }
            add { op = "log", text = "build placed=" .. #oasis.build_plan(x, y), at = at + 300 }
        elseif variant == "pumps" then
            -- one offshore pump per side, each into a line of pipes (the far pipe filling proves the flow)
            local c = { x + 0.5, y + 0.5 }
            local sides = { { "north", 0, -1, defines.direction.south }, { "east", 1, 0, defines.direction.west },
                { "south", 0, 1, defines.direction.north }, { "west", -1, 0, defines.direction.east } }
            local report = {}
            for _, sd in pairs(sides) do
                local pp = { c[1] + sd[2] * 4, c[2] + sd[3] * 4 }
                local ok = surface.can_place_entity { name = "offshore-pump", position = pp, direction = sd[4], force = player.force }
                local pump = surface.create_entity { name = "offshore-pump", position = pp, direction = sd[4], force = player.force }
                for r = 5, 8 do
                    surface.create_entity { name = "pipe", position = { c[1] + sd[2] * r, c[2] + sd[3] * r }, force = player.force }
                end
                local tp = { c[1] + sd[2] * 8, c[2] + sd[3] * 8 }
                report[#report + 1] = { name = sd[1], pos = tp, pump = pp }
                log("OASIS pump " .. sd[1] .. " can_place=" .. tostring(ok) .. " built=" .. tostring(pump ~= nil))
            end
            add { op = "tanks", sides = report, at = t0 + 300 }
            add { op = "tanks", sides = report, at = t0 + 900 }
            add { op = "text", text = "Four pumps, four sides", pos = { x + 0.5, y - 11 }, ttl = 900, at = t0 + 60 }
        elseif variant == "chest" then
            local chest = chest_of(surface, o)
            if chest then
                player.teleport({ chest.position.x, chest.position.y + 2 }, surface)
                local inv = contents(chest)
                log("OASIS chest tier=" .. tier .. " at " .. chest.position.x .. "," .. chest.position.y .. ": " .. table.concat(inv, "; "))
                add { op = "open", o = o, at = t0 + 60 }
                o.chest = { x = chest.position.x, y = chest.position.y, items = inv }
            end
        elseif variant == "guards" then
            player.teleport({ x + 0.5, y + 0.5 }, surface)
            -- the pockets are built one per tick after the breach: kill from tick 240 on, whatever stands then
            local at = t0 + 240
            add { op = "count", pos = { x + 0.5, y + 0.5 }, radius = o.radius + 20, at = at - 1 }
            for _ = 1, 40 do
                add { op = "kill", pos = { x + 0.5, y + 0.5 }, radius = o.radius + 20, at = at }
                at = at + 22
            end
            add { op = "log", text = "guards cleared", at = at + 60 }
        elseif variant == "edge" then
            settings.global["diggy-collapse-enabled"] = { value = true }
            local R = o.radius
            -- an ordinary cave pocket overlapping the hall's east edge (flagstone stays flagstone)
            devtools.open_blob(surface, x + R + 5, y + 8, 9)
            clear_enemies(surface, { x + R, y }, 30)
            player.force.chart(surface, { { x + R - 12, y - 14 }, { x + R + 18, y + 14 } })
            -- build right up to the flagstone edge, no pillars
            local at = t0 + 90
            local home = { x + R - 6.5, y + 0.5 }
            for _, dy in pairs({ -9, -6, -3, 0, 3 }) do
                add { op = "place", item = "stone-furnace", pos = { x + R - 3, y + dy }, home = home, at = at }
                at = at + 12
            end
            for dy = -9, 9 do
                add { op = "place", item = "transport-belt", pos = { x + R - 6.5, y + 0.5 + dy }, dir = defines.direction.north, home = home, at = at }
                at = at + 6
            end
            -- concrete along a line across the border: refused on flagstone, laid on the ordinary floor
            for dx = -5, 7 do
                add { op = "concrete", pos = { x + R + dx + 0.5, y + 8.5 }, at = at }
                at = at + 8
            end
            add { op = "hot", x = x + R, y = y + 4, radius = 16, cx = x, cy = y, R = R, at = at + 200 }
            add { op = "tp", pos = home, at = at }
            o.border = { x = x + R, y = y }
        end
        storage.oasis_demo = { steps = steps, next = 1, player_index = player.index }
        if BUS then BUS.wake(KEY) end
        return o
    end

    function oasis.demo_register(bus)
        BUS = bus
        bus.tick(step, KEY)
        bus.remote("demo_oasis", function(pi, variant, arg, region) return oasis.demo(game.get_player(pi), variant, arg, region) end)
    end
end
