-- A dig on a nest roll does not put a nest under the digger at once: the
-- spot rumbles for five seconds (a ring and a countdown), then the nest or
-- worm comes up.
--   setup (tick 130): a sure nest roll in the Nauvis region, one dig
--   final (tick 440): the nest or worm is there
local M = {}
local s = {}

local SPOT = { x = 40, y = -220 }

local function threats(surface)
    return surface.count_entities_filtered { position = SPOT, radius = 12, force = "enemy", type = { "unit-spawner", "turret" } }
end

local function rings()
    local n = 0
    for _, obj in pairs(rendering.get_all_objects("diggy")) do
        if obj.valid and obj.type == "circle" then n = n + 1 end
    end
    return n
end

function M.setup(surface, check)
    remote.call("diggy-v2", "open_blob", 1, SPOT.x, SPOT.y, 4)
    local rock = surface.find_entities_filtered { name = "diggy-rock", position = SPOT, radius = 9, limit = 1 }[1]
    check("rumble: a rock to dig", rock ~= nil, "none")
    if not rock then return end
    s.rings0 = rings()
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 1)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0)
    rock.die()
    remote.call("diggy-dev", "set_setting", "diggy-dig-nest-chance", 0.02)
    remote.call("diggy-dev", "set_setting", "diggy-dig-biter-chance", 0.1)
    s.dug = true
    s.rings1 = rings()
    check("rumble: nothing comes up at once, the spot rumbles", threats(surface) == 0 and s.rings1 > s.rings0,
        serpent.line { threats = threats(surface), rings = rings(), before = s.rings0 })
end

function M.final(surface, check)
    if not s.dug then return end
    check("rumble: after the warning the nest or worm is there, the ring gone", threats(surface) > 0 and rings() < s.rings1,
        serpent.line { threats = threats(surface), rings = rings() })
end

return M
