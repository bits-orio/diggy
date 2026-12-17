-- Ice pillars melt near heat. Any ice pillar with a heat
-- source above 50 degrees within 4 tiles dies; Diggy's own support-removed
-- path then re-judges the ceiling it was holding.
local ice = {}

local HEAT_TYPES = { "heat-pipe", "heat-interface", "reactor", "boiler", "heating-tower" }

local function hot_near(surface, position, radius)
    for _, h in pairs(surface.find_entities_filtered { type = HEAT_TYPES, position = position, radius = radius }) do
        local ok, temp = pcall(function() return h.temperature end)
        if ok and temp and temp > 50 then return true end
    end
    return false
end

-- Q3: a nest sealed in ice sleeps until heat reaches it.
function ice.freeze(nest)
    nest.disabled_by_script = true
    local p = nest.position
    local tint = rendering.draw_rectangle {
        surface = nest.surface, filled = true, draw_on_ground = false,
        left_top = { p.x - 3, p.y - 3 }, right_bottom = { p.x + 3, p.y + 3 },
        color = { r = 0.10, g = 0.22, b = 0.36, a = 0.45 },
    }
    storage.frozen_nests = storage.frozen_nests or {}
    storage.frozen_nests[#storage.frozen_nests + 1] = { nest = nest, tint = tint.id }
end

local function thaw_step()
    local list = storage.frozen_nests or {}
    for i = #list, 1, -1 do
        local f = list[i]
        if not f.nest.valid then
            local r = rendering.get_object_by_id(f.tint)
            if r then r.destroy() end
            table.remove(list, i)
        elseif hot_near(f.nest.surface, f.nest.position, 6) then
            local nest, surface = f.nest, f.nest.surface
            nest.disabled_by_script = false
            local r = rendering.get_object_by_id(f.tint)
            if r then r.destroy() end
            surface.create_entity { name = "water-splash", position = nest.position }
            local target = surface.find_nearest_enemy { position = nest.position, max_distance = 60, force = "enemy" }
            for n = 1, 6 do
                local name = (n % 3 == 0) and "medium-biter" or "small-biter"
                local pos = surface.find_non_colliding_position(name, nest.position, 6, 0.5)
                if pos then
                    local u = surface.create_entity { name = name, position = pos, force = "enemy" }
                    if u and u.commandable and target then
                        u.commandable.set_command { type = defines.command.attack_area, destination = target.position, radius = 10 }
                    end
                end
            end
            table.remove(list, i)
        end
    end
end

function ice.on_nth_tick()
    thaw_step()
    -- Without Space Age there are no ice pillars (the prototype is SA-only).
    if not prototypes.entity["diggy-ice-pillar"] then return end
    for _, surface in pairs(game.surfaces) do
        for _, pillar in pairs(surface.find_entities_filtered { name = "diggy-ice-pillar" }) do
            for _, h in pairs(surface.find_entities_filtered { type = HEAT_TYPES, position = pillar.position, radius = 4 }) do
                local ok, temp = pcall(function() return h.temperature end)
                if ok and temp and temp > 50 then
                    local pos = pillar.position
                    pillar.die()
                    surface.create_entity { name = "water-splash", position = pos }
                    break
                end
            end
        end
    end
end

return ice
