-- Demolishers in the cave. Like every hostile here they come only from
-- digging (a Vulcanus nest roll), so a Diggy surface never generates the
-- planet's own demolisher territories. Each one wakes with a small home
-- territory around its dig and patrols there, and it wakes alone: none
-- while another is within reach.
local planets = require("scripts.planets")

local demolishers = {}

local CAP_RADIUS = 128 -- tiles from a demolisher's head where no second one wakes
local HOME_REACH = 1   -- home = the dig's chunk and this many chunks around it
local CHUNK = 32

local function head(unit)
    local nodes = unit.get_body_nodes()
    return nodes and nodes[1]
end

local function one_near(surface, position)
    local r2 = CAP_RADIUS * CAP_RADIUS
    for _, unit in pairs(surface.get_segmented_units()) do
        local p = head(unit)
        if p then
            local dx, dy = p.x - position.x, p.y - position.y
            if dx * dx + dy * dy < r2 then return true end
        end
    end
    return false
end

-- A chunk is free for a home when no guarded territory holds it (an empty
-- one, left by a dead demolisher, gives its chunks up).
local function free_chunk(surface, chunk)
    if not surface.is_chunk_generated(chunk) then return false end
    local territory = surface.get_territory_for_chunk(chunk)
    return territory == nil or #territory.get_segmented_units() == 0
end

local function home_chunks(surface, position)
    local cx, cy = math.floor(position.x / CHUNK), math.floor(position.y / CHUNK)
    local chunks = {}
    for dx = -HOME_REACH, HOME_REACH do
        for dy = -HOME_REACH, HOME_REACH do
            local chunk = { x = cx + dx, y = cy + dy }
            if free_chunk(surface, chunk) then chunks[#chunks + 1] = chunk end
        end
    end
    return chunks
end

-- Whether a demolisher may wake here: none near, and room for a home.
function demolishers.can_wake(surface, position)
    return not one_near(surface, position) and #home_chunks(surface, position) > 0
end

-- Wakes one at the position with its home territory. Returns the unit, or
-- nil when demolishers.can_wake says no.
function demolishers.wake(surface, position, name)
    if not demolishers.can_wake(surface, position) then return nil end
    local home = surface.create_territory { chunks = home_chunks(surface, position) }
    if not home then return nil end
    return surface.create_segmented_unit { name = name, position = position, force = "enemy", territory = home }
end

-- No map-gen territories on a Diggy surface: Vulcanus would otherwise place
-- its own demolishers as chunks are made, and they patrol hundreds of chunks
-- of cave, crushing rock and bases.
function demolishers.tame_surface(surface)
    if not (surface.valid and planets.is_diggy(surface)) then return end
    local mgs = surface.map_gen_settings
    if mgs.territory_settings == nil then return end
    mgs.territory_settings = nil
    surface.map_gen_settings = mgs
end

local function clear_surface(surface)
    local removed = 0
    for _, territory in pairs(surface.get_territories()) do
        removed = removed + #territory.get_segmented_units()
        territory.destroy()
    end
    for _, unit in pairs(surface.get_segmented_units()) do
        removed = removed + 1
        unit.destroy()
    end
    return removed
end

-- Saves from Diggy 0.5.0 and older: map-gen territories with their
-- demolishers, and demolishers woken by digs that roam without a home and
-- crush the cave (each crushed rock rolled a new dig spawn). Runs once per
-- save, before any home exists. Returns how many demolishers it removed.
function demolishers.heal_save()
    if storage.demolishers_healed then return 0 end
    storage.demolishers_healed = true
    local removed = 0
    for _, surface in pairs(game.surfaces) do
        if planets.is_diggy(surface) then
            demolishers.tame_surface(surface)
            removed = removed + clear_surface(surface)
        end
    end
    return removed
end

-- A new map has nothing to heal.
function demolishers.on_init()
    storage.demolishers_healed = true
end

return demolishers
