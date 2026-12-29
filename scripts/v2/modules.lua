-- Feature modules. Each exports register(bus) and is listed here; control.lua
-- stays free of per-feature lines. The last five are the filming scenes and
-- test helpers (remote interfaces diggy-v2 and diggy-dev): they cost nothing
-- until a scene is started.
local MODULES = {
    "chute",
    "skylights",
    "skylit_solar",
    "lava2",
    "noise",
    "oasis",
    "ambience",
    "awe_host",
    "devtools",
    "demos",
    "walls",
    "fauna_demo",
    "dev_remote",
}
return function(bus)
    for _, name in pairs(MODULES) do
        bus.owner = name
        require("scripts.v2." .. name).register(bus)
    end
    bus.owner = nil
end
