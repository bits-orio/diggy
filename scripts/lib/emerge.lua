-- Where attackers come out of the cave: the foot of a rock face, on bare
-- floor, never out of the middle of an open hall. Diggy's own noise attacks
-- and AWE's raids (through the "awe-host" interface) both ask here, so the
-- rule is the same for every creature. Water at the foot lets nothing out
-- either (units cannot stand there, and were once placed on the players'
-- floor beside the pool instead).
--
-- The floor ladder: each floor closes one more way in, and also does what
-- the ones before it do. Its ceiling support is separate and unchanged
-- (scripts/lib/mirror.lua FLOOR_SUPPORT).
--   grade 1, stone path (no research): ground attacks don't come out of a
--       rock face whose foot is paved (concrete and refined concrete too);
--   grade 2, concrete (research "diggy-reinforced-flooring"): flyers don't
--       come down on it;
--   grade 3, refined concrete (research "diggy-sealed-flooring"): nothing
--       breaks out of the land there (AWE's crossings, storm-born wraiths).
-- A floor never works above the grade its owner has researched; the owner is
-- the force of a building near the spot. Blocked attacks move, they are not
-- cancelled: the search reaches out to the nearest face (or floor) still open.
-- Read from the tile mirror (scripts/lib/mirror.lua), so a search is cheap.
local mirror = require("scripts.lib.mirror")

local emerge = {}

local function code(surface, x, y)
    return mirror.tile_value(surface, math.floor(x), math.floor(y))
end

-- Water, bare floor or paving: a ray walks on.
local function open(v) return v ~= nil and v >= mirror.WATER and v < 8 end
-- Bare floor: something can come out here.
local function bare(v) return v == mirror.FLOOR end

-- Tile code to floor grade: stone path 1, concrete 2, refined concrete 3.
local function grade(v) return (v and v >= 3 and v <= 5) and (v - 2) or 0 end
local GRADE_TECH = { [2] = "diggy-reinforced-flooring", [3] = "diggy-sealed-flooring" }
local OWNED = { "assembling-machine", "furnace", "mining-drill", "lab", "electric-pole", "transport-belt",
    "inserter", "ammo-turret", "electric-turret", "fluid-turret", "wall", "container", "boiler", "generator",
    "pipe", "radar", "roboport", "splitter", "underground-belt", "accumulator", "solar-panel", "rocket-silo" }

-- The highest grade the owner of the ground near `near` has researched.
local function unlocked(surface, near)
    local e = surface.find_entities_filtered { position = near, radius = 48, type = OWNED, limit = 1 }[1]
    local techs = e and e.force.technologies
    if not techs then return 1 end
    for g = 3, 2, -1 do
        local t = techs[GRADE_TECH[g]]
        if t and t.researched then return g end
    end
    return 1
end
emerge.unlocked = unlocked
emerge.GRADE_TECH = GRADE_TECH

-- The working grade of the floor at (x, y), its research counted.
function emerge.grade_at(surface, x, y, cap)
    return math.min(grade(code(surface, x, y)), cap or unlocked(surface, { x = x, y = y }))
end

-- Is the floor at (x, y) sealed against `what`: "land" (grade 2) or "rise"
-- (grade 3)? AWE asks this through the "awe-host" interface.
function emerge.sealed(surface, x, y, what)
    local need = what == "rise" and 3 or 2
    return emerge.grade_at(surface, x, y) >= need
end

function emerge.is_open(surface, x, y) return open(code(surface, x, y)) end
function emerge.is_bare(surface, x, y) return bare(code(surface, x, y)) end

-- Open floor around `near` where flyers may come down (they drop from the
-- dark, not out of the rock): not on floor sealed against landing. Nothing
-- in [min_r, max_r]: the nearest such floor further out, up to FLY_REACH.
local FLY_REACH = 64
function emerge.ceiling_point(surface, near, min_r, max_r)
    local cap = unlocked(surface, near)
    local function lands(x, y)
        local v = code(surface, x, y)
        return open(v) and math.min(grade(v), cap) < 2
    end
    local a0 = (game.tick % 997) / 997
    for k = 0, 23 do
        local a = (k + a0) / 24 * 2 * math.pi
        local d = min_r + (k % 4) * (max_r - min_r) / 4
        local x, y = near.x + math.cos(a) * d, near.y + math.sin(a) * d
        if lands(x, y) then return { x = x, y = y } end
    end
    if lands(near.x, near.y) then return { x = near.x, y = near.y } end
    for d = math.max(max_r, min_r) + 2, FLY_REACH, 2 do
        for k = 0, 23 do
            local a = (k + a0) / 24 * 2 * math.pi
            local x, y = near.x + math.cos(a) * d, near.y + math.sin(a) * d
            if lands(x, y) then return { x = x, y = y } end
        end
    end
    return nil
end

-- The nearest unpaved foot of a rock face within [min_r, max_r] along 24
-- rays. The rays march outward together, half a tile at a time, so the
-- search stops at the first face reached past min_r instead of running
-- every ray to its end (the nearest face, the first ray on a tie). A ray
-- whose face has a paved or flooded foot ends there with nothing.
local RAYS = 24
function emerge.wall_point(surface, near, min_r, max_r)
    local a0 = (game.tick % 997) / 997
    local dx, dy, alive, lx, ly, lb = {}, {}, {}, {}, {}, {}
    for k = 1, RAYS do
        local a = (k - 1 + a0) / RAYS * 2 * math.pi
        dx[k], dy[k], alive[k] = math.cos(a), math.sin(a), true
    end
    local d, left = 0, RAYS
    while d <= max_r and left > 0 do
        for k = 1, RAYS do
            if alive[k] then
                local x, y = near.x + dx[k] * d, near.y + dy[k] * d
                local v = code(surface, x, y)
                if open(v) then
                    lx[k], ly[k], lb[k] = x, y, bare(v)
                else
                    if lb[k] and d >= min_r then return { x = lx[k], y = ly[k] } end
                    alive[k], left = false, left - 1
                end
            end
        end
        d = d + 0.5
    end
    return nil -- no face within max_r, or every face reached is paved
end

function emerge.point(surface, near, how, min_r, max_r)
    min_r, max_r = min_r or 6, max_r or 24
    if how == "ceiling" then return emerge.ceiling_point(surface, near, min_r, max_r) end
    return emerge.wall_point(surface, near, min_r, max_r)
end

return emerge
