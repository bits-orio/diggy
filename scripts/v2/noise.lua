-- Noise. Working machines and digging make noise; noise draws
-- attention; enough attention in an area brings an attack from the cave
-- walls aimed at the loudest machine there. What answers depends on the
-- region: biters in the Nauvis core; in the planet regions the creatures of
-- Alien Wildlife Enemies (AWE, optional: its "awe" remote interface), or
-- biters again when AWE is not installed.
--
-- Loudness = base(type) x energy factor. Efficiency modules (negative
-- consumption bonus) make a machine quieter, speed modules louder, and the
-- Acoustic dampening research takes 20% off per level.
--
-- Attackers come out of the nearest rock face whose foot is bare floor
-- (scripts/lib/emerge.lua): never out of the middle of a hall, never through
-- paving. A surface gets one attack per gap ("diggy-noise-attack-gap"
-- seconds), aimed at the zone the cave heard best, so a big base is not
-- attacked more often than a small one, only harder.
--
-- Cheap: machines are visited round-robin (MAX_PER_STEP every STEP ticks); noise
-- sums per 48x48 zone; a sweep closes once every machine was visited.
local planets = require("scripts.planets")
local hash = require("scripts.lib.hash")
local eyes = require("scripts.lib.eyes")
local emerge = require("scripts.lib.emerge")

local noise = {}

noise.BASE = {
    ["mining-drill"] = 8,
    ["assembling-machine"] = 4,
    ["furnace"] = 3,
    ["boiler"] = 3,
    ["generator"] = 4,
    ["lab"] = 1,
    ["rocket-silo"] = 10,
    ["agricultural-tower"] = 3,
}
-- Types whose consumption/speed bonuses exist (module slots).
local MODULED = { ["mining-drill"] = true, ["assembling-machine"] = true, ["furnace"] = true, ["lab"] = true, ["rocket-silo"] = true }
local STEP = 5            -- ticks between steps: small slices, no spikes
local MAX_PER_STEP = 42   -- ~250 machines per 30 ticks, as before
local QUIET = 18          -- chunk noise a cave tolerates
local GAIN = 0.35         -- attention per point over QUIET per sweep
local TRIGGER = 100
local COOLDOWN = 60 * 60  -- per chunk, after an attack
local DIG_NOISE = 6
local FACE_REACH = 160     -- tiles: how far out an attack looks for a rock face

local function st()
    storage.noise = storage.noise or { list = {}, cursor = 1, acc = {}, level = {}, attention = {}, cool = {}, loudest = {} }
    return storage.noise
end

-- Noise pools per 48x48 zone (a gallery and its machines, roughly).
local ZONE = 48
local function chunk_key(si, x, y)
    return si .. ":" .. math.floor(x / ZONE) .. "," .. math.floor(y / ZONE)
end

local function dampening(force)
    local f = 1
    for i = 1, 3 do
        local t = force.technologies["diggy-acoustic-dampening-" .. i]
        if t and t.researched then f = f - 0.2 end
    end
    return f
end

function noise.loudness(e, damp)
    local base = noise.BASE[e.type]
    if not base then return 0 end
    local energy, speed = 1, 1
    if MODULED[e.type] then
        energy = math.max(0.2, 1 + e.consumption_bonus)
        speed = 1 + math.max(0, e.speed_bonus) * 0.5
    end
    return base * energy * speed * (damp or dampening(e.force))
end

-- A tracked machine: what never changes about it is read once here, so a
-- visit costs a valid and a status read (plus the bonuses when moduled).
local function entry(e)
    local pos = e.position
    return {
        e = e, base = noise.BASE[e.type], moduled = MODULED[e.type] or false,
        force = e.force, unit = e.unit_number, x = pos.x, y = pos.y, si = e.surface_index,
        key = chunk_key(e.surface_index, pos.x, pos.y),
    }
end

