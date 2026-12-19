-- Where attackers come out of the cave: the foot of a rock face. Diggy's own
-- noise attacks and AWE's raids (through the "awe-host" interface) both ask
-- here, so the rule is the same for every creature:
--   * they come out of rock, never out of the middle of an open hall;
--   * they come out on bare cave floor only: a face whose foot is paved
--     (stone path, concrete) or water lets nothing out. Paving a gallery up
--     to its walls closes it. (A foot of water used to count: units cannot
--     stand there, so they were placed on the nearest dry tile, often the
--     players' floor beside a pool.)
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

function emerge.is_open(surface, x, y) return open(code(surface, x, y)) end
function emerge.is_bare(surface, x, y) return bare(code(surface, x, y)) end

-- Open floor around `near` (flyers drop from the dark, not out of the rock).
function emerge.ceiling_point(surface, near, min_r, max_r)
    for k = 0, 23 do
        local a = (k + (game.tick % 997) / 997) / 24 * 2 * math.pi
        local d = min_r + (k % 4) * (max_r - min_r) / 4
        local x, y = near.x + math.cos(a) * d, near.y + math.sin(a) * d
        if open(code(surface, x, y)) then return { x = x, y = y } end
    end
    return open(code(surface, near.x, near.y)) and { x = near.x, y = near.y } or nil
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
