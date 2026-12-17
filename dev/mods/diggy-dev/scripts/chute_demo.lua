-- Chute: self-contained demo scenes for filming.
--   build   carve a hall north of the player, build a chute from the
--           player's cursor, watch the ceiling open
--   refuse  (chute hall as above, built at once) carve a bay east of the
--           chute and try a rocket silo there from the cursor, then a ghost:
--           both refused with the message; then the silo goes into the
--           chute's opening and is accepted
--   launch  a silo built from the cursor inside the chute, powered, filled
--           with rocket parts and launched
-- One demo at a time; it runs from the chute module's 2-tick handler.
local chute = require("__diggy__.scripts.chute")
local world = require("__diggy__.scripts.world")
local mirror = require("__diggy__.scripts.lib.mirror")
local collapse = require("__diggy__.scripts.collapse")

local demo = {}

local HALL = 17      -- hall radius round the chute
local OFFSET = -26   -- chute centre relative to the player (north)

local function carve(surface, tiles)
    for _, t in pairs(tiles) do
        world.carve_tile(surface, t[1], t[2], game.forces.player, true)
        local tile = surface.get_tile(t[1], t[2])
        if tile.valid and tile.collides_with("water_tile") then
            surface.set_tiles({ { name = "dirt-5", position = t } })
            mirror.set_floor(surface, t[1], t[2], "dirt-5")
        end
    end
    world.advance_frontier(surface, tiles)
end

local function clear(surface, area)
    for _, e in pairs(surface.find_entities_filtered { area = area }) do
        if e.valid and e.type ~= "character" and e.type ~= "resource" and not e.name:find("^diggy%-rocket%-chute") then
            if e.type == "simple-entity" and e.name:find("^diggy%-") then mirror.set_rock(surface, e.position, false) end
            e.destroy()
        end
    end
end

