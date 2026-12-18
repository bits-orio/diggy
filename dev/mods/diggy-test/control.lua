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

local function quiet(name, fn)
    local ok, err = pcall(fn)
    check(name, ok, err)
end

script.on_event(defines.events.on_tick, function(e)
    local surface = game.surfaces.nauvis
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
    elseif e.tick == 800 then
        log("DIGGY_TEST DONE")
        script.finish_test(failures == 0)
    end
end)
