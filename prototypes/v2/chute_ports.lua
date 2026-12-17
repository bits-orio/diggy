-- The rocket chute passes items and beacon effects
-- through to the silo standing in it (scripts/chute_ports.lua). The hatches
-- are proxy containers: once pointed at the silo, inserters reach its
-- inventories through them with no script at all.
--   diggy-chute-hatch-in     the silo's ingredients (rocket parts)
--   diggy-chute-hatch-cargo  the rocket's cargo
--   diggy-chute-hatch-out    what the silo gives back (its trash/output)
-- Mirror beacons (one per beacon prototype) are made in data-final-fixes
-- (chute_ports_final.lua) so other mods' beacons get one too.
local util = require("util")

local function hatch(name, tint)
    return {
        type = "proxy-container",
        name = name,
        icons = { { icon = "__base__/graphics/icons/steel-chest.png", icon_size = 64, tint = tint } },
        flags = { "placeable-player", "player-creation", "not-blueprintable", "not-deconstructable", "not-rotatable", "not-on-map" },
        hidden = true,
        max_health = 1000,
        collision_box = { { -0.35, -0.35 }, { 0.35, 0.35 } },
        collision_mask = { layers = {} },
        selection_box = { { -0.5, -0.5 }, { 0.5, 0.5 } },
        selection_priority = 60,
        picture = {
            layers = {
                { filename = "__base__/graphics/entity/steel-chest/steel-chest.png", width = 64, height = 80,
                    shift = util.by_pixel(-0.25, -0.5), scale = 0.4, tint = tint },
                { filename = "__base__/graphics/entity/steel-chest/steel-chest-shadow.png", width = 110, height = 46,
                    shift = util.by_pixel(12.25, 8), scale = 0.4, draw_as_shadow = true },
            },
        },
    }
end

data:extend({
    hatch("diggy-chute-hatch-in", { 0.75, 1, 0.75, 1 }),
    hatch("diggy-chute-hatch-cargo", { 0.7, 0.85, 1, 1 }),
    hatch("diggy-chute-hatch-out", { 1, 0.8, 0.55, 1 }),
})
