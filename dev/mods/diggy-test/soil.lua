-- The Gleba region has farmland (Discord, Dec 2026: "cant find any soil to
-- grow stuff"): patches of natural yumako and jellynut soil in the floor, and
-- wetlands where artificial soil can be laid.
local M = {}
local s = {}
local farm

local function gleba_spot()
    local core = remote.call("diggy-dev", "core")
    local far = 330 + core.shift
    for _, p in pairs({ { far, 0 }, { -far, 0 }, { 0, far }, { 0, -far } }) do
        if remote.call("diggy-dev", "theme_wall", 1, p[1], p[2]) == "diggy-rock-gleba" then
            return { x = p[1], y = p[2] }
        end
    end
end

function M.run(surface, check)
    local c = gleba_spot()
    check("soil: a Gleba region spot", c ~= nil, "none")
    if not c then return end
    remote.call("diggy-v2", "open_blob", 1, c.x, c.y, 30)
    local area = { { c.x - 40, c.y - 40 }, { c.x + 40, c.y + 40 } }
    local count = {}
    for _, name in pairs({ "natural-yumako-soil", "natural-jellynut-soil", "midland-turquoise-bark" }) do
        count[name] = surface.count_tiles_filtered { area = area, name = name }
    end
    local floor = surface.count_tiles_filtered { area = area, name = { "natural-yumako-soil", "natural-jellynut-soil",
        "midland-turquoise-bark", "midland-cracked-lichen", "lowland-olive-blubber", "midland-yellow-crust" } }
    check("soil: yumako and jellynut soil in the Gleba floor", count["natural-yumako-soil"] > 0 and count["natural-jellynut-soil"] > 0,
        serpent.line { counts = count, floor = floor })
    log("DIGGY_TEST INFO Gleba floor " .. floor .. " tiles: " .. serpent.line(count))
    s.tower = farm(surface, area)
end

-- An agricultural tower with power and seeds beside the most yumako soil.
farm = function(surface, area)
    local best, most
    for _, t in pairs(surface.find_tiles_filtered { area = area, name = "natural-yumako-soil" }) do
        local p = { x = t.position.x + 0.5, y = t.position.y + 0.5 }
        local n = surface.count_tiles_filtered { position = p, radius = 4, name = "natural-yumako-soil" }
        if surface.can_place_entity { name = "agricultural-tower", position = p, force = "player" } and (not most or n > most) then
            best, most = p, n
        end
    end
    if not best then return nil end
    local tower = surface.create_entity { name = "agricultural-tower", position = best, force = "player" }
    local eei = surface.create_entity { name = "electric-energy-interface", position = { best.x, best.y - 3 }, force = "player" }
    if eei then eei.power_production = 1e9 / 60; eei.electric_buffer_size = 1e9 end
    surface.create_entity { name = "medium-electric-pole", position = { best.x + 2, best.y - 2 }, force = "player" }
    if not tower then return nil end
    s.seeds = tower.insert { name = "yumako-seed", count = 20 }
    return tower
end

function M.final(surface, check)
    if not s.tower then
        check("soil: an agricultural tower beside yumako soil", false, "no place for one")
        return
    end
    -- Seeds used, not plants counted: the region's finds are plants too.
    local left = s.tower.get_item_count("yumako-seed")
    check("soil: an agricultural tower plants yumako on it", s.seeds > 0 and left < s.seeds,
        serpent.line { seeds = s.seeds, left = left })
end

return M
