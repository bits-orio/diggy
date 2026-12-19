-- Dev-only (dev/run-legacy.sh). Two phases, told apart by this mod's own
-- version (the runner stages it as 0.1.1 for the load):
--   old Diggy (a past release): dig into the rock, put supports down, visit
--     another planet, research the rocket silo, generate far chunks, note what
--     the old Diggy says about its world, then save.
--   current Diggy loading that save: check the world kept its shape and that
--     digging, collapses and new ground still work.
-- A 0.3.x save has no planet regions; a 0.4.0 save has them with the small
-- Nauvis core, which it must keep.
local TAG = "DIGGY_LEGACY"
local PLANET = script.active_mods["space-age"] ~= nil
local NEW = script.active_mods["diggy-legacy-test"] == "0.1.1"
local function dev(fn, ...)
    if remote.interfaces["diggy-dev"] and remote.interfaces["diggy-dev"][fn] then return remote.call("diggy-dev", fn, ...) end
end

local function s() return storage.t end
local function nauvis() return game.surfaces.nauvis end

local function pass(name) log(TAG .. " PASS " .. name) end
local failures = 0
local function check(name, ok, why)
    if ok then pass(name) else failures = failures + 1; log(TAG .. " FAIL " .. name .. ": " .. tostring(why)) end
end

local function count(surface, name, x, y, r)
    return surface.count_entities_filtered { name = name, position = { x, y }, radius = r }
end

local function dig(surface, r, limit)
    local n = 0
    for _, e in pairs(surface.find_entities_filtered { name = "diggy-rock", area = { { -r, -r }, { r, r } }, limit = limit }) do
        if e.valid then e.die(); n = n + 1 end
    end
    return n
end

local function open_tiles(surface, r)
    local n = 0
    for x = -r, r do for y = -r, r do
        if surface.get_tile(x, y).name ~= "out-of-map" then n = n + 1 end
    end end
    return n
end

-- Old phase ---------------------------------------------------------------
local function old_phase(tick)
    local t = s()
    if tick == 60 then
        local surface = nauvis()
        t.open_before = open_tiles(surface, 40)
        t.dug = dig(surface, 22, 80)
        for i = -3, 3 do
            surface.create_entity { name = "stone-wall", position = { i * 3 + 0.5, 6.5 }, force = "player" }
        end
        surface.request_to_generate_chunks({ 230, 0 }, 3)
        surface.request_to_generate_chunks({ -230, 0 }, 3)
        surface.force_generate_chunk_requests()
        log(TAG .. " old: dug " .. t.dug .. " rocks, east rocks " .. count(surface, "diggy-rock", 230, 0, 60))
        game.forces.player.technologies["rocket-silo"].researched = true
        if PLANET then
            local v = game.planets["vulcanus"].create_surface()
            v.request_to_generate_chunks({ 0, 0 }, 3)
            v.force_generate_chunk_requests()
            log(TAG .. " old: vulcanus surface with " .. v.count_entities_filtered { area = { { -100, -100 }, { 100, 100 } } } .. " entities")
            t.old_v_diggy = dev("is_diggy", v.index) == true
        end
        -- What the old Diggy says about its world (0.4.0 and newer can tell)
        local st = dev("planet_state")
        t.old_regions = st and st.regions or false
        t.old_layout = st and st.layout or 1 -- 0.4.0 had one layout and no field for it
        t.old_theme = { far = dev("theme_wall", 1, 230, 0), near = dev("theme_wall", 1, 100, 0) }
        log(TAG .. " old: regions " .. tostring(t.old_regions) .. ", theme at 100,0 " .. tostring(t.old_theme.near)
            .. ", at 230,0 " .. tostring(t.old_theme.far))
    elseif tick == 400 then
        local surface = nauvis()
        log(TAG .. " old: open tiles " .. t.open_before .. " -> " .. open_tiles(surface, 40) .. ", rubble " .. surface.count_entities_filtered { name = "diggy-rubble" })
        game.server_save("legacy")
        log(TAG .. " SAVED")
    end
end

