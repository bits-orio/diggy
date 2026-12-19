-- Dev-only test mod (TEST_MOD in dev/harness.conf). Runs in the game's test
-- mode on a fresh map: logs DIGGY_TEST PASS/FAIL lines and DONE.
local SPACE_AGE = script.active_mods["space-age"] ~= nil
local DEV = true
local failures, t = 0, {}

local function check(name, ok, why)
    if ok then log("DIGGY_TEST PASS " .. name)
    else failures = failures + 1; log("DIGGY_TEST FAIL " .. name .. ": " .. tostring(why)) end
end

local function open_tiles(surface, cx, cy, r)
    local n = 0
    for x = cx - r, cx + r do for y = cy - r, cy + r do
        if surface.get_tile(x, y).name ~= "out-of-map" then n = n + 1 end
    end end
    return n
end

-- Enemy units near a point, as a list
local function enemies(surface, c, r)
    return surface.find_entities_filtered { position = c, radius = r, force = "enemy", type = "unit" }
end

local function clear(surface, c, r)
    for _, u in pairs(enemies(surface, c, r)) do u.destroy() end
end

-- Noise attacks (all in the Nauvis core). A hall far wider than the old
-- 40-tile wall search: the biters must still come out of its rock face.
-- A hall paved to its walls: nothing comes. Two noisy halls on one surface:
-- one attack per gap, the second only after it.
local HALL, PAVED, WET = { x = -150, y = 0 }, { x = -150, y = 220 }, { x = -150, y = 320 }
local NOISY = { { x = 150, y = 0 }, { x = 150, y = 150 } }

