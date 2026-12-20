-- The floor ladder (scripts/lib/emerge.lua), made discoverable: every floor
-- does two jobs underground, ceiling support and defence, and players learn
-- both from what they already look at.
--   * "Cave flooring": a cheap red research that explains the two jobs. Dig
--     speed 1 needs it, so everyone reads it early. It unlocks nothing.
--   * With Alien Wildlife Enemies (flyers and bosses exist only with it):
--     "Reinforced flooring" (blue) lets concrete stop flyers, "Sealed
--     flooring" (purple and yellow) lets refined concrete stop what breaks
--     out of the land.
--   * The floor items and tiles say what they do in the cave.
local AWE = mods["alien-wildlife-enemies"] ~= nil

local function packs(list)
    local out = {}
    for _, p in pairs(list) do out[#out + 1] = { p, 1 } end
    return out
end
local function lines(keys)
    local out = {}
    for _, k in pairs(keys) do
        out[#out + 1] = { type = "nothing", effect_description = { "technology-effect." .. k } }
    end
    return out
end

local techs = {
    {
        type = "technology", name = "diggy-cave-flooring",
        localised_description = { AWE and "technology-description.diggy-cave-flooring-awe" or "technology-description.diggy-cave-flooring" },
        icons = { { icon = "__base__/graphics/icons/stone-brick.png", icon_size = 64 } },
        effects = lines({ "diggy-floor-support", "diggy-floor-walls" }),
        unit = { count = 10, time = 10, ingredients = packs({ "automation-science-pack" }) },
        order = "diggy-00",
    },
}
if AWE then
    techs[#techs + 1] = {
        type = "technology", name = "diggy-reinforced-flooring",
        icons = { { icon = "__base__/graphics/technology/concrete.png", icon_size = 256 } },
        effects = lines({ "diggy-floor-land" }),
        prerequisites = { "diggy-cave-flooring", "concrete", "chemical-science-pack" },
        unit = { count = 150, time = 30,
            ingredients = packs({ "automation-science-pack", "logistic-science-pack", "chemical-science-pack" }) },
        order = "diggy-f1",
    }
    techs[#techs + 1] = {
        type = "technology", name = "diggy-sealed-flooring",
        icons = { { icon = "__base__/graphics/icons/refined-concrete.png", icon_size = 64 } },
        effects = lines({ "diggy-floor-rise" }),
        prerequisites = { "diggy-reinforced-flooring", "production-science-pack", "utility-science-pack" },
        unit = { count = 300, time = 45, ingredients = packs({ "automation-science-pack", "logistic-science-pack",
            "chemical-science-pack", "production-science-pack", "utility-science-pack" }) },
        order = "diggy-f2",
    }
end
data:extend(techs)

-- Grade of each floor (1 stone path, 2 concrete, 3 refined concrete), for
-- its item and tiles.
local FLOORS = {
    { grade = 1, items = { "stone-brick" }, tiles = { "stone-path" } },
    { grade = 2, items = { "concrete", "hazard-concrete" }, tiles = { "concrete", "hazard-concrete-left", "hazard-concrete-right" } },
    { grade = 3, items = { "refined-concrete", "refined-hazard-concrete" },
        tiles = { "refined-concrete", "refined-hazard-concrete-left", "refined-hazard-concrete-right" } },
}
for _, f in pairs(FLOORS) do
    local text = { "diggy.floor-" .. f.grade .. (AWE and "-awe" or "") }
    for _, n in pairs(f.items) do
        local item = data.raw.item[n]
        if item then item.localised_description = text end
    end
    for _, n in pairs(f.tiles) do
        local tile = data.raw.tile[n]
        if tile then tile.localised_description = text end
    end
end
