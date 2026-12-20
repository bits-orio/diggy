-- Diggy as a host of Alien Wildlife Enemies (AWE, an optional
-- dependency). The data half is prototypes/v2/awe_host_rules.lua (walls and
-- supports protected, rock closes a tile, Diggy's own director). This is
-- the runtime half: the "awe-host" remote interface AWE asks its cold
-- questions through (hot ones, is_open and pick_target, AWE answers itself
-- from the rules). Registered whether or not AWE is installed: harmless.
--   region(surface_index, x, y)       planet region of a cave position, or nil
--   too_shallow(surface_index, x, y)  inside the Nauvis start area
--   emerge_point(surface_index, near, how, min_r, max_r)
--       how = "wall": bare floor at the foot of a rock face (scripts/lib/emerge.lua);
--       how = "ceiling": open floor (flyers drop from the dark)
--   find_pool(surface_index, x, y, r) a water or lava pool near (x, y)
--   sealed(surface_index, x, y, what) the floor ladder (scripts/lib/emerge.lua):
--       "land" (flyers) or "rise" (crossings, storm-born wraiths)
-- Also: the one-time suggestion to install AWE (Space Age games without it).
local planets = require("scripts.planets")
local emerge = require("scripts.lib.emerge")
local world = require("scripts.world")

local awe_host = {}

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

-- Blocked attacks move, they are not cancelled: a wave looks for a rock
-- face out to WALL_REACH, however short AWE's own reach (the noise attacks'
-- reach too, scripts/v2/noise.lua).
local WALL_REACH = 160
function awe_host.emerge_point(surface, near, how, min_r, max_r)
    if how ~= "ceiling" then max_r = math.max(max_r or 24, WALL_REACH) end
    return emerge.point(surface, near, how, min_r, max_r)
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
        sealed = surface_call(emerge.sealed),
    })
    bus.on(defines.events.on_player_created, suggest)
    bus.on(defines.events.on_player_joined_game, suggest)
end

return awe_host
