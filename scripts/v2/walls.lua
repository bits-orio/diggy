-- Wall tiers: the demo halls. The walls themselves need no runtime: their
-- ceiling support is a row each in scripts/lib/support_table.lua, and the
-- collapse engine, the mirror and control.lua's build/remove handlers read
-- that table. This module only holds the filming demo:
--
--   remote.call("diggy-v2", "demo_walls", player_index, variant)
--     "gallery"  (default) one hall per tier, east of the player, each held
--                by a pillar lattice at that tier's calm spacing; labels.
--     "collapse" three halls at the SAME spacing (9): stone caves in,
--                holmium cracks in places, cryo-lithium holds.
--     "showcase" every tier (stone first) as the same small fort, side by
--                side: the connection pictures, for stills.
--     "film"     the gallery built live: empty halls, a camera glide (cutscene
--                controller) while each lattice goes up with build sounds.
--     "<tier>"   just that tier's hall (stone, tungsten, holmium, carbon,
--                cryo, promethium).
local planets = require("scripts.planets")
local world = require("scripts.world")
local mirror = require("scripts.lib.mirror")
local collapse = require("scripts.collapse")

local walls = {}

-- name, calm spacing at base reach (pillar every N tiles), label colour.
-- Spacings come from the stress model (design.md): the largest lattice
-- period whose worst cell stays under the 3.3 warning line.
walls.TIERS = {
    { key = "stone", name = "stone-wall", label = "Stone wall (Nauvis)", spacing = 3, color = { 0.85, 0.8, 0.7 } },
    { key = "tungsten", name = "diggy-wall-tungsten", label = "Tungsten bulwark (Vulcanus)", spacing = 5, color = { 1, 0.55, 0.25 } },
    { key = "holmium", name = "diggy-wall-holmium", label = "Holmium bulwark (Fulgora)", spacing = 6, color = { 1, 0.5, 0.75 } },
    { key = "carbon", name = "diggy-wall-carbon", label = "Carbon-fibre bio-bulwark (Gleba)", spacing = 7, color = { 0.7, 1, 0.3 } },
    { key = "cryo", name = "diggy-wall-cryo", label = "Cryo-lithium bulwark (Aquilo)", spacing = 9, color = { 0.5, 0.85, 1 } },
    { key = "promethium", name = "diggy-wall-promethium", label = "Promethium lattice bulwark (beyond)", spacing = 12, color = { 1, 0.3, 0.55 } },
}
local BY_KEY = {}
for _, t in pairs(walls.TIERS) do BY_KEY[t.key] = t end

-- A hall is about 26 x 17 tiles of lattice; the lattice starts half a
-- spacing in from the rock rim (as a player would build it), so every cell
-- sits inside a square of four pillars or the rim. Returns w, h, nx, ny, m.
local function hall_size(spacing)
    local nx = math.max(3, math.floor(26 / spacing))
    local ny = math.max(2, math.floor(17 / spacing))
    local m = math.ceil(spacing / 2)
    return (nx - 1) * spacing + 2 * m - 1, (ny - 1) * spacing + 2 * m - 1, nx, ny, m
end

local function clear_tile(surface, x, y)
    for _, e in pairs(surface.find_entities_filtered { area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } } }) do
        if e.valid and e.type ~= "character" then
            local was_rock = e.type == "simple-entity"
            if e.prototype and e.prototype.type == "wall" then mirror.support_removed(e) end
            e.destroy()
            if was_rock then mirror.set_rock(surface, { x = x, y = y }, false) end
        end
    end
end

local function open_tile(surface, x, y, force)
    clear_tile(surface, x, y)
    world.carve_tile(surface, x, y, force, true)
end

local function rock_tile(surface, x, y, force)
    clear_tile(surface, x, y)
    world.carve_tile(surface, x, y, force, true)
    local theme = planets.theme(surface, x, y) or planets.THEMES.nauvis
    local tile = surface.get_tile(x, y)
    if tile.valid and tile.name ~= "out-of-map" and not tile.name:find("water") then
        surface.create_entity { name = theme.wall, position = { x + 0.5, y + 0.5 }, force = "neutral" }
        mirror.set_rock(surface, { x = x, y = y }, true)
    end
end

