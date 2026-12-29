-- Solar panels under a lit Fulgora skylight: a hidden copy of every solar
-- panel with SKYLIT_FACTOR times the output. The runtime swaps a panel for
-- its copy while it stands in a skylight's sun (scripts/v2/skylit_solar.lua);
-- the copy mines back into the normal panel item. Skylights need Space Age.
if not mods["space-age"] then return end
local util = require("util")

local SKYLIT_FACTOR = 5
local PREFIX = "diggy-skylit-"

local function scaled(energy)
    local watts = util.parse_energy(energy) * 60
    return string.format("%dW", math.floor(watts * SKYLIT_FACTOR + 0.5))
end

local function item_of(panel)
    local mine = panel.minable
    return mine and (mine.result or (mine.results and mine.results[1] and mine.results[1].name))
end

local copies = {}
for name, panel in pairs(data.raw["solar-panel"]) do
    local item = item_of(panel)
    if not name:find("^" .. PREFIX) and not panel.hidden and item and panel.production then
        local copy = table.deepcopy(panel)
        copy.name = PREFIX .. name
        copy.production = scaled(panel.production)
        copy.hidden = true
        copy.hidden_in_factoriopedia = true
        copy.factoriopedia_alternative = name
        copy.placeable_by = { item = item, count = 1 }
        copy.localised_name = panel.localised_name or { "entity-name." .. name }
        copy.localised_description = { "entity-description.diggy-skylit-solar", tostring(SKYLIT_FACTOR) }
        copies[#copies + 1] = copy
        -- The normal panel says so too, or nobody would try.
        panel.localised_description = { "", { "?", panel.localised_description or { "entity-description." .. name }, "" },
            "\n", { "diggy.skylit-solar-hint", tostring(SKYLIT_FACTOR) } }
    end
end
if #copies > 0 then data:extend(copies) end
