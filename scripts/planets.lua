-- Per-planet Diggy themes. A surface is a Diggy world when its
-- base planet has a theme; the theme supplies the frontier-wall entity, the
-- floor tiles, the pool liquid, the starter ores and the vein table.
local hash = require("scripts.lib.hash")

local planets = {}

local S_FLOOR = 50 -- same stream as world.lua's floor pick

planets.THEMES = {
    nauvis = {
        wall = "diggy-rock", trees = true, pool = "water", fish = true,
        floor = { "dirt-1", "dirt-2", "dirt-3", "dirt-4", "dirt-5", "dirt-6", "dirt-7" },
        starter = { "iron-ore", "copper-ore", "coal", "stone" },
    },
    vulcanus = {
        wall = "diggy-rock-vulcanus", pool = "lava",
        floor = { "volcanic-ash-flats", "volcanic-ash-light", "volcanic-cracks", "volcanic-smooth-stone", "volcanic-folds-flat", "volcanic-ash-dark" },
        starter = { "tungsten-ore", "calcite", "coal" },
        ores = {
            { name = "tungsten-ore", control = "tungsten_ore", seed = 2100, width = 0.05, min_depth = 24, base = 400, per_dist = 3 },
            { name = "calcite", control = "calcite", seed = 2200, width = 0.05, min_depth = 20, base = 500, per_dist = 3 },
            { name = "coal", control = "vulcanus_coal", seed = 2300, width = 0.05, min_depth = 20, base = 400, per_dist = 2 },
        },
        -- The map sliders (autoplace controls) for this planet's resources
        controls = { ["tungsten-ore"] = "tungsten_ore", calcite = "calcite", coal = "vulcanus_coal" },
        well = "sulfuric-acid-geyser", well_control = "sulfuric_acid_geyser",
        -- Research triggers must stay reachable: mined finds on opened floor.
        finds = { { name = "big-volcanic-rock", chance = 0.01 }, { name = "huge-volcanic-rock", chance = 0.004 } },
        -- No small fauna on Vulcanus: a nest roll wakes a demolisher.
        threats = { { nest1 = "small-demolisher", nest2 = "small-demolisher" }, { nest1 = "small-demolisher", nest2 = "medium-demolisher" } },
    },
    fulgora = {
        wall = "diggy-rock-fulgora", pool = "oil-ocean-shallow",
        floor = { "fulgoran-dust", "fulgoran-sand", "fulgoran-rock", "fulgoran-dunes" },
        starter = { "scrap" },
        ores = { { name = "scrap", control = "scrap", seed = 2400, width = 0.07, min_depth = 20, base = 500, per_dist = 3 } },
        controls = { scrap = "scrap" },
        -- Light: half-size packs and no nests. With Alien Wildlife Enemies
        -- the pack is its scrap skitters (awe = the region it asks for),
        -- otherwise small biters, medium from 25% evolution.
        threats = {
            { awe = "fulgora", biter = "small-biter", spitter = "small-spitter", no_nest = true, scale = 0.5 },
            { awe = "fulgora", biter = "medium-biter", spitter = "medium-spitter", no_nest = true, scale = 0.5 },
        },
        finds = { { name = "fulgoran-ruin-vault", chance = 0.003, embed = true }, { name = "fulgoran-ruin-small", chance = 0.01 } },
    },
    gleba = {
        wall = "diggy-rock-gleba", pool = "wetland-green-slime", seams = true,
        finds = {
            { name = "iron-stromatolite", chance = 0.008, embed = true }, { name = "copper-stromatolite", chance = 0.008, embed = true },
            { name = "yumako-tree", chance = 0.008 }, { name = "jellystem", chance = 0.008 },
        },
        floor = { "midland-turquoise-bark", "midland-cracked-lichen", "lowland-olive-blubber", "midland-yellow-crust" },
        -- Farmland: patches of natural soil for yumako and jellystem, and
        -- pools of their wetlands, where artificial soil can be laid.
        soil = { { tile = "natural-yumako-soil", seed = 2610 }, { tile = "natural-jellynut-soil", seed = 2620 } },
        pools = { "wetland-yumako", "wetland-green-slime", "wetland-jellynut" },
        starter = { "stone" },
        ores = { { name = "stone", control = "gleba_stone", seed = 2500, width = 0.05, min_depth = 20, base = 400, per_dist = 2 } },
        controls = { stone = "gleba_stone" },
        -- Pentapods hit far harder than biters of the same evolution: packs
        -- of 60%, and the region's edge starts small (Discord, Dec 2026:
        -- big stompers met a team on its first Gleba tiles at evolution 0.93).
        ramp = 150,
        threats = {
            { biter = "small-wriggler-pentapod", spitter = "small-strafer-pentapod", worm = "gleba-spawner-small", nest1 = "gleba-spawner-small", nest2 = "gleba-spawner-small", scale = 0.6 },
            { biter = "medium-wriggler-pentapod", spitter = "medium-strafer-pentapod", worm = "gleba-spawner-small", nest1 = "gleba-spawner-small", nest2 = "gleba-spawner", scale = 0.6 },
            { biter = "big-wriggler-pentapod", spitter = "big-strafer-pentapod", worm = "gleba-spawner", nest1 = "gleba-spawner", nest2 = "gleba-spawner", scale = 0.6 },
            { biter = "big-wriggler-pentapod", spitter = "big-stomper-pentapod", worm = "gleba-spawner", nest1 = "gleba-spawner", nest2 = "gleba-spawner", scale = 0.6 },
        },
    },
    aquilo = {
        wall = "diggy-rock-aquilo", pool = "ammoniacal-ocean",
        -- Snow only: ice-smooth/ice-rough are frozen sea, nothing can be built
        -- on them (pillars would fail and spawn would cave in).
        floor = { "snow-flat", "snow-patchy", "snow-crests", "snow-lumpy" },
        starter = { "stone" },
        ores = {},
        well = "lithium-brine", well_control = "lithium_brine",
        finds = { { name = "lithium-iceberg-big", chance = 0.008 } },
        -- Q3: no wandering fauna; nest rolls find a brood frozen in the ice.
        threats = { { nest1 = "biter-spawner", nest2 = "spitter-spawner", frozen = true } },
    },
}

