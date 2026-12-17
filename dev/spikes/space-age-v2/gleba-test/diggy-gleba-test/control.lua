-- Dev-only test of the Gleba creatures (scripts/v2/gleba*.lua): builds the
-- demo scene headless and checks the owner's rules over a whole encounter.
--   variant (script.test_arg): "kill" (default) | "exit" | "swarm"
-- Lines: DIGGY_TEST PASS <name> / FAIL <name>: <why> / DONE.
local variant = (script.test_arg ~= nil and script.test_arg ~= "") and script.test_arg or "kill"
local failures = 0
local seen = { emerged = false, hitbox = false, stomped = 0, hurt = false, critters = 0, max_alpha = 0, alpha_before_entry = 0 }

local function check(name, ok, why)
    if ok then log("DIGGY_TEST PASS " .. name) else failures = failures + 1; log("DIGGY_TEST FAIL " .. name .. ": " .. (why or "")) end
end

local function finish()
    log("DIGGY_TEST DONE")
    script.finish_test(failures == 0)
end

local info
local LIMIT = 3600

script.on_event(defines.events.on_tick, function(e)
    if e.tick == 30 then
        if not script.active_mods["space-age"] then
            log("DIGGY_TEST PASS skipped-without-space-age")
            return finish()
        end
        local p = game.players[1]
        info = remote.call("diggy-v2", "demo_gleba", p.index, variant)
        check("demo-started", type(info) == "table" and info.started, serpent.line(info))
        if failures > 0 then return finish() end
    end
    if not info or e.tick < 31 or e.tick % 10 ~= 0 then return end
    local c = remote.call("diggy-v2", "gleba_check")
    seen.critters = math.max(seen.critters, c.critters)
    local check_rocks = c.rocks_now == c.rocks_before
    if not check_rocks then
        check("rocks-untouched", false, c.rocks_before .. " -> " .. c.rocks_now .. " at tick " .. e.tick)
        return finish()
    end
    for _, s in pairs(c.stalkers) do
        seen.emerged = seen.emerged or s.emerged
        seen.hitbox = seen.hitbox or s.hitbox
        seen.stomped = math.max(seen.stomped, s.stomped)
        seen.hurt = seen.hurt or s.hp < s.max_hp
        seen.max_alpha = math.max(seen.max_alpha, s.alpha)
        if s.s < s.entry_s - 3.6 then seen.alpha_before_entry = math.max(seen.alpha_before_entry, s.alpha) end
        if s.hitbox and s.alpha < 0.5 then check("hitbox-only-in-open", false, "alpha " .. s.alpha) end
    end
    local over = c.walkers == 0 and c.swarms == 0 and e.tick > 300
    if over or e.tick >= LIMIT then
        check("finished-in-time", over, "still active at tick " .. e.tick)
        check("rocks-untouched", c.rocks_now == c.rocks_before, c.rocks_before .. " -> " .. c.rocks_now)
        check("hidden-in-rock", seen.alpha_before_entry < 0.02, "alpha " .. seen.alpha_before_entry .. " deep in the rock")
        if variant == "swarm" then
            check("critters-came", seen.critters >= 8, "max critters " .. seen.critters)
            check("critters-gone", c.critters == 0, c.critters .. " left")
        else
            check("emerged", seen.emerged and seen.max_alpha > 0.95, "max alpha " .. seen.max_alpha)
            check("hitbox", seen.hitbox, "never targetable")
            check("stomped", seen.stomped > 0, "never stomped")
            check("wrecked", c.buildings_now < c.buildings_before, c.buildings_before .. " -> " .. c.buildings_now)
            if variant == "kill" then check("turrets-hurt-it", seen.hurt, "pool untouched") end
            if variant ~= "exit" then check("swarm-came", seen.critters > 0, "no critters") end
            check("critters-gone", c.critters == 0, c.critters .. " left")
        end
        log("DIGGY_TEST info " .. serpent.line(c) .. " seen " .. serpent.line(seen))
        finish()
    end
end)
