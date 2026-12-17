-- Wires the chute filming scenes (chute_demo.lua) into Diggy's chute module:
-- the remote and the 2-tick stepper.
local demo = require("__diggy-dev__.scripts.chute_demo")

local M = {}

function M.register(bus)
    bus.nth(2, function(event) demo.step(event.tick) end)
    bus.remote("demo_chute", function(player_index, variant)
        return demo.start(player_index, variant or "build")
    end)
end

return M
