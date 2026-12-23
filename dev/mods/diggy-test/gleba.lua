-- Gleba's enemies (Space Age, the Gleba region of Nauvis): the checks made
-- for demolishers in demolishers.lua, for pentapods. They never break the
-- cave's rock, like demolishers. Pentapods of every kind attack a chest:
-- once in an open hall with rock all round (stomps and strafer shots land
-- next to the rock face), once sealed behind rock (nothing to reach but
-- through the rock). Rock killed by the enemy force near either is counted.
local M = {}
local s = { crushed = 0 }

local PENTAPODS = { "small-wriggler-pentapod", "small-strafer-pentapod", "small-stomper-pentapod",
    "medium-wriggler-pentapod", "medium-strafer-pentapod", "medium-stomper-pentapod" }
local RANGE = 60

local function gleba_spot()
    local core = remote.call("diggy-dev", "core")
    local far = 250 + core.shift
    for _, p in pairs({ { far, 0 }, { -far, 0 }, { 0, far }, { 0, -far }, { far * 0.7, far * 0.7 }, { -far * 0.7, -far * 0.7 } }) do
        if remote.call("diggy-dev", "theme_wall", 1, p[1], p[2]) == "diggy-rock-gleba" then
            return { x = p[1], y = p[2] }
        end
    end
end

local function attack(surface, from, target)
    for i, name in pairs(PENTAPODS) do
        local pos = surface.find_non_colliding_position(name, { from.x + (i % 3) * 2, from.y + math.floor(i / 3) * 2 }, 8, 0.5)
        local e = pos and surface.create_entity { name = name, position = pos, force = "enemy" }
        if e and e.commandable then
            e.commandable.set_command { type = defines.command.attack, target = target, distraction = defines.distraction.none }
        end
    end
end

-- Rock the enemy kills in the Gleba region on a sure nest roll: no nest,
-- worm or pack.
local function enemy_digs(surface, check)
    local c = { x = s.c.x, y = s.c.y - 34 }
    local function hostiles()
        return surface.count_entities_filtered { position = c, radius = 30, force = "enemy", type = { "unit", "unit-spawner", "turret", "spider-unit" } }
    end
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0)
    remote.call("diggy-v2", "open_blob", 1, c.x, c.y, 8)
    local before = hostiles()
    local rocks = surface.find_entities_filtered { name = "diggy-rock-gleba", position = c, radius = 10, limit = 20 }
    for _, r in pairs(rocks) do if r.valid then r.die("enemy") end end
    local after = hostiles()
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0.02)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0.1)
    check("gleba: enemy digs wake nothing", #rocks > 0 and after == before,
        serpent.line { dug = #rocks, before = before, after = after })
end

-- A Gleba surface places no enemy bases of its own (only digs bring them).
local function planet_check(check)
    local gleba = game.planets.gleba.surface or game.planets.gleba.create_surface()
    local entity = gleba.map_gen_settings.autoplace_settings.entity
    local placed = {}
    for name in pairs(entity and entity.settings or {}) do placed[#placed + 1] = name end
    check("gleba: a new Gleba surface autoplaces no enemies",
        entity ~= nil and entity.treat_missing_as_default == false and #placed == 0, serpent.line(entity))
end

function M.setup(surface, check)
    s.c = gleba_spot()
    check("gleba: a Gleba region spot", s.c ~= nil, "none")
    if not s.c then return end
    local open, sealed = { x = s.c.x, y = s.c.y }, { x = s.c.x + 24, y = s.c.y }
    remote.call("diggy-v2", "open_blob", 1, open.x, open.y, 9)
    remote.call("diggy-v2", "open_blob", 1, sealed.x, sealed.y, 2)
    s.open_chest = surface.create_entity { name = "wooden-chest", position = { open.x + 0.5, open.y + 0.5 }, force = "player" }
    s.sealed_chest = surface.create_entity { name = "wooden-chest", position = { sealed.x + 0.5, sealed.y + 0.5 }, force = "player" }
    attack(surface, { x = open.x - 5, y = open.y - 3 }, s.open_chest)
    attack(surface, { x = open.x + 3, y = open.y + 3 }, s.sealed_chest)
    enemy_digs(surface, check)
    planet_check(check)
    s.watch = true
end

function M.on_rock_died(event)
    if not (s.watch and event.force and event.force.name == "enemy") then return end
    local p = event.entity.position
    if (p.x - s.c.x) ^ 2 + (p.y - s.c.y) ^ 2 < RANGE * RANGE then s.crushed = s.crushed + 1 end
end

function M.final(surface, check)
    if not s.c then return end
    local attackers = surface.count_entities_filtered { position = s.c, radius = RANGE, force = "enemy" }
    local state = serpent.line { crushed = s.crushed, attackers = attackers,
        open_chest = s.open_chest.valid and s.open_chest.health or "destroyed",
        sealed_chest = s.sealed_chest.valid and s.sealed_chest.health or "destroyed" }
    log("DIGGY_TEST gleba state " .. state)
    -- The open chest must have been attacked, or the run proves nothing.
    check("gleba: pentapods attacked and broke no rock", s.crushed == 0 and not (s.open_chest.valid and s.open_chest.health == s.open_chest.max_health), state)
end

return M
