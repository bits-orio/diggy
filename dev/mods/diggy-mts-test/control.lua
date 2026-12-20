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
-- Server-console steps: /dmt dig (every team world not dug yet), /dmt finish
-- (the main map, the comparison, DONE). Lines: DIGGY_TEST PASS/FAIL/OBS, and
-- DIGGY_TEST STEP <name> at the end of each step.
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
    say("STEP", "dug", table.concat(done, " "))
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
    say("STEP", "finished")
end

commands.add_command("dmt", "Diggy MTS test step (dev only)", function(c)
    if c.parameter == "dig" then step_dig()
    elseif c.parameter == "finish" then step_finish() end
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
