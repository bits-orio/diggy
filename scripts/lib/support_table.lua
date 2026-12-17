-- Every ceiling-support entity in one table. mirror.lua, collapse.lua
-- and control.lua read it; a new support is one row here.
--   mult  = strength as a multiple of the host's diggy-wall-support setting
--   fixed = strength regardless of the setting (wins over mult)
--   reach = extra reach in tiles over the force's researched reach (cap 10 total)
--   crowd = counts toward/suffers stone-wall crowding (only stone walls today)
local ROWS = {
    ["stone-wall"] = { mult = 1, crowd = true },
    ["nuclear-reactor"] = { fixed = 6 },
    ["diggy-ice-pillar"] = { mult = 1 },
    ["diggy-tungsten-strut"] = { mult = 3, reach = 3 },
    ["diggy-wall-tungsten"] = { mult = 2.5, reach = 1, crowd = true }, -- walls agent: tier ladder (#9)
    ["diggy-wall-holmium"] = { mult = 3.5, reach = 2, crowd = true },
    ["diggy-wall-carbon"] = { mult = 5, reach = 3, crowd = true },
    ["diggy-wall-cryo"] = { mult = 8.5, reach = 4, crowd = true },
    ["diggy-wall-promethium"] = { mult = 13.5, reach = 6, crowd = true },
    ["diggy-oasis-monolith"] = { fixed = 60, reach = 6 }, -- oasis agent: the ancients' pillars hold an oasis roof
    ["diggy-oasis-column"] = { fixed = 36, reach = 6 },
    ["diggy-rocket-chute-anchor"] = { fixed = 60, reach = 6 }, -- chute: rock anchors round a rocket chute
}

local t = { rows = {}, names = {} }
for name, row in pairs(ROWS) do
    if prototypes.entity[name] then
        t.rows[name] = row
        t.names[#t.names + 1] = name
    end
end
table.sort(t.names)

function t.strength(name)
    local row = t.rows[name]
    if not row then return 0 end
    if row.fixed then return row.fixed end
    return settings.global["diggy-wall-support"].value * (row.mult or 1)
end

function t.reach(name)
    local row = t.rows[name]
    return row and row.reach or nil
end

return t
