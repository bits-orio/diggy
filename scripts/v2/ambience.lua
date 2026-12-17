-- Each planet region of the cave sounds like its planet.
-- Every few seconds a player in a region hears one of its sounds
-- (prototypes/v2/ambience.lua: Vulcanus rumble and magma, Gleba mud insects
-- and frogs, Fulgora distant thunder and sand wind, Aquilo ice cracks and
-- cold wind). Entering a region plays one at once. Sound only: nothing in the game state depends on it.
local planets = require("scripts.planets")
local hash = require("scripts.lib.hash")
local eyes = require("scripts.lib.eyes")

local M = {}
local S_AMB = 7301
local MIN_GAP, MAX_GAP = 5 * 60, 12 * 60

local function state()
    storage.ambience = storage.ambience or { next = {}, region = {} }
    return storage.ambience
end

-- Map seeds never change; map_gen_settings builds a big table per read.
local seeds = {}
local valid = {}
local function region_of(player, e)
    local surface = player.surface
    if not planets.is_diggy(surface) then return nil end
    local si = e.si
    local seed = seeds[si]
    if not seed then
        seed = surface.map_gen_settings.seed % 65536
        seeds[si] = seed
    end
    local r = planets.region_at(e.x, e.y, seed)
    if not r then return nil end
    local ok = valid[r]
    if ok == nil then
        ok = helpers.is_valid_sound_path("diggy-amb-" .. r)
        valid[r] = ok
    end
    if ok then return r end
end

-- Not positional: the engine fades world sounds as the view zooms out, and
-- ambience should carry at any zoom (a map flyover included).
local function play(player, region)
    player.play_sound { path = "diggy-amb-" .. region, volume_modifier = 0.8 }
end

local function step(event)
    local s = state()
    local tick = event.tick
    for _, e in pairs(eyes.list()) do
        local player = e.player
        if not (player.valid and player.connected) then goto continue end
        local pi = player.index
        local region = region_of(player, e)
        local entered = region and s.region[pi] ~= region
        s.region[pi] = region
        if region and (entered or (s.next[pi] or 0) <= tick) then
            play(player, region)
            s.next[pi] = tick + MIN_GAP + math.floor(hash.roll(pi, tick % 65521, 3, S_AMB) * (MAX_GAP - MIN_GAP))
        end
        ::continue::
    end
end

function M.register(bus)
    if not script.active_mods["space-age"] then return end
    bus.init(function() state() end)
    bus.nth(60, step)
    -- Dev: what the module sees for a player
    bus.remote("ambience_probe", function(pi)
        local p = game.get_player(pi)
        local pos = p.position
        return { region = region_of(p, { si = p.surface_index, x = pos.x, y = pos.y }), raw = planets.region_at(pos.x, pos.y, p.surface.map_gen_settings.seed % 65536),
            diggy = planets.is_diggy(p.surface) }
    end)
end

return M