-- Every cover-entity name any theme can place (for COVER / mirror / support lists).
function planets.wall_names()
    local names = { "diggy-rock", "diggy-tree", "diggy-rubble" }
    for p, t in pairs(planets.THEMES) do
        if t.wall ~= "diggy-rock" and prototypes.entity[t.wall] then names[#names + 1] = t.wall end
    end
    return names
end

-- The base planet a surface stands for: its planet, or its name with MTS
-- team decorations (team-N-<planet>, mts-<planet>-N) stripped.
function planets.base(surface)
    if surface.planet then
        local n = surface.planet.name
        return n:match("^mts%-(.+)%-%d+$") or n
    end
    local n = surface.name
    return n:match("^team%-%d+%-(.+)$") or n:match("^mts%-(.+)%-%d+$") or n
end

-- Planet regions: on a new Nauvis map the ground beyond a Nauvis core takes
-- the theme of a planet, in four organic quadrants: east Fulgora, south
-- Gleba, west Vulcanus, north Aquilo. The borders wander: the position is
-- domain-warped and the angle bent by two octaves of noise, and a per-tile
-- jitter frays the seam a few tiles wide so floors and rocks interleave where
-- two regions meet.
--
-- The core is a noisy circle: radius mean + wobble * noise (+-1 jitter). A
-- save keeps the layout it started with (storage.region_layout): maps made
-- with Diggy 0.4.0 have the small core (57 to 87 tiles), newer maps the big
-- one (about 409 to 511 tiles), so no save ever gets a ring of new ground
-- that contradicts the chunks it already has.
local Simplex = require("scripts.lib.simplex")
local S_JITTER = 151
local HALF_PI = math.pi / 2
local QUADS = { "fulgora", "gleba", "vulcanus", "aquilo" } -- from east, clockwise on screen
local LAYOUTS = {
    { mean = 72, wobble = 14, scale = 70 },   -- 1: Diggy 0.4.0 maps
    { mean = 460, wobble = 50, scale = 250 }, -- 2: newer maps
}
planets.LAYOUT = #LAYOUTS -- what a new map gets

local function layout()
    return LAYOUTS[storage.region_layout or planets.LAYOUT]
end

-- The nearest and furthest the core edge can be from spawn on this save.
function planets.core_min() local l = layout(); return l.mean - l.wobble - 1 end
function planets.core_max() local l = layout(); return l.mean + l.wobble + 1 end
-- How much further out the planet ground starts than on a 0.4.0 map (whose
-- core edge reaches at most 87 tiles). Demo scenes and test worlds were tuned
-- on 0.4.0 maps and add this to their distances.
function planets.core_shift() return planets.core_max() - 87 end

function planets.region_at(x, y, seed)
    local s = (seed or 0) % 65536
    local wx = x + 30 * Simplex.d2(x / 95, y / 95, s + 11)
    local wy = y + 30 * Simplex.d2(x / 95, y / 95, s + 12)
    local jitter = hash.roll(s, x, y, S_JITTER) - 0.5
    local l = layout()
    local core = l.mean + l.wobble * Simplex.d2(x / l.scale, y / l.scale, s + 13) + 2 * jitter
    if x * x + y * y < core * core then return nil end
    local a = math.atan2(wy, wx) + 0.5 * Simplex.d2(x / 130, y / 130, s + 14)
        + 0.16 * Simplex.d2(x / 37, y / 37, s + 15) + 0.05 * jitter
    local q = math.floor((a + math.pi / 4) / HALF_PI) % 4
    return QUADS[q + 1]
end

-- Map seeds never change, and map_gen_settings builds a table per read.
local seeds = {}
local function seed_of(surface)
    local s = seeds[surface.index]
    if not s then
        s = surface.map_gen_settings.seed
        seeds[surface.index] = s
    end
    return s
end

-- Existing saves keep the world they have: planet regions on Nauvis are a
-- property of the save (storage.regions, set by planets.start_save), and a
-- planet surface that existed when Diggy was added to or updated in a save
-- (0.3.1 and earlier made only Nauvis a cave): it stays the planet it is.
function planets.vanilla_surface(surface)
    local v = storage.vanilla_surfaces
    return v ~= nil and v[surface.index] == true
end

local NAUVIS_LIKE = { nauvis = true }
local PLANET_CAVES = settings.startup["diggy-planet-caves"].value

function planets.theme(surface, x, y)
    local base = planets.base(surface)
    local t = planets.THEMES[base]
    if not t then return nil end
    if not NAUVIS_LIKE[base] and (not PLANET_CAVES or planets.vanilla_surface(surface)) then return nil end
    if not prototypes.entity[t.wall] then return nil end
    if base == "nauvis" and x and storage.regions then
        local r = planets.region_at(x, y, seed_of(surface))
        local rt = r and planets.THEMES[r]
        if rt and prototypes.entity[rt.wall] then return rt end
    end
    return t
end

-- The planet's threat tier for an evolution level; nil = the default
-- Nauvis ladder, false = no dig spawns on this planet.
function planets.threat_tier(surface, evolution, x, y)
    local t = planets.theme(surface, x, y)
    if not t or not t.threats then return nil end
    if #t.threats == 0 then return false end
    local i = evolution >= 0.85 and 4 or evolution >= 0.55 and 3 or evolution >= 0.25 and 2 or 1
    -- A ramp, in a region of Nauvis: its first tiles field the weakest tier
    -- however far evolution has gone, one step stronger every `ramp` tiles
    -- further out. The planet itself has no edge to ramp from.
    if t.ramp and x and planets.base(surface) == "nauvis" then
        local into = math.sqrt(x * x + y * y) - planets.core_max()
        i = math.min(i, 1 + math.floor(math.max(into, 0) / t.ramp))
    end
    return t.threats[math.min(i, #t.threats)]
end

-- Called once per save: a new map gets regions and planet caves; a save that
-- already has a world (Diggy 0.3.1 and older, or Diggy added mid-game) keeps
-- exactly that world. Nauvis stays as generated and every planet surface that
-- already has chunks stays vanilla. Returns the names of the planet surfaces
-- it left alone.
function planets.start_save(existing)
    storage.regions = not existing
    storage.region_layout = planets.LAYOUT
    storage.vanilla_surfaces = {}
    local kept = {}
    if not existing then return kept end
    for _, surface in pairs(game.surfaces) do
        if not NAUVIS_LIKE[planets.base(surface)] and planets.THEMES[planets.base(surface)] then
            for _ in surface.get_chunks() do
                storage.vanilla_surfaces[surface.index] = true
                kept[#kept + 1] = surface.name
                break
            end
        end
    end
    return kept
end

function planets.is_diggy(surface)
    return planets.theme(surface) ~= nil
end

-- Only the real planet surface is ever built from scratch (MTS team
-- surfaces of Nauvis are clones).
function planets.buildable(surface)
    local t = planets.theme(surface)
    if t == nil then return false end
    local base = planets.base(surface)
    if surface.name == base then return true end
    -- M1: MTS planet variants (mts-vulcanus-N) are built from scratch; their
    -- seeds are normalised to the base planet's, so every team's cave is
    -- identical. Nauvis team surfaces stay clones (compat/clone_mirror).
    return base ~= "nauvis" and surface.planet ~= nil
end

-- Soil comes in patches a few tiles to a dozen wide, about one floor tile
-- in ten for each kind.
local SOIL_SCALE, SOIL_THRESHOLD = 16, 0.45

local function soil_at(theme, seed, x, y)
    local s = seed % 65536
    for _, soil in pairs(theme.soil or {}) do
        if prototypes.tile[soil.tile] and Simplex.d2(x / SOIL_SCALE, y / SOIL_SCALE, s + soil.seed) > SOIL_THRESHOLD then
            return soil.tile
        end
    end
end

function planets.floor(surface, seed, x, y)
    local theme = planets.theme(surface, x, y) or planets.THEMES.nauvis
    local soil = theme.soil and soil_at(theme, seed, x, y)
    if soil then return soil end
    local f = theme.floor
    return f[hash.range(seed, x, y, S_FLOOR, 1, #f)]
end

-- A pool's liquid. A theme with several picks them by broad noise, so each
-- pool is mostly one kind.
local POOL_SCALE = 40
function planets.pool(surface, x, y)
    local theme = planets.theme(surface, x, y)
    if not theme then return "water" end
    local list = theme.pools
    if not list then return theme.pool end
    local n = Simplex.d2(x / POOL_SCALE, y / POOL_SCALE, seed_of(surface) % 65536 + 2630)
    local pick = list[math.min(#list, math.floor((n + 1) / 2 * #list) + 1)]
    return prototypes.tile[pick] and pick or theme.pool
end

return planets
