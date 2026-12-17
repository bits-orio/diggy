-- Acoustic dampening research, 3 levels, each 20% quieter.
local prereq = { "efficiency-module" }
for i = 1, 3 do
    local packs = { { "automation-science-pack", 1 }, { "logistic-science-pack", 1 } }
    if i >= 2 then packs[#packs + 1] = { "chemical-science-pack", 1 } end
    if i >= 3 then packs[#packs + 1] = { "production-science-pack", 1 } end
    data:extend({ {
        type = "technology",
        name = "diggy-acoustic-dampening-" .. i,
        localised_name = { "", { "technology-name.diggy-acoustic-dampening" }, " " .. i },
        localised_description = { "technology-description.diggy-acoustic-dampening" },
        icon = "__base__/graphics/technology/efficiency-module-1.png",
        icon_size = 256,
        effects = { { type = "nothing", effect_description = { "technology-effect.diggy-acoustic-dampening" } } },
        prerequisites = i == 1 and prereq or { "diggy-acoustic-dampening-" .. (i - 1) },
        unit = { count = 150 * i, ingredients = packs, time = 30 },
        upgrade = i > 1,
    } })
end
