-- A silo in a rocket chute is fed, unloaded and
-- beaconed through the chute, since nothing big fits in its 2-tile margin.
-- Built for MTS servers with many teams: no polling of items at all, and
-- beacons are re-checked only on events plus a slow round-robin.
--
-- Hatches: twelve proxy containers on the chute's outer rim row (where an
-- inserter standing just outside drops and picks up), three per side: the
-- silo's ingredients, the rocket's cargo, and what the silo gives back. They
-- are pointed at the silo when it is built and cleared when it goes; after
-- that the engine does all the work.
--
-- Beacons: every working beacon whose reach touches the chute's 19x19
-- footprint (and does not reach the silo by itself) gets an invisible mirror
-- on the silo with the same prototype, quality and modules
-- (prototypes/v2/chute_ports_final.lua), so the silo gets the effect and the
-- same diminishing profile as if the beacon stood next to it. Re-synced
-- when a beacon is built or removed near a chute, when a beacon's window is
-- closed (modules changed by hand), and one chute every 5 s round-robin
-- (robots delivering modules, power loss).
local ports = {}

local IN, CARGO, OUT = "diggy-chute-hatch-in", "diggy-chute-hatch-cargo", "diggy-chute-hatch-out"
local TARGET = {
    [IN] = defines.inventory.crafter_input,
    [CARGO] = defines.inventory.rocket_silo_rocket,
    [OUT] = defines.inventory.rocket_silo_trash,
}
local SIDE = 9 -- outer rim row, from the chute centre
local HATCHES = {}
for _, h in pairs({ { IN, -4 }, { OUT, 0 }, { CARGO, 4 } }) do
    local name, d = h[1], h[2]
    HATCHES[#HATCHES + 1] = { name, d, -SIDE }
    HATCHES[#HATCHES + 1] = { name, -d, SIDE }
    HATCHES[#HATCHES + 1] = { name, -SIDE, -d }
    HATCHES[#HATCHES + 1] = { name, SIDE, d }
end
local REACH = 12 -- how far beyond the footprint a beacon may stand

local function available()
    return prototypes.entity[IN] ~= nil
end

local function point(c, silo)
    for _, h in pairs(c.hatches or {}) do
        if h.valid then
            if silo and silo.valid then
                h.proxy_target_entity = silo
                h.proxy_target_inventory = TARGET[h.name]
            else
                h.proxy_target_entity = nil
            end
        end
    end
end

function ports.create(c)
    if not available() then return end
    local e = c.entity
    local surface, force = e.surface, e.force
    c.hatches, c.mirrors = {}, {}
    for _, h in pairs(HATCHES) do
        local p = surface.create_entity { name = h[1], position = { c.x + h[2], c.y + h[3] }, force = force }
        if p then
            p.destructible = false
            p.minable_flag = false
            c.hatches[#c.hatches + 1] = p
        end
    end
end

local function clear_mirrors(c)
    for unit, m in pairs(c.mirrors or {}) do
        if m.entity and m.entity.valid then m.entity.destroy() end
        c.mirrors[unit] = nil
    end
end

function ports.remove(c)
    for _, h in pairs(c.hatches or {}) do
        if h.valid then h.destroy() end
    end
    clear_mirrors(c)
    c.hatches, c.mirrors, c.silo = {}, {}, nil
end

-- Beacons: which real beacons reach the chute, and with what.
local function box_hit(a_l, a_t, a_r, a_b, b_l, b_t, b_r, b_b)
    return a_l < b_r and b_l < a_r and a_t < b_b and b_t < a_b
end

local function signature(b)
    local parts = { b.name, b.quality.name }
    local inv = b.get_module_inventory()
    local items = inv and inv.get_contents() or {}
    table.sort(items, function(x, y) return x.name .. x.quality < y.name .. y.quality end)
    for _, it in pairs(items) do parts[#parts + 1] = it.name .. "/" .. it.quality .. "x" .. it.count end
    return table.concat(parts, ";"), items
end

local function wanted_beacons(c, silo, except)
    local h = 9.5
    local sb = silo.bounding_box
    local out = {}
    for _, b in pairs(silo.surface.find_entities_filtered {
        type = "beacon", area = { { c.x - h - REACH, c.y - h - REACH }, { c.x + h + REACH, c.y + h + REACH } },
        force = silo.force,
    }) do
        if b.unit_number ~= except and b.status == defines.entity_status.working and prototypes.entity["diggy-chute-mirror-" .. b.name] then
            local d = b.prototype.get_supply_area_distance(b.quality)
            local bb = b.bounding_box
            local l, t = bb.left_top.x - d, bb.left_top.y - d
            local r, bo = bb.right_bottom.x + d, bb.right_bottom.y + d
            if box_hit(l, t, r, bo, c.x - h, c.y - h, c.x + h, c.y + h)
                and not box_hit(l, t, r, bo, sb.left_top.x, sb.left_top.y, sb.right_bottom.x, sb.right_bottom.y) then
                out[b.unit_number] = b
            end
        end
    end
    return out
end

local function sync_beacons(c, except)
    local silo = c.silo
    if not (silo and silo.valid) then return clear_mirrors(c) end
    c.mirrors = c.mirrors or {}
    local want = wanted_beacons(c, silo, except)
    for unit, m in pairs(c.mirrors) do
        local b = want[unit]
        if not (b and m.entity and m.entity.valid and m.sig == signature(b)) then
            if m.entity and m.entity.valid then m.entity.destroy() end
            c.mirrors[unit] = nil
        end
    end
    for unit, b in pairs(want) do
        if not c.mirrors[unit] then
            local sig, items = signature(b)
            local m = silo.surface.create_entity {
                name = "diggy-chute-mirror-" .. b.name, position = silo.position, force = silo.force,
                quality = b.quality.name,
            }
            if m then
                m.destructible = false
                local inv = m.get_module_inventory()
                for _, it in pairs(items) do inv.insert { name = it.name, count = it.count, quality = it.quality } end
                c.mirrors[unit] = { entity = m, sig = sig }
            end
        end
    end
end

-- A silo arrived in (or left) the chute: point the hatches, sync beacons.
function ports.attach(c, silo)
    if not available() then return end
    if not c.hatches then ports.create(c) end -- a chute from before the ports
    c.silo = silo and silo.valid and silo or nil
    point(c, c.silo)
    sync_beacons(c)
end

-- Something about beacons changed near (x, y) on a surface: re-sync the
-- chutes it can reach. The chute list is short (a few per team).
-- except: a beacon unit number that is being removed (still valid now).
function ports.beacon_changed(chutes, surface_index, x, y, except)
    local m = 9.5 + REACH + 2
    for _, c in pairs(chutes) do
        if c.silo and c.surface_index == surface_index and math.abs(c.x - x) <= m and math.abs(c.y - y) <= m then
            sync_beacons(c, except)
        end
    end
end

-- Round-robin: one chute per call (bus.nth(300)), for what has no event.
function ports.slow_step(chutes)
    local key = storage.chute_port_cursor
    if key ~= nil and not chutes[key] then key = nil end
    local unit, c = next(chutes, key)
    if unit == nil then unit, c = next(chutes) end
    storage.chute_port_cursor = unit
    if c and c.silo then sync_beacons(c) end
end

function ports.mirror_count(c)
    local n = 0
    for _, m in pairs(c.mirrors or {}) do
        if m.entity and m.entity.valid then n = n + 1 end
    end
    return n
end

return ports
