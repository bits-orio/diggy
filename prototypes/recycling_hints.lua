-- Recycling is researched by mining a Fulgoran vault ruin. Diggy buries the
-- vaults in the Fulgora region of Nauvis, and a destroyed one does not count:
-- the research and the vault say so (scripts/recycling_hints.lua does the rest).
if not mods["space-age"] then return end

local function append(proto, kind, key)
    if not proto then return end
    proto.localised_description = { "", { "?", proto.localised_description or { kind .. "-description." .. proto.name }, "" },
        "\n", { key } }
end

append(data.raw.technology["recycling"], "technology", "diggy.recycling-tech-hint")
append(data.raw["simple-entity"]["fulgoran-ruin-vault"], "entity", "diggy.vault-hint")
