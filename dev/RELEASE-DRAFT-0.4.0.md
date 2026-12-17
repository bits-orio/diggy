# Diggy 0.4.0 release draft

Nothing here is applied. The version bump (info.json 0.3.1 to 0.4.0), the
changelog.txt entry, the README and the portal text wait for the user's
approval. To release: apply the sections below, then run
`python3 tools/portal_lint.py`, commit, `tools/release.sh`.

Before the portal page goes live:
- Alien Wildlife Enemies must be on the portal first (the text links to
  https://mods.factorio.com/mod/alien-wildlife-enemies and 404s until then).
- Add `alien-wildlife-enemies` to the "Works with" list of the AWE page in
  the same step (the cross-link goes both ways).

## 1. changelog.txt (new top entry, Factorio format)

```
---------------------------------------------------------------------------------------------------
Version: 0.4.0
Date: 2026-12-17
  Major Features:
    - Space Age planets on one map. On a new Nauvis map, the ground beyond a Nauvis core of about 70 tiles belongs to the planets: Fulgora to the east, Gleba to the south, Vulcanus to the west, Aquilo to the north. The borders wander, and floors and rock interleave where two regions meet. Each region has its own rock, floor, liquid, ore and sound. Needs Space Age and a new map.
    - Planets as caves. With Space Age, Vulcanus, Fulgora, Gleba and Aquilo are Diggy caves too, each in its own planet style, and a new planet, Subterra, plays like classic Diggy Nauvis. The startup setting "Space Age planets as caves" turns this off.
    - The rocket chute. A rocket silo can only be placed inside a rocket chute, a 19x19 structure that cuts the cave ceiling open round a 13x13 silo opening and braces it with rock anchors. It is animated, comes with its own research (a prerequisite of the rocket silo) and recipe, and passes items and beacon effects through to the silo. A launch shakes the cave: ceilings near breaking within 20 tiles of the silo give way.
    - Noise draws attacks. Mining, drills, furnaces, assemblers and the like make noise, summed per area. When an area stays loud for long enough, an attack comes out of the rock at the loudest machine. Efficiency modules make a machine quieter, speed modules louder, and three Acoustic dampening researches take 20% off each. A small meter in the top left of the screen shows the noise where you stand.
    - Planet wall tiers. Five walls past stone, each unlocked by its planet's science pack and made from that planet's materials plus one wall of the tier below: tungsten (Vulcanus), superconducting holmium (Fulgora), carbon-fibre (Gleba), cryo-lithium (Aquilo) and promethium lattice. They hold the ceiling 2.5, 3.5, 5, 8.5 and 13.5 times as well as a stone wall, with more reach.
    - Optional creatures. With the new mod Alien Wildlife Enemies installed, the planet regions are home to its creatures: a small wave enemy, a flyer and a boss for each of Vulcanus, Gleba, Fulgora and Aquilo. They come out of the rock when the noise brings them and are never hurt by rock or collapses, and they leave your walls and pillars alone. Without it, biters answer the noise everywhere, and the game suggests the mod once per save.
  Features:
    - Fulgora skylights. Fulgora's ceiling has hidden holes. When the floor under one is dug open, daylight falls through it in a bright patch with a slanted shaft of light. Storms still come, but lightning strikes only inside those patches, so rods and collectors only work there. Fulgora has no lightning anywhere else.
    - Lava spills. Breaching a lava pocket on Vulcanus cracks the floor and rumbles for three seconds, then lava creeps over open floor one ring every half second, and stops after 8 to 12 tiles. Walls, supports and rock stop it. An offshore pump drains it and the floor and ore come back; left alone it cools after ten minutes into floor with half its ore.
    - Oases. Sanctuary rooms are now oases blessed by the ancients: a large hall (radius 18 to 44 tiles, bigger the deeper it is) of ancient flagstones whose ceiling never falls, with a pool you can pump from, monoliths and broken columns, and a golden reliquary chest. From the second tier on, guards (spawners and worms) wait in pockets of rock around it.
    - Planet details: Vulcanus rock waking a demolisher in a chamber it breaks open, red egg seams on Gleba that can hatch a brood, bare dug floor on Gleba growing back into rock unless it is paved or lit, nests frozen in ice on Aquilo that wake when heat reaches them, scrap on Fulgora, tungsten, calcite and coal on Vulcanus, and each planet's research-trigger rocks and plants hidden in its rock.
    - Derelict ship rooms: opening the chest of a ship sealed in rock researches a planet discovery (Vulcanus).
    - Each planet region has its own ambient sound.
    - A startup setting, "Space Age planets as caves" (default on).
  Changes:
    - Existing maps keep their world. A map from 0.3.1 or earlier gets no planet regions on Nauvis, planets you had already visited stay vanilla, and ground that does not exist yet follows the rules it was made under. A planet you first visit after updating is a cave. If you had researched the rocket silo, the rocket chute research comes with it. The game says so once after the update.
    - Collapses only happen on Diggy worlds. A vanilla planet surface has sky and no ceiling.
    - Demolishers, pentapod giants and other big Space Age creatures are not crushed by collapses, and the rubble rings them instead.
    - The setting descriptions for "Announce collapses to other teams" and "Dig spawn pack size multiplier" are written out.
  Info:
    - Planet caves change how Vulcanus, Fulgora, Gleba and Aquilo generate (flat, empty ground that Diggy turns into rock). On an existing save where you have already explored a planet, turn the startup setting "Space Age planets as caves" off, or new ground on that planet comes out empty.
    - Without Space Age nothing changes: no regions, no planet content.
```

## 2. info.json summary and portal_meta.json

Current summary words that must survive (checked against the new text):
world, solid, rock, dig, factory, hand, prop, ceilings, collapse, roof,
underground, cave-in, pillar, ore, tunnels, buried, treasure, deeper,
standalone, reimagining, RedMew's, Diggy, scenario. New terms: Space Age,
planets, rocket. Title stays `Diggy`.

Proposed summary (about 440 characters, under the 500 the lint allows):

> The whole world is solid rock. Dig your factory out by hand, prop up the ceilings you carve, and watch an underground cave-in collapse the roof onto whoever mined one pillar too many. Ore, tunnels and buried treasure surface only as you dig deeper. With Space Age, the planets become regions of the same cave. A standalone reimagining of RedMew's Diggy scenario.

`tools/portal_meta.json`: set `summary` to the text above and
`"tags": ["environment", "mining", "planets", "enemies"]` (planets: the
regions and planet caves; enemies: dig spawns and noise attacks). Category
stays `content`. The in-game `info.json` description is a different text
today (it ends "with first-class Multi-Team Support integration"); leave it
unless the user wants them equal.

## 3. docs/portal.md (replacement text, follows the portal skeleton)

Replace the part of the page from the intro to the end of Compatibility with
this. "Works with", "Links" and "Development" keep their text, except for
the two new lines marked below. 10 feature bullets, 3 subheads, no emoji
(the page has none, the cap is 3), every link absolute, the AI sentence
unchanged.

```markdown
# Diggy
> The world is solid rock. Mind the ceiling.

[![Discord](https://img.shields.io/badge/Discord-join%20the%20server-5865F2?logo=discord&logoColor=white)](https://discord.gg/tWz4FT74pH) [![GitHub](https://img.shields.io/badge/GitHub-source-181717?logo=github&logoColor=white)](https://github.com/bits-orio/diggy)

Nauvis starts as one unbroken slab of black rock. You dig your factory out of it by hand, and every cave you carve is held up only by the rock you leave standing: take too much and the ceiling comes down on your machines. With Space Age, dig far enough and the rock turns into Fulgora, Gleba, Vulcanus and Aquilo, with a rocket chute to launch from. Diggy is a standalone reimagining of [RedMew's Diggy scenario](https://github.com/Refactorio/RedMew) for Factorio 2.1, rebuilt as a normal mod. Install it, start a map, play alone or with friends. No server and no scenario file required.

## Status

Playable start to finish and under active development, so expect balance and settings to keep moving. Bug reports are genuinely useful at this stage.

Diggy builds its world as you dig, so a new map gives you all of it: the planet regions around Nauvis only exist on a map made with 0.4.0. A map from an earlier version loads and keeps the world it has, and new ground follows the rules it was made under. The mod cannot turn a map you have already played into rock, so adding Diggy to a running game does nothing.

## Quick start

1. Enable Diggy and start a **new** map.
2. You spawn in a small cleared cave. Mine the black wall around it to open more ground.
3. Leave pillars of rock standing as you widen a room, or brace the ceiling with stone walls and stone or concrete flooring.
4. Turn on ALT view. Ceiling strain is drawn right on the tiles.
5. Dig deeper. Ore gets richer, caverns get stranger, and the things you unearth get meaner. With Space Age, past about 70 tiles the rock changes to a planet's.

Difficulty is host-tunable from mod settings and most of it applies mid-game: wall strength, support reach, cavern countdown, threat and treasure rates, and whether collapses bury your buildings.

## Features

### Dig it out, hold it up

- **Everything is rock.** The map is generated as solid stone and opened into caves at runtime. Only what you have revealed exists. Ore veins, sealed treasure chests and tunnels are computed from the map seed the moment a tile opens, and they get richer with depth.
- **Dig by hand or by force.** Mine the frontier wall, or break it with explosives, fire, vehicles and gunfire. Construction robots cannot deconstruct it, so opening ground is always a deliberate act.
- **Caverns carve themselves.** A dig can breach a tunnel, sometimes ending in a room: an empty cave, a nest room guarded by worms, a hoard of chests, or a sanctuary with a safe pool. Kill the last guardian and the ancient ceiling starts a countdown.
- **Cave-ins.** A ceiling cell's load is read live from what is around it, open floor minus nearby support. Remaining rock, walls, reactors and stone or concrete flooring brace it. Strain shows as warning triangles in ALT view, and every failing tile gets a countdown and an honest verdict. Buildings caught in a cave-in can be buried and dug back out (off by default).

### Down there with you

- **Hostiles only exist once you dig them up.** Enemies enter the world as dig spawns and room contents, and depth gates the tiers. Vanilla expansion is off by default, and evolution rises from the nests you clear rather than from mining.
- **Two research lines that matter underground.** Thirty-five tiers of team-wide mining speed, and six tiers of support struts that stretch the reach of every wall and reactor, so pillars can stand further apart.

### Space Age

- **The planets on one map.** Beyond a Nauvis core of about 70 tiles, a new map turns into Fulgora (east), Gleba (south), Vulcanus (west) and Aquilo (north), with wandering borders, each with its own rock, floor, ore, liquid and sound. Visiting the planets themselves gives caves in the same style, and a planet called Subterra plays like classic Diggy Nauvis.
- **The rocket chute.** A rocket silo can only stand inside a rocket chute: an animated 19x19 structure that opens the ceiling and braces it. It has its own research before the silo, and a launch shakes the cave.
- **Noise draws attacks.** Drills, furnaces and assemblers make noise. A loud area draws an attack out of the rock, aimed at the loudest machine. Efficiency modules and the Acoustic dampening research make you quieter.
- **Planet hazards and walls.** Lava spills slowly after a warning and can be cleaned up. Fulgora's lightning strikes only through skylights in the ceiling. Oases hold their ceilings forever. Five wall tiers, one per planet science, hold the ceiling better than stone.

## Compatibility

- Requires Factorio 2.1. On Factorio 2.0, use 0.2.2.
- Single player and multiplayer, vanilla or modded.
- Space Age is optional. Without it Diggy plays as before: no planet regions, no rocket chute, no planet walls.
- Existing maps keep their world. On a map where you have already explored a planet, set the startup option "Space Age planets as caves" to off, or new ground on that planet comes out empty.
- Diggy replaces Nauvis map generation, so it will not co-exist with another mod that overhauls Nauvis terrain.

## Works with

(Add as the first bullet:)
- **[Alien Wildlife Enemies](https://mods.factorio.com/mod/alien-wildlife-enemies)** (optional, recommended with Space Age). Gives each planet region its own creatures: a wave enemy, a flyer and a boss that answer the noise. They are never hurt by rock or collapses and leave your walls alone. Without it, biters answer everywhere.
(The rest of the section stays.)
```

`docs/portal.md` header line for "Works with" otherwise unchanged. The
portal text keeps the Development section verbatim:
"Developed with AI coding assistants alongside human review and in-game
testing."

## 4. README.md changes

- Replace the "A new map, always." block-quote with:
  `> **A new map gives you everything.** The world is generated as you dig. A map from 0.3.1 or earlier loads and keeps the world it has (no planet regions on Nauvis, planets you already visited stay vanilla, a planet first visited after the update is a cave). Planet regions need a map made with 0.4.0.`
- In "Features", add a `### 🪐 Space Age (optional)` section after "Research":
  - **One surface, four planets.** On a new map the ground beyond a Nauvis core of about 70 tiles is Fulgora (east), Gleba (south), Vulcanus (west) and Aquilo (north). Borders wander and fray, and each region has its own rock, floor, liquid, ore, finds and sound.
  - **Planet caves.** Vulcanus, Fulgora, Gleba and Aquilo are Diggy worlds when you visit them, and Subterra is a new planet that plays like classic Nauvis. Startup setting "Space Age planets as caves" turns this off.
  - **Rocket chute.** A rocket silo can only be placed inside a rocket chute: a 19x19 animated structure that cuts the ceiling open round a 13x13 opening, braced by rock anchors. Its research is a prerequisite of the rocket silo. It passes items and beacon effects to the silo, and a launch shakes the cave.
  - **Noise.** Machines and digging make noise per 48x48 zone. A zone that stays loud draws an attack out of the rock at the loudest machine. Efficiency modules lower it, speed modules raise it, three Acoustic dampening researches take 20% each. A small meter shows the noise where you stand.
  - **Wall tiers.** Tungsten, superconducting holmium, carbon-fibre, cryo-lithium and promethium lattice walls, each gated by its planet's science pack, made from its planet's materials plus the tier below.
  - **Skylights, lava, oases.** Fulgora's lightning only strikes through skylights. Lava spills slowly, with a warning, 8 to 12 tiles at most, and gives its ore back. Sanctuaries are oases whose ceiling never falls, with guards from the second tier on.
  - **Alien Wildlife Enemies.** The optional mod gives each region a wave enemy, a flyer and a boss. Diggy hosts them: collapses spare them, they never hurt walls and pillars. Without it, biters answer the noise and Diggy suggests the mod once per save.
- In "Compatibility": replace "Space Age is supported where present, and entirely optional." with "Space Age is optional. With it: planet regions, planet caves, the rocket chute and the planet walls. Without it nothing changes." Add: "[Alien Wildlife Enemies](https://mods.factorio.com/mod/alien-wildlife-enemies) is optional and adds the planet creatures." and "Existing 0.3.1 maps load and keep their world; see the note at the top."
- Replace the line "Requires **Factorio 2.1** ... and a **brand-new map**." with "Requires **Factorio 2.1** (`base >= 2.1`). Planet regions need a map made with 0.4.0. On Factorio 2.0, use 0.2.2."
- In "Development": add
  `dev/run-tests.sh` (smoke and scenario tests, base and Space Age; `WITH_AWE=1` adds Alien Wildlife Enemies for the Space Age set), `dev/run-legacy.sh` (old-save test), `dev/run-mp.sh` (multiplayer join), and a line that `dev/mods/` holds dev-only mods (`diggy-dev`: filming scenes and test helpers, never in the release zip).
- Under "Design docs", the SPIKE.md line stays (it is the original engine spike).

## 5. Checks run for this draft

- Summary terms diffed against the live one: nothing dropped.
- `python3 tools/portal_lint.py` on the replacement text: run it after
  applying (emoji cap 3, absolute links, summary under 500).
