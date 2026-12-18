# Script cost of the v2 modules (measured 2026-12-16)

Stress world from `remote.call("diggy-v2", "demo_perf", player_index)`:
five halls (Nauvis core plus one per planet region), 345 fuelled burner
drills and stone furnaces, 408 cryo-wall pillars, noise attacks from every
region. Profiled with `perf-run.sh` (bus profiler, 3600 ticks, Factorio
2.1.25, client on llvmpipe at about 60 UPS). Durations are milliseconds over
the whole minute; divide by 3600 for ms per tick.

| module    | all modules | after noise rework | notes |
|-----------|------------:|-------------------:|-------|
| core      | 350 | 267 | Diggy's own handlers; rises with combat (collapses, deaths) |
| noise     | 156 | 135 | was 0.9 ms every 20 ticks; now 42 machines every 5 ticks |
| wyrm      | 104 | 106 | while a wyrm is crossing |
| gleba     | 104 | 102 | stalker and swarms |
| chute     |  60 |  59 | animations every 2 ticks (incl. the demo stepper) |
| fulgora   |  28 |  33 | |
| oasis     |   4 |   4 | |
| walls     |   2 |   2 | |
| lava2     | 1.5 | 1.5 | a forced spill of 12 tiles: 7.6 |
| skylights | 0.7 | 0.7 | a forced storm: 0.8 |
| **total** | ~810 (0.23 ms/tick) | ~710 (0.20 ms/tick) | |

Baseline, same world with only `devtools demos` (no v2 features): core 75
(0.02 ms/tick).

Noise sweep alone (attacks off with `storage.noise_gain_boost = 0`):
- before the rework (30-tick steps of 250, every field read per visit): 178
- ripples off: 137 (ripples cost about 40)
- fixed fields cached per machine (`entry`), ripples off: 98
- with ripples drawn only within 64 tiles of a player: about 100 to 130,
  depending on how many machines are on screen

Balance note: the stress world's zones ran at noise 54 to 237 against
QUIET = 18, so attention reached TRIGGER in seconds and 21 attacks came in
about 100 s (one per zone per minute). See option N6 in the catalogue.

## MTS pass (same day, after the user's "8 active + 12 idle teams" note)

- Wall immunity moved from an on_entity_damaged handler to prototypes
  (trigger target masks; melee made a tiny area hit because direct triggers
  ignore masks). Zero script cost.
- Chute hatches are proxy containers (engine-served, no polling); beacon
  mirrors re-sync on beacon build/remove/GUI-close events plus one chute per
  300 ticks.
- `scripts/lib/eyes.lua`: one snapshot of connected players' positions every
  30 ticks, in storage (render objects drawn from it are game state, so a
  Lua-local cache would desync a client joining mid-window). Chute life,
  noise ripples and ambience use it.
- Noise skips machines of forces with nobody connected (idle MTS teams make
  no noise and get no attacks).
- Chute module, one chute, player 150 tiles away (rig, 600 ticks): 10.2 ms
  before, 6.6 after cutting allocations, 3.3 with the 30-tick snapshot
  (0.0055 ms/tick). No chute: 0.7 ms. Watched: 11.8 ms.
- Ambience: 7.7 ms per 60 calls before (map_gen_settings read per call), 1.0
  after caching the seed.
- `dev/run-mp.sh 20 40 space-age`: MP JOIN OK with all modules.

## All six creatures redone (round 3), same stress world, 3600 ticks

| module | before round 3 | round 3 |
|---|---:|---:|
| core | 383 | 213 |
| noise (incl. summoning attackers) | 148 | 141 |
| chute | 82 | 75 |
| wyrm | 111 | 31 |
| gleba | 95 | 14 |
| fulgora | 34 | 13 |
| oasis | 6 | 0.08 |
| walls, lava2, skylights, ambience | 6 | 5 |
| **total** | ~865 (0.24 ms/tick) | ~492 (0.14 ms/tick) |

