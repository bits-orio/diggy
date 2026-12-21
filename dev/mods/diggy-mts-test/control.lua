-- Dev-only driver behind dev/run-mts.sh: Diggy under Multi-Team Support with
-- real teams, claimed by a real client through MTS's landing pen.
--
-- Every team digs the same ground and must find the same ore and wells,
-- tile for tile and amount for amount, as the main map, on a map made with
-- non-default resource sliders (a team world is created from the planet's
-- defaults, so only reading the sliders from the main Nauvis makes them
-- match). Team worlds are dug before the main map: they start as copies of
-- its ground, and a dug main map would be copied rather than generated.
--
-- Then the three mods at play on the team worlds (Alien Wildlife Enemies
-- staged): a little burner mine per team draws noise attacks, which only
-- the online team gets; raids in all four regions; a light pack from a
-- Fulgora dig; a cave-in; the floor ladder by each team's own research;
-- the same state after a save and reload; a soak with a client connected.
--
-- Server-console steps (one argument at most): dig, base, watch_start,
-- watch_end <online surface>, raid <surface>, creatures <surface>,
-- fulgora <surface>, after_fulgora <surface>, collapse <surface>,
-- after_collapse <surface>, ladder, remember, after_load, soak_start,
-- soak_end <online surface>, finish (the main map, the ore comparison,
-- DONE). Lines: DIGGY_TEST PASS/FAIL/OBS, and DIGGY_TEST STEP <name> at the
-- end of each step.
local TAG = "DIGGY_TEST "
local function say(kind, name, detail)
    log(TAG .. kind .. " " .. name .. (detail ~= nil and (": " .. tostring(detail)) or ""))
end
local function check(name, ok, detail) say(ok and "PASS" or "FAIL", name, detail) end

