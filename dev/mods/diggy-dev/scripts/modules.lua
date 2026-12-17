-- The dev-only feature modules (filming scenes, test helpers), registered
-- on Diggy's bus by scripts/v2/modules.lua when this mod is active.
local MODULES = {
    "devtools",
    "demos",
    "walls",
    "fauna_demo",
    "chute_demo_hook",
    "oasis_demo_hook",
    "remote",
}
return function(bus)
    for _, name in pairs(MODULES) do
        bus.owner = "dev-" .. name
        require("__diggy-dev__.scripts." .. name).register(bus)
    end
    bus.owner = nil
end
