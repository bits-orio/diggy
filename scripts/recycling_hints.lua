-- Recycling is researched by mining a Fulgoran vault ruin. In Diggy the
-- vaults hide in the rock of Nauvis's Fulgora region, so teams that never
-- went east never learned it, and a vault blown up by turrets does not count.
-- Hints, each only while the team still lacks Recycling:
--   the first dig into the Fulgora region says what to look for;
--   a vault uncovered says where it is and how to take it;
--   a vault destroyed says it did not count.
local planets = require("scripts.planets")
local mts = require("scripts.mts")
local pop_text = require("scripts.pop_text")

local recycling_hints = {}

local VAULT = "fulgoran-ruin-vault"
local TECH = "recycling"
local GOLD = { r = 1, g = 0.8, b = 0.2 }

local function wants_hint(force)
    if not (force and force.valid) then return false end
    local tech = force.technologies[TECH]
    return tech ~= nil and not tech.researched
end

-- Recycling waits on its prerequisite (Planet discovery Fulgora): a vault
-- mined before that is wasted, so the hint says so.
local function tell(force, message)
    force.print(message)
    for _, pre in pairs(force.technologies[TECH].prerequisites) do
        if not pre.researched then
            force.print({ "diggy.recycling-needs-first", "[technology=" .. pre.name .. "]" })
        end
    end
end

local function gps(surface, position)
    return string.format("[gps=%d,%d,%s]", math.floor(position.x), math.floor(position.y), surface.name)
end

-- A dig in the Fulgora region, first one per team.
function recycling_hints.on_dig(dig)
    if dig.hostile or not prototypes.entity[VAULT] then return end
    local force = dig.force
    if not wants_hint(force) then return end
    storage.fulgora_hinted = storage.fulgora_hinted or {}
    if storage.fulgora_hinted[force.index] then return end
    local theme = planets.theme(dig.surface, dig.position.x, dig.position.y)
    if theme ~= planets.THEMES.fulgora then return end
    storage.fulgora_hinted[force.index] = true
    tell(force, { "diggy.fulgora-region-hint" })
end

-- ore_veins placed a vault in the rock.
function recycling_hints.on_vault(surface, vault)
    local force = mts.surface_owner_force(surface)
    if not wants_hint(force) then return end
    tell(force, { "diggy.vault-found-hint", gps(surface, vault.position) })
    pop_text.spawn(surface, vault.position, { "diggy.vault-found-pop" }, GOLD, force)
end

local function on_vault_died(event)
    local surface = event.entity.surface
    local force = mts.surface_owner_force(surface)
    if not wants_hint(force) then return end
    force.print({ "diggy.vault-destroyed-hint", gps(surface, event.entity.position) })
end

function recycling_hints.register(bus)
    if not prototypes.entity[VAULT] then return end
    bus.on(defines.events.on_entity_died, on_vault_died, { { filter = "name", name = VAULT } })
end

return recycling_hints