local function hall(surface, c)
    local tiles = {}
    for dx = -HALL - 1, HALL + 1 do
        for dy = -HALL - 1, HALL + 1 do
            if dx * dx + dy * dy <= HALL * HALL then
                tiles[#tiles + 1] = { math.floor(c.x) + dx, math.floor(c.y) + dy }
            end
        end
    end
    carve(surface, tiles)
    clear(surface, { { c.x - 10, c.y - 10 }, { c.x + 10, c.y + 10 } })
end

local function find_chute(surface, c)
    for _, ch in pairs(chute.list()) do
        if ch.surface_index == surface.index and math.abs(ch.x - c.x) < 1 and math.abs(ch.y - c.y) < 1 then return ch end
    end
end

local function build_from_cursor(player, item, pos)
    local ok = false
    if player.character or player.controller_type == defines.controllers.god then
        player.cursor_stack.set_stack { name = item, count = 1 }
        if player.can_build_from_cursor { position = pos } then
            player.build_from_cursor { position = pos }
            ok = true
        end
        player.cursor_stack.clear()
    end
    return ok
end

local function centre(player)
    local p = player.position
    return { x = math.floor(p.x) + 0.5, y = math.floor(p.y) + OFFSET + 0.5 }
end

function demo.start(player_index, variant)
    local player = game.get_player(player_index)
    if not (player and player.valid) then return false end
    local surface = player.surface
    -- Re-use a chute near the player (an earlier demo's), else plan one north.
    local c, best = nil, 45 * 45
    for _, ch in pairs(chute.list()) do
        local dx, dy = ch.x - player.position.x, ch.y - player.position.y
        if ch.surface_index == surface.index and dx * dx + dy * dy < best then
            best = dx * dx + dy * dy
            c = { x = ch.x, y = ch.y }
        end
    end
    c = c or centre(player)
    local d
    d = { variant = variant, player_index = player_index, surface_index = surface.index, c = c, t0 = game.tick - game.tick % 2 }
    storage.chute_demo = d
    -- The hall is carved in one go; hold the ceiling until the chute's rock
    -- anchors stand (re-enabled by demo.step once a chute is in service).
    local setting = settings.global["diggy-collapse-enabled"]
    if setting.value and not d.held then
        d.held = true
        settings.global["diggy-collapse-enabled"] = { value = false }
    end
    hall(surface, c)
    if variant ~= "build" and not find_chute(surface, c) then
        chute.open(surface, c, player.force, false)
    end
    if variant == "refuse" then
        local tiles = {}
        for x = math.floor(c.x) + 9, math.floor(c.x) + 22 do
            for y = math.floor(c.y) - 7, math.floor(c.y) + 12 do tiles[#tiles + 1] = { x, y } end
        end
        carve(surface, tiles)
        clear(surface, { { c.x + 10, c.y - 7 }, { c.x + 22, c.y + 12 } })
        if player.character then player.teleport({ c.x + 15.5, c.y + 10.5 }, surface) end
    elseif player.character then
        player.teleport({ c.x, c.y + 12.5 }, surface)
    end
    -- (A god or spectator camera stays where the caller put it.)
    return true
end

local function release(d, surface)
    if d.held then
        d.held = nil
        settings.global["diggy-collapse-enabled"] = { value = true }
        collapse.evaluate_around(surface, d.c, HALL + 6)
    end
end

local function done()
    local d = storage.chute_demo
    if d and d.held then release(d, game.surfaces[d.surface_index]) end
    storage.chute_demo = nil
end

local STEPS = {}

STEPS.build = function(d, t, player, surface)
    if t == 120 then
        if not build_from_cursor(player, "diggy-rocket-chute", d.c) then
            chute.open(surface, d.c, player.force, true)
        end
    elseif t > 500 then
        done()
    end
end

STEPS.refuse = function(d, t, player, surface)
    local spot = { d.c.x + 15.5, d.c.y + 0.5 }
    if t == 60 then
        player.insert { name = "rocket-silo", count = 1 }
        if not build_from_cursor(player, "rocket-silo", spot) then
            -- Out of reach or blocked: the rule still answers for a raw build.
            local e = surface.create_entity { name = "rocket-silo", position = spot, force = player.force, raise_built = true }
            if e and e.valid then chute.on_built({ entity = e, player_index = player.index }) end
        end
    elseif t == 300 then
        surface.create_entity { name = "entity-ghost", inner_name = "rocket-silo", position = spot, force = player.force, raise_built = true }
    elseif t == 540 then
        -- ...and the same silo inside the chute's opening is accepted.
        local c = d.c
        if surface.count_entities_filtered { type = "rocket-silo", area = { { c.x - 6, c.y - 6 }, { c.x + 6, c.y + 6 } } } == 0 then
            if not build_from_cursor(player, "rocket-silo", { c.x, c.y }) then
                surface.create_entity { name = "rocket-silo", position = { c.x, c.y }, force = player.force, raise_built = true }
            end
        end
    elseif t > 760 then
        done()
    end
end

STEPS.launch = function(d, t, player, surface)
    local c = d.c
    if t == 30 then
        clear(surface, { { c.x - 6.4, c.y - 6.4 }, { c.x + 6.4, c.y + 6.4 } })
        if not build_from_cursor(player, "rocket-silo", { c.x, c.y }) then
            surface.create_entity { name = "rocket-silo", position = { c.x, c.y }, force = player.force, raise_built = true }
        end
        local eei = surface.create_entity { name = "electric-energy-interface", position = { c.x - 5.5, c.y - 3.5 }, force = player.force }
        if eei then
            eei.electric_buffer_size = 1e10
            eei.power_production = 1e9
        end
        surface.create_entity { name = "substation", position = { c.x - 5.5, c.y - 5.5 }, force = player.force }
    elseif t == 60 then
        local silo = surface.find_entities_filtered { type = "rocket-silo", position = { c.x, c.y }, radius = 2 }[1]
        if silo then
            d.silo = silo
            silo.rocket_parts = silo.prototype.rocket_parts_required
        else
            done()
        end
    elseif t > 60 and t % 10 == 0 and d.silo and d.silo.valid and not d.launched then
        if d.silo.rocket_silo_status == defines.rocket_silo_status.rocket_ready then
            local ok, res = pcall(function() return d.silo.launch_rocket() end)
            if ok and res then d.launched = t end
        end
    elseif d.launched and t > d.launched + 900 then
        done()
    elseif t > 6000 then
        done()
    end
end

function demo.step(tick)
    local d = storage.chute_demo
    if not d then return end
    local player = game.get_player(d.player_index)
    local surface = game.surfaces[d.surface_index]
    if not (player and player.valid and surface and surface.valid) then return done() end
    local fn = STEPS[d.variant]
    if not fn then return done() end
    local t = tick - d.t0
    -- Hand the ceiling over to the chute once it stands (and, for "build",
    -- once its opening sequence has started).
    if d.held and t >= 124 and find_chute(surface, d.c) then release(d, surface) end
    fn(d, t, player, surface)
end

return demo
