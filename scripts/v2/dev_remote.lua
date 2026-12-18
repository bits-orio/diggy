-- The "diggy-dev" remote interface: helpers for tests and filming that reach
-- into Diggy's internals. Dev only (the diggy-dev mod; a release has none).
local world = require("scripts.world")
local caverns = require("scripts.caverns")
local collapse = require("scripts.collapse")
local chute = require("scripts.chute")
local planets = require("scripts.planets")

local M = {}

function M.register()
    remote.add_interface("diggy-dev", {
        -- Force a cavern room of a kind ("sanctuary", "guard", ...).
        debug_room = function(surface_index, x, y, kind)
            return caverns.debug_room(game.surfaces[surface_index], x, y, kind, game.forces.player)
        end,
        find_pool = function(surface_index, x, y, radius)
            return world.find_pool(game.surfaces[surface_index], x, y, radius)
        end,
        -- Planet regions on Nauvis on or off for this save (see planets.start_save).
        regions = function(on)
            storage.regions = on and true or false
        end,
        set_setting = function(name, value)
            settings.global[name] = { value = value }
        end,
        set_collapse_enabled = function(on)
            settings.global["diggy-collapse-enabled"] = { value = on }
        end,
        evaluate = function(surface_index, x, y, radius)
            collapse.evaluate_around(game.surfaces[surface_index], { x = x, y = y }, radius)
        end,
        -- What the save decided about planet regions (see planets.start_save).
        planet_state = function()
            return { regions = storage.regions, layout = storage.region_layout, vanilla = storage.vanilla_surfaces }
        end,
        -- Where the Nauvis core ends on this save (see planets.region_at).
        core = function()
            return { min = planets.core_min(), max = planets.core_max(), shift = planets.core_shift() }
        end,
        theme_wall = function(surface_index, x, y)
            local t = planets.theme(game.surfaces[surface_index], x, y)
            return t and t.wall
        end,
        is_diggy = function(surface_index)
            return planets.is_diggy(game.surfaces[surface_index])
        end,
        open_chute = function(surface_index, x, y)
            return chute.open(game.surfaces[surface_index], { x = x, y = y }) ~= nil
        end,
    })
end

return M
