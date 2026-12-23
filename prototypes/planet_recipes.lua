-- Planet recipes on Nauvis. The cave's planet regions bring Vulcanus,
-- Fulgora, Gleba and Aquilo resources to Nauvis (calcite and tungsten, scrap,
-- stromatolites and fruit, lithium), but Space Age only lets their machines
-- and science packs be crafted on the planet itself (a pressure or magnetic
-- field condition). With the setting on, a recipe that only one of those
-- planets allows is widened to allow Nauvis as well. Recipes no planet
-- allows (space only) are left alone, and so is everything Nauvis already
-- allows.
if not mods["space-age"] then return end
if not settings.startup["diggy-planet-recipes-on-nauvis"].value then return end

local REGION_PLANETS = { "vulcanus", "fulgora", "gleba", "aquilo" }

local function value(planet, property)
    local own = planet.surface_properties and planet.surface_properties[property]
    if own ~= nil then return own end
    local p = data.raw["surface-property"][property]
    return p and p.default_value
end

local function fits(condition, v)
    return v ~= nil and (condition.min == nil or v >= condition.min) and (condition.max == nil or v <= condition.max)
end

local function allows(conditions, planet)
    for _, c in pairs(conditions) do
        if not fits(c, value(planet, c.property)) then return false end
    end
    return true
end

local function region_planet_allows(conditions)
    for _, name in pairs(REGION_PLANETS) do
        local planet = data.raw.planet[name]
        if planet and allows(conditions, planet) then return true end
    end
    return false
end

-- Stretch each condition just far enough to take in Nauvis's value.
local function widen(conditions, nauvis)
    for _, c in pairs(conditions) do
        local v = value(nauvis, c.property)
        if v ~= nil then
            if c.min ~= nil and v < c.min then c.min = v end
            if c.max ~= nil and v > c.max then c.max = v end
        end
    end
end

local nauvis = data.raw.planet.nauvis
for _, recipe in pairs(data.raw.recipe) do
    local conditions = recipe.surface_conditions
    if nauvis and conditions and not allows(conditions, nauvis) and region_planet_allows(conditions) then
        widen(conditions, nauvis)
    end
end
