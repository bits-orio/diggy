-- On Fulgora (the east region, or Diggy Fulgora) the ceiling
-- has hidden holes. Nobody sees a hole; once the floor under one is dug open,
-- sunlight shows: a brighter, dappled patch of floor and a slanted shaft of
-- light with dust. Storms come and go; during a storm lightning strikes only
-- inside lit skylights (rods and collectors there catch it). Fulgora's own
-- strike rate is zero on a Diggy Fulgora (prototypes/planets.lua).
--
--   skylights.near(surface, position, radius) -> list of lit spots {x, y, r}
--   skylights.storming(surface) -> bool
local planets = require("scripts.planets")
local hash = require("scripts.lib.hash")

local skylights = {}

local CELL = 22
local S_SPOT, S_JX, S_JY, S_R, S_STRIKE = 160, 161, 162, 163, 170
local STORM_LEN = 45 * 60
local HAS_LIGHTNING = prototypes.entity["lightning"] ~= nil

local function seed_of(surface)
    storage.sky_seeds = storage.sky_seeds or {}
    local s = storage.sky_seeds[surface.index]
    if not s then s = surface.map_gen_settings.seed % 65536; storage.sky_seeds[surface.index] = s end
    return s
end

local function is_fulgora(surface, x, y)
    local t = planets.theme(surface, x, y)
    return t ~= nil and t == planets.THEMES.fulgora
end

-- The spot of lattice cell (i, j), or nil. Pure function of the map seed.
local function spot(surface, i, j)
    local seed = seed_of(surface)
    if hash.roll(seed, i, j, S_SPOT) > 0.42 then return nil end
    local x = (i + 0.5) * CELL + (hash.roll(seed, i, j, S_JX) - 0.5) * 12
    local y = (j + 0.5) * CELL + (hash.roll(seed, i, j, S_JY) - 0.5) * 12
    x, y = math.floor(x) + 0.5, math.floor(y) + 0.5
    if not is_fulgora(surface, x, y) then return nil end
    return { x = x, y = y, r = 3 + hash.roll(seed, i, j, S_R) * 2.5, i = i, j = j }
end

local function lit()
    storage.skylights = storage.skylights or {}
    return storage.skylights
end

local function key(si, i, j) return si .. ":" .. i .. "," .. j end

-- Other features react when a skylight lights (skylit solar panels).
local lit_listeners = {}
function skylights.on_lit(fn) lit_listeners[#lit_listeners + 1] = fn end

function skylights.light(surface, s)
    local k = key(surface.index, s.i, s.j)
    if lit()[k] then return end
    local scale = s.r / 2.6
    local ids = {
        rendering.draw_sprite { sprite = "diggy-sunpool", surface = surface, target = { s.x, s.y },
            x_scale = scale, y_scale = scale, render_layer = "decorative" }.id,
        rendering.draw_animation { animation = "diggy-sunshaft", surface = surface,
            target = { s.x - 0.72 * scale, s.y - 5 * scale }, x_scale = scale, y_scale = scale,
            render_layer = "light-effect", animation_offset = (s.i * 7 + s.j * 3) % 16 }.id,
        rendering.draw_light { sprite = "utility/light_medium", surface = surface, target = { s.x, s.y },
            scale = s.r / 1.5, intensity = 0.95, color = { 1, 0.9, 0.7 } }.id,
    }
    lit()[k] = { surface_index = surface.index, x = s.x, y = s.y, r = s.r, ids = ids }
    for _, fn in pairs(lit_listeners) do fn(surface, lit()[k]) end
end

-- A dig opened floor: light any hidden skylight it reached.
function skylights.on_dig(surface, x, y)
    if not is_fulgora(surface, x, y) then return end
    local ci, cj = math.floor(x / CELL), math.floor(y / CELL)
    for i = ci - 1, ci + 1 do
        for j = cj - 1, cj + 1 do
            local s = spot(surface, i, j)
            if s then
                local dx, dy = x - s.x, y - s.y
                if dx * dx + dy * dy <= (s.r + 0.8) ^ 2 then skylights.light(surface, s) end
            end
        end
    end
end

function skylights.near(surface, position, radius)
    local out = {}
    for _, s in pairs(lit()) do
        if s.surface_index == surface.index then
            local dx, dy = position.x - s.x, position.y - s.y
            if dx * dx + dy * dy <= (radius + s.r) ^ 2 then out[#out + 1] = s end
        end
    end
    return out
end

-- Storm weather is per map: ~45 s storms every 2.5 to 4.5 minutes.
local function weather()
    storage.sky_weather = storage.sky_weather or { storm_until = 0, next_storm = 60 * 60 }
    return storage.sky_weather
end

function skylights.storming()
    return game.tick < weather().storm_until
end

function skylights.force_storm(seconds)
    weather().storm_until = game.tick + (seconds or 45) * 60
end

local function on_weather(event)
    local w = weather()
    if event.tick >= w.next_storm and event.tick >= w.storm_until then
        w.storm_until = event.tick + STORM_LEN
        w.next_storm = event.tick + STORM_LEN + math.floor((150 + hash.roll(1, event.tick, 0, 171) * 120) * 60)
    end
end

local function on_strikes(event)
    if not (HAS_LIGHTNING and skylights.storming()) then return end
    for k, s in pairs(lit()) do
        local surface = game.surfaces[s.surface_index]
        if not (surface and surface.valid) then
            lit()[k] = nil
        elseif hash.roll(math.floor(s.x), math.floor(s.y), event.tick, S_STRIKE) < (storage.sky_strike_rate or 0.16) then
            local a = hash.roll(math.floor(s.x), math.floor(s.y), event.tick, S_STRIKE + 1) * 2 * math.pi
            local d = math.sqrt(hash.roll(math.floor(s.x), math.floor(s.y), event.tick, S_STRIKE + 2)) * s.r * 0.8
            local x, y = s.x + math.cos(a) * d, s.y + math.sin(a) * d
            -- Lightning is Fulgora's alone: a skylight on a frayed region
            -- seam never strikes the ground on the other side.
            if is_fulgora(surface, x, y) then
                surface.execute_lightning { name = "lightning", position = { x, y } }
            end
        end
    end
end

function skylights.register(bus)
    bus.nth(60, on_weather)
    bus.nth(20, on_strikes)
    bus.remote("storm", function(seconds) skylights.force_storm(seconds) end)
    bus.remote("skylights_near", function(surface_index, x, y, r)
        return skylights.near(game.surfaces[surface_index], { x = x, y = y }, r)
    end)
    bus.remote("strike_rate", function(p) storage.sky_strike_rate = p end)
    -- Light whatever skylight a dig at (x, y) would reach (tests).
    bus.remote("light_near", function(surface_index, x, y)
        skylights.on_dig(game.surfaces[surface_index], x, y)
    end)
    -- Find the nearest hidden spot to a position (for demos and tests),
    -- optionally not the one at (not_x, not_y).
    bus.remote("skylight_spot_near", function(surface_index, x, y, not_x, not_y)
        local surface = game.surfaces[surface_index]
        local best, bd
        local ci, cj = math.floor(x / CELL), math.floor(y / CELL)
        for i = ci - 6, ci + 6 do
            for j = cj - 6, cj + 6 do
                local s = spot(surface, i, j)
                if s and not (s.x == not_x and s.y == not_y) then
                    local d = (s.x - x) ^ 2 + (s.y - y) ^ 2
                    if not bd or d < bd then best, bd = s, d end
                end
            end
        end
        return best
    end)
end

return skylights
