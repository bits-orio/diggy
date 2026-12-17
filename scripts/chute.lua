-- The rocket chute. A 19x19 structure round a 13x13 cut
-- in the cave ceiling (prototypes/v2/chute.lua). Inside its footprint there
-- is no ceiling to judge (collapse.sky_check / protection_check use
-- chute.covers); eight rock anchors round the rim are ceiling supports
-- (scripts/lib/support_table.lua) that hold a wide ring of open floor round
-- it. A rocket silo may only stand fully inside a chute's opening: one built
-- anywhere else on a Diggy surface is refused and its item handed back.
--
-- Event wiring lives in scripts/v2/chute.lua; control.lua routes real
-- rocket-silo builds to chute.on_built.
local planets = require("scripts.planets")
local collapse = require("scripts.collapse")
local mirror = require("scripts.lib.mirror")
local hash = require("scripts.lib.hash")
local ports = require("scripts.chute_ports")
local eyes = require("scripts.lib.eyes")

local chute = {}

chute.NAME = "diggy-rocket-chute"
chute.PLACER = "diggy-rocket-chute-placer"
chute.ANCHOR = "diggy-rocket-chute-anchor"
chute.HALF = 9.5 -- footprint 19x19
chute.OPEN = 6.5 -- opening 13x13
chute.MESSAGE = { "diggy.chute-refused" } -- "Rocket silo can only be placed inside of a rocket chute structure"

-- Kept for older callers (scripts/skylight.lua strikes within this of x, y).
chute.RADIUS = 7.5

for _, n in pairs({ chute.NAME, chute.ANCHOR, "diggy-rocket-chute-rim-ns", "diggy-rocket-chute-rim-we" }) do
    collapse.SPARED_NAMES[n] = true
end

local RIMS = {
    { "diggy-rocket-chute-rim-ns", 0, -8 }, { "diggy-rocket-chute-rim-ns", 0, 8 },
    { "diggy-rocket-chute-rim-we", -8, 0 }, { "diggy-rocket-chute-rim-we", 8, 0 },
}
-- Where the model's rock anchors sit (Factorio coords, y south).
local ANCHORS = {
    { -9.1, -9.1 }, { 9.1, -9.1 }, { -9.1, 9.1 }, { 9.1, 9.1 },
    { 0, -9.1 }, { 0, 9.1 }, { -9.1, 0 }, { 9.1, 0 },
}

-- Moving parts drawn over the static sprite, and where the beacon domes and
-- vent hoods appear on screen (offsets include their height).
local BACK_ANIMS = { "winch-e", "winch-w", "winch-n1", "winch-n2", "beacon-nw", "beacon-ne" }
local FRONT_ANIMS = { "beacon-sw", "beacon-se" }
local BEACONS = {
    -- Group, ground x, ground y, height, Blender phase (radians)
    { "beacon-nw", -6.8, -6.8, 2.6, 0.0 }, { "beacon-ne", 6.8, -6.8, 2.6, 2.1 },
    { "beacon-sw", -6.8, 6.8, 2.6, 4.2 }, { "beacon-se", 6.8, 6.8, 2.6, 1.0 },
}
local VENTS = { { -9.17, -4.8 - 2.7 }, { 9.17, -4.8 - 2.7 } }
local BEACON_SPEED, BEACON_FRAMES = 0.25, 16
local WINCH_SPEED, SHAFT_SPEED = 0.3, 0.12

chute.FRONT_LAYER = "higher-object-under"
chute.FRONT_OVERLAY_LAYER = "higher-object-above"
chute.BACK_OVERLAY_LAYER = "lower-object-above-shadow"
chute.SHAFT_LAYER = "light-effect"
local OPENING_TICKS = 240

local function list()
    storage.chutes = storage.chutes or {}
    return storage.chutes
end
chute.list = list

-- ── geometry ────────────────────────────────────────────────────────────

-- Inside a chute's footprint (structure and opening): no ceiling there.
function chute.covers(surface, x, y)
    local h = chute.HALF + 0.5
    for _, c in pairs(list()) do
        if c.surface_index == surface.index and math.abs(x - c.x) <= h and math.abs(y - c.y) <= h then
            return true
        end
    end
    return false
