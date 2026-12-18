-- Dev-only (dev/run-mp.sh, MP_WORLD in dev/harness.conf): keep creatures
-- out in every planet region while a client joins, so a desync or a
-- handler mismatch from the cave creatures (Alien Wildlife Enemies, staged
-- by run-mp: switchable tick handlers, render objects, storage-backed
-- caches) shows up in the join test.
-- Runs identically on server and client (same mod set, same events).
-- One hall per region, just outside the Nauvis core (115 tiles out on a
-- 0.4.0 map, shifted out with the core on newer ones).
local HALLS = {
    { name = "vulcanus", x = -115, y = 0 },
    { name = "gleba", x = 0, y = 115 },
    { name = "fulgora", x = 115, y = 0 },
    { name = "aquilo", x = 0, y = -115 },
}
-- The shift is read once in on_init and kept in storage, so a joining client
-- uses the server's halls.
local function sgn(v) return v > 0 and 1 or v < 0 and -1 or 0 end
local function halls()
    local shift, out = storage.shift or 0, {}
    for i, h in pairs(HALLS) do
        out[i] = { name = h.name, x = h.x + sgn(h.x) * shift, y = h.y + sgn(h.y) * shift }
    end
    return out
end

local function iface(name)
    return remote.interfaces["diggy-v2"] and remote.interfaces["diggy-v2"][name]
end

script.on_init(function()
    storage.shift = remote.interfaces["diggy-dev"] and remote.call("diggy-dev", "core").shift or 0
    local s = game.surfaces.nauvis
    for _, h in pairs(halls()) do s.request_to_generate_chunks({ h.x, h.y }, 2) end
    s.force_generate_chunk_requests()
end)

script.on_nth_tick(120, function(ev)
    if ev.tick ~= 120 then return end
    for _, h in pairs(halls()) do
        if iface("open_blob") then remote.call("diggy-v2", "open_blob", 1, h.x, h.y, 22) end
    end
    -- a little factory in each hall for them to wreck, walls beside it
    local s = game.surfaces.nauvis
    for _, h in pairs(halls()) do
        for i = -3, 3 do
            s.create_entity { name = "stone-wall", position = { h.x + i + 0.5, h.y - 6.5 }, force = "player" }
            s.create_entity { name = "transport-belt", position = { h.x + i + 0.5, h.y + 2.5 }, force = "player" }
        end
    end
    log("DIGGY_MP world ready")
end)

-- Creatures of Alien Wildlife Enemies ("awe-..." entities) around each hall.
local function creatures()
    local s = game.surfaces.nauvis
    local parts = {}
    for _, h in pairs(halls()) do
        local n = 0
        for _, e in pairs(s.find_entities_filtered { position = { h.x, h.y }, radius = 60, force = "enemy" }) do
            if e.name:sub(1, 4) == "awe-" then n = n + 1 end
        end
        parts[#parts + 1] = h.name .. "=" .. n
    end
    return table.concat(parts, " ")
end

script.on_nth_tick(900, function(ev)
    if ev.tick == 0 then return end
    log("DIGGY_MP creatures out: " .. creatures())
    -- through the noise director: waves, flyers and bosses as it decides;
    -- evolution climbs so later rounds bring bosses with escorts
    local round = math.floor(ev.tick / 900)
    game.forces.enemy.set_evolution_factor(math.min(0.9, 0.2 * round), game.surfaces.nauvis)
    local parts = {}
    for _, h in pairs(halls()) do
        if iface("noise_attack") then
            local ok, r = pcall(remote.call, "diggy-v2", "noise_attack", 1, h.x, h.y, 1 + round % 3)
            parts[#parts + 1] = h.name .. "=" .. tostring(ok and r)
        end
    end
    if iface("storm") then pcall(remote.call, "diggy-v2", "storm", 20) end
    log("DIGGY_MP round " .. round .. ": " .. table.concat(parts, ", "))
end)
