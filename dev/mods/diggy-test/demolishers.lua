-- Demolishers (Space Age, the Vulcanus region of Nauvis). Regression test for
-- the Diggy 0.5.0 swarm: map-gen and dig-woken demolishers roamed the cave, and
-- every rock they crushed rolled a new dig spawn.
--   step 1: rocks killed by the enemy force open the rock but wake nothing
--   step 2: a player's dig on a nest roll rumbles: nothing wakes yet
--   step 3: after the warning one demolisher woke with a home, away from
--           the dig; more digs near it wake no second one
--   step 4: a new Vulcanus surface has no map-gen territories
--   final:  the demolisher broke no rock while it patrolled, and the save
--           repair removes a roaming demolisher and a map-style territory
local M = {}
local s = {}

local function vulcanus_spot()
    local core = remote.call("diggy-dev", "core")
    local far = 250 + core.shift
    for _, p in pairs({ { far, 0 }, { -far, 0 }, { 0, far }, { 0, -far } }) do
        if remote.call("diggy-dev", "theme_wall", 1, p[1], p[2]) == "diggy-rock-vulcanus" then
            return { x = p[1], y = p[2] }
        end
    end
end

local function rocks(surface, c, n)
    return surface.find_entities_filtered { name = "diggy-rock-vulcanus", position = c, radius = 14, limit = n }
end

local function near(surface, c, r)
    local n = 0
    for _, unit in pairs(surface.get_segmented_units()) do
        local p = unit.get_body_nodes()[1]
        if p and (p.x - c.x) ^ 2 + (p.y - c.y) ^ 2 < r * r then n = n + 1 end
    end
    return n
end

local function hostiles(surface, c)
    return surface.count_entities_filtered { position = c, radius = 80, force = "enemy", type = { "unit", "unit-spawner", "turret" } }
end

local function dig(surface, c, n, force)
    local list = rocks(surface, c, n)
    for _, r in pairs(list) do if r.valid then r.die(force) end end
    return #list
end

local function step1(surface, check)
    s.c = vulcanus_spot()
    check("demolishers: a Vulcanus region spot", s.c ~= nil, "none")
    if not s.c then return end
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0)
    remote.call("diggy-dev", "set_setting", "diggy-cavern-chance", 1)
    remote.call("diggy-v2", "open_blob", 1, s.c.x, s.c.y, 6)
    s.hostiles0 = hostiles(surface, s.c)
    s.enemy_dug = dig(surface, s.c, 20, "enemy")
end

local function step2(surface, check)
    if not s.c then return end
    check("demolishers: enemy digs wake nothing", s.enemy_dug > 0 and near(surface, s.c, 200) == 0
        and hostiles(surface, s.c) == s.hostiles0,
        serpent.line { dug = s.enemy_dug, units = near(surface, s.c, 200), hostiles = hostiles(surface, s.c), before = s.hostiles0 })
    remote.call("diggy-dev", "set_setting", "diggy-cavern-chance", 0)
    s.dug_at = rocks(surface, s.c, 1)[1]
    s.dug_at = s.dug_at and s.dug_at.position
    s.player_dug = dig(surface, s.c, 1)
    check("demolishers: a dig rumbles before anything wakes", s.player_dug == 1 and near(surface, s.c, 200) == 0,
        serpent.line { dug = s.player_dug, units = near(surface, s.c, 200) })
end

local function step3(surface, check)
    if not s.c then return end
    local units = surface.get_segmented_units()
    local home = units[1] and units[1].territory
    check("demolishers: after the warning one wakes with a small home",
        near(surface, s.c, 200) == 1 and home ~= nil and #home.get_chunks() <= 9,
        serpent.line { dug = s.player_dug, units = near(surface, s.c, 200), chunks = home and #home.get_chunks() })
    -- It woke a chamber away from the dig, not under the digger.
    local head = units[1] and units[1].get_body_nodes()[1]
    local d = head and s.dug_at and math.sqrt((head.x - s.dug_at.x) ^ 2 + (head.y - s.dug_at.y) ^ 2)
    check("demolishers: it wakes away from the dig", d ~= nil and d >= 6, serpent.line { distance = d })
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0)
    s.more_dug = dig(surface, s.c, 30)
    s.watch = true
end

local function step4(surface, check)
    if not s.c then return end
    check("demolishers: no second one wakes near the first", near(surface, s.c, 200) == 1,
        serpent.line { dug = s.more_dug, units = near(surface, s.c, 200) })
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0.02)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0.1)
    remote.call("diggy-dev", "set_setting", "diggy-cavern-chance", 0.05)
    local vulcanus = game.planets.vulcanus.surface or game.planets.vulcanus.create_surface()
    check("demolishers: a new Vulcanus has no map-gen territories", vulcanus.map_gen_settings.territory_settings == nil,
        serpent.line(vulcanus.map_gen_settings.territory_settings))
end

-- From step 3 on: rock an enemy kills near the woken demolisher.
function M.on_rock_died(event)
    if not (s.watch and event.force and event.force.name == "enemy") then return end
    local p = event.entity.position
    if (p.x - s.c.x) ^ 2 + (p.y - s.c.y) ^ 2 < 200 * 200 then s.crushed = (s.crushed or 0) + 1 end
end

-- An old save: a roaming demolisher and one guarding a territory, next to
-- the one woken in step 2.
local function repair(surface, check)
    surface.request_to_generate_chunks(s.c, 3)
    surface.force_generate_chunk_requests()
    surface.create_entity { name = "small-demolisher", position = { s.c.x + 60, s.c.y }, force = "enemy" }
    local t = surface.create_territory { chunks = { { x = math.floor(s.c.x / 32), y = math.floor(s.c.y / 32) + 2 } } }
    surface.create_segmented_unit { name = "small-demolisher", position = { s.c.x, s.c.y + 70 }, territory = t }
    local removed = remote.call("diggy-dev", "heal_demolishers")
    check("demolishers: the save repair removes them all", removed == 3 and #surface.get_segmented_units() == 0
        and #surface.get_territories() == 0, serpent.line { removed = removed, left = #surface.get_segmented_units() })
end

-- Hundreds of ticks after step 3: the demolisher patrolled its home, rock
-- all round it, and broke none.
function M.final(surface, check)
    if not s.c then return end
    local head = surface.get_segmented_units()[1]
    local p = head and head.get_body_nodes()[1]
    check("demolishers: a demolisher breaks no rock", s.watch and (s.crushed or 0) == 0 and p ~= nil,
        serpent.line { crushed = s.crushed, head = p, from = s.c })
    repair(surface, check)
end

M.steps = { step1, step2, step3, step4 }

return M
