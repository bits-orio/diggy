-- Diggy's rules for Alien Wildlife Enemies (AWE, an optional
-- dependency), published as data. AWE reads every mod-data prototype of
-- data_type "awe-host-rules" (its scripts/host/rules.lua lists the fields);
-- without AWE this prototype is inert.
--   protected_types / protected_names  never damaged or targeted: walls,
--       gates and the ceiling supports, so creatures can't bring a ceiling
--       down (trigger target masks and resistances, all prototype-side)
--   unharmed_prefixes  Diggy's rock and rubble take no wildlife damage:
--       creatures never dig for the player
--   blocking_names/_prefixes  rock, rubble and cave trees close a tile: AWE's
--       is_open (open cave floor) and its crossings out of the rock faces
--   preferred_types    what creatures go for first
--   director = false   Diggy's noise director decides raids (scripts/v2/noise.lua)
--   storm_wraiths      lightning through Fulgora skylights births Arc Wraiths
-- The runtime half is the "awe-host" remote interface (scripts/v2/awe_host.lua).
data:extend({ {
    type = "mod-data",
    name = "diggy-awe-host-rules",
    data_type = "awe-host-rules",
    data = {
        protected_types = { "wall", "gate" },
        protected_names = {
            "nuclear-reactor", "diggy-ice-pillar", "diggy-tungsten-strut",
            "diggy-wall-tungsten", "diggy-wall-holmium", "diggy-wall-carbon", "diggy-wall-cryo",
            "diggy-wall-promethium", "diggy-oasis-monolith", "diggy-oasis-column", "diggy-rocket-chute-anchor",
        },
        unharmed_prefixes = { "diggy-" },
        -- the cover entities of scripts/planets.lua wall_names() (not "diggy-rock"
        -- as a prefix: it would match the rocket chute's parts)
        blocking_names = { "diggy-rock", "diggy-rubble", "diggy-tree" },
        blocking_prefixes = { "diggy-rock-" },
        preferred_types = { "mining-drill", "assembling-machine", "furnace", "electric-pole", "transport-belt",
            "inserter", "lab", "ammo-turret", "electric-turret", "fluid-turret" },
        director = false,
        storm_wraiths = true,
    },
} })
