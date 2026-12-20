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
5. Dig deeper. Ore gets richer, caverns get stranger, and the things you unearth get meaner. With Space Age, past about 400 to 500 tiles the rock changes to a planet's.

Difficulty is host-tunable from mod settings and most of it applies mid-game: wall strength, support reach, cavern countdown, threat and treasure rates, and whether collapses bury your buildings.

## Features

### Dig it out, hold it up

- **Everything is rock.** The map is generated as solid stone and opened into caves at runtime. Only what you have revealed exists. Ore veins, sealed treasure chests and tunnels are computed from the map seed the moment a tile opens, and they get richer with depth. The resource sliders on the map-creation screen shape the veins, and a startup setting mixes the ores tile by tile.
- **Dig by hand or by force.** Mine the frontier wall, or break it with explosives, fire, vehicles and gunfire. Construction robots cannot deconstruct it, so opening ground is always a deliberate act.
- **Caverns carve themselves.** A dig can breach a tunnel, sometimes ending in a room: an empty cave, a nest room guarded by worms, a hoard of chests, or a sanctuary with a safe pool. Kill the last guardian and the ancient ceiling starts a countdown.
- **Cave-ins.** A ceiling cell's load is read live from what is around it, open floor minus nearby support. Remaining rock, walls, reactors and stone or concrete flooring brace it. Strain shows as warning triangles in ALT view, and every failing tile gets a countdown and an honest verdict. Buildings caught in a cave-in can be buried and dug back out (off by default).

### Down there with you

- **Hostiles only exist once you dig them up.** Enemies enter the world as dig spawns and room contents, and depth gates the tiers. Vanilla expansion is off by default, and evolution rises from the nests you clear rather than from mining.
- **Two research lines that matter underground.** Thirty-five tiers of team-wide mining speed, and six tiers of support struts that stretch the reach of every wall and reactor, so pillars can stand further apart.

### Space Age

- **The planets on one map.** Beyond a Nauvis core that reaches 400 to 500 tiles from spawn, a new map turns into Fulgora (east), Gleba (south), Vulcanus (west) and Aquilo (north), with wandering borders, each with its own rock, floor, ore, liquid and sound. Visiting the planets themselves gives caves in the same style.
- **The rocket chute.** A rocket silo can only stand inside a rocket chute: an animated 19x19 structure that opens the ceiling and braces it. It has its own research before the silo, and a launch shakes the cave.
- **Noise draws attacks.** Drills, furnaces and assemblers make noise. A loud area draws an attack out of the nearest rock face, aimed at the loudest machine, at most once every 90 seconds per surface (a map setting). Floors keep them out, one step more per floor: stone path closes the walls it reaches, researched concrete keeps flyers off, researched refined concrete stops anything breaking out of the ground. Blocked attacks come from the nearest open wall instead. Efficiency modules and the Acoustic dampening research make you quieter.
- **Planet hazards and walls.** Lava spills slowly after a warning and can be cleaned up. Fulgora's lightning strikes only through skylights in the ceiling. Oases hold their ceilings forever. Five wall tiers, one per planet science, hold the ceiling better than stone.

## Compatibility

- Requires Factorio 2.1. On Factorio 2.0, use 0.2.2.
- Single player and multiplayer, vanilla or modded.
- Space Age is optional. Without it Diggy plays as before: no planet regions, no rocket chute, no planet walls.
- Existing maps keep their world. On a map where you have already explored a planet, set the startup option "Space Age planets as caves" to off, or new ground on that planet comes out empty.
- Diggy replaces Nauvis map generation, so it will not co-exist with another mod that overhauls Nauvis terrain.

## Works with

- **[Alien Wildlife Enemies](https://mods.factorio.com/mod/alien-wildlife-enemies)** (optional, recommended with Space Age). Gives each planet region its own creatures: a wave enemy, a flyer and a boss that answer the noise. They are never hurt by rock or collapses and leave your walls alone. Without it, biters answer everywhere.
- **[Multi-Team Support](https://mods.factorio.com/mod/multi-team-support)** (optional, auto-detected). Every team digs its own copy of the exact same world. Veins, tunnels, treasure and spawns all derive from the map seed, so races are fair down to the tile, and a team's collapse can be broadcast to its rivals with a coloured team label.
- **[Mother](https://mods.factorio.com/mod/Mother)** (optional). A bundled adapter wires its enemies into the depth-gated dig pool with no cooperation needed from that mod.
- **Other mods' enemies.** The `diggy-v1` remote interface lets any mod register threats declaratively; rolls stay seed-keyed so registered enemies appear identically for every team. [How to register](https://github.com/bits-orio/diggy/blob/master/README.md).

Also from the same author, if you are building a multi-team server: [Land Title Registry](https://mods.factorio.com/mod/land-title-registry) and [MTS Dimension Warp](https://mods.factorio.com/mod/mts-dimension-warp).

## Links

- [Source on GitHub](https://github.com/bits-orio/diggy)
- [Report a bug](https://github.com/bits-orio/diggy/issues)
- [Admin commands and the mod-author API](https://github.com/bits-orio/diggy/blob/master/README.md)
- [Community Discord](https://discord.gg/tWz4FT74pH)

## Development

Developed with AI coding assistants alongside human review and in-game testing. Issues and pull requests are welcome on [GitHub](https://github.com/bits-orio/diggy).

License: GPL v3, derived from RedMew's GPL-3.0 Diggy scenario.

## Credits

Diggy is built on other people's ideas and work. Thank you to all of them.

- [RedMew's Diggy](https://github.com/Refactorio/RedMew/tree/develop/map_gen/maps/diggy), the scenario by the [RedMew](https://github.com/Refactorio/RedMew) community, is where it all started: a world of solid rock that you dig out by hand, and ceilings that come down when you take too much. This mod is a from-scratch reimagining of it, licensed GPL-3.0 like the original.
- The simplex noise behind the ore veins and planet regions is ported from RedMew, which took it from [lua-simplexnoise](https://github.com/thenumbernine/lua-simplexnoise) by Christopher E. Moore (thenumbernine), MIT License.
- Caverns come from [Warp Drive Machine](https://mods.factorio.com/mod/Warp-Drive-Machine) by [MFerrari](https://mods.factorio.com/user/MFerrari). Its cave loop, where a dig can break into a tunnel that winds outward and may end in a room, gave Diggy the idea. Diggy's caverns are written from scratch and contain none of its code.
- A demolisher that you dig up first breaks open a round chamber around itself, an idea from [The Cave](https://mods.factorio.com/mod/the-cave) by [behroozzx](https://mods.factorio.com/user/behroozzx). Only the idea came across; Diggy contains none of The Cave's code.
