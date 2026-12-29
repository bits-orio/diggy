-- A solar panel in the sun of a lit Fulgora skylight works SKYLIT_FACTOR
-- times as hard (prototypes/v2/skylit_solar.lua). The runtime keeps each
-- panel the right prototype: the skylit copy inside a skylight's sun, the
-- normal one anywhere else. It acts when a panel is built and when a
-- skylight lights up, never by polling.
local skylights = require("scripts.v2.skylights")

local skylit_solar = {}

local PREFIX = "diggy-skylit-"
-- A panel counts when its centre is within a skylight's radius plus this,
-- so a 3x3 panel half in the sun still counts.
local EDGE = 1

local function copy_of(name)
    local copy = PREFIX .. name
    return prototypes.entity[copy] and copy or nil
end

local function base_of(name)
    if name:sub(1, #PREFIX) ~= PREFIX then return nil end
    return name:sub(#PREFIX + 1)
end

local function in_sun(surface, position)
    return #skylights.near(surface, position, EDGE) > 0
end

local function swap(entity, name)
    local spec = {
        name = name, position = entity.position, force = entity.force, quality = entity.quality,
        direction = entity.direction, create_build_effect_smoke = false,
    }
    local surface = entity.surface
    entity.destroy()
    return surface.create_entity(spec)
end

-- The right prototype for where the panel stands.
function skylit_solar.settle(entity)
    if not (entity and entity.valid) then return end
    local base = base_of(entity.name)
    if base then
        if not in_sun(entity.surface, entity.position) then swap(entity, base) end
        return
    end
    local copy = copy_of(entity.name)
    if copy and in_sun(entity.surface, entity.position) then swap(entity, copy) end
end

-- A skylight just lit: panels already standing in its sun light up too.
function skylit_solar.on_lit(surface, s)
    for _, panel in pairs(surface.find_entities_filtered {
        type = "solar-panel", position = { s.x, s.y }, radius = s.r + EDGE,
    }) do
        skylit_solar.settle(panel)
    end
end

local function on_built(event)
    skylit_solar.settle(event.entity)
end

function skylit_solar.register(bus)
    skylights.on_lit(skylit_solar.on_lit)
    local filter = { { filter = "type", type = "solar-panel" } }
    bus.on(defines.events.on_built_entity, on_built, filter)
    bus.on(defines.events.on_robot_built_entity, on_built, filter)
    bus.on(defines.events.script_raised_built, on_built, filter)
    bus.on(defines.events.script_raised_revive, on_built, filter)
    -- Saves from before the boost: settle panels in skylights lit already.
    bus.init(function()
        for _, s in pairs(storage.skylights or {}) do
            local surface = game.surfaces[s.surface_index]
            if surface and surface.valid then skylit_solar.on_lit(surface, s) end
        end
    end)
end

return skylit_solar
