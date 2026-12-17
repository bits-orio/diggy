-- Diggy as a host of Alien Wildlife Enemies (AWE, an optional
-- dependency). The data half is prototypes/v2/awe_host_rules.lua (walls and
-- supports protected, rock closes a tile, Diggy's own director). This is
-- the runtime half: the "awe-host" remote interface AWE asks its cold
-- questions through (hot ones, is_open and pick_target, AWE answers itself
-- from the rules). Registered whether or not AWE is installed: harmless.
--   region(surface_index, x, y)       planet region of a cave position, or nil
--   too_shallow(surface_index, x, y)  inside the Nauvis start area
--   emerge_point(surface_index, near, how, min_r, max_r)
--       how = "wall": open floor at the foot of a rock face;
--       how = "ceiling": open floor (flyers drop from the dark)
--   find_pool(surface_index, x, y, r) a water or lava pool near (x, y)
-- Also: the one-time suggestion to install AWE (Space Age games without it).
local planets = require("scripts.planets")
local mirror = require("scripts.lib.mirror")
local world = require("scripts.world")

local awe_host = {}

local function is_open(surface, x, y)
    local v = mirror.tile_value(surface, math.floor(x), math.floor(y))
    return v ~= nil and v >= 1 and v < 8
end

function awe_host.region(surface, x, y)
    local theme = planets.theme(surface, x, y)
    if not theme then return nil end
    for name, t in pairs(planets.THEMES) do
        if t == theme then return name end
    end
end

function awe_host.too_shallow(surface, x, y)
    return planets.base(surface) == "nauvis" and x * x + y * y < 70 * 70
end

local function ceiling_point(surface, near, min_r, max_r)
    for k = 0, 23 do
        local a = (k + (game.tick % 997) / 997) / 24 * 2 * math.pi
        local d = min_r + (k % 4) * (max_r - min_r) / 4
        local x, y = near.x + math.cos(a) * d, near.y + math.sin(a) * d
        if is_open(surface, x, y) then return { x = x, y = y } end
    end
    return is_open(surface, near.x, near.y) and { x = near.x, y = near.y } or nil
end

-- The nearest foot of a rock face within [min_r, max_r] along 24 rays.
-- The rays march outward together, half a tile at a time, so the search
-- stops at the first face reached past min_r instead of running every ray to
-- its end (the same answer: the nearest face, the first ray on a tie).
local RAYS = 24
local function wall_point(surface, near, min_r, max_r)
    local a0 = (game.tick % 997) / 997
    local dx, dy, alive, last = {}, {}, {}, {}
    for k = 1, RAYS do
        local a = (k - 1 + a0) / RAYS * 2 * math.pi
        dx[k], dy[k], alive[k] = math.cos(a), math.sin(a), true
    end
    local d, left = 0, RAYS
    while d <= max_r and left > 0 do
        for k = 1, RAYS do
            if alive[k] then
                local x, y = near.x + dx[k] * d, near.y + dy[k] * d
                if is_open(surface, x, y) then
                    last[k] = { x = x, y = y }
                else
                    if last[k] and d >= min_r then return last[k] end
                    alive[k], left = false, left - 1
                end
            end
        end
        d = d + 0.5
    end
    -- Rays that never met a face within max_r end there (the old rule: d > max_r is no face)
    return nil
end

function awe_host.emerge_point(surface, near, how, min_r, max_r)
    min_r, max_r = min_r or 6, max_r or 24
    if how == "ceiling" then return ceiling_point(surface, near, min_r, max_r) end
    return wall_point(surface, near, min_r, max_r)
end

local function surface_call(fn)
    return function(si, ...)
        local surface = game.get_surface(si)
        if not (surface and surface.valid) then return nil end
        return fn(surface, ...)
    end
end

-- Once per save, when the first player joins a Space Age game without AWE.
local function suggest()
    if storage.awe_suggested then return end
    if not script.active_mods["space-age"] or script.active_mods["alien-wildlife-enemies"] then return end
    storage.awe_suggested = true
    game.print({ "diggy.awe-suggest" }, { color = { 1, 0.8, 0.4 } })
    log("DIGGY_AWE suggestion shown")
end

function awe_host.register(bus)
    remote.add_interface("awe-host", {
        region = surface_call(awe_host.region),
        too_shallow = surface_call(awe_host.too_shallow),
        emerge_point = surface_call(awe_host.emerge_point),
        find_pool = surface_call(world.find_pool),
    })
    bus.on(defines.events.on_player_created, suggest)
    bus.on(defines.events.on_player_joined_game, suggest)
end

return awe_host