18 noise attacks in the window. Keyed tick handlers (bus.wake/sleep): wyrm/gleba
crossings and the oasis demo cost nothing with nothing out. The chute line
includes GC work charged to its frequent calls while attackers spawn; alone,
an unwatched chute measured 0.0055 ms/tick.

MP: `dev/run-mp.sh 40 60 space-age` with `MP_WORLD=diggy-mp-world` (dev/mods:
summons a wyrm, a Gleba swarm and Fulgora creatures every 15 s and a storm)
ran 6905 ticks with creatures out before, during and after the join: MP JOIN
OK, no desync. (Fixed the harness on the way: run-mp waited with
`timeout N tail -f /dev/null`, which returns at once when the inotify watch
limit is used up, so JOIN_AFTER and STAY were silently zero on this machine.)

## Round 5: twelve creatures (wave, flyer, boss per planet), same stress world

ms per 3600 ticks, 16 noise attacks in the window (all four regions fielding
waves, flyers and bosses): noise 132 (incl. summoning), core 88, chute 76
(GC attribution, see above), cinder 25, fulgora 24, aquilo 17, gleba 12,
walls 3, lava2 1.5, ambience 1, skylights 0.6, oasis 0.1. Total ~380 ms =
0.105 ms/tick (round 3: 0.14, before round 3: 0.24). With nothing out every
fauna module has no tick handler (keyed bus.tick).

## After the split into Alien Wildlife Enemies (2026-12-16)

Same stress world, `perf-run.sh` (now also profiles AWE's own bus,
`awe-dev` bus_profile). ms per 3600 ticks, two runs:

| module | round 5 (in Diggy) | split, run 1 | split, run 2 |
|---|---:|---:|---:|
| noise (incl. summoning through `awe`) | 132 | 154 | 157 |
| core | 88 | 212 | 86 |
| chute | 76 | 76 | 87 |
| AWE cinder | 25 | 37 | 34 |
| AWE fulgora | 24 | 23 | 24 |
| AWE aquilo | 17 | 18 | 17 |
| AWE gleba | 12 | 14 | 13 |
| walls, lava2, ambience, skylights, oasis | 6 | 5 | 6 |
| **total** | ~380 (0.105 ms/tick) | ~539 (0.150) | ~424 (0.118) |

Run 1's core spike is combat (collapses and deaths), as before. The split
costs about 0.01 ms/tick here: noise pays for the remote calls into `awe`
(+25), and the creatures' `is_open` now asks the engine for rock entities
instead of reading Diggy's mirror (measured: 2.6 µs per call on open
floor, 1 µs in void, 0.44 µs in open country without blocking rules; one
remote `emerge_point` into Diggy 0.41 ms, once per group spawned).

AWE alone with nothing out (`HARNESS_ARG=idle HARNESS_TICKS=4000
dev/run-tests.sh` in AWE, a player standing in a Vulcanus base): only the
director's 12 looks, 0.45 ms per 3600 ticks; no tick handler, no other
module called.

## CPU pass after the split (2026-12-16, later)

**Why the 0.118 above was not a real regression.** Noise attacks roll on
the tick they fire, and with `perf-run.sh` the world is built whenever the
console command lands, so every run fights a different battle (mimic bosses
in one, skitter waves in another; Diggy's core swings 80 to 210 with
it). `perf-fixed.sh` builds the stress world at tick 900 and profiles ticks
1800 to 5400; then a build replays the same battle (three runs agree within
1 %), and all builds roll the same raid plans (checked in the logs).

Three builds, 3 runs each, ms per 3600 ticks (median; runs in brackets).
"Pre-split" is the 15:39 rig snapshot of the spike (round 8, creatures
inside Diggy) with its full module list restored.

