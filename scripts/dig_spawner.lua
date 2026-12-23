-- Dig spawns: hostiles enter the world exclusively as a consequence of digging
-- (CONTEXT.md "Dig spawn"). All rolls are seed-keyed by tile (ADR 0005), so
-- MTS teams digging the same tile face identical spawns — except unit tier,
-- which follows the team's own evolution. This module is the seed the threat
-- registry (ADR 0002) grows from.
local hash = require("scripts.lib.hash")
local planets = require("scripts.planets")
-- World is required lazily (world -> collapse -> ... load order).
local world_module
local function require_world() return world_module end
local ice = require("scripts.ice")
local demolishers = require("scripts.demolishers")
local function require_ice_freeze(nest) ice.freeze(nest) end

local dig_spawner = {}
function dig_spawner.set_world(w) world_module = w end

-- No hostiles shallower than this; the carve-out and early base stay calm.
local PEACEFUL_DEPTH = 65
-- Nests stay sparse: at most this many spawners within the cap radius.
local NEST_CAP, NEST_CAP_RADIUS = 2, 40

-- Hash stream ids (keep unique across all dig modules).
local S_SPAWN, S_TYPE, S_COUNT, S_NEST_KIND = 10, 11, 12, 13

local UNIT_LADDER = {
    { evolution = 0.00, biter = "small-biter", spitter = "small-spitter", worm = "small-worm-turret" },
    { evolution = 0.25, biter = "medium-biter", spitter = "medium-spitter", worm = "medium-worm-turret" },
    { evolution = 0.55, biter = "big-biter", spitter = "big-spitter", worm = "big-worm-turret" },
    { evolution = 0.85, biter = "behemoth-biter", spitter = "behemoth-spitter", worm = "behemoth-worm-turret" },
}

-- Public: caverns use the same ladder for nest-room inhabitants.
function dig_spawner.tier_for(evolution)
    local tier = UNIT_LADDER[1]
    for _, candidate in pairs(UNIT_LADDER) do
        if evolution >= candidate.evolution then tier = candidate end
    end
    return tier
end
local tier_for = dig_spawner.tier_for

-- Packs, not singles: rare ambushes (defaults ~1 in 65 digs) that start right
-- past the peaceful radius and grow steadily with depth until the size cap
-- (reached around depth 600) — beyond that, evolution carries the difficulty
-- (stronger tiers plus a modest pack bonus).
local function pack_bounds(depth, evolution)
    local progress = math.max(depth - PEACEFUL_DEPTH, 0)
    local min_pack = math.min(2 + math.floor(progress / 130), 8)
    local max_pack = math.min(3 + math.floor(progress / 55), 12) + math.floor(evolution * 8)
    return min_pack, math.min(max_pack, 20)
end

-- A region whose pack comes from Alien Wildlife Enemies (tier.awe): asked
-- once per load which regions AWE fields a wave in, like the noise director.
local awe_waves
local function awe_wave(region)
    if not remote.interfaces["awe"] then return false end
    awe_waves = awe_waves or {}
    if awe_waves[region] == nil then
        local has = remote.call("awe", "has", region)
        awe_waves[region] = (has and has.wave) and true or false
    end
    return awe_waves[region]
end

local function spawn_units(surface, position, tier, seed, x, y, count_override)
    local depth = math.sqrt(position.x * position.x + position.y * position.y)
    local evolution = game.forces.enemy.get_evolution_factor(surface)
    local min_pack, max_pack = pack_bounds(depth, evolution)
    local multiplier = settings.global["diggy-pack-size-multiplier"].value
    if not tier.biter then return end
    local count = math.max(1,
        math.floor((count_override or hash.range(seed, x, y, S_COUNT, min_pack, max_pack)) * multiplier * (tier.scale or 1) + 0.5))
    if tier.awe and awe_wave(tier.awe) then
        remote.call("awe", "wave", tier.awe, surface.index, position.x, position.y, count)
        return
    end
    for i = 1, count do
        local name = hash.roll(seed, x, y, S_TYPE + i * 100) < 0.7 and tier.biter or tier.spitter
        -- The dying cover entity still occupies its tile during the event, so
        -- a collision-free spot often doesn't exist yet; spawning at the dig
        -- position is fine — the cover is gone by the end of the tick.
        local spot = surface.find_non_colliding_position(name, position, 5, 0.5) or position
        surface.create_entity { name = name, position = spot, force = "enemy" }
    end
