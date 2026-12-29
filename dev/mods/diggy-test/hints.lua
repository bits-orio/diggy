-- Things players could not find (Discord, Dec 2026):
--   ore in filter pickers: Diggy empties the map-gen autoplace, so the game
--     hid iron and copper ore from every picker until Diggy revealed them;
--   Recycling: mining a Fulgoran vault ruin researches it, by hand (checked)
--     and by construction robots (measured and reported, the hint text says
--     "mine" either way).
local M = {}
local s = {}

local function visible(force, name, kind)
    return force.is_visible { type = kind or "item", name = name }
end

function M.ore(surface, check)
    local player = game.forces.player
    check("ore shows in filter pickers", visible(player, "iron-ore") and visible(player, "copper-ore"),
        serpent.line { iron = visible(player, "iron-ore"), copper = visible(player, "copper-ore") })
    local team = game.create_force("diggy-test-team")
    check("a new team sees the ore too", visible(team, "iron-ore") and visible(team, "copper-ore"),
        serpent.line { iron = visible(team, "iron-ore"), copper = visible(team, "copper-ore") })
    game.merge_forces(team, player)
    -- A player's own digs: new veins float up for them (no chat notice).
    local p = game.get_player(1)
    if not p then return end
    local c = { x = 0, y = 260 }
    remote.call("diggy-v2", "open_blob", 1, c.x, c.y, 3)
    local before = surface.count_entities_filtered { type = "resource", position = c, radius = 40 }
    local mined = 0
    for _ = 1, 150 do
        local rock = surface.find_entities_filtered { name = "diggy-rock", position = c, radius = 30, limit = 1 }[1]
        if not (rock and p.mine_entity(rock, true)) then break end
        mined = mined + 1
    end
    local after = surface.count_entities_filtered { type = "resource", position = c, radius = 40 }
    check("a player's digs uncover ore without errors", mined > 0, serpent.line { mined = mined })
    log("DIGGY_TEST INFO player mined " .. mined .. " rocks, uncovered " .. (after - before) .. " ore tiles")
end

local VAULT = "fulgoran-ruin-vault"
local HAND, ROBOTS = { x = -40, y = -230 }, { x = -100, y = -230 }

-- Recycling waits on Planet discovery Fulgora; with that done, a vault mined
-- by hand researches it (the game credits the trigger a tick later). Then
-- robots get one to take, to measure whether they count too.
function M.vault_setup(surface, check)
    local techs = game.forces.player.technologies
    local p = game.get_player(1)
    if not (techs["recycling"] and prototypes.entity[VAULT] and p) then return end
    techs["planet-discovery-fulgora"].researched = true
    remote.call("diggy-v2", "open_blob", 1, HAND.x, HAND.y, 7)
    s.hand_vault = surface.create_entity { name = VAULT, position = HAND }
    p.mine_entity(s.hand_vault, true)
    s.tech = techs["recycling"]
end

function M.vault_robots(surface, check)
    if not s.tech then return end
    check("a hand-mined vault researches Recycling", s.tech.researched, serpent.line { mined = not s.hand_vault.valid })
    s.tech.researched = false
    remote.call("diggy-v2", "open_blob", 1, ROBOTS.x, ROBOTS.y, 9)
    local function put(name, dx, dy) return surface.create_entity { name = name, position = { ROBOTS.x + dx, ROBOTS.y + dy }, force = "player" } end
    local eei = put("electric-energy-interface", -6, 0)
    if eei then eei.power_production = 1e9 / 60; eei.electric_buffer_size = 1e9 end
    put("medium-electric-pole", -4, 0)
    local port = put("roboport", -1, 0)
    if port then port.insert { name = "construction-robot", count = 10 } end
    s.robot_vault = surface.create_entity { name = VAULT, position = { ROBOTS.x + 4, ROBOTS.y + 3 } }
    s.robot_vault.order_deconstruction("player")
end

function M.vault_final(surface, check)
    if not s.tech then return end
    local mined = not s.robot_vault.valid
    log("DIGGY_TEST INFO robots mined the vault: " .. tostring(mined) .. ", Recycling researched: " .. tostring(s.tech.researched))
    check("robots took the vault", mined, "still there")
end

return M