-- Nauvis core ground (oil, uranium and the four common ores), and with
-- Space Age a patch of the Fulgora region past the core.
local AREAS = { { 60, 0, 14 }, { 250, 150, 20 }, { -300, -200, 18 }, { 0, -380, 14 } }
if script.active_mods["space-age"] then AREAS[#AREAS + 1] = { 640, 0, 14 } end

local function is_team_nauvis(name)
    return name:match("^mts%-nauvis%-%d+$") or name:match("^team%-%d+%-nauvis$")
end

local function dig(surface)
    for _, a in pairs(AREAS) do
        surface.request_to_generate_chunks({ a[1], a[2] }, math.ceil(a[3] * 1.4 / 32) + 1)
    end
    surface.force_generate_chunk_requests()
    for _, a in pairs(AREAS) do remote.call("diggy-v2", "open_blob", surface.index, a[1], a[2], a[3]) end
end

local function fingerprint(surface)
    local rows = {}
    for _, a in pairs(AREAS) do
        for _, r in pairs(surface.find_entities_filtered { type = "resource", position = { a[1], a[2] }, radius = a[3] * 1.4 + 2 }) do
            rows[#rows + 1] = string.format("%s %.1f %.1f %d", r.name, r.position.x, r.position.y, r.amount)
        end
    end
    table.sort(rows)
    return rows
end

local function summary(rows)
    local count = {}
    for _, r in pairs(rows) do
        local n = r:match("^(%S+)")
        count[n] = (count[n] or 0) + 1
    end
    return serpent.line(count)
end

local function first_difference(a, b)
    for i = 1, math.max(#a, #b) do
        if a[i] ~= b[i] then return i .. ": " .. tostring(a[i]) .. " vs " .. tostring(b[i]) end
    end
end

local function richness(surface, name)
    local c = (surface.map_gen_settings.autoplace_controls or {})[name]
    return c and c.richness or 1
end

local function step_dig()
    storage.dug = storage.dug or {}
    local done = {}
    for _, surface in pairs(game.surfaces) do
        if is_team_nauvis(surface.name) and not storage.dug[surface.name] then
            dig(surface)
            storage.dug[surface.name] = fingerprint(surface)
            say("OBS", "dug " .. surface.name, summary(storage.dug[surface.name])
                .. ", its own iron richness slider " .. richness(surface, "iron-ore")
                .. ", seed " .. surface.map_gen_settings.seed)
            done[#done + 1] = surface.name
        end
    end
    say("STEP", "dig", table.concat(done, " "))
end

local function step_finish()
    local nauvis = game.surfaces.nauvis
    dig(nauvis)
    local main = fingerprint(nauvis)
    say("OBS", "dug nauvis", summary(main) .. ", iron richness slider " .. richness(nauvis, "iron-ore")
        .. ", seed " .. nauvis.map_gen_settings.seed)
    local teams = 0
    for name, rows in pairs(storage.dug or {}) do
        teams = teams + 1
        local same = #rows == #main and first_difference(rows, main) == nil
        check(name .. " found the main map's ore and wells, tile for tile", same,
            #rows .. " vs " .. #main .. " entities" .. (same and "" or (", first difference " .. tostring(first_difference(rows, main)))))
    end
    check("at least two teams compared", teams >= 2, teams)
    check("the main map's sliders are not the defaults", richness(nauvis, "iron-ore") ~= 1, richness(nauvis, "iron-ore"))
    log(TAG .. "DONE")
    say("STEP", "finish")
end

-- ── play ─────────────────────────────────────────────────────────────────
local BASE = { x = 60, y = 60 }        -- the burner mine (Nauvis core)
local LADDER = { x = 60, y = -60 }     -- a concrete hall with the team's chest
local CAVE = { x = -60, y = 60 }       -- an unsupported hall that must fall
-- Clear of the ore areas above (their fingerprints reach 1.4 r + 2 tiles)
local FULGORA = { x = 640, y = 60 }
local REGIONS = {
    { name = "vulcanus", x = -640, y = 0 }, { name = "gleba", x = 0, y = 640 },
    { name = "fulgora", x = 640, y = -60 }, { name = "aquilo", x = 0, y = -640 },
}

local function teams()
    local out = {}
    for _, surface in pairs(game.surfaces) do
        if is_team_nauvis(surface.name) then out[#out + 1] = surface end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end

local function team_force(surface)
    local n = surface.name:match("^mts%-nauvis%-(%d+)$") or surface.name:match("^team%-(%d+)%-nauvis$")
    return n and game.forces["team-" .. n]
end

local function generate(surface, c, r)
    surface.request_to_generate_chunks({ c.x, c.y }, math.ceil(r / 32) + 1)
    surface.force_generate_chunk_requests()
end

local function hall(surface, c, r, force, tile)
    generate(surface, c, r * 1.4)
    remote.call("diggy-v2", "open_blob", surface.index, c.x, c.y, r)
    if tile then
        local tiles = {}
        for x = c.x - r * 1.4, c.x + r * 1.4 do for y = c.y - r * 1.4, c.y + r * 1.4 do
            if surface.get_tile(x, y).name ~= "out-of-map" then tiles[#tiles + 1] = { name = tile, position = { x, y } } end
        end end
        surface.set_tiles(tiles, true, false, true, true)
    end
    surface.create_entity { name = "wooden-chest", position = { c.x + 0.5, c.y + 0.5 }, force = force }
end

-- Stone-wall pillars every third tile, wherever there is room: a test hall
-- must not cave in on what it holds (the chest the floor ladder reads its
-- owner from, the mine, the raid targets). Laid after their contents.
local function pillars(surface, c, r, force)
    local n = 0
    for x = math.floor(c.x - r * 1.4), math.ceil(c.x + r * 1.4) do
        for y = math.floor(c.y - r * 1.4), math.ceil(c.y + r * 1.4) do
            -- offset from the hall's centre, so a pillar never lands on its chest
            if (x - c.x) % 3 == 1 and (y - c.y) % 3 == 1 and surface.get_tile(x, y).name ~= "out-of-map" then
                local p = { x + 0.5, y + 0.5 }
                if surface.can_place_entity { name = "stone-wall", position = p, force = force } then
                    -- raised as built: Diggy learns of new supports from that event
                    if surface.create_entity { name = "stone-wall", position = p, force = force, raise_built = true } then n = n + 1 end
                end
            end
        end
    end
    return n
end

local function step_base()
    storage.based = storage.based or {}
    local done = {}
    for _, surface in pairs(teams()) do
        local force = team_force(surface)
        if force and not storage.based[surface.name] then
            storage.based[surface.name] = true
            hall(surface, BASE, 12, force)
            local drills = 0
            for i = 0, 7 do
                local x, y = BASE.x - 7 + (i % 4) * 4, BASE.y - 3 + math.floor(i / 4) * 5
                for dx = 0, 1 do for dy = 0, 1 do
                    surface.create_entity { name = "iron-ore", position = { x + dx + 0.5, y + dy + 0.5 }, amount = 100000 }
                end end
                local d = surface.create_entity { name = "burner-mining-drill", position = { x + 1, y + 1 }, force = force,
                    raise_built = true }
                if d then
                    -- the soak measures attack pacing, not defence: the mine must
                    -- stay loud for half an hour (refuelled below)
                    d.destructible = false
                    storage.drills = storage.drills or {}
                    storage.drills[#storage.drills + 1] = d
                    d.get_fuel_inventory().insert { name = "coal", count = 50 }
                    -- a chest to mine into: on bare ground a drill stops at its first ore
                    local box = surface.create_entity { name = "wooden-chest", position = d.drop_position, force = force }
                    if box then box.destructible = false end
                    drills = drills + 1
                end
            end
            -- turrets keep the mine alive through the soak, so the noise goes on
            for k = 0, 5 do
                local a = k / 6 * 2 * math.pi
                local t = surface.create_entity { name = "gun-turret", force = force,
                    position = { BASE.x + math.cos(a) * 9, BASE.y + math.sin(a) * 9 } }
                if t then t.insert { name = "piercing-rounds-magazine", count = 200 } end
            end
            pillars(surface, BASE, 12, force)
            hall(surface, LADDER, 8, force, "concrete")
            pillars(surface, LADDER, 8, force)
            for _, r in pairs(REGIONS) do
                hall(surface, r, 20, force)
                for i = -3, 3 do
                    surface.create_entity { name = "stone-wall", position = { r.x + i + 0.5, r.y - 6.5 }, force = force }
                    surface.create_entity { name = "transport-belt", position = { r.x + i + 0.5, r.y + 2.5 }, force = force }
                end
                pillars(surface, r, 20, force)
            end
            -- Team 1 researches Reinforced flooring, team 2 does not
            if surface.name:match("1$") then force.technologies["diggy-reinforced-flooring"].researched = true end
            say("OBS", "base on " .. surface.name, drills .. " burner drills for " .. force.name)
            done[#done + 1] = surface.name
        end
    end
    say("STEP", "base", table.concat(done, " "))
end

local function attacks(surface)
    return remote.call("diggy-v2", "noise_state", surface.index, 0, 0).attacks_here
end

local function step_watch_start()
    storage.watch = {}
    for _, surface in pairs(teams()) do storage.watch[surface.name] = attacks(surface) end
    say("STEP", "watch_start", serpent.line(storage.watch))
end

local function step_watch_end(online)
    for _, surface in pairs(teams()) do
        local n = attacks(surface) - (storage.watch[surface.name] or 0)
        if surface.name == online then
            check("noise draws attacks on " .. surface.name .. ", its team online", n >= 1, n .. " attacks")
        else
            check("no noise attacks on " .. surface.name .. ", its team offline", n == 0, n .. " attacks")
        end
    end
    say("STEP", "watch_end")
end

local function creatures(surface)
    local parts, regions = {}, 0
    for _, r in pairs(REGIONS) do
        local n = 0
        for _, e in pairs(surface.find_entities_filtered { position = { r.x, r.y }, radius = 80, force = "enemy" }) do
            if e.name:sub(1, 4) == "awe-" then n = n + 1 end
        end
        if n > 0 then regions = regions + 1 end
        parts[#parts + 1] = r.name .. "=" .. n
    end
    return regions, table.concat(parts, " ")
end

local function step_raid(name)
    local surface = game.surfaces[name]
    game.forces.enemy.set_evolution_factor(0.5, surface)
    local parts, answered = {}, 0
    for _, r in pairs(REGIONS) do
        local ok, who = pcall(remote.call, "diggy-v2", "noise_attack", surface.index, r.x, r.y, 2)
        if ok and who then answered = answered + 1 end
        parts[#parts + 1] = r.name .. "=" .. tostring(ok and who or who)
    end
    check("raids on " .. name .. " in all four regions", answered == 4, table.concat(parts, ", "))
    say("STEP", "raid")
end

local function step_creatures(name)
    local regions, line = creatures(game.surfaces[name])
    check("creatures out on " .. name .. " in at least three regions", regions >= 3, line)
    say("STEP", "creatures")
end

local function step_fulgora(name)
    local surface = game.surfaces[name]
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0)
    generate(surface, FULGORA, 20)
    remote.call("diggy-v2", "open_blob", surface.index, FULGORA.x, FULGORA.y, 6)
    for _, e in pairs(surface.find_entities_filtered { position = FULGORA, radius = 40, force = "enemy" }) do e.destroy() end
    local rocks = surface.find_entities_filtered { position = FULGORA, radius = 12, type = "simple-entity", limit = 4 }
    for _, r in pairs(rocks) do r.die() end
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0.1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0.02)
    say("STEP", "fulgora", #rocks .. " rocks dug")
end

local function step_after_fulgora(name)
    local surface = game.surfaces[name]
    local units = surface.count_entities_filtered { position = FULGORA, radius = 60, force = "enemy", type = "unit" }
    local nests = surface.count_entities_filtered { position = FULGORA, radius = 60, force = "enemy", type = "unit-spawner" }
    check("a Fulgora dig on " .. name .. " brings a light pack, no nest", units > 0 and nests == 0,
        units .. " units, " .. nests .. " nests")
    say("STEP", "after_fulgora")
end

local function step_collapse(name)
    local surface = game.surfaces[name]
    generate(surface, CAVE, 30)
    storage.rubble = surface.count_entities_filtered { position = CAVE, radius = 30, name = "diggy-rubble" }
    remote.call("diggy-v2", "open_blob", surface.index, CAVE.x, CAVE.y, 15)
    remote.call("diggy-dev", "evaluate", surface.index, CAVE.x, CAVE.y, 20)
    say("STEP", "collapse")
end

local function step_after_collapse(name)
    local surface = game.surfaces[name]
    local n = surface.count_entities_filtered { position = CAVE, radius = 30, name = "diggy-rubble" }
    check("an unsupported hall on " .. name .. " caves in", n > (storage.rubble or 0), (storage.rubble or 0) .. " -> " .. n)
    say("STEP", "after_collapse")
end

-- What each team's floor research does to its own concrete hall
local function ladder_state()
    local out = {}
    for _, surface in pairs(teams()) do
        local force = team_force(surface)
        out[surface.name] = {
            reinforced = force and force.technologies["diggy-reinforced-flooring"].researched,
            land = remote.call("awe-host", "sealed", surface.index, LADDER.x, LADDER.y, "land"),
            machines = remote.call("diggy-v2", "noise_state", surface.index, 0, 0).machines,
        }
    end
    return out
end

local function step_ladder()
    local st = ladder_state()
    for name, v in pairs(st) do
        check("the floor ladder follows " .. name .. "'s own research", v.land == v.reinforced and (v.land == name:match("1$") ~= nil),
            serpent.line(v))
    end
    say("STEP", "ladder")
end

local function step_remember()
    storage.before = ladder_state()
    storage.before_teams = #teams()
    say("STEP", "remember", serpent.line(storage.before))
end

local function step_after_load()
    local now = ladder_state()
    check("team worlds survive the reload", #teams() == storage.before_teams, #teams())
    check("research, sealed floor and tracked machines survive the reload",
        serpent.line(now) == serpent.line(storage.before), serpent.line(now) .. " was " .. serpent.line(storage.before))
    say("STEP", "after_load")
end

local function step_soak_start()
    storage.soak = { tick = game.tick, before = {} }
    for _, surface in pairs(teams()) do storage.soak.before[surface.name] = attacks(surface) end
    say("STEP", "soak_start")
end

local function step_soak_end(online)
    local secs = (game.tick - storage.soak.tick) / 60
    local gap = settings.global["diggy-noise-attack-gap"].value
    for _, surface in pairs(teams()) do
        local n = attacks(surface) - storage.soak.before[surface.name]
        if surface.name == online then
            local want = math.max(0, math.floor(secs / gap) - 1) -- the gap is the only limit
            check("soak: " .. surface.name .. " attacked about once per gap", n >= want and n <= math.floor(secs / gap) + 1,
                string.format("%d attacks in %.0f s (gap %d s)", n, secs, gap))
        else
            check("soak: " .. surface.name .. " left alone while offline", n == 0, n .. " attacks")
        end
    end
    local connected = 0
    for _, p in pairs(game.connected_players) do connected = connected + 1 end
    check("soak: the client stayed connected", connected >= 1, connected)
    say("STEP", "soak_end", string.format("%.0f s", secs))
end

local STEPS = {
    dig = step_dig, finish = step_finish, base = step_base, watch_start = step_watch_start, watch_end = step_watch_end,
    raid = step_raid, creatures = step_creatures, fulgora = step_fulgora, after_fulgora = step_after_fulgora,
    collapse = step_collapse, after_collapse = step_after_collapse, ladder = step_ladder, remember = step_remember,
    after_load = step_after_load, soak_start = step_soak_start, soak_end = step_soak_end,
}

commands.add_command("dmt", "Diggy MTS test step (dev only)", function(c)
    local name, arg = (c.parameter or ""):match("^(%S+)%s*(%S*)")
    local fn = name and STEPS[name]
    if not fn then say("FAIL", "unknown step", c.parameter) return end
    local ok, err = pcall(fn, arg ~= "" and arg or nil)
    if not ok then
        say("FAIL", "step " .. name, err)
        say("STEP", name, "error")
    end
end)

-- Keep the mines fuelled (registered at parse time, the same on every peer)
script.on_nth_tick(1200, function()
    for _, d in pairs(storage.drills or {}) do
        if d.valid then d.get_fuel_inventory().insert { name = "coal", count = 20 } end
    end
end)

-- MTS's team-created event, registered the same way on every peer
local function hook()
    local id = remote.interfaces["mts-v1"] and remote.call("mts-v1", "get_event_id", "on_team_created")
    if id then
        script.on_event(id, function(e)
            say("STEP", "fixtures", "team=" .. tostring(e.force_name))
        end)
    end
end
script.on_init(hook)
script.on_load(hook)
