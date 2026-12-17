-- , data-final-fixes: an invisible mirror of every
-- beacon prototype. scripts/chute_ports.lua puts one on the silo for each
-- real beacon that reaches the chute, with the same quality and modules, so
-- the silo gets the effect (and the same diminishing profile) as if the
-- beacon stood beside it.
if not (data.raw["proxy-container"] and data.raw["proxy-container"]["diggy-chute-hatch-in"]) then return end

local mirrors = {}
for name, b in pairs(data.raw.beacon or {}) do
    if not name:find("^diggy%-chute%-mirror%-") then
        local m = table.deepcopy(b)
        m.name = "diggy-chute-mirror-" .. name
        m.localised_name = { "", { "entity-name." .. name }, " ", { "diggy.through-the-chute" } }
        m.flags = { "not-on-map", "not-blueprintable", "not-deconstructable", "not-selectable-in-game", "placeable-off-grid", "no-copy-paste" }
        m.hidden = true
        m.hidden_in_factoriopedia = true
        m.minable = nil
        m.placeable_by = nil
        m.next_upgrade = nil
        m.fast_replaceable_group = nil
        m.corpse = nil
        m.dying_explosion = nil
        m.collision_box = { { -0.1, -0.1 }, { 0.1, 0.1 } }
        m.collision_mask = { layers = {} }
        m.selection_box = nil
        m.selectable_in_game = false
        m.supply_area_distance = 1
        m.energy_source = { type = "void" }
        m.graphics_set = nil
        m.animation = nil
        m.base_picture = nil
        m.radius_visualisation_picture = nil
        m.working_sound = nil
        m.open_sound = nil
        m.close_sound = nil
        m.water_reflection = nil
        m.icons_positioning = nil
        m.max_health = 1000
        m.resistances = nil
        mirrors[#mirrors + 1] = m
    end
end
if #mirrors > 0 then data:extend(mirrors) end
