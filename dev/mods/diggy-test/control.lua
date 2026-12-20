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
-- Counts and amounts in the ore window on seed 1 at default sliders: as
-- Diggy 0.4.3 placed them, with the oil yield tripled in 0.5.0
local ORE_PRINT = "coal=382/1158384 copper-ore=567/1993429 crude-oil=40/21760855 iron-ore=850/4261251 stone=499/1439992 uranium-ore=243/717751"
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

-- Ore veins (scripts/ore_veins.lua), read without digging: what each tile
-- of a window would hold, under test slider values.
local function scan(x1, y1, x2, y2)
    local tiles, count, sum = {}, {}, {}
    for x = x1, x2 do for y = y1, y2 do
        local v = remote.call("diggy-dev", "vein_at", 1, x, y)
        if v then
            tiles[x .. "," .. y] = v
            count[v.name] = (count[v.name] or 0) + 1
            sum[v.name] = (sum[v.name] or 0) + v.amount
        end
    end end
    return tiles, count, sum
end

local function ore_checks()
    local W = { 200, 100, 280, 180 } -- Nauvis core, 220 to 330 tiles out: every ore and oil
    local base, count, sum = scan(table.unpack(W))
    local print = {}
    for _, n in pairs({ "coal", "copper-ore", "crude-oil", "iron-ore", "stone", "uranium-ore" }) do
        print[#print + 1] = n .. "=" .. (count[n] or 0) .. "/" .. (sum[n] or 0)
    end
    print = table.concat(print, " ")
    check("default sliders give Diggy's own veins", print == ORE_PRINT, print)

    remote.call("diggy-dev", "ore_controls_test", { ["iron-ore"] = { frequency = 1, size = 1, richness = 2 },
        ["crude-oil"] = { frequency = 1, size = 1, richness = 0.5 } })
    local rich = scan(table.unpack(W))
    local bad = 0
    for k, v in pairs(base) do
        local r = rich[k]
        local want = v.name == "iron-ore" and math.floor(v.amount * 2) or v.name == "crude-oil" and math.floor(v.amount * 0.5) or v.amount
        if not r or r.name ~= v.name or math.abs(r.amount - want) > 1 then bad = bad + 1 end
    end
    check("richness slider scales the amount, same tiles", bad == 0, bad .. " tiles differ")

    remote.call("diggy-dev", "ore_controls_test", { ["iron-ore"] = { frequency = 1, size = 2, richness = 1 } })
    local _, wide = scan(table.unpack(W))
    local ratio = (wide["iron-ore"] or 0) / math.max(1, count["iron-ore"] or 0)
    check("size slider widens the veins", ratio > 1.5 and ratio < 2.6, string.format("iron tiles x%.2f", ratio))

    remote.call("diggy-dev", "ore_controls_test", { ["iron-ore"] = { frequency = 1, size = 0, richness = 1 },
        ["crude-oil"] = { frequency = 3, size = 1, richness = 1 } })
    local _, none = scan(table.unpack(W))
    check("size none removes the ore; oil frequency adds fields", (none["iron-ore"] or 0) == 0
        and (none["crude-oil"] or 0) > (count["crude-oil"] or 0), serpent.line(none))
    remote.call("diggy-dev", "ore_controls_test", nil)

    -- A Nauvis copy with the same seed but other sliders of its own: the
    -- sliders come from the map's own Nauvis, so every tile still matches.
    -- (Real MTS teams carry the map's sliders anyway: dev/run-mts.sh.)
    local mgs = game.surfaces.nauvis.map_gen_settings
    mgs.autoplace_controls = mgs.autoplace_controls or {}
    mgs.autoplace_controls["iron-ore"] = { frequency = 1, size = 1, richness = 3 }
    local team = game.create_surface("team-2-nauvis", mgs)
    local differ, compared = 0, 0
    for x = W[1], W[1] + 40 do for y = W[2], W[2] + 40 do
        local a, b = remote.call("diggy-dev", "vein_at", 1, x, y), remote.call("diggy-dev", "vein_at", team.index, x, y)
        compared = compared + 1
        if (a and a.name) ~= (b and b.name) or (a and a.amount) ~= (b and b.amount) then differ = differ + 1 end
    end end
    game.delete_surface(team)
    check("a team world gets the same veins and wells, tile for tile", differ == 0, differ .. " of " .. compared .. " differ")

    remote.call("diggy-dev", "ore_mixed_test", true)
    local mixed = scan(table.unpack(W))
    local same, kinds, neighbours = true, {}, 0
    for k, v in pairs(base) do if v.kind == "ore" and not (mixed[k] and mixed[k].kind == "ore") then same = false end end
    for k, v in pairs(mixed) do
        if v.kind == "ore" then
            kinds[v.name] = true
            if not (base[k] and base[k].kind == "ore") then same = false end
            local x, y = k:match("^(-?%d+),(-?%d+)$")
            local right = mixed[(tonumber(x) + 1) .. "," .. y]
            if right and right.kind == "ore" and right.name ~= v.name then neighbours = neighbours + 1 end
        end
    end
    local n = 0
    for _ in pairs(kinds) do n = n + 1 end
    check("mixed ore: the same ore tiles, the ores side by side", same and n >= 5 and neighbours > 100,
        tostring(same) .. " kinds=" .. n .. " mixed neighbours=" .. neighbours)
    remote.call("diggy-dev", "ore_mixed_test", nil)

    if SPACE_AGE then
        -- A Diggy 0.4.0 map: the Nauvis core ends 57 to 87 tiles out, short of
        -- oil (120) and uranium (250). The regions must carry both, or Oil and
        -- Uranium processing can never be researched.
        remote.call("diggy-dev", "set_layout", 1)
        local _, east = scan(130, -20, 330, 20)
        local _, south = scan(-20, 130, 20, 330)
        remote.call("diggy-dev", "set_layout", 2)
        check("a small-core map has crude oil and uranium in the regions",
            (east["crude-oil"] or 0) + (south["crude-oil"] or 0) > 0 and (east["uranium-ore"] or 0) + (south["uranium-ore"] or 0) > 0
                and (east["scrap"] or 0) > 0,
            serpent.line { east = east, south = south })
    end
end

-- AWE (when installed) in a Vulcanus-region hall paved up to its walls:
-- the wave comes out of the rock faces (Diggy's floor rule), the flyers drop
-- from the ceiling and the wyrm crosses face to face (AWE's own rules), so
-- paving stops only the wave. A bare hall beside it is the control.
local function awe_paving(surface)
    local paved, bare = { x = -700, y = 60 }, { x = -700, y = -60 }
    for _, c in pairs({ paved, bare }) do
        remote.call("diggy-v2", "open_blob", 1, c.x, c.y, 18)
        clear(surface, c, 60)
    end
    local tiles = {}
    for x = paved.x - 26, paved.x + 26 do for y = paved.y - 26, paved.y + 26 do
        if surface.get_tile(x, y).name ~= "out-of-map" then tiles[#tiles + 1] = { name = "concrete", position = { x, y } } end
    end end
    surface.set_tiles(tiles, true, false, true, true)
    local where = remote.call("diggy-dev", "theme_wall", 1, paved.x, paved.y) .. " / " .. remote.call("diggy-dev", "theme_wall", 1, bare.x, bare.y)
    local wave_bare = remote.call("awe", "wave", "vulcanus", 1, bare.x, bare.y, 8)
    local wave_paved = remote.call("awe", "wave", "vulcanus", 1, paved.x, paved.y, 8)
    local flyers = remote.call("awe", "flyer", "vulcanus", 1, paved.x, paved.y, 4)
    local wyrm = remote.call("awe", "boss", "vulcanus", 1, paved.x, paved.y, 1)
    local seen = serpent.line { where = where, wave_bare = wave_bare, wave_paved = wave_paved, flyers = flyers, wyrm = wyrm }
    check("AWE in Vulcanus: a paved hall stops the wave", wave_bare > 0 and wave_paved == 0, seen)
    check("AWE in Vulcanus: flyers and the wyrm still come to a paved hall", flyers > 0 and wyrm == true, seen)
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
    elseif e.tick == 50 then
        if DEV and SPACE_AGE and remote.interfaces["awe"] then quiet("AWE scenes", function() awe_paving(surface) end) end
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
    elseif e.tick == 1350 then
        if DEV then quiet("ore checks", ore_checks) end
    elseif e.tick == 1400 then
        log("DIGGY_TEST DONE")
        script.finish_test(failures == 0)
    end
end)
