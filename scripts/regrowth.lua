-- On Gleba the rock is alive. Dug floor that is bare (not
-- paved), unlit (no lamp within 6 tiles) and touching rock grows back
-- into rock over time. Paving or lighting a tunnel keeps it open.
local planets = require("scripts.planets")
local mirror = require("scripts.lib.mirror")
local hash = require("scripts.lib.hash")

local regrowth = {}

local S_GROW = 150
local PER_STEP = 1
local MIN_AGE = 240 -- ticks a dug tile stays open before it can regrow
local DIRS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
local PAVED = { ["stone-path"] = true, ["concrete"] = true, ["refined-concrete"] = true, ["hazard-concrete-left"] = true, ["hazard-concrete-right"] = true, ["diggy-oasis-flagstone"] = true }

local function list()
    storage.regrow = storage.regrow or {}
    return storage.regrow
end

function regrowth.on_dig(surface, x, y)
    if planets.base(surface) ~= "gleba" or not planets.is_diggy(surface) then return end
    list()[#list() + 1] = { surface.index, x, y, game.tick }
end

local function touches_rock(surface, x, y)
    for _, d in pairs(DIRS) do
        for _, e in pairs(surface.find_entities_filtered { area = { { x + d[1] + 0.05, y + d[2] + 0.05 }, { x + d[1] + 0.95, y + d[2] + 0.95 } }, type = "simple-entity" }) do
            if e.name:find("^diggy%-") then return true end
        end
    end
    return false
end

function regrowth.on_nth_tick(event)
    local l = list()
    if #l == 0 then return end
    for n = 1, PER_STEP do
        local i = 1 + math.floor(hash.roll(1, event.tick, n, S_GROW) * #l)
        local e = l[i]
        local surface = game.surfaces[e[1]]
        local x, y = e[2], e[3]
        if surface and surface.valid and event.tick - (e[4] or 0) >= MIN_AGE then
            local tile = surface.get_tile(x, y)
            local free = surface.count_entities_filtered { area = { { x + 0.05, y + 0.05 }, { x + 0.95, y + 0.95 } } } == 0
            local lit = surface.count_entities_filtered { name = "small-lamp", position = { x + 0.5, y + 0.5 }, radius = 6 } > 0
            if tile.valid and not PAVED[tile.name] and free and not lit and touches_rock(surface, x, y) then
                local theme = planets.theme(surface)
                surface.create_entity { name = theme.wall, position = { x + 0.5, y + 0.5 }, force = "neutral" }
                mirror.set_rock(surface, { x = x, y = y }, true)
                table.remove(l, i)
            elseif tile.valid and PAVED[tile.name] then
                table.remove(l, i)
            end
        end
        if #l == 0 then break end
    end
end

return regrowth
