-- Prototype files of the feature modules, one line each.
local FILES = {
    "awe_host_rules",
    "chute",
    "chute_ports",
    "skylights",
    "lava2",
    "noise",
    "walls",
    "flooring",
    "oasis",
    "ambience",
}
for _, f in pairs(FILES) do require("prototypes.v2." .. f) end