-- A hall with its top-left corner at (x0, y0), a 2-deep rock rim, and a
-- pillar lattice of `name` every `spacing` tiles. Returns its rectangle.
local function build_hall(surface, force, x0, y0, spacing, name, label, color, queue)
    local w, h, nx, ny, m = hall_size(spacing)
    for x = x0 - 2, x0 + w + 1 do
        for y = y0 - 2, y0 + h + 1 do
            if x < x0 or x >= x0 + w or y < y0 or y >= y0 + h then
                rock_tile(surface, x, y, force)
            else
                open_tile(surface, x, y, force)
            end
        end
    end
    local pillars = 0
    if name and prototypes.entity[name] then
        for i = 0, nx - 1 do
            for j = 0, ny - 1 do
                local px, py = x0 + m - 1 + i * spacing, y0 + m - 1 + j * spacing
                if queue then
                    queue[#queue + 1] = { name = name, x = px + 0.5, y = py + 0.5 }
                    pillars = pillars + 1
                else
                    local e = surface.create_entity { name = name, position = { px + 0.5, py + 0.5 }, force = force, raise_built = true }
                    if e then pillars = pillars + 1 end
                end
            end
        end
    end
    if label then
        rendering.draw_text {
            text = { "", "[item=", name, "] ", label }, surface = surface, target = { x0 + w / 2, y0 + 0.6 },
            color = color, scale = 2.2, alignment = "center", use_rich_text = true, scale_with_zoom = false,
        }
        rendering.draw_text {
            text = string.format("pillar every %d tiles  ·  %d pillars hold %d open tiles", spacing, pillars, w * h - pillars),
            surface = surface, target = { x0 + w / 2, y0 + h - 1.4 }, color = { 0.92, 0.9, 0.85 }, scale = 1.5,
            alignment = "center", scale_with_zoom = false,
        }
    end
    return { x0 = x0, y0 = y0, w = w, h = h, pillars = pillars }
end

local function settle(surface, rects, enable_at)
    -- Judge every cell of the halls once the build is complete; collapses
    -- (if any) start their telegraph when collapse is switched back on.
    -- The halls are watched for cave-ins (a rumble where rubble lands).
    local rubble = {}
    for i, r in pairs(rects) do
        rubble[i] = surface.count_entities_filtered { name = "diggy-rubble", area = { { r.x0, r.y0 }, { r.x0 + r.w, r.y0 + r.h } } }
    end
    storage.walls_demo = { surface = surface.index, rects = rects, at = enable_at, rubble = rubble, until_tick = game.tick + 60 * 120 }
end

local function halls_in_a_row(player, list, spacing_override, queue)
    local surface, force = player.surface, player.force
    settings.global["diggy-collapse-enabled"] = { value = false }
    local x = math.floor(player.position.x) + 6
    local cy = math.floor(player.position.y)
    local rects = {}
    for _, t in pairs(list) do
        local s = spacing_override or t.spacing
        local w, h = hall_size(s)
        local name = t.name
        local label = t.label
        if spacing_override and spacing_override > t.spacing then
            label = label .. "  [over its limit]"
        end
        rects[#rects + 1] = build_hall(surface, force, x, cy - math.floor(h / 2), s, name, label, t.color, queue)
        x = x + w + 3
    end
    -- the viewer stands in the doorway of the first hall
    player.teleport({ rects[1].x0 + 1.5, rects[1].y0 + rects[1].h / 2 }, surface)
    if not queue then settle(surface, rects, game.tick + 90) end
    return rects
end

-- Film: the halls stand empty (collapse off) and the camera glides along
-- them while each hall's lattice goes up pillar by pillar with the build
-- sound; once the last pillar stands, collapse comes back on and every
-- hall is judged (they all hold).
local BUILD_EVERY = 4
local function film(player)
    local queue = {}
    local rects = halls_in_a_row(player, walls.TIERS, nil, queue)
    local surface = player.surface
    -- The camera arrives at a hall, waits 30 ticks, the lattice goes up one
    -- pillar every BUILD_EVERY ticks, then the finished hall holds for 2 s.
    local wps, t = {}, 0
    local k = 1
    for i, r in ipairs(rects) do
        local travel = i == 1 and 1 or 80
        local dwell = 30 + r.pillars * BUILD_EVERY + (i == #rects and 200 or 120)
        -- frame the whole hall (labels included) in a 1280x720 view
        local zoom = math.min(1.1, 1280 / (32 * (r.w + 3)), 720 / (32 * (r.h + 3)))
        wps[#wps + 1] = { position = { r.x0 + r.w / 2, r.y0 + r.h / 2 }, transition_time = travel, time_to_wait = dwell, zoom = zoom }
        for n = 1, r.pillars do
            queue[k].at = t + travel + 30 + n * BUILD_EVERY
            k = k + 1
        end
        t = t + travel + dwell
    end
    local base = game.tick
    for _, q in pairs(queue) do q.at = base + q.at end
    storage.walls_build = { surface = surface.index, force = player.force.index, queue = queue, next = 1, rects = rects, done_at = base + t }
    player.set_controller { type = defines.controllers.cutscene, waypoints = wps,
        start_position = wps[1].position, start_zoom = wps[1].zoom, final_transition_time = 60 }
    return base + t
end

local function build_tick(event)
    local b = storage.walls_build
    if not b then return end
    local surface = game.surfaces[b.surface]
    while b.queue[b.next] and b.queue[b.next].at <= event.tick do
        local q = b.queue[b.next]
        local e = surface.create_entity { name = q.name, position = { q.x, q.y }, force = game.forces[b.force], raise_built = true }
        if e then surface.play_sound { path = "utility/build_medium", position = e.position, volume_modifier = 0.9 } end
        b.next = b.next + 1
    end
    if not b.queue[b.next] then
        storage.walls_build = nil
        settle(surface, b.rects, event.tick + 30)
    end
end

-- Every tier (stone first) built as the same little fort: a closed ring,
-- a T, a 2x2 block (filling), a corner, a free pillar and a stub, side by
-- side so their connection pictures can be compared.
local FORT = {
    "#####.##.",
    "#...#.##.",
    "#.#.###..",
    "#...#.#.#",
    "#####.##.",
}
local function showcase(player)
    local surface, force = player.surface, player.force
    settings.global["diggy-collapse-enabled"] = { value = false }
    local w, h = #FORT[1], #FORT
    local x0 = math.floor(player.position.x) + 4
    local y0 = math.floor(player.position.y) - 3
    local total = #walls.TIERS * (w + 3) + 1
    for x = x0 - 2, x0 + total + 1 do
        for y = y0 - 4, y0 + h + 3 do
            if x < x0 or x > x0 + total - 1 or y < y0 - 2 or y > y0 + h + 1 then
                rock_tile(surface, x, y, force)
            else
                open_tile(surface, x, y, force)
            end
        end
    end
    local rects = {}
    for i, t in ipairs(walls.TIERS) do
        local bx = x0 + 2 + (i - 1) * (w + 3)
        for row = 1, h do
            for col = 1, w do
                if FORT[row]:sub(col, col) == "#" then
                    surface.create_entity { name = t.name, position = { bx + col - 0.5, y0 + row - 0.5 }, force = force, raise_built = true }
                end
            end
        end
        rendering.draw_text {
            text = { "", "[item=", t.name, "]" }, surface = surface, target = { bx + w / 2, y0 - 1.8 },
            color = t.color, scale = 1.6, alignment = "center", use_rich_text = true,
        }
    end
    rects[1] = { x0 = x0, y0 = y0 - 2, w = total, h = h + 4 }
    player.teleport({ x0 + total / 2, y0 + h + 1 }, surface)
    settle(surface, rects, game.tick + 60)
    return rects[1]
end

function walls.demo(player_index, variant)
    local player = game.get_player(player_index)
    if not player then return false end
    variant = variant or "gallery"
    if variant == "gallery" then
        halls_in_a_row(player, walls.TIERS)
    elseif variant == "collapse" then
        halls_in_a_row(player, { BY_KEY.stone, BY_KEY.holmium, BY_KEY.cryo }, 9)
        local r = storage.walls_demo.rects
        player.teleport({ r[3].x0 + 2.5, r[3].y0 + r[3].h / 2 }, player.surface)
    elseif variant == "film" then
        film(player)
    elseif variant == "showcase" then
        showcase(player)
    elseif BY_KEY[variant] then
        halls_in_a_row(player, { BY_KEY[variant] })
    else
        return false
    end
    return true
end

local function on_nth(event)
    local d = storage.walls_demo
    if not (d and d.at and event.tick >= d.at) then return end
    local surface = game.surfaces[d.surface]
    settings.global["diggy-collapse-enabled"] = { value = true }
    if surface then
        for _, r in pairs(d.rects) do
            local cx, cy = r.x0 + r.w / 2, r.y0 + r.h / 2
            collapse.evaluate_around(surface, { x = cx, y = cy }, math.ceil(math.max(r.w, r.h) / 2) + 2)
        end
    end
    d.at = nil
end

-- A cave-in in a demo hall is heard: one rumble per hall per check where
-- new rubble landed (the collapse engine itself is silent).
local function listen(event)
    local d = storage.walls_demo
    if not (d and d.rubble) then return end
    if event.tick > d.until_tick then d.rubble = nil; return end
    local surface = game.surfaces[d.surface]
    if not surface then return end
    for i, r in pairs(d.rects) do
        local area = { { r.x0, r.y0 }, { r.x0 + r.w, r.y0 + r.h } }
        local n = surface.count_entities_filtered { name = "diggy-rubble", area = area }
        if n > (d.rubble[i] or 0) then
            local found = surface.find_entities_filtered { name = "diggy-rubble", area = area }
            local p = found[#found].position
            surface.play_sound { path = "diggy-walls-cave-in", position = p }
            surface.create_trivial_smoke { name = "smoke-building", position = p }
        end
        d.rubble[i] = n
    end
end

-- Worst stress over a hall (for tests and captions).
function walls.hall_stress(surface, r)
    return collapse.max_in_area(surface, r.x0, r.y0, r.x0 + r.w - 1, r.y0 + r.h - 1, true)
end

function walls.register(bus)
    -- One keyed handler: it runs only while a scene is being built or watched.
    bus.tick(function(event)
        if event.tick % 2 == 0 then build_tick(event) end
        if event.tick % 15 == 0 then listen(event) end
        if event.tick % 30 == 0 then on_nth(event) end
        local d = storage.walls_demo
        if not storage.walls_build and not (d and (d.at or d.rubble)) then bus.sleep("walls-demo") end
    end, "walls-demo")
    bus.remote("demo_walls", function(player_index, variant)
        local ok = walls.demo(player_index, variant)
        if ok then bus.wake("walls-demo") end
        return ok
    end)
    bus.remote("walls_report", function()
        local d = storage.walls_demo
        if not d then return nil end
        local surface = game.surfaces[d.surface]
        local out = {}
        for i, r in pairs(d.rects) do out[i] = walls.hall_stress(surface, r) end
        return out
    end)
end

return walls
