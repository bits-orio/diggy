-- Headless checks of the Magma Wyrm crossing (dev only; see ../run.sh).
-- script.test_arg picks the case:
--   cross  demo "default": it comes out, hunts, wrecks the belt and furnaces
--          on its line, rides over the wall line without hurting a wall,
--          leaves through the far wall; no rock or tile changes
--   kill   demo "kill": four uranium turrets kill it mid-crossing (health
--          pool polled from the hitboxes); carcass or ore; walls whole
--   ghost  demo "ghost": nothing built, nobody near: the crossing runs to
--          the far wall without ever creating a hitbox or a render object
local failures = 0
local function check(name, ok, why)
    if ok then log("DIGGY_TEST PASS " .. name)
    else failures = failures + 1; log("DIGGY_TEST FAIL " .. name .. ": " .. tostring(why)) end
end
local function finish()
    log("DIGGY_TEST DONE")
    script.finish_test(failures == 0)
end

script.on_event(defines.events.on_tick, function(ev)
    local case = script.test_arg ~= "" and script.test_arg or "cross"
    storage.t = storage.t or {}
    local t = storage.t
    if ev.tick == 30 then
        local p = game.players[1]
        if not p then check("player", false, "no player"); return finish() end
        local variant = case == "kill" and "kill" or case == "ghost" and "ghost" or "default"
        local r = remote.call("diggy-v2", "demo_wyrm", p.index, variant)
        check("demo builds", type(r) == "table" and r.id ~= nil, serpent.line(r))
        if type(r) ~= "table" or not r.id then return finish() end
        t.start = ev.tick
        local c0 = remote.call("diggy-v2", "wyrm_check")
        t.walls0, t.belts0, t.furnaces0 = c0.line_walls, c0.belts, c0.furnaces
        t.objects0 = #rendering.get_all_objects("diggy")
        log("DIGGY_TEST start " .. serpent.line(c0))
        check("refused outside vulcanus", remote.call("diggy-v2", "summon_wyrm", p.surface.index, 0, 0, 1) == false)
    elseif t.start and ev.tick % 20 == 0 then
        local c = remote.call("diggy-v2", "wyrm_check")
        if c.hitboxes > 0 then t.saw_hitbox = true end
        if c.state then
            if c.state.mood == "hunt" then t.saw_hunt = true end
            if c.state.mood == "calm" and c.state.visible > 0 then t.saw_calm = true end
            if c.state.watched then t.saw_watched = true end
        end
        if case == "ghost" then
            local n = #rendering.get_all_objects("diggy")
            t.max_objects = math.max(t.max_objects or 0, n)
        end
        if c.active == 0 and ev.tick > t.start + 300 then
            log("DIGGY_TEST end " .. serpent.line(c))
            check("rocks untouched", c.rocks_now == c.rocks_before, c.rocks_before .. " -> " .. c.rocks_now)
            check("no tile changed", c.voids_now == c.voids_before, c.voids_before .. " -> " .. c.voids_now)
            check("hitboxes gone", c.hitboxes == 0, c.hitboxes)
            check("walls all standing", c.walls_now == c.walls_before, c.walls_before .. " -> " .. c.walls_now)
            check("no wall scratched", c.walls_damaged == 0, c.walls_damaged)
            if case == "ghost" then
                check("never a hitbox", not t.saw_hitbox)
                check("no render objects while unwatched", (t.max_objects or 0) <= t.objects0 + 2, t.objects0 .. " -> " .. tostring(t.max_objects))
                check("left through the wall", c.outcome == "left", c.outcome)
            else
                check("hitboxes appeared", t.saw_hitbox)
                check("watched", t.saw_watched)
                check("hunted", t.saw_hunt)
            end
            if case == "kill" then
                check("killed", c.outcome == "killed", c.outcome)
                check("loot", c.corpses > 0 or c.ore_on_ground > 0, serpent.line(c))
            elseif case == "cross" then
                check("left through the wall", c.outcome == "left", c.outcome)
                check("belt cut", c.belts < t.belts0, t.belts0 .. " -> " .. c.belts)
                check("furnaces wrecked", c.furnaces < t.furnaces0, t.furnaces0 .. " -> " .. c.furnaces)
                check("wall line whole", c.line_walls == t.walls0, t.walls0 .. " -> " .. c.line_walls)
            end
            return finish()
        elseif ev.tick > t.start + 3400 then
            check("finished in time", false, serpent.line(c))
            return finish()
        end
    end
end)
