# Space Age planets spike (branch spike/space-age-planets)

A feasibility spike, not a release: Diggy's real engine on Space Age
planets, plus three small rules the options catalogue proposes. Uncommitted
on its branch in a separate worktree; nothing here is merged or pushed.

What changed (about 790 lines of mod code):

- `scripts/planets.lua`: a theme per planet (wall entity, floor tiles, pool
  liquid, starter ores, vein table, deep "well" resource) and the surface
  helpers `base`, `theme`, `is_diggy`, `buildable`, `wall_names`.
- `prototypes/planets.lua`: per-planet frontier rock (`diggy-rock-<planet>`,
  diggy-rock wearing that planet's rock sprites), planet map gen with
  entities, decoratives and cliffs off, and the `diggy-chute` entity (its
  sprite is the Blender render in `graphics/chute.png`).
- `scripts/lib/pools.lua`: lava, oil ocean, ammoniacal ocean and Gleba
  wetland count as Diggy "water" (mirror code 1, no ore, no rubble).
- `world.lua`, `ore_veins.lua`, `lib/mirror.lua`, `collapse.lua`,
  `dig_yield.lua`, `control.lua`: read the theme instead of assuming
  Nauvis; `COVER`, `ROCK_NAMES` and `SUPPORT_NAMES` include every planet rock.
- F1: `collapse.evaluate_around` and `trigger` return early off Diggy
  surfaces (vanilla planets have sky).
- F2 + B1: `fill_cell` skips invalid entities and never crushes segmented
  units or pentapods (their tiles get no rubble; the rubble rings them).
- Threats: themes carry a dig-spawn ladder (`planets.threat_tier`); Gleba
  spawns wrigglers, strafers, stompers and egg rafts, Vulcanus only wakes a
  demolisher on a nest roll, Fulgora and Aquilo have no dig spawns yet.
  Gleba spawners count as nests in `control.lua`.
- R1: `scripts/chute.lua` opens a sky disc (radius 7.5, enough for a whole rocket silo) that
  `collapse.protection_check` honours; rocket silos built outside a chute
  are refused and refunded. Remote `diggy-dev.open_chute` places one.
- U3: `scripts/skylight.lua`; Fulgora's natural strike rate is 0, strikes
  land only inside chutes on Fulgora.
- Q2: `diggy-ice-pillar` (support, stone-wall strength) and
  `scripts/ice.lua`, which melts pillars with heat above 50 degrees within
  4 tiles. Q3: Aquilo nest rolls place frozen (disabled) nests that wake
  when heat comes within 6 tiles.
- V2: `scripts/lava.lua`; a breached lava pocket floods open floor with a
  budget, burning entities, stopped by walls and rock.
- G4: Gleba egg seams; seam clusters (simplex) set red infected ground
  under the rock, and a dig on a seam tile can hatch a brood
  (`world.crack_seam`).
- G2: `scripts/regrowth.lua`; bare, unlit Gleba floor touching rock grows
  back into rock after a minimum age.
- P4: `diggy-tungsten-strut`, a support whose record carries a reach bonus
  (+3) that the stress lookups add to the force's researched reach.
- P1: a `derelict` room kind (debug hook only) with a crashed ship and a
  chest; opening the chest researches Planet discovery: Vulcanus
  (`on_gui_opened`, `storage.derelict_charts`).
- E3/R2: `collapse.force_area` brings down cells in a disc (respecting
  protection); a `diggy-seismic-charge` brings down a 6-tile disc when it
  dies, and a rocket launch brings down cells above 3.3 stress within 20
  tiles of the silo.
- V3: a nest roll that picks a demolisher first carves a radius-6 chamber
  around the dig (The Cave's envelope idea), then spawns it there.
- C3: dig-spawn tier evolution is at least depth / 1200
  (`storage.spike_depth_floor`).
- C2: an armed room's countdown pauses (30 ticks per heartbeat, capped at
  60 s) while support ghosts are pending inside it (`storage.spike_ghost_pause`).
- C1: sanctuaries register as permanently protected rooms
  (`storage.spike_sanctuary_fix`, switched by remote for before/after).
- W4: with `storage.spike_regions = "rings"` the planets come by depth
  instead (Vulcanus 60-90, Fulgora 90-120, Gleba 120-150, Aquilo beyond).
- W5: a Subterra planet (prototype, space connection from Nauvis) with a
  classic Diggy theme; it is built like any planet surface.
- W3: `planets.theme(surface, x, y)`; with `storage.spike_regions` on (remote
  `diggy-dev.regions`), Nauvis beyond 60 tiles takes a compass-wedge
  planet theme (west Vulcanus, east Fulgora, south Gleba, north Aquilo).
- `collapse.lua` `execute()` also honours `protection_check`, so protection
  granted during a countdown (a chute opening) stops the pending collapse.
- Debug remotes on `diggy-dev`: `debug_room`, `sanctuary_fix`,
  `find_pool`, `set_collapse_enabled`, `set_setting`, `regions`, `ghost_pause`, `depth_floor`, `evaluate`,
  `open_chute`.

Findings while filming:

- With entity autoplace off, Space Age research triggers hard-lock: tungsten
  carbide, recycling, agriculture, heating tower, yumako, jellynut and
  lithium processing all need a natural entity mined. Themes now carry
  `finds` placed on opened floor (`ore_veins.place_find`); vaults and
  stromatolites embed (a vault cannot fit a tunnel, stromatolites collide
  with Gleba land tiles). Verified on all four planets.

- Aquilo's `ice-smooth` and `ice-rough` cannot be built on: as cave floor
  they left the spawn lattice without a quadrant and spawn caved in. Aquilo
  floors are snow only now.
- Without B1 a demolisher's own movement sets off collapses that kill it in
  about two seconds; with B1 it survives and bores tunnels, because every
  rock it breaks is a real Diggy dig.
- Pentapods attacking a pillared Gleba hall destroy every pillar with no
  extra AI, but the hall stood: it was a breached cavern with live worms,
  so the guardian rule protected it (stress 4.0 over the 3.57 threshold).

Regression check (2026-12-15): `dev/run-tests.sh base space-age` passes
(smoke: load, on_init, 600 ticks). `/diggy-sim` on Nauvis matches shipped
0.3.1: pillared 804 dug, 0 collapses, peak stress 3.03; bare 804 dug, 8
collapses, peak 2.97. Bare mode is not deterministic across runs:
its collapse count depends on the start tick's phase in Diggy's 30-tick
heartbeat (runs starting 7-8 ticks in gave 8 collapses on both builds; spike
runs starting 9 or 13 ticks in gave 7). Struts widen only their own
evaluation radius (a first version widened every support's). A first base-game run also crashed on the SA-only
ice-pillar name in `ice.lua`; it is guarded now.

Filming rig: `launch.sh`, `mock.sh film|still <scene>`, `batch.sh`, and the
dev mod `diggy-sa-film` (scenes `real_spawn_<planet>`, `real_dig_<planet>`,
`real_chute_nauvis`, `real_demolisher_vulcanus`, `real_pentapods_gleba`).
Output goes to `/data/src/mts-promo-media/diggy-space-age-mocks/real/`.

Out of scope: MTS planet variants (mts-<planet>-N surfaces are not built
yet; `set_surface_planet` is the hook to add), caverns and sanctuaries
themed per planet, Fulgora and Aquilo threats.
