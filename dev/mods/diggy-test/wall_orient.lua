-- A wall layout holds the ceiling the same however it is turned (Eagle34,
-- Dec 2026: a room with horizontal wall segments collapsed, the same layout
-- built vertically held). The room is carved four times, turned a quarter
-- each time about an even corner point (so the 2x2 stress cells map onto
-- cells), and every turn must read the same highest stress.
-- Before the fix a cell's mask sat on its north-west tile, so a turn changed
-- which points were sampled: 3.484 as built, 3.601 turned once (threshold 3.57).
local M = {}

local R = 14
local SITES = { { 260, -120 }, { -300, -60 }, { -300, 100 }, { -300, 260 } } -- even centres

-- Short wall segments (length 5, gaps of 3) on a lattice, in room-local tile
-- coordinates (the centre point is the corner shared by tiles (-1,-1)..(0,0)).
local function wall_tiles()
    local out = {}
    for _, v in pairs({ -8, -4, 0, 4, 8 }) do
        for _, u0 in pairs({ -9, -1, 7 }) do
            for u = u0, u0 + 4 do
                if u * u + v * v <= (R - 3) * (R - 3) then out[#out + 1] = { u, v } end
            end
        end
    end
    return out
end

local function disc_tiles()
    local out = {}
    for u = -R, R do
        for v = -R, R do
            if u * u + v * v <= R * R then out[#out + 1] = { u, v } end
        end
    end
    return out
end

-- A quarter turn k times about the centre point: tile (u, v) -> (-v - 1, u).
local function turn(u, v, k)
    for _ = 1, k do u, v = -v - 1, u end
    return u, v
end

-- Natural water is not ceiling load; pave it so the four rooms differ only
-- in how their walls are turned.
local function drain(surface, c)
    local tiles = {}
    for _, t in pairs(surface.find_tiles_filtered { area = { { c.x - R - 4, c.y - R - 4 }, { c.x + R + 5, c.y + R + 5 } } }) do
        if t.prototype.fluid then tiles[#tiles + 1] = { name = "dirt-1", position = t.position } end
    end
    surface.set_tiles(tiles, true, false, true, true)
end

local function build_room(surface, c, k)
    for _, t in pairs(disc_tiles()) do
        local u, v = turn(t[1], t[2], k)
        remote.call("diggy-v2", "open_path", 1, c.x + u, c.y + v, c.x + u, c.y + v, 1)
    end
    drain(surface, c)
    for _, t in pairs(wall_tiles()) do
        local u, v = turn(t[1], t[2], k)
        surface.create_entity { name = "stone-wall", position = { c.x + u + 0.5, c.y + v + 0.5 }, force = "player", raise_built = true }
    end
end

local function highest(c)
    local top = -99
    for x = c.x - R - 2, c.x + R + 2, 2 do
        for y = c.y - R - 2, c.y + R + 2, 2 do
            top = math.max(top, remote.call("diggy-dev", "stress_at", 1, x, y))
        end
    end
    return top
end

function M.run(surface, check)
    remote.call("diggy-dev", "set_collapse_enabled", false)
    local tops = {}
    for k = 0, 3 do
        local c = { x = SITES[k + 1][1], y = SITES[k + 1][2] }
        build_room(surface, c, k)
        tops[#tops + 1] = highest(c)
    end
    remote.call("diggy-dev", "set_collapse_enabled", true)
    local spread = math.max(unpack(tops)) - math.min(unpack(tops))
    check("wall layout reads the same stress turned a quarter, half and three quarters", spread < 0.001, serpent.line(tops))
end

return M
