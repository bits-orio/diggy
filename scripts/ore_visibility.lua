-- Filter pickers (inserter, splitter, logistic requests) list only what a
-- force can obtain. The game works that out from the planet's map-gen
-- autoplace, which Diggy empties: ore comes from digging instead, so iron
-- and copper ore were missing from every picker. Each resource a Diggy
-- surface gets is revealed to every player force the first time it appears.
-- Every team's cave holds the same ores, so one shared list is enough.
local ore_visibility = {}

local function playing_forces()
    local out = {}
    for _, force in pairs(game.forces) do
        if force.name ~= "enemy" and force.name ~= "neutral" then out[#out + 1] = force end
    end
    return out
end

local function products(resource_name)
    local proto = prototypes.entity[resource_name]
    local mine = proto and proto.mineable_properties
    return (mine and mine.products) or {}
end

local function show(force, resource_name)
    for _, p in pairs(products(resource_name)) do
        if p.type == "item" or p.type == "fluid" then
            force.set_script_visible({ type = p.type, name = p.name }, true)
        end
    end
end

local function revealed()
    storage.ore_revealed = storage.ore_revealed or {}
    return storage.ore_revealed
end

-- A resource entity was placed: reveal its products once per save.
function ore_visibility.reveal(resource_name)
    local list = revealed()
    if list[resource_name] then return end
    list[resource_name] = true
    for _, force in pairs(playing_forces()) do show(force, resource_name) end
end

-- A team made after the ore was found sees it too.
function ore_visibility.on_force_created(event)
    for name in pairs(revealed()) do show(event.force, name) end
end

-- Saves from before this fix: reveal what the Diggy surfaces already hold.
function ore_visibility.heal_save(is_diggy)
    for _, surface in pairs(game.surfaces) do
        if is_diggy(surface) then
            for name in pairs(surface.get_resource_counts()) do ore_visibility.reveal(name) end
        end
    end
end

return ore_visibility