end

local function box_inside_opening(cx, cy, pos, box)
    local m = chute.OPEN + 0.05
    return pos.x + box.left_top.x >= cx - m and pos.x + box.right_bottom.x <= cx + m
        and pos.y + box.left_top.y >= cy - m and pos.y + box.right_bottom.y <= cy + m
end

-- The chute (storage entry) whose opening holds a box at pos, if any.
function chute.opening_for(surface, pos, box)
    for _, c in pairs(list()) do
        if c.surface_index == surface.index and box_inside_opening(c.x, c.y, pos, box) then return c end
    end
end

-- Also chutes still planned (ghosts), for silo ghosts.
local function ghost_opening_for(surface, pos, box)
    for _, g in pairs(surface.find_entities_filtered {
        position = pos, radius = chute.HALF + 4, ghost_name = { chute.NAME, chute.PLACER },
    }) do
        if box_inside_opening(g.position.x, g.position.y, pos, box) then return g end
    end
end

local function silo_in(c, except)
    local surface = game.surfaces[c.surface_index]
    for _, s in pairs(surface.find_entities_filtered {
        type = "rocket-silo",
        area = { { c.x - chute.OPEN, c.y - chute.OPEN }, { c.x + chute.OPEN, c.y + chute.OPEN } },
    }) do
        if s ~= except then return s end
    end
end

-- A silo came or went (built, removed, or the chute just registered): a
-- chute holding a silo cannot be mined (the silo would lose its sky), and
-- the chute's hatches and beacons are pointed at the silo.
function chute.refresh_lock(c, except)
    local silo = silo_in(c, except)
    if c.entity and c.entity.valid then
        c.entity.minable_flag = silo == nil
    end
    ports.attach(c, silo)
end

-- ── visuals ─────────────────────────────────────────────────────────────

local function beacon_orientation(b, tick)
    -- The dome's bright lobe points at Blender angle a (counter-clockwise
    -- from east); Factorio orientation runs clockwise from north.
    local frame = (tick * BEACON_SPEED) % BEACON_FRAMES
    local a = b[5] + 2 * math.pi * frame / BEACON_FRAMES
    return (0.25 - a / (2 * math.pi)) % 1
end

local function draw(c)
    local e = c.entity
    local surface = e.surface
    local r = {}
    local tick = game.tick
    r.front = rendering.draw_sprite { sprite = "diggy-chute-front", surface = surface, target = e, render_layer = chute.FRONT_LAYER }.id
    r.anims = {}
    local function overlay(g, layer)
        local speed = g:find("^beacon") and BEACON_SPEED or WINCH_SPEED
        r.anims[#r.anims + 1] = rendering.draw_animation {
            animation = "diggy-chute-" .. g, surface = surface, target = e, render_layer = layer,
            animation_speed = speed, animation_offset = -tick * speed,
        }.id
    end
    for _, g in pairs(BACK_ANIMS) do overlay(g, chute.BACK_OVERLAY_LAYER) end
    for _, g in pairs(FRONT_ANIMS) do overlay(g, chute.FRONT_OVERLAY_LAYER) end
    -- animation_offset above makes frame 0 the build tick: the light cones
    -- below follow from game.tick - c.anim_tick.
    c.anim_tick = tick
    local a = c.opening and 0 or 1
    r.shaft = rendering.draw_animation {
        animation = "diggy-chute-shaft", surface = surface, target = e, render_layer = chute.SHAFT_LAYER,
        animation_speed = SHAFT_SPEED,
        tint = { r = a, g = a, b = a, a = a },
    }.id
    r.pool = rendering.draw_sprite {
        sprite = "diggy-chute-sunpool", surface = surface, target = e, render_layer = "ground-patch-higher2",
        tint = { r = a, g = a, b = a, a = a },
    }.id
    r.haze = rendering.draw_sprite {
        sprite = "diggy-chute-haze", surface = surface, target = e, render_layer = chute.SHAFT_LAYER,
        tint = { r = a, g = a, b = a, a = a },
    }.id
    r.sky = rendering.draw_light {
        sprite = "utility/light_medium", surface = surface, target = e, scale = 7,
        intensity = 0.95 * a, color = { r = 1, g = 0.94, b = 0.8 },
    }.id
    r.beams = {}
    for i, b in pairs(BEACONS) do
        r.beams[i] = rendering.draw_light {
            sprite = "utility/light_cone", surface = surface, oriented = true,
            orientation = beacon_orientation(b, 0),
            target = { entity = e, offset = { b[2], b[3] - b[4] } },
            scale = 1.6, intensity = 0.75, color = { r = 1, g = 0.55, b = 0.1 },
        }.id
    end
    c.renders = r