local function track(e)
    if not (e and e.valid and noise.BASE[e.type] and planets.is_diggy(e.surface)) then return end
    if e.force.name == "enemy" or e.force.name == "neutral" then return end
    local list = st().list
    list[#list + 1] = entry(e)
end

local function add(key, amount, x, y, si)
    local s = st()
    s.acc[key] = (s.acc[key] or 0) + amount
    if x then
        local l = s.loudest[key]
        if not l or amount > l.amount then
            s.loudest[key] = { amount = amount, x = x, y = y, si = si }
        end
    end
end

-- Sound ripples on a noisy machine: rings whose size and brightness follow
-- its loudness (an efficiency-moduled drill barely ripples). Drawn only for
-- the players who turned on "diggy-noise-ripples" (off by default).
local SEEN = 64 -- tiles: about a screen at normal zoom

local function ripple_viewers()
    local out
    for _, p in pairs(game.connected_players) do
        if p.mod_settings["diggy-noise-ripples"].value then
            out = out or {}
            out[#out + 1] = p
        end
    end
    return out
end

local function ripple(e, loud, viewers)
    local r0 = 1.2 + loud * 0.22
    local a = math.min(1, 0.25 + loud / 10)
    for k = 0, 2 do
        local f = (1 - k * 0.3) * a
        rendering.draw_circle { surface = e.surface, target = e, radius = r0 + k * (0.6 + loud * 0.15),
            width = 3, color = { 1 * f, 0.85 * f, 0.45 * f, f }, time_to_live = 20 + k * 10, draw_on_ground = true,
            players = viewers }
    end
end

local BITERS = { { "small-biter", "small-spitter" }, { "medium-biter", "medium-spitter" }, { "big-biter", "big-spitter" } }

local function biters(surface, target, intensity)
    -- No reachable face with a bare foot (a hall paved to its walls): nothing comes
    local p = emerge.wall_point(surface, target, 4, FACE_REACH)
    if not p then return false end
    local evo = game.forces.enemy.get_evolution_factor(surface)
    local tier = BITERS[evo > 0.6 and 3 or evo > 0.3 and 2 or 1]
    local n = 4 + intensity * 4
    local units = {}
    for i = 1, n do
        local name = tier[(i % 3 == 0) and 2 or 1]
        local pos = surface.find_non_colliding_position(name, p, 6, 0.5)
        if pos then
            local u = surface.create_entity { name = name, position = pos, force = "enemy" }
            if u then units[#units + 1] = u end
        end
    end
    surface.create_entity { name = "big-explosion", position = p }
    for _, u in pairs(units) do
        u.commandable.set_command { type = defines.command.attack_area, destination = target, radius = 12,
            distraction = defines.distraction.by_anything }
    end
    return #units > 0
end

-- The director: with AWE installed, every planet region has a wave enemy, a
-- flyer and a boss (AWE's "awe" remote interface). Danger rises with the
-- zone's noise (intensity 1-3) and the enemy evolution; it sets the wave
-- size, the chance that a boss comes instead, and late on a boss with an
-- escort or several bosses. The Nauvis core, and every region without AWE,
-- gets biter waves. Seed-keyed rolls: identical on every client.
local AWE = "awe"
local S_DIRECT = 191

local function region_of(surface, target)
    local theme = planets.theme(surface, target.x, target.y)
    for name, t in pairs(planets.THEMES) do
        if t == theme then return name end
    end
end

-- What AWE can field in a region: { wave, flyer, boss } ({} without AWE).
-- Fixed for a load (AWE registers its creatures in its main chunk), so it
-- is asked once per region and kept in a local: every peer, a joining one
-- too, asks the same question and gets the same answer.
local NONE = {}
local has_cache
local function awe_has(region)
    if region == "nauvis" then return NONE end
    if not has_cache then
        has_cache = {}
        if not remote.interfaces[AWE] then setmetatable(has_cache, { __index = function() return NONE end }) end
    end
    local h = has_cache[region]
    if h == nil then
        h = remote.call(AWE, "has", region)
        has_cache[region] = h
    end
    return h
end

function noise.wave_size(danger)
    return math.floor(5 + 15 * danger + 0.5)
end

-- Has: { boss = bool, flyer = bool } (what the region can field). AWE's
-- own director uses the same rules (its scripts/director/plan.lua).
function noise.plan(intensity, evo, roll, has)
    has = has or {}
    local has_boss = has.boss
    local danger = math.max(0, math.min(1, 0.55 * evo + 0.25 * (intensity - 1)))
    local plan = { danger = danger, wave = 0, flyers = 0, bosses = 0, tier = 1 }
    local boss_chance = has_boss and (0.15 + 0.5 * danger) or 0
    if roll < boss_chance then
        plan.bosses = danger > 0.9 and 3 or danger > 0.7 and 2 or 1
        plan.tier = danger > 0.66 and 3 or danger > 0.33 and 2 or 1
        if danger > 0.4 then plan.wave = math.floor(4 + 8 * danger) end -- escort
    else
        plan.wave = noise.wave_size(danger)
    end
    -- Part of every wave flies over the walls, more as danger rises
    if has.flyer and plan.wave > 0 then
        plan.flyers = math.floor(plan.wave * (0.15 + 0.35 * danger) + 0.5)
        plan.wave = plan.wave - plan.flyers
    end
    return plan
end

function noise.attack(surface, target, intensity)
    local region = region_of(surface, target) or "nauvis"
    local has = awe_has(region)
    local evo = game.forces.enemy.get_evolution_factor(surface)
    local roll = hash.roll(math.floor(target.x), math.floor(target.y), game.tick % 65521, S_DIRECT)
    local plan = noise.plan(intensity, evo, roll, has)
    if has.wave then
        -- The region's own creatures, the whole plan in one call; if their
        -- caps are full, nothing comes
        return remote.call(AWE, "raid", region, surface.index, target.x, target.y, plan)
    end
    -- No creatures here (Nauvis core, or no AWE): biters
    if plan.wave > 0 and biters(surface, target, intensity) then return "biters" end
    return nil
end

-- N6 (storage.noise_tuning == "tuned"): for big bases. Attention grows with
-- the square root of the excess (a zone ten times too loud is about three
-- times as urgent, not ten), the cooldown starts at 5 minutes and shrinks to 2
-- with evolution, and intensity follows evolution, nudged by loudness.
local TUNED_GAIN = 0.6
local function tuned_cooldown(surface)
    local evo = game.forces.enemy.get_evolution_factor(surface)
    return math.floor(60 * 60 * (5 - 3 * math.min(1, evo)))
end
local function tuned_intensity(surface, level)
    local evo = game.forces.enemy.get_evolution_factor(surface)
    local i = evo > 0.6 and 3 or evo > 0.25 and 2 or 1
    if level > QUIET * 6 then i = i + 1 end
    return math.min(3, i)
end

-- One attack per surface per gap: while a surface waits, its zones keep
-- their attention (held at the trigger) and the best heard goes next.
local function gap_ticks()
    return 60 * settings.global["diggy-noise-attack-gap"].value
end

local function surface_of(key)
    return tonumber(key:match("^(%d+):"))
end

local function close_sweep()
    local s = st()
    s.next_at = s.next_at or {}
    local tuned = storage.noise_tuning == "tuned"
    -- Attention grows per second of noise, however long a sweep took
    local dt = math.max(1, game.tick - (s.last_close or game.tick - 30)) / 30
    s.last_close = game.tick
    s.level = s.acc
    s.acc = {}
    -- Per surface, the ready zone the cave heard best (ties: the smaller key)
    local best = {}
    for key, level in pairs(s.level) do
        local over = level - QUIET
        local push = math.max(0, over) * GAIN
        if tuned then push = math.sqrt(math.max(0, over)) * TUNED_GAIN end
        local a = (s.attention[key] or 0) * (0.97 ^ dt) + push * dt * (storage.noise_gain_boost or 1)
        if a >= TRIGGER and (s.cool[key] or 0) <= game.tick then
            local si = surface_of(key)
            local b = best[si]
            if (s.next_at[si] or 0) > game.tick then
                a = TRIGGER -- waiting for the surface's gap
            elseif not b or a > b.a or (a == b.a and key < b.key) then
                best[si] = { key = key, a = a, level = level }
            end
        end
        s.attention[key] = a
    end
    for si, b in pairs(best) do
        local key, level = b.key, b.level
        local l = s.loudest[key]
        local surface = l and game.surfaces[l.si]
        local who
        if surface and surface.valid then
            local intensity = level > QUIET * 3 and 3 or level > QUIET * 2 and 2 or 1
            if tuned then intensity = tuned_intensity(surface, level) end
            who = noise.attack(surface, { x = l.x, y = l.y }, intensity)
            log("DIGGY_V2 noise attack " .. key .. " level=" .. math.floor(level) .. " by " .. tostring(who))
            if who then
                rendering.draw_text { text = { "diggy.noise-heard" }, surface = surface, target = { l.x, l.y - 2 },
                    color = { 1, 0.35, 0.25 }, scale = 1.5, alignment = "center", time_to_live = 180 }
                s.next_at[si] = game.tick + gap_ticks()
                s.attacks, s.last_attack = (s.attacks or 0) + 1, key
                s.attacks_by = s.attacks_by or {}
                s.attacks_by[si] = (s.attacks_by[si] or 0) + 1
            end
        end
        s.attention[key] = 0
        s.cool[key] = game.tick + (tuned and surface and surface.valid and tuned_cooldown(surface) or COOLDOWN)
    end
    for key in pairs(s.attention) do
        if not s.level[key] then
            s.attention[key] = s.attention[key] * 0.9
            if s.attention[key] < 1 then s.attention[key] = nil end
        end
    end
    s.loudest = {}
end

local function on_step(event)
    local s = st()
    local list = s.list
    local n = #list
    if n == 0 then close_sweep() return end
    local visited = 0
    local damp = {} -- per force, for this step (research changes it rarely)
    local online = {} -- per force: anyone of it connected? (MTS: idle teams make no noise)
    local spin = math.floor(event.tick / 30)
    local viewers -- players who see ripples: looked up once per step, when needed
    while visited < MAX_PER_STEP and n > 0 do
        if s.cursor > n then
            s.cursor = 1
            close_sweep()
            break
        end
        local m = list[s.cursor]
        if type(m) ~= "table" and m.valid then -- a save from before entries
            m = entry(m)
            list[s.cursor] = m
        end
        local e = type(m) == "table" and m.e or m
        if not e.valid then
            list[s.cursor] = list[n]
            list[n] = nil
            n = n - 1
        else
            local force = m.force
            if not force.valid then -- forces merged (MTS teams)
                force = e.force
                m.force = force
            end
            local on = online[force.index]
            if on == nil then
                on = #force.connected_players > 0
                online[force.index] = on
            end
            if on and e.status == defines.entity_status.working then
                local d = damp[force.index]
                if not d then
                    d = dampening(force)
                    damp[force.index] = d
                end
                local loud = m.base * d
                if m.moduled then
                    loud = loud * math.max(0.2, 1 + e.consumption_bonus) * (1 + math.max(0, e.speed_bonus) * 0.5)
                end
                add(m.key, loud, m.x, m.y, m.si)
                if (m.unit + spin) % 4 == 0 and not storage.noise_ripples_off and eyes.near(m.si, m.x, m.y, SEEN) then
                    if viewers == nil then viewers = ripple_viewers() or false end
                    if viewers then ripple(e, loud, viewers) end
                end
            end
            s.cursor = s.cursor + 1
        end
        visited = visited + 1
    end
end

-- A dig is loud too (hand mining, or a drill eating the frontier).
function noise.on_dig(surface, position)
    add(chunk_key(surface.index, position.x, position.y), DIG_NOISE)
end

-- The meter: the noise around a player, and how close the cave is to coming.
local function bar(v, max, n)
    local k = math.max(0, math.min(n, math.floor(v / max * n + 0.5)))
    return string.rep("█", k) .. string.rep("░", n - k)
end

-- A row is a static, localised title and a plain-text value: only the value
-- changes each second, which keeps the update cheap.
local function meter_row(frame, name, caption)
    local flow = frame.add { type = "flow", name = name, direction = "horizontal" }
    flow.add { type = "label", name = "title", caption = caption }
    flow.add { type = "label", name = "reading" }
end

local function on_meter()
    local s = st()
    for _, p in pairs(game.connected_players) do
        local frame = p.gui.top["diggy-noise"]
        if p.surface and planets.is_diggy(p.surface) and storage.noise_meter ~= false then
            local key = chunk_key(p.surface.index, p.position.x, p.position.y)
            local level = s.level[key] or 0
            local att = s.attention[key] or 0
            if not frame then
                frame = p.gui.top.add { type = "frame", name = "diggy-noise", direction = "vertical", caption = { "diggy.noise-title" } }
                meter_row(frame, "level", { "diggy.noise-here" })
                meter_row(frame, "att", { "diggy.noise-heard-meter" })
            end
            frame.level.reading.caption = bar(level, QUIET * 3, 12) .. " " .. math.floor(level)
            frame.att.reading.caption = bar(att, TRIGGER, 12) .. " " .. math.floor(att) .. "%"
            local color = att > 60 and { 1, 0.4, 0.3 } or { 0.9, 0.85, 0.7 }
            frame.att.title.style.font_color = color
            frame.att.reading.style.font_color = color
        elseif frame then
            frame.destroy()
        end
    end
end

local function rescan()
    local s = st()
    s.list = {}
    local types = {}
    for t in pairs(noise.BASE) do types[#types + 1] = t end
    for _, surface in pairs(game.surfaces) do
        if planets.is_diggy(surface) then
            for _, e in pairs(surface.find_entities_filtered { type = types }) do track(e) end
        end
    end
end

function noise.register(bus)
    local filters = {}
    for t in pairs(noise.BASE) do filters[#filters + 1] = { filter = "type", type = t } end
    local function on_built(ev) track(ev.entity) end
    bus.on(defines.events.on_built_entity, on_built, filters)
    bus.on(defines.events.on_robot_built_entity, on_built, filters)
    bus.on(defines.events.script_raised_built, on_built, filters)
    bus.on(defines.events.script_raised_revive, on_built, filters)
    bus.init(function()
        if not storage.noise then rescan() end
    end)
    bus.nth(STEP, on_step)
    bus.nth(60, on_meter)
    bus.remote("noise_rescan", rescan)
    bus.remote("noise_meter", function(on) storage.noise_meter = on end)
    bus.remote("noise_tuning", function(mode) storage.noise_tuning = mode end) -- nil or "tuned" (N6)
    -- Noise heard in a zone this sweep, as if a machine there were that loud
    bus.remote("noise_add", function(surface_index, x, y, amount)
        add(chunk_key(surface_index, x, y), amount, x, y, surface_index)
    end)
    bus.remote("noise_attack", function(surface_index, x, y, intensity)
        return noise.attack(game.surfaces[surface_index], { x = x, y = y }, intensity or 1)
    end)
    bus.remote("noise_state", function(surface_index, x, y)
        local s = st()
        local key = chunk_key(surface_index, x, y)
        return { level = s.level[key] or 0, attention = s.attention[key] or 0, machines = #s.list,
            key = key, attacks = s.attacks or 0, last = s.last_attack,
            attacks_here = s.attacks_by and s.attacks_by[surface_index] or 0,
            wait = math.max(0, (s.next_at and s.next_at[surface_index] or 0) - game.tick) }
    end)
end

return noise
