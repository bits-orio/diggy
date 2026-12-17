-- Adds the oasis filming scenes (oasis_demo.lua) to Diggy's oasis module.
local oasis = require("__diggy__.scripts.v2.oasis")

local M = {}

function M.register(bus)
    require("__diggy-dev__.scripts.oasis_demo")(oasis)
    oasis.demo_register(bus) -- dormant (no tick handler) until a demo runs
end

return M
