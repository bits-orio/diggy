-- Event wiring for the rocket chute (scripts/chute.lua). control.lua still
-- routes real rocket-silo builds to chute.on_built; everything else is
-- registered here, with the filming remote
--   remote.call("diggy-v2", "demo_chute", player_index, "build"|"refuse"|"launch")
local chute = require("scripts.chute")
local demo = require("scripts.v2.chute_demo")
local collapse = require("scripts.collapse")
local mirror = require("scripts.lib.mirror")

local M = {}

local function names(...)
    local f = {}
    for _, n in pairs({ ... }) do
        if prototypes.entity[n] then f[#f + 1] = { filter = "name", name = n } end
    end
    return f
end

function M.register(bus)
    bus.init(function()
        storage.chutes = storage.chutes or {}
    end)

    if not prototypes.entity[chute.NAME] then return end

    local chute_f = names(chute.NAME, chute.PLACER)
    for _, ev in pairs({ "on_built_entity", "on_robot_built_entity", "script_raised_built", "script_raised_revive" }) do
        bus.on(defines.events[ev], chute.on_chute_built, chute_f)
    end
    -- Silo ghosts: refused outside a chute like the real thing.
    local ghost_f = { { filter = "ghost_type", type = "rocket-silo" } }
    bus.on(defines.events.on_built_entity, chute.on_ghost_built, ghost_f)
    bus.on(defines.events.script_raised_built, chute.on_ghost_built, ghost_f)

    -- Beacons near a chute: re-sync its mirrors only when something changes
    -- (built or removed nearby, modules edited by hand), plus one chute every
    -- 5 s for what has no event. Cheap when there are no chutes.
    local ports = chute.ports
    local function beacon_event(except)
        return function(event)
            local e = event.entity
            if not (e and e.valid) or not next(storage.chutes or {}) then return end
            ports.beacon_changed(storage.chutes, e.surface_index, e.position.x, e.position.y, except and e.unit_number)
        end
    end
    local beacon_f = { { filter = "type", type = "beacon" } }
    for _, ev in pairs({ "on_built_entity", "on_robot_built_entity", "script_raised_built", "script_raised_revive" }) do
        bus.on(defines.events[ev], beacon_event(false), beacon_f)
    end
    for _, ev in pairs({ "on_player_mined_entity", "on_robot_mined_entity", "on_entity_died", "script_raised_destroy" }) do
        bus.on(defines.events[ev], beacon_event(true), beacon_f)
    end
    local function beacon_touched(event)
        local e = event.entity
        if e and e.valid and e.type == "beacon" and next(storage.chutes or {}) then
            ports.beacon_changed(storage.chutes, e.surface_index, e.position.x, e.position.y)
        end
    end
    bus.on(defines.events.on_gui_closed, beacon_touched)
    bus.on(defines.events.on_player_fast_transferred, beacon_touched)
    bus.nth(300, function()
        if next(storage.chutes or {}) then ports.slow_step(storage.chutes) end
    end)

    bus.on("diggy-chute-build", chute.on_build_key)
    bus.on(defines.events.on_player_setup_blueprint, chute.on_setup_blueprint)

    local removed = { "on_player_mined_entity", "on_robot_mined_entity", "on_entity_died", "script_raised_destroy" }
    local real_f = names(chute.NAME)
    local silo_f = { { filter = "type", type = "rocket-silo" } }
    for _, ev in pairs(removed) do
        bus.on(defines.events[ev], chute.on_chute_removed, real_f)
        bus.on(defines.events[ev], chute.on_silo_removed, silo_f)
    end

    bus.nth(2, function(event)
        if next(storage.chutes or {}) then chute.on_nth_tick(event) end
    end)

    -- Filming scenes (chute_demo.lua): the stepper runs only while a scene does.
    bus.tick(function(event)
        if event.tick % 2 == 0 then demo.step(event.tick) end
        if not storage.chute_demo then bus.sleep("chute-demo") end
    end, "chute-demo")

    bus.remote("demo_chute", function(player_index, variant)
        local r = demo.start(player_index, variant or "build")
        bus.wake("chute-demo")
        return r
    end)

    -- Dev probe: highest ceiling stress per 2-tile ring round (x, y), on open
    -- cells only; logged and returned as "r=value ..." (threshold ~3.57).
    bus.remote("chute_probe", function(surface_index, x, y)
        local surface = game.surfaces[surface_index]
        local bands = {}
        for cx = 2 * math.floor((x - 24) / 2), x + 24, 2 do
            for cy = 2 * math.floor((y - 24) / 2), y + 24, 2 do
                local d = math.sqrt((cx + 1 - x) ^ 2 + (cy + 1 - y) ^ 2)
                local v = mirror.tile_value(surface, cx, cy)
                if d <= 24 and v >= 2 and v < 8 then
                    local b = 2 * math.floor(d / 2)
                    local s = collapse.compute_cell(surface, cx, cy)
                    if not bands[b] or s > bands[b] then bands[b] = s end
                end
            end
        end
        local out = {}
        for b = 0, 24, 2 do
            if bands[b] then out[#out + 1] = string.format("%d=%.2f", b, bands[b]) end
        end
        local line = table.concat(out, " ")
        log("CHUTE_PROBE " .. line)
        return line
    end)
end

return M
