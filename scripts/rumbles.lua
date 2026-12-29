-- Rumbles: what a dig wakes (a nest, a worm, a demolisher) gives WARN_TICKS
-- of warning before it comes up: a pulsing ring on the spot, a countdown,
-- RUMBLING! and the sound of moving rock. Before this a worm could appear
-- right under the player who dug, who died before they could react.
--
--   rumbles.on_due(kind, fn)       fn(surface, position, args) when one is due
--   rumbles.start(surface, position, kind, args)
--   rumbles.tick(now)              from control.lua's per-tick handler
--
-- Entries live in storage.rumbles; args must be plain data (saved).
local pop_text = require("scripts.pop_text")

local rumbles = {}

local WARN_TICKS = 5 * 60
local RING_RADIUS = 3
local SOUND_EVERY = 60
local RED = { r = 1, g = 0.15, b = 0.05 }

local handlers = {}
function rumbles.on_due(kind, fn) handlers[kind] = fn end

local function list()
    storage.rumbles = storage.rumbles or {}
    return storage.rumbles
end

local function play(surface, position)
    if not helpers.is_valid_sound_path("diggy-rumble") then return end
    surface.play_sound { path = "diggy-rumble", position = position }
end

function rumbles.start(surface, position, kind, args)
    local ring = rendering.draw_circle {
        surface = surface, target = position, radius = RING_RADIUS, color = RED, width = 4, filled = false,
    }
    local timer = rendering.draw_text {
        surface = surface, target = position, text = tostring(WARN_TICKS / 60), color = RED,
        scale = 2, alignment = "center", vertical_alignment = "middle",
    }
    pop_text.spawn(surface, position, { "diggy.rumbling-pop" }, RED)
    play(surface, position)
    local entries = list()
    entries[#entries + 1] = {
        surface_index = surface.index, x = position.x, y = position.y, kind = kind, args = args,
        at_tick = game.tick + WARN_TICKS, ring_id = ring.id, timer_id = timer.id,
    }
end

local function clear(entry)
    for _, id in pairs({ entry.ring_id, entry.timer_id }) do
        local obj = rendering.get_object_by_id(id)
        if obj then obj.destroy() end
    end
end

local function fire(entry)
    clear(entry)
    local surface = game.surfaces[entry.surface_index]
    local fn = handlers[entry.kind]
    if surface and surface.valid and fn then fn(surface, { x = entry.x, y = entry.y }, entry.args) end
end

-- The ring pulses and the countdown runs down; the sound repeats each second.
local function animate(entry, now)
    local left = entry.at_tick - now
    local timer = rendering.get_object_by_id(entry.timer_id)
    if timer then timer.text = tostring(math.ceil(left / 60)) end
    local ring = rendering.get_object_by_id(entry.ring_id)
    if ring then ring.radius = RING_RADIUS + 0.6 * math.sin(now * 0.25) end
    if left % SOUND_EVERY == 0 then
        local surface = game.surfaces[entry.surface_index]
        if surface and surface.valid then play(surface, { x = entry.x, y = entry.y }) end
    end
end

function rumbles.tick(now)
    local entries = storage.rumbles
    if not entries or #entries == 0 then return end
    for i = #entries, 1, -1 do
        local entry = entries[i]
        if now >= entry.at_tick then
            table.remove(entries, i)
            fire(entry)
        else
            animate(entry, now)
        end
    end
end

return rumbles