| module | pre-split | split | optimised |
|---|---:|---:|---:|
| noise (incl. all summoning) | 144.0 (144.1/143.7/144.0) | 141.2 (141.2/139.1/142.8) | 140.2 (140.2/140.7/137.5) |
| wyrm / crosser | 0 (no crossing in the window) | 0 | 0 |
| gleba | 43.8 | 11.2 | 11.0 |
| fulgora | 21.5 | 23.6 | 23.4 |
| cinder | 30.3 | 35.7 | 34.1 |
| aquilo | 14.3 | 18.5 | 17.9 |
| core | 85.5 | 77.7 | 77.3 |
| chute | 4.0 | 3.3 | 3.6 |
| other Diggy | 5.5 | 4.6 | 4.9 |
| **total** | **347.9 (0.0966 ms/tick)** | **315.8 (0.0877)** | **313.0 (0.0869)** |

Totals per run: pre-split 349.1 / 347.9 / 347.8, split 315.8 / 316.9 /
315.7, optimised 313.6 / 313.0 / 309.6. The pre-split fight after the
raids differs (its Gleba flies stay out longer: 4748 gleba events against
4106), so gleba is not like for like between pre-split and split; split and
optimised replay the identical fight.

The same builds with `perf-run.sh` (wall-clock timing, different battles):
pre-split 389.9 / 371.8 / 505.3 (median 0.108), split 410.4 / 398.7 / 516.6
(median 0.114), optimised (an earlier variant) 372.1 / 408.3 / 407.7.

What changed in the optimised build:
- one remote call per raid (`awe.raid`, the plan built in noise.lua);
  `has` asked once per region per load;
- AWE's is_open: a memo per burst of work fetches blocking entities once
  per 16x16 block (10 000 queries: 1.7 ms instead of 26 ms); flyer leashes
  and spawn checks keep tile answers in the group's storage record;
  crossings decide "beside a face" per track sample once, at plan time;
  emerge points cached for the tick (one raid asks once for wave, flyers
  and boss). Counted over the stress window: 1273 tile reads, 149 single-tile
  entity counts, 28 block searches in all;
- Diggy's awe-host emerge_point marches its 24 rays together and stops at
  the first face past min_r: 0.31 ms per call instead of 0.41, the same
  answers. (Whole-tile steps made it 0.17 ms but moved the spawn spots, which
  changed the battle: not kept.)

AWE alone, idle (`HARNESS_ARG=idle`): director only, 0.32 ms per 3600 ticks.

## Release pass 0.4.0 (2026-12-17)

`perf-fixed.sh`, same stress world, ms per 3600 ticks, with the dev mod
(`diggy-dev`) staged as the rig does. The machine was busy (other sessions'
rigs ran beside it; load average 40 in the first two runs, 20 in the last),
so compare ratios, not absolutes.

| run | AWE (4 modules) | Diggy | total | ms/tick | Diggy / AWE |
|---|---:|---:|---:|---:|---:|
| optimised build (Dec 16, quiet machine) | 86.4 | 225.5 | 313.0 | 0.0869 | 2.61 |
| release 1, load 40 | 120.0 | 287.1 | 407.1 | 0.1131 | 2.39 |
| release 2, load 40 | 113.9 | 287.3 | 401.2 | 0.1114 | 2.52 |
| release 3, load 20 | 95.4 | 251.4 | 346.8 | 0.0963 | 2.64 |

AWE's own modules, whose code this pass did not touch, moved by the same
factor as Diggy's, so the extra is the machine (and AWE's working tree),
not the release work. Diggy's modules in the last run: noise 160.4, core
85.8, chute 2.0, lava2 1.4, ambience 1.0, skylights 0.7, oasis 0.1.
The dev scenes (`dev-*` owners in the profile) cost 5 ms and exist only with
the dev mod.

Release pass, demos back in the mod (idle): same stress world, load 16 to
20: AWE 97.5, Diggy 190.2, total 287.7 ms (0.080 ms/tick). The demo and dev
modules (devtools, demos, walls, fauna_demo, chute and oasis scenes) show no
profile line at all: with no scene started they have no event, nth or tick
handler running (scenes use keyed bus.tick handlers that sleep when done).
The core line swings with the battle (85.8 in the last run, 25.8 here).