local function noise_scenes(surface)
    remote.call("diggy-v2", "open_blob", 1, HALL.x, HALL.y, 60)
    clear(surface, HALL, 120)
    remote.call("diggy-v2", "noise_attack", 1, HALL.x, HALL.y, 1)
    local units, inside = enemies(surface, HALL, 120), 0
    for _, u in pairs(units) do
        if surface.count_entities_filtered { position = u.position, radius = 6, type = "simple-entity" } == 0 then inside = inside + 1 end
    end
    check("noise attackers come out of the rock face, not the middle of a wide hall", #units > 0 and inside == 0,
        #units .. " units, " .. inside .. " with no rock within 6 tiles")

    remote.call("diggy-v2", "open_blob", 1, PAVED.x, PAVED.y, 8)
    clear(surface, PAVED, 60)
    local tiles = {}
    for x = PAVED.x - 16, PAVED.x + 16 do for y = PAVED.y - 16, PAVED.y + 16 do
        if surface.get_tile(x, y).name ~= "out-of-map" then tiles[#tiles + 1] = { name = "concrete", position = { x, y } } end
    end end
    surface.set_tiles(tiles, true, false, true, true)
    local who = remote.call("diggy-v2", "noise_attack", 1, PAVED.x, PAVED.y, 1)
    local face = remote.call("awe-host", "emerge_point", 1, PAVED, "wall", 4, 48)
    check("a hall paved up to its walls lets nothing out", who == nil and face == nil and #enemies(surface, PAVED, 60) == 0,
        tostring(who) .. " " .. serpent.line(face))

    -- A pool filling a hall up to its rock: water is no place to come out of
    remote.call("diggy-v2", "open_blob", 1, WET.x, WET.y, 8)
    clear(surface, WET, 60)
    local wet = {}
    for x = WET.x - 16, WET.x + 16 do for y = WET.y - 16, WET.y + 16 do
        if surface.get_tile(x, y).name ~= "out-of-map"
            and surface.count_entities_filtered { area = { { x, y }, { x + 1, y + 1 } }, type = "simple-entity" } == 0 then
            wet[#wet + 1] = { name = "water", position = { x, y } }
        end
    end end
    surface.set_tiles(wet, true, false, true, true)
    local pool = remote.call("awe-host", "emerge_point", 1, WET, "wall", 4, 48)
    check("a pool against the rock lets nothing out", #wet > 0 and pool == nil, #wet .. " water tiles, " .. serpent.line(pool))

    remote.call("diggy-dev", "set_setting", "diggy-noise-attack-gap", 10)
    for _, c in pairs(NOISY) do
        remote.call("diggy-v2", "open_blob", 1, c.x, c.y, 6)
        clear(surface, c, 60)
    end
    t.attacks0 = remote.call("diggy-v2", "noise_state", 1, 0, 0).attacks
end

local function noise_state() return remote.call("diggy-v2", "noise_state", 1, 0, 0) end

local function quiet(name, fn)
    local ok, err = pcall(fn)
    check(name, ok, err)
end

script.on_event(defines.events.on_tick, function(e)
    local surface = game.surfaces.nauvis
    -- Both noisy halls stay loud (a sweep closes every few ticks on this map)
    if DEV and e.tick > 40 and e.tick < 1300 and e.tick % 5 == 0 then
        for _, c in pairs(NOISY) do remote.call("diggy-v2", "noise_add", 1, c.x, c.y, 3000) end
    end
    if e.tick == 5 then
        t.open0 = open_tiles(surface, 0, 0, 40)
        t.rocks = surface.find_entities_filtered { name = "diggy-rock", area = { { -22, -22 }, { 22, 22 } }, limit = 60 }
        for _, r in pairs(t.rocks) do r.die() end
        check("rocks found to dig", #t.rocks > 0, "none")
        if DEV then
            local st = remote.call("diggy-dev", "planet_state")
            check("a new map has planet regions", st.regions == true, serpent.line(st))
            local core = remote.call("diggy-dev", "core")
            check("a new map has the big Nauvis core", st.layout == 2 and core.min >= 400, serpent.line(core))
            if SPACE_AGE then
                local inside = {}
                for _, p in pairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 0.7, 0.7 }, { -0.7, -0.7 } }) do
                    local w = remote.call("diggy-dev", "theme_wall", 1, p[1] * (core.min - 2), p[2] * (core.min - 2))
                    if w ~= "diggy-rock" then inside[#inside + 1] = tostring(w) end
                end
                check("only Nauvis inside the core", #inside == 0, table.concat(inside, ", "))
            end
            local walls, n = {}, 0
            local far = 250 + core.shift
            for _, p in pairs({ { far, 0 }, { -far, 0 }, { 0, far }, { 0, -far } }) do
                local w = remote.call("diggy-dev", "theme_wall", 1, p[1], p[2])
                if w and not walls[w] then walls[w] = true; n = n + 1 end
            end
            check(SPACE_AGE and "four planet regions around Nauvis" or "no regions without Space Age",
                SPACE_AGE and n == 4 or n == 1, serpent.line(walls))
            remote.call("diggy-v2", "open_blob", 1, 100, 0, 15)
            remote.call("diggy-dev", "evaluate", 1, 100, 0, 20)
            t.rubble0 = surface.count_entities_filtered { name = "diggy-rubble" }
        end
    elseif e.tick == 30 then
        check("digging opens floor", open_tiles(surface, 0, 0, 40) > t.open0, t.open0)
    elseif e.tick == 40 then
        if DEV then quiet("noise scenes", function() noise_scenes(surface) end) end
    elseif e.tick == 700 then
        if DEV then
            local rubble = surface.count_entities_filtered { name = "diggy-rubble" }
            check("an unsupported hall collapses", rubble > t.rubble0, t.rubble0 .. " -> " .. rubble)
        end
    elseif e.tick == 760 then
        if DEV then
            quiet("dev scene: walls gallery", function() if SPACE_AGE then remote.call("diggy-v2", "demo_walls", 1, "gallery") end end)
            quiet("dev scene: regions band", function() if SPACE_AGE then remote.call("diggy-v2", "demo_regions", 1, "vulcanus-aquilo") end end)
            quiet("dev scene: cinema", function() remote.call("diggy-v2", "cinema", 1, 1) end)
        end
    elseif e.tick == 300 then
        if DEV then
            local s = noise_state()
            check("two noisy halls: one attack, then the surface waits", s.attacks - t.attacks0 == 1 and s.wait > 0,
                serpent.line(s))
            t.first = s.last
        end
    elseif e.tick == 1300 then
        if DEV then
            local s = noise_state()
            check("after the gap the other hall is attacked", s.attacks - t.attacks0 == 2 and s.last ~= t.first,
                serpent.line(s) .. " first " .. tostring(t.first))
        end
    elseif e.tick == 1400 then
        log("DIGGY_TEST DONE")
        script.finish_test(failures == 0)
    end
end)
