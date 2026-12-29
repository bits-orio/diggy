-- The "diggy-dev" remote interface: helpers for tests and filming that reach
-- into Diggy's internals. Dev only (the diggy-dev mod; a release has none).
local world = require("scripts.world")
local caverns = require("scripts.caverns")
local collapse = require("scripts.collapse")
local chute = require("scripts.chute")
local planets = require("scripts.planets")
local ore_veins = require("scripts.ore_veins")
local demolishers = require("scripts.demolishers")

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
        -- Stress of one cell (test probe), computed from the mirror.
        stress_at = function(surface_index, x, y)
            return collapse.compute_cell(game.surfaces[surface_index], x, y)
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
        -- What digging a tile would uncover: { kind, name, amount } or nil
        vein_at = function(surface_index, x, y)
            local kind, name, amount = ore_veins.pick(game.surfaces[surface_index], x, y)
            return kind and { kind = kind, name = name, amount = amount } or nil
        end,
        -- Test overrides: slider values per control name ({ ["iron-ore"] =
        -- { frequency, size, richness } }, nil clears), mixed ore on/off (nil
        -- follows the startup setting), and the planet-region layout.
        ore_controls_test = function(t) storage.ore_controls_test = t end,
        ore_mixed_test = function(on) storage.ore_mixed_test = on end,
        set_layout = function(n) storage.region_layout = n end,
        -- Run the once-per-save demolisher repair again (as on an old save).
        heal_demolishers = function()
            storage.demolishers_healed = nil
            return demolishers.heal_save()
        end,
        open_chute = function(surface_index, x, y)
            return chute.open(game.surfaces[surface_index], { x = x, y = y }) ~= nil
        end,
    })
end

return M
