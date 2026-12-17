-- Filming and test helpers (remote interface diggy-v2).
--   open_blob(si, x, y, r)            carve an organic open cave pocket (+ frontier rock)
--   open_path(si, x1, y1, x2, y2, w)  carve a tunnel
--   region_map(si, cx, cy, half, step, path)   write the region layout as a PPM
--   cinema(player_index, zoom)        film mode: ALT on, GUI hidden, console cleared
local world = require("__diggy__.scripts.world")
local planets = require("__diggy__.scripts.planets")
local Simplex = require("__diggy__.scripts.lib.simplex")

local devtools = {}

local function carve_all(surface, tiles)
    local opened = {}
    for _, t in pairs(tiles) do
        if world.carve_tile(surface, t[1], t[2], game.forces.player, false) then opened[#opened + 1] = t end
    end
    world.advance_frontier(surface, tiles)
    return #opened
end

function devtools.open_blob(surface, x, y, r)
    local tiles = {}
    local seed = surface.map_gen_settings.seed % 65536
    for dx = -math.ceil(r * 1.4), math.ceil(r * 1.4) do
        for dy = -math.ceil(r * 1.4), math.ceil(r * 1.4) do
            local tx, ty = math.floor(x) + dx, math.floor(y) + dy
            local rr = r * (1 + 0.3 * Simplex.d2(tx / 9, ty / 9, seed + 901))
            if dx * dx + dy * dy <= rr * rr then tiles[#tiles + 1] = { tx, ty } end
        end
    end
    return carve_all(surface, tiles)
end

function devtools.open_path(surface, x1, y1, x2, y2, w)
    local tiles, seen = {}, {}
    local len = math.max(1, math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2))
    local hw = (w or 3) / 2
    for i = 0, math.ceil(len) do
        local cx, cy = x1 + (x2 - x1) * i / len, y1 + (y2 - y1) * i / len
        for dx = -math.ceil(hw), math.ceil(hw) do
            for dy = -math.ceil(hw), math.ceil(hw) do
                if dx * dx + dy * dy <= hw * hw + 0.5 then
                    local tx, ty = math.floor(cx + dx), math.floor(cy + dy)
                    local k = tx .. "," .. ty
                    if not seen[k] then seen[k] = true; tiles[#tiles + 1] = { tx, ty } end
                end
            end
        end
    end
    return carve_all(surface, tiles)
end

local COLORS = {
    nauvis = { 112, 92, 64 }, vulcanus = { 168, 52, 24 }, fulgora = { 120, 96, 150 },
    gleba = { 86, 130, 60 }, aquilo = { 150, 190, 220 },
}

function devtools.region_map(surface, cx, cy, half, step, path)
    local seed = surface.map_gen_settings.seed % 65536
    local n = math.floor(2 * half / step)
    local rows = { "P3", n .. " " .. n, "255" }
    for j = 0, n - 1 do
        local row = {}
        for i = 0, n - 1 do
            local x, y = cx - half + i * step, cy - half + j * step
            local r = planets.region_at(x, y, seed) or "nauvis"
            local c = COLORS[r]
            row[#row + 1] = c[1] .. " " .. c[2] .. " " .. c[3]
        end
        rows[#rows + 1] = table.concat(row, " ")
    end
    helpers.write_file(path, table.concat(rows, "\n") .. "\n")
end

function devtools.cinema(player, zoom)
    local s = player.game_view_settings
    s.show_entity_info = true
    s.show_controller_gui = false
    s.show_minimap = false
    s.show_research_info = false
    s.show_side_menu = false
    s.show_quickbar = false
    s.show_shortcut_bar = false
    s.show_alert_gui = false
    s.show_crafting_queue = false
    s.show_tool_bar = false
    s.show_hotkey_suggestions = false
    s.show_entity_tooltip = false
    s.show_pins_gui = false
    s.show_surface_list = false
    s.update_entity_selection = false -- the parked cursor must not highlight anything
    player.clear_console()
    if zoom then player.zoom = zoom end
end

function devtools.register(bus)
    bus.remote("open_blob", function(si, x, y, r) return devtools.open_blob(game.surfaces[si], x, y, r) end)
    bus.remote("open_path", function(si, x1, y1, x2, y2, w) return devtools.open_path(game.surfaces[si], x1, y1, x2, y2, w) end)
    bus.remote("region_map", function(si, cx, cy, half, step, path) devtools.region_map(game.surfaces[si], cx, cy, half, step, path) end)
    bus.remote("cinema", function(pi, zoom) devtools.cinema(game.get_player(pi), zoom) end)
end

return devtools