-- New phase ---------------------------------------------------------------
local function new_phase(tick)
    local t = s()
    local surface = nauvis()
    if tick == 10 then
        local st = remote.call("diggy-dev", "planet_state")
        local far, near = dev("theme_wall", 1, 230, 0), dev("theme_wall", 1, 100, 0)
        if not t.old_regions then
            check("old save keeps no regions", st.regions == false, serpent.line(st))
            check("theme far east is plain rock", far == "diggy-rock", tostring(far))
            check("rocket chute research follows the silo", game.forces.player.technologies["diggy-rocket-chute"].researched,
                "not researched")
        else
            check("old save keeps its regions", st.regions == true, serpent.line(st))
            check("and its Nauvis core", st.layout == t.old_layout and near == t.old_theme.near and far == t.old_theme.far,
                serpent.line { layout = st.layout, was_layout = t.old_layout, near = near, far = far, was = t.old_theme })
        end
        check("existing far chunks stay void", surface.get_tile(230, 0).name == "out-of-map", surface.get_tile(230, 0).name)
        if PLANET then
            local v = game.surfaces["vulcanus"]
            if t.old_v_diggy then
                check("visited planet stays a cave", v and dev("is_diggy", v.index) == true, serpent.line(st))
            else
                check("visited planet stays vanilla", v and st.vanilla and st.vanilla[v.index] == true
                    and dev("is_diggy", v.index) == false, serpent.line(st))
            end
        end
        t.east_rock = far or "diggy-rock"
        t.east_floor = t.old_regions and PLANET and "" or "^dirt"
        t.rubble0 = surface.count_entities_filtered { name = "diggy-rubble" }
        t.open0 = open_tiles(surface, 60)
        t.rocks0 = count(surface, "diggy-rock", 0, 0, 80)
        surface.request_to_generate_chunks({ 420, 0 }, 2)
        surface.force_generate_chunk_requests()
        t.dug = dig(surface, 40, 400)
        -- A hall carved far east, where a new map has Fulgora: here it is
        -- dirt and plain rock. A second, big one in the west with no
        -- supports: its ceiling must come down.
        remote.call("diggy-v2", "open_blob", 1, 230, 0, 9)
        remote.call("diggy-v2", "open_blob", 1, -100, 0, 15)
        remote.call("diggy-dev", "evaluate", 1, -100, 0, 20)
        if PLANET then
            local v = game.surfaces["vulcanus"]
            v.request_to_generate_chunks({ 400, 400 }, 1)
            v.force_generate_chunk_requests()
        end
    elseif tick == 60 then
        local floor = surface.get_tile(230, 0).name
        check("a hall in the old east has the floor it had", floor:find(t.east_floor) ~= nil and floor ~= "out-of-map", floor)
        local other = t.east_rock == "diggy-rock" and "diggy-rock-fulgora" or "diggy-rock"
        check("and the rock it had round it", count(surface, t.east_rock, 230, 0, 14) > 0
            and (not PLANET or count(surface, other, 230, 0, 14) == 0),
            t.east_rock .. " " .. count(surface, t.east_rock, 230, 0, 14)
                .. (PLANET and (", " .. other .. " " .. count(surface, other, 230, 0, 14)) or ""))
        check("new far chunks are void like the rest", surface.get_tile(420, 0).name == "out-of-map", surface.get_tile(420, 0).name)
        if PLANET and not t.old_v_diggy then
            local v = game.surfaces["vulcanus"]
            check("new vanilla-planet ground is untouched by Diggy", count(v, "diggy-rock-vulcanus", 400, 400, 60) == 0
                and v.get_tile(400, 400).name ~= "out-of-map", v.get_tile(400, 400).name)
        end
        check("digging removed rocks", t.dug > 0, "dug " .. t.dug)
    elseif tick == 900 then
        check("digging opened floor", open_tiles(surface, 60) > t.open0, t.open0 .. " -> " .. open_tiles(surface, 60))
        local rubble = surface.count_entities_filtered { name = "diggy-rubble" }
        check("unsupported ceilings still collapse", rubble > t.rubble0, t.rubble0 .. " -> " .. rubble)
        if PLANET then
            local g = game.planets["gleba"].create_surface()
            g.request_to_generate_chunks({ 0, 0 }, 2)
            g.force_generate_chunk_requests()
            t.gleba = g.index
        end
    elseif tick == 960 then
        if PLANET then
            local g = game.surfaces[t.gleba]
            check("a planet first visited after the update is a cave",
                remote.call("diggy-dev", "is_diggy", g.index) == true and count(g, "diggy-rock-gleba", 0, 0, 60) > 0,
                "rocks " .. count(g, "diggy-rock-gleba", 0, 0, 60))
        end
        log(TAG .. " DONE failures=" .. failures)
        script.finish_test(failures == 0)
    end
end

script.on_init(function() storage.t = {} end)
script.on_configuration_changed(function() storage.t = storage.t or {} end)

script.on_event(defines.events.on_tick, function(e)
    storage.t = storage.t or {}
    if NEW then
        storage.t.base = storage.t.base or e.tick
        new_phase(e.tick - storage.t.base)
    else
        old_phase(e.tick)
    end
end)
