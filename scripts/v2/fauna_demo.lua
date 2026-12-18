-- The cave filming scenes for Alien Wildlife Enemies (AWE). The
-- creatures and their scenes live in AWE now; Diggy keeps only the cave
-- part: find a spot in the right region, carve the pocket, set collapses,
-- hand the pocket to AWE's scene ("awe-dev" demo), then put ceiling
-- supports on the open floor (so ALT mode shows no collapse markers).
-- Remotes on diggy-v2, as before the split:
--   demo_wyrm, demo_cinder, demo_gleba, demo_fulgora, demo_aquilo
--       (player_index, variant) -> AWE's scene info
--   summon_wyrm(surface_index, x, y, intensity) -> started
--   wyrm_check, wyrm_state, cinder_check, gleba_check, aquilo_check,
--   fulgora_stats, fulgora_spawn: forwarded to "awe-dev" unchanged
-- Without AWE every one of them returns a short message.
local planets = require("scripts.planets")
local world = require("scripts.world")
local mirror = require("scripts.lib.mirror")
local devtools = require("scripts.v2.devtools")
local Simplex = require("scripts.lib.simplex")

local fauna_demo = {}

local NEED = "install Alien Wildlife Enemies for the cave creatures"

-- Where each family's scene goes, how its pocket is carved, and which
-- variants keep collapses on.
local SCENES = {
    wyrm = { region = "vulcanus", angles = { 1, 0.92, 1.08, 0.85, 1.15 }, d = { 100, 260, 4 }, room = { 24, 16 }, dry = 24,
        pocket = { w = 20, h = 14, rx = 17, ry = 11, wob = 0.18, salt = 4401, pillar = true }, collapse = { collapse = true },
        supports = { name = "stone-wall", xs = { -15, 15, 3 }, ys = { -9, -6, -3, 0, 3, 6, 9 } } },
    cinder = { region = "vulcanus", angles = { 1.04, 0.95, 1.12, 0.88 }, d = { 120, 280, 4 }, room = { 24, 16 }, dry = 24,
        pocket = { w = 21, h = 14, rx = 18, ry = 11.5, wob = 0.16, salt = 5501 }, collapse = {},
        supports = { name = "stone-wall", xs = { -15, 15, 4 }, ys = { -9, -5, -1, 3, 7 } } },
    gleba = { region = "gleba", angles = { 0.5, 0.42, 0.58, 0.35, 0.65 }, d = { 100, 260, 4 }, room = { 26, 18 },
        pocket = { w = 22, h = 15, rx = 18, ry = 12, wob = 0.16, salt = 4402 }, collapse = { collapse = true, walls = true },
        supports = { name = "diggy-wall-tungsten", xs = { -18, 18, 4 }, ys = { -10, -5, 5, 10 } } },
    aquilo = { region = "aquilo", angles = { -0.5, -0.42, -0.58, -0.35, -0.65 }, d = { 110, 280, 4 }, room = { 26, 18 },
        pocket = { w = 24, h = 16, rx = 20, ry = 13, wob = 0.14, salt = 4411 }, collapse = { wave = true, harrier = true },
        supports = { name = "diggy-wall-tungsten", xs = { -20, 20, 4 }, ys = { -10, -5, 0, 5, 10 } } },
    fulgora = { region = "fulgora", angles = { 0, 0.05, -0.05, 0.1, -0.1 }, d = { 110, 220, 2 }, room = { 14, 12 },
        blob = 13 },
}

local function has_awe()
    return remote.interfaces["awe-dev"] ~= nil
end

local function spot(surface, s)
    local seed = surface.map_gen_settings.seed % 65536
    for _, f in pairs(s.angles) do
        local a = f * math.pi
        local shift = planets.core_shift() -- the distances were tuned on a 0.4.0 map
        for d = s.d[1] + shift, s.d[2] + shift, s.d[3] do
            local x, y = math.floor(math.cos(a) * d), math.floor(math.sin(a) * d)
            local ok = true
            for _, o in pairs({ { 0, 0 }, { s.room[1], 0 }, { -s.room[1], 0 }, { 0, s.room[2] }, { 0, -s.room[2] } }) do
                if planets.region_at(x + o[1], y + o[2], seed) ~= s.region then ok = false break end
            end
            if ok and not (s.dry and world.find_pool(surface, x, y, s.dry)) then return { x = x, y = y } end
        end
    end
end

-- An organic oval pocket (with a 2x2 rock pillar on the crossing line for the wyrm).
local function carve_pocket(surface, c, p, force)
    local seed = surface.map_gen_settings.seed % 65536
    local tiles = {}
    for dx = -p.w, p.w do
        for dy = -p.h, p.h do
            local x, y = c.x + dx, c.y + dy
            local wob = 1 + p.wob * Simplex.d2(x / 7, y / 7, seed + p.salt)
            local pillar = p.pillar and (dx == -7 or dx == -6) and (dy == -1 or dy == 0)
            if not pillar and (dx / p.rx) ^ 2 + (dy / p.ry) ^ 2 <= wob * wob then tiles[#tiles + 1] = { x, y } end
        end
    end
    for _, t in pairs(tiles) do world.carve_tile(surface, t[1], t[2], force, true) end
    world.advance_frontier(surface, tiles)
end

local function supports(surface, c, s, force)
    local name = prototypes.entity[s.name] and s.name or "stone-wall"
    for dx = s.xs[1], s.xs[2], s.xs[3] do
        for _, dy in pairs(s.ys) do
            local p = { c.x + dx + 0.5, c.y + dy + 0.5 }
            local v = mirror.tile_value(surface, math.floor(p[1]), math.floor(p[2]))
            if v and v >= 2 and v < 8 and surface.can_place_entity { name = name, position = p, force = force } then
                surface.create_entity { name = name, position = p, force = force, raise_built = true }
            end
        end
    end
end

function fauna_demo.run(family, player, variant)
    if not has_awe() then return NEED end
    local s = SCENES[family]
    local surface = game.surfaces["nauvis"]
    local c = spot(surface, s)
    if not c then return "no " .. s.region .. " spot" end
    if s.collapse and settings.global["diggy-collapse-enabled"] then
        settings.global["diggy-collapse-enabled"] = { value = s.collapse[variant or ""] == true }
    end
    if s.blob then devtools.open_blob(surface, c.x, c.y, s.blob) else carve_pocket(surface, c, s.pocket, player.force) end
    local info = remote.call("awe-dev", "demo", family, player.index, variant, surface.index, c.x, c.y)
    if s.supports then supports(surface, c, s.supports, player.force) end
    return info
end

local FORWARD = { "wyrm_check", "wyrm_state", "cinder_check", "gleba_check", "aquilo_check", "fulgora_stats", "fulgora_spawn" }

function fauna_demo.register(bus)
    for family in pairs(SCENES) do
        bus.remote("demo_" .. family, function(pi, variant) return fauna_demo.run(family, game.get_player(pi), variant) end)
    end
    bus.remote("summon_wyrm", function(si, x, y, intensity)
        if not remote.interfaces["awe"] then return NEED end
        return remote.call("awe", "boss", "vulcanus", si, x, y, intensity or 1)
    end)
    for _, name in pairs(FORWARD) do
        bus.remote(name, function(...)
            if not has_awe() then return NEED end
            return remote.call("awe-dev", name, ...)
        end)
    end
end

return fauna_demo
