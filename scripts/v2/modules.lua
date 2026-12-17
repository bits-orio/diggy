-- Feature modules. Each exports register(bus) and is listed here; control.lua
-- stays free of per-feature lines.
local MODULES = {
    "chute",
    "skylights",
    "lava2",
    "noise",
    "oasis",
    "ambience",
    "awe_host",
}
return function(bus)
    for _, name in pairs(MODULES) do
        bus.owner = name
        require("scripts.v2." .. name).register(bus)
    end
    bus.owner = nil
    -- Dev-only modules (filming scenes, test helpers) come from the dev mod
    -- dev/mods/diggy-dev, which no release contains: with it absent nothing
    -- below runs and none of its files exist.
    if script.active_mods["diggy-dev"] then
        require("__diggy-dev__.scripts.modules")(bus)
    end
end