end

local function obj(id)
    return id and rendering.get_object_by_id(id)
end

local function undraw(c)
    local r = c.renders or {}
    for _, id in pairs({ r.front, r.shaft, r.haze, r.pool, r.sky }) do
        local o = obj(id)
        if o then o.destroy() end
    end
    for _, t in pairs({ r.anims or {}, r.beams or {} }) do
        for _, id in pairs(t) do
            local o = obj(id)
            if o then o.destroy() end
        end
    end
    c.renders = nil
end

-- ── build and removal ───────────────────────────────────────────────────

local function create_parts(c)
    local e = c.entity
    local surface, force = e.surface, e.force
    c.rims, c.anchors = {}, {}
    for _, r in pairs(RIMS) do
        local p = surface.create_entity { name = r[1], position = { c.x + r[2], c.y + r[3] }, force = force }
        if p then
            p.destructible = false
            c.rims[#c.rims + 1] = p
        end
    end
    for _, a in pairs(ANCHORS) do
        local p = surface.create_entity { name = chute.ANCHOR, position = { c.x + a[1], c.y + a[2] }, force = force }
        if p then
            p.destructible = false
            c.anchors[#c.anchors + 1] = p
            mirror.support_added(p)
        end
    end
    ports.create(c)
end

local function remove_parts(c)
    for _, a in pairs(c.anchors or {}) do
        if a.valid then
            mirror.support_removed(a)
            a.destroy()
        end
    end
    for _, r in pairs(c.rims or {}) do
        if r.valid then r.destroy() end
    end
    c.anchors, c.rims = {}, {}
    ports.remove(c)
end

local function evaluate(surface, c)
    collapse.evaluate_around(surface, { x = c.x, y = c.y }, chute.HALF + 12)
end

-- Take a freshly built real chute into service. opening = play the
-- ceiling-cut sequence (light fades in, rock rains down, sounds).
function chute.register(e, opening)
    local x, y = e.position.x, e.position.y
    local c = {
        unit = e.unit_number, entity = e, surface_index = e.surface.index, x = x, y = y,
        force = e.force.name, opening = opening and (game.tick - game.tick % 2) or nil,
    }
    list()[e.unit_number] = c
    create_parts(c)
    draw(c)
    chute.refresh_lock(c)
    evaluate(e.surface, c)
    return c
end

function chute.unregister(unit)
    local c = list()[unit]
    if not c then return end
    list()[unit] = nil
    undraw(c)
    remove_parts(c)
    local surface = game.surfaces[c.surface_index]
    if surface and surface.valid then evaluate(surface, c) end
end

-- Build a chute by script (the dev mod's filming scenes and tests).
-- Snaps to a tile centre (the footprint is odd-sized).
function chute.open(surface, position, force, opening)
    local x, y = math.floor(position.x) + 0.5, math.floor(position.y) + 0.5
    if not surface.can_place_entity { name = chute.PLACER, position = { x, y }, force = force or "player" } then return nil end
    local e = surface.create_entity { name = chute.NAME, position = { x, y }, force = force or "player" }
    if not e then return nil end
    chute.register(e, opening ~= false)
    return e
end

local function refund_to(player, items, surface, pos, force)
    for _, it in pairs(items) do
        local n = it.count
        if player and player.valid then
            n = n - player.insert { name = it.name, count = it.count, quality = it.quality }
        end
        if n > 0 then
            surface.spill_item_stack { position = player and player.valid and player.position or pos,
                stack = { name = it.name, count = n, quality = it.quality },
                enable_looted = true, force = player == nil and force or nil, allow_belts = false }
        end
    end
end

local function consumed(event, fallback)
    local items = {}
    local inv = event.consumed_items
    if inv and inv.valid and not inv.is_empty() then
        for _, it in pairs(inv.get_contents()) do
            items[#items + 1] = { name = it.name, count = it.count, quality = it.quality }
        end
    elseif event.stack and event.stack.valid_for_read then
        items[1] = { name = event.stack.name, count = 1, quality = event.stack.quality.name }
    else
        items[1] = fallback
    end
    return items
end

local function tell(player, surface, pos, force, text)
    log(string.format("diggy chute: refused at %.1f,%.1f: %s", pos.x, pos.y, text[1]))
    if player and player.valid then
        player.play_sound { path = "utility/cannot_build" }
        player.create_local_flying_text { text = text, position = pos, surface = surface }
        return
    end
    for _, p in pairs(force.connected_players) do
        if p.surface == surface then
            p.play_sound { path = "utility/cannot_build", position = pos }
            p.create_local_flying_text { text = text, position = pos, surface = surface }
        end
    end
end

-- Placer built (cursor, robot, script): swap in the real chute. A real
-- chute built straight from a ghost (undo) is checked for room the same way.
function chute.on_chute_built(event)
    local e = event.entity
    if not (e and e.valid) then return end
    local surface, pos, force, quality = e.surface, e.position, e.force, e.quality.name
    local player = event.player_index and game.get_player(event.player_index)
    if e.name == chute.PLACER then
        e.destroy()
        local real = surface.create_entity { name = chute.NAME, position = pos, force = force, quality = quality }
        if real then
            if player then real.last_user = player end
            chute.register(real, true)
        end
        return
    end
    if e.name ~= chute.NAME or list()[e.unit_number] then return end
    -- Undo/ghost path: the real chute has no collision of its own, so check
    -- for room as the placer would.
    if not surface.can_place_entity { name = chute.PLACER, position = pos, force = force } then
        e.destroy()
        refund_to(player, consumed(event, { name = chute.NAME, count = 1, quality = quality }), surface, pos, force)
        tell(player, surface, pos, force, { "diggy.chute-no-room" })
        return
    end
    chute.register(e, true)
end

function chute.on_chute_removed(event)
    local e = event.entity
    if e and e.unit_number then chute.unregister(e.unit_number) end
end

-- ── the silo rule ───────────────────────────────────────────────────────

local function silo_box(e, ghost)
    local proto = ghost and e.ghost_prototype or e.prototype
    return proto.collision_box
end

-- Real silo built (control.lua routes rocket-silo builds here).
function chute.on_built(event)
    local e = event.entity
    if not (e and e.valid and e.type == "rocket-silo") then return end
    if not planets.is_diggy(e.surface) then return end
    local c = chute.opening_for(e.surface, e.position, silo_box(e))
    if c then
        chute.refresh_lock(c)
        return
    end
    local surface, pos, force = e.surface, e.position, e.force
    local item = e.prototype.items_to_place_this and e.prototype.items_to_place_this[1]
    local fallback = { name = item and item.name or "rocket-silo", count = 1, quality = e.quality.name }
    local player = event.player_index and game.get_player(event.player_index)
    e.destroy()
    refund_to(player, consumed(event, fallback), surface, pos, force)
    tell(player, surface, pos, force, chute.MESSAGE)
end

-- Silo ghost placed: refused the same way unless it sits in a chute's
-- opening (built or planned).
function chute.on_ghost_built(event)
    local e = event.entity
    if not (e and e.valid and e.type == "entity-ghost" and e.ghost_type == "rocket-silo") then return end
    if not planets.is_diggy(e.surface) then return end
    local box = silo_box(e, true)
    if chute.opening_for(e.surface, e.position, box) or ghost_opening_for(e.surface, e.position, box) then return end
    local surface, pos, force = e.surface, e.position, e.force
    local player = event.player_index and game.get_player(event.player_index)
    e.destroy()
    tell(player, surface, pos, force, chute.MESSAGE)
end

-- Build key pressed with a silo (or its ghost) in hand: when the silo would
-- land on a chute's rim, the engine refuses it as "in the way" and no build
-- event follows, so name the real rule here.
local function held_silo(player)
    local cs = player.cursor_stack
    local proto
    if cs and cs.valid_for_read then
        proto = cs.prototype.place_result
    elseif player.cursor_ghost then
        local g = player.cursor_ghost
        local item = g.name
        if type(item) ~= "string" then item = item.name end
        local p = prototypes.item[item]
        proto = p and p.place_result
    end
    if proto and proto.type == "rocket-silo" then return proto end
end

local function snap(v, size)
    -- Odd sizes centre on a tile, even sizes on a tile corner
    if size % 2 == 1 then return math.floor(v) + 0.5 end
    return math.floor(v + 0.5)
end

function chute.on_build_key(event)
    local player = game.get_player(event.player_index)
    if not (player and player.valid and event.cursor_position) then return end
    local proto = held_silo(player)
    if not proto then return end
    local surface = player.surface
    if not planets.is_diggy(surface) then return end
    local box = proto.collision_box
    local w, h = proto.tile_width, proto.tile_height
    local pos = { x = snap(event.cursor_position.x, w), y = snap(event.cursor_position.y, h) }
    if chute.opening_for(surface, pos, box) then return end
    local reach = chute.HALF
    for _, c in pairs(list()) do
        if c.surface_index == surface.index
            and pos.x + box.right_bottom.x > c.x - reach and pos.x + box.left_top.x < c.x + reach
            and pos.y + box.right_bottom.y > c.y - reach and pos.y + box.left_top.y < c.y + reach then
            tell(player, surface, pos, player.force, chute.MESSAGE)
            return
        end
    end
end

-- Blueprints: a real chute goes in as the placer, so the planned chute has
-- the placer's full collision and is swapped back when built.
local function bp_entities(bp)
    if not (bp and bp.valid) then return nil end
    if bp.object_name == "LuaItemStack" then
        if not (bp.valid_for_read and bp.is_blueprint) then return nil end
    elseif bp.object_name == "LuaRecord" then
        if bp.type ~= "blueprint" then return nil end
    else
        return nil
    end
    return bp.get_blueprint_entities()
end

local function setup_target(event, player)
    -- event.stack / event.record (2.x); the others cover older paths
    for _, bp in pairs({ event.stack or false, event.record or false, player.blueprint_to_setup,
        player.cursor_stack or false, player.cursor_record or false }) do
        local ents = bp and bp_entities(bp)
        if ents then return bp, ents end
    end
end

function chute.on_setup_blueprint(event)
    local player = game.get_player(event.player_index)
    if not player then return end
    local bp, ents = setup_target(event, player)
    if not bp then return end
    local changed = false
    for _, e in pairs(ents) do
        if e.name == chute.NAME then
            e.name = chute.PLACER
            changed = true
        end
    end
    if changed then bp.set_blueprint_entities(ents) end
end

-- A silo leaving its chute frees the chute to be mined again.
function chute.on_silo_removed(event)
    local e = event.entity
    if not (e and e.valid and e.type == "rocket-silo") then return end
    local c = chute.opening_for(e.surface, e.position, silo_box(e))
    if c then chute.refresh_lock(c, e) end
end

-- ── per-tick life: the opening sequence, beacon beams, vent steam ───────

local PARTICLES = { "big-rock-stone-particle-medium", "rock-damage-stone-particle-medium",
    "rock-damage-stone-particle-medium", "rock-damage-stone-particle-small" }
local POOL = 0.5 -- sunlight pool strength (additive)

local function opening_step(c, surface, t)
    local rnd_n = 0 -- per call: no state survives the tick (multiplayer-safe)
    local p = math.min(1, t / OPENING_TICKS)
    local r = c.renders or {}
    local shaft = obj(r.shaft)
    if shaft then
        local a = p * p
        shaft.color = { r = a, g = a, b = a, a = a }
    end
    c.light = p
    local sky = obj(r.sky)
    if sky then sky.intensity = 0.95 * p end
    if t == 0 then
        surface.play_sound { path = "diggy-chute-alarm", position = { c.x, c.y } }
    elseif t == 30 then
        surface.play_sound { path = "diggy-chute-doors", position = { c.x, c.y } }
    elseif t == 60 or t == 110 or t == 160 then
        surface.play_sound { path = "diggy-chute-rumble", position = { c.x, c.y } }
    elseif t == 212 then
        surface.play_sound { path = "diggy-chute-lock", position = { c.x, c.y } }
    end
    -- Rock and dust rain down the shaft while it opens
    if t >= 50 and t <= 210 and t % 2 == 0 then
        local function rnd(a, b)
            rnd_n = rnd_n + 1
            return hash.range(c.unit, t, rnd_n, 7300, a, b)
        end
        for _ = 1, 3 do
            local px = c.x + (rnd(0, 120) - 60) / 10
            local py = c.y + (rnd(0, 120) - 60) / 10
            local name = PARTICLES[rnd(1, #PARTICLES)]
            if prototypes.particle[name] then
                surface.create_particle { name = name, position = { px, py }, movement = { 0, 0 },
                    height = 5 + rnd(0, 50) / 10, vertical_speed = -0.05 - rnd(0, 10) / 100, frame_speed = 1 }
            end
        end
        if t % 6 == 0 then
            for _ = 1, 3 do
                surface.create_trivial_smoke { name = "smoke-building", position = { c.x + (rnd(0, 120) - 60) / 10, c.y + (rnd(0, 120) - 60) / 10 } }
            end
        end
        if t % 10 == 0 then
            surface.play_sound { path = "diggy-chute-debris", position = { c.x + (rnd(0, 100) - 50) / 10, c.y } }
        end
    end
    if t >= OPENING_TICKS then
        c.opening = nil
        c.light = nil
    end
end

-- Purely visual life (beams, haze shimmer, hum, steam) runs only for chutes
-- within about a screen of a connected player: on an MTS server most teams'
-- chutes are out of everyone's sight most of the time.
local SEEN = 80

function chute.on_nth_tick(event)
    local tick = event.tick
    for unit, c in pairs(list()) do
        local e = c.entity
        if not (e and e.valid) then
            chute.unregister(unit)
        else
            if c.opening then
                opening_step(c, e.surface, tick - c.opening)
            end
            if not eyes.near(c.surface_index, c.x, c.y, SEEN) then goto continue end
            local surface = e.surface
            -- The haze shimmers: two slow beats, scaled by how far open
            local a = (c.light or 1) * (0.78 + 0.14 * math.sin(tick / 47) + 0.08 * math.sin(tick / 13 + unit))
            for k, f in pairs({ haze = 1, pool = POOL }) do
                local o = obj(c.renders and c.renders[k])
                if o then o.color = { r = a * f, g = a * f, b = a * f, a = a * f } end
            end
            -- The machinery hums, the winches clank now and then
            if (tick / 2 + unit) % 420 == 0 then
                surface.play_sound { path = "diggy-chute-hum", position = { c.x, c.y - 4 } }
            end
            if (tick / 2 + unit * 7) % 95 == 0 then
                surface.play_sound { path = "diggy-chute-winch", position = { c.x + (math.floor(tick / 190) % 2 == 0 and 7.8 or -7.8), c.y - 1 } }
            end
            local beams = c.renders and c.renders.beams or {}
            for i, b in pairs(BEACONS) do
                local o = obj(beams[i])
                if o then o.orientation = beacon_orientation(b, tick - (c.anim_tick or 0)) end
            end
            if tick % 60 == 0 then
                for k, v in pairs(VENTS) do
                    if (tick / 60 + k) % 3 ~= 0 then
                        surface.create_trivial_smoke { name = "light-smoke", position = { c.x + v[1], c.y + v[2] } }
                    end
                end
            end
        end
        ::continue::
    end
end

chute.ports = ports

return chute