end

-- A demolisher needs room: it wakes in a chamber it breaks open around the
-- dig (The Cave's envelope idea), then patrols its home (scripts/demolishers).
-- None wakes while another is near: the roll passes quietly.
local function wake_demolisher(surface, position, name, x, y)
    if not demolishers.can_wake(surface, position) then return end
    local world = require_world()
    local carved = {}
    for dx = -6, 6 do
        for dy = -6, 6 do
            if dx * dx + dy * dy <= 36 and world.carve_tile(surface, x + dx, y + dy, nil, true) then
                carved[#carved + 1] = { x + dx, y + dy }
            end
        end
    end
    world.advance_frontier(surface, carved)
    surface.create_entity { name = "big-explosion", position = position }
    demolishers.wake(surface, position, name)
end

local function spawn_nest(surface, position, tier, seed, x, y)
    if tier.no_nest then return spawn_units(surface, position, tier, seed, x, y) end
    if surface.count_entities_filtered {
            type = "unit-spawner", position = position, radius = NEST_CAP_RADIUS, limit = NEST_CAP,
        } >= NEST_CAP then
        return spawn_units(surface, position, tier, seed, x, y)
    end
    local name = hash.roll(seed, x, y, S_NEST_KIND) < 0.6 and (tier.nest1 or "biter-spawner") or (tier.nest2 or "spitter-spawner")
    local proto = prototypes.entity[name]
    if proto and proto.type == "segmented-unit" then
        return wake_demolisher(surface, position, name, x, y)
    end
    -- A spawner needs open space; in a tight tunnel fall back to a worm, and
    -- failing even that, to units.
    local spot = surface.find_non_colliding_position(name, position, 5, 0.5)
    if not spot and tier.worm then
        name = tier.worm
        spot = surface.find_non_colliding_position(name, position, 3, 0.5)
    end
    if spot then
        local nest = surface.create_entity { name = name, position = spot, force = "enemy" }
        if nest and tier.frozen then require_ice_freeze(nest) end
    else
        spawn_units(surface, position, tier, seed, x, y)
    end
end

function dig_spawner.on_dig(dig)
    local position = dig.position
    if position.x * position.x + position.y * position.y < PEACEFUL_DEPTH * PEACEFUL_DEPTH then
        return
    end

    local surface = dig.surface
    local seed = surface.map_gen_settings.seed
    local x = math.floor(position.x)
    local y = math.floor(position.y)

    local nest_chance = settings.global["diggy-dig-nest-chance"].value
    local unit_chance = settings.global["diggy-dig-biter-chance"].value
    local roll = hash.roll(seed, x, y, S_SPAWN)
    if roll >= nest_chance + unit_chance then
        return
    end

    local tier = tier_for(game.forces.enemy.get_evolution_factor(surface))
    local planet_tier = planets.threat_tier(surface, game.forces.enemy.get_evolution_factor(surface), x, y)
    if planet_tier == false then return end
    if planet_tier then tier = planet_tier end
    if roll < nest_chance then
        spawn_nest(surface, position, tier, seed, x, y)
    else
        spawn_units(surface, position, tier, seed, x, y)
    end
end

-- Death rattle: a killed nest releases its brood in place — a pack at the
-- depth's upper bound plus a bonus, so sieging nests is never free.
function dig_spawner.on_nest_died(entity)
    local surface = entity.surface
    local position = entity.position
    local seed = surface.map_gen_settings.seed
    local depth = math.sqrt(position.x * position.x + position.y * position.y)
    local evolution = game.forces.enemy.get_evolution_factor(surface)
    local _, max_pack = pack_bounds(depth, evolution)
    local tier = tier_for(evolution)
    spawn_units(surface, position, tier, seed,
        math.floor(position.x), math.floor(position.y), max_pack + 3)
end

-- Expansion would let nests appear without digging; keep it host-controlled
-- and off by default.
function dig_spawner.apply_expansion_setting()
    game.map_settings.enemy_expansion.enabled = settings.global["diggy-enemy-expansion"].value
end

return dig_spawner
