<p align="center"><img src="thumbnail.png" alt="Diggy" width="220"></p>

# Diggy

> **The world is solid rock. Mind the ceiling.**

A Factorio 2.1 mod where Nauvis starts as one black slab of stone. You dig the factory out by hand, and every cave you carve is held up only by what you leave standing. Pull too much rock and the ceiling comes down on you. A standalone reimagining of [RedMew's Diggy scenario](https://github.com/Refactorio/RedMew), rebuilt as a mod with first-class optional [Multi-Team Support](https://mods.factorio.com/mod/multi-team-support) integration.

> **A new map gives you everything.** The world is generated as you dig. A map from 0.3.1 or earlier loads and keeps the world it has (no planet regions on Nauvis, planets you already visited stay vanilla, a planet first visited after the update is a cave). Planet regions need a map made with 0.4.0.

> **Inspired by RedMew's Diggy.** This is a from-scratch reimagining for Factorio 2.0, not a port: the ceiling-stress model, the cavern system, and the threat economy are all new. Licensed GPL-3.0, like the original.

> **Note on tooling:** This mod is developed with AI coding assistants alongside human review and in-game testing. Bug reports, feature requests, and contributions are welcome from everyone.

## 💬 Community

Join the Discord: https://discord.gg/tWz4FT74pH

## ✨ Features

### ⛏️ Dig the world out
- 🌑 **Everything is rock.** Nauvis generates as out-of-map void, built into caves at runtime. Only the space you've revealed exists, so there are no spoilers waiting in the dark.
- 🪓 **Dig by hand or by force.** Mine the frontier wall, or break it with explosives, fire, vehicles, and gunfire. Construction robots *cannot* deconstruct it, so digging is always a deliberate act. Tree-cover patches clear faster, but they burn.
- 💎 **Ore veins materialize as you dig.** Resources are computed from the map seed at the moment a tile opens, not pre-placed. Veins fatten and richen with depth, and the first exposure of each ore announces to your team. The resource sliders on the map-creation screen (frequency, size, richness) shape them; all at 100% gives Diggy's own balance. The startup setting "Mixed ore veins" mixes the ores tile by tile.
- 🎁 **Sealed treasure.** Loot chests are buried in the rock at fixed, seed-keyed spots, and their contents scale with how deep you found them.

### 🕳️ Caverns
- 🐍 **Tunnels carve at dig time.** A seed-keyed roll can breach a snaking tunnel, sometimes ending in a room. The roll is fixed per map seed, so every team meets the same caves.
- 🏛️ **Rooms have personalities.** Depth gates what you can find: empty caves, **nest rooms** (spawners guarded by worms), **hoard rooms** (chest clusters), and rare **sanctuaries** where grass, water and fish give you a safe breath.
- 🪱 **Worm-guarded ceilings.** While a room's worms live, nothing in it can collapse, so the only way in is to fight. Kill the last guardian and the ancient ceiling **arms**: a countdown runs, then it sheds. Shore it up in time and it holds.

### 🪨 Cave collapses
- 📐 **Stress is pure geometry.** A ceiling cell's load is computed live from what's actually around it (open floor minus nearby support), never accumulated in hidden bookkeeping. Identical layouts always read identically, and collapses happen exactly where the rock says they should.
- 🧱 **Hold it up.** Remaining rock, stone walls, nuclear reactors, and stone/concrete flooring all brace the ceiling. The spawn cave comes pre-pillared so your homestead starts safe.
- ⚠️ **You can see the danger.** Strain shows as warning triangles in ALT view, shading yellow→red and fading faint→solid by severity. Every failing tile gets a box, a live countdown, and an honest verdict: **COLLAPSE!** when it falls, **IT HOLDS!** when your supports save it.
- 💀 **Crushed, not gone.** Buildings caught in a cave-in are buried with their inventories. Dig them back out to recover the materials. This one is opt-in and off by default.
- 🎚️ **Tune the difficulty live.** Host settings cover wall strength, the Support Struts ceiling, a wall-crowding penalty (so solid wall lines can't cheese support), and the cavern countdown. All of them apply mid-game.

### 🔬 Research
- ⚡ **Dig speed.** Thirty-five tiers of manual-mining speed for the whole team, ramping deep into the game.
- 🏗️ **Support struts.** Six tiers that extend the reach of *every* wall and reactor the instant a tier completes, so pillars can stand further apart.

### 🪐 Space Age *(optional)*
- **One surface, four planets.** On a new map the ground beyond a Nauvis core that reaches 400 to 500 tiles from spawn is Fulgora (east), Gleba (south), Vulcanus (west) and Aquilo (north). Borders wander and fray, and each region has its own rock, floor, liquid, ore, finds and sound. Nauvis's crude oil (where a region has no wells of its own) and uranium reach into the regions too.
- **Planet caves.** Vulcanus, Fulgora, Gleba and Aquilo are Diggy worlds when you visit them. Startup setting "Space Age planets as caves" turns this off.
- **Rocket chute.** A rocket silo can only be placed inside a rocket chute: a 19x19 animated structure that cuts the ceiling open round a 13x13 opening, braced by rock anchors. Its research is a prerequisite of the rocket silo. It passes items and beacon effects to the silo, and a launch shakes the cave.
- **Noise.** Machines and digging make noise per 48x48 zone. A zone that stays loud draws an attack out of the nearest rock face at the loudest machine. Each surface gets at most one attack per 90 seconds (map setting "Seconds between noise attacks"), aimed at the zone heard best, so a big base is attacked harder, not more often. Attackers come out on bare floor only, and blocked attacks are moved to the nearest bare face, not cancelled. Efficiency modules lower the noise, speed modules raise it, three Acoustic dampening researches take 20% each. A small meter shows the noise where you stand; rings on each machine show its loudness if you turn on "Show noise ripples on machines" (per player, off by default).
- **Wall tiers.** Tungsten, superconducting holmium, carbon-fibre, cryo-lithium and promethium lattice walls, each gated by its planet's science pack, made from its planet's materials plus the tier below.
- **Floors do two jobs.** They brace the ceiling (stone path a little, concrete more, refined concrete most; they help pillars, never replace them) and they keep attackers out, one step more per floor:
  - stone path, and every floor above it: nothing on foot comes out of a rock wall where floor reaches its foot;
  - concrete, after the Reinforced flooring research: flyers cannot land on it;
  - refined concrete, after the Sealed flooring research: nothing breaks out of the land there (the Magma Wyrm, the Gleba walker) and lightning on it births no Arc Wraith.

  The two researches exist with Alien Wildlife Enemies, the only source of flyers and bosses. The cheap Cave flooring research, needed for Dig speed 1, and the floor items' tooltips explain all of this in game.
- **Digging in each region.** Digging can release that region's own enemies: pentapods and Gleba spawners on Gleba, demolishers on Vulcanus, nests frozen in ice on Aquilo, and light packs with no nests on Fulgora (AWE's scrap skitters, or small biters without it).
- **Skylights, lava, oases.** Fulgora's lightning only strikes through skylights. Lava spills slowly, with a warning, 8 to 12 tiles at most, and gives its ore back. Sanctuaries are oases whose ceiling never falls, with guards from the second tier on.
- **Alien Wildlife Enemies.** The optional mod gives each region a wave enemy, a flyer and a boss. Diggy hosts them: collapses spare them, they never hurt walls and pillars. Without it, biters answer the noise and Diggy suggests the mod once per save.

### 👾 Threats come from digging
- 🥚 **Hostiles only exist once dug up.** Enemies enter the world only as dig spawns and room contents. Vanilla biter expansion is off by default, so the caves stay exactly as dangerous as your digging makes them.
- 📊 **Depth-gated tiers.** Deeper digs unlock meaner threats. Evolution rises from what you *fight* (the nests you clear), not from the act of digging.
- 🦂 **Bundled adapters.** Detected content mods get wired in automatically, so their enemies can surface from the deep, tier-banded by depth and weakened on first contact.

### 🤝 Multi-Team Support *(auto-detected)*
- 🌍 **Per-team cave worlds, identically seeded.** Each team digs its own copy of the exact same world. Every dig outcome (veins, tunnels, treasure, spawns) is derived from the map seed, so races are fair down to the tile.
- 📢 **Cross-team collapse alerts.** A team's cave-in can broadcast to rivals with the suffering team's colored label (host-toggleable). Player-less digs (fire, biters chewing the wall) are attributed to the surface's owning team.

## ⚙️ Compatibility

- Requires **Factorio 2.1** (`base >= 2.1`). Planet regions need a map made with 0.4.0. On Factorio 2.0, use 0.2.2.
- Existing 0.3.1 maps load and keep their world; see the note at the top.
- **[Multi-Team Support](https://mods.factorio.com/mod/multi-team-support)** is optional and auto-detected. Install it for per-team cave worlds and cross-team alerts.
- **Space Age** is optional. With it: planet regions, planet caves, the rocket chute and the planet walls. Without it nothing changes.
- **[Alien Wildlife Enemies](https://mods.factorio.com/mod/alien-wildlife-enemies)** is optional and adds the planet creatures.
- **Content/enemy mods**: bundled adapters detect supported mods and register their threats, with no cooperation required from those mods.

## ⌨️ Commands

Admin-only testing tools:

- `/diggy-kit` hands you a test kit: 4× mining, a stack of walls, and powered MK2 armor (shields, lasers, roboports, bots), all pre-charged.
- `/diggy-mine <n>` sets your character mining-speed modifier directly (default 10). It resets on death.
- `/diggy-stress` shows live ceiling-stress values around you for 10 seconds.
- `/diggy-sim [bare|slow|stop]` runs a repeatable collapse benchmark that clears a hall beside you and reports a pass/fail verdict. Add `slow` to watch it with a live stress overlay.

## 🔌 For Mod Authors

Diggy exposes a versioned remote interface (`diggy-v1`) so other mods can add their own enemies to the dig-spawn pool declaratively, with no Diggy-specific code paths. Rolls stay seed-keyed, so registered threats appear identically across all teams.

```lua
if remote.interfaces["diggy-v1"] then
    remote.call("diggy-v1", "register_threat", {
        name      = "my-mod-crawlers",                  -- unique id (re-registering by name replaces)
        entities  = { "small-crawler", "big-crawler" }, -- ordered weakest → strongest
        min_depth = 120,                                -- only digs deeper than this can roll it
        chance    = 0.04,                               -- per-dig chance once gated
        announce  = "my-mod.crawler-warning",           -- optional locale key shown to the team
    })
end
```

Register it from a deferred one-shot (not directly in `on_load`); the interface name is versioned, so breaking changes will ship as a parallel `diggy-v2` rather than mutating v1.

## 📚 Design docs

- [CONTEXT.md](CONTEXT.md) is the project glossary: frontier wall, dig, stress, caverns, crushed remains.
- [docs/adr/](docs/adr/) holds the architecture decisions and the reasoning behind them, including the void world, seed-keyed determinism, and the geometric stress engine.
- [docs/SPIKE.md](docs/SPIKE.md) is the engine spike that validated the architecture.
- [docs/BACKLOG.md](docs/BACKLOG.md) tracks deferred decisions and the roadmap.

## 🛠️ Development

```sh
./link-mod.sh        # symlink this repo into your Factorio mods dirs
./tools/release.sh   # tag + push a release (CI builds the zip and uploads to the portal)
```

Tests: `dev/run-tests.sh` (smoke and scenario tests, base and Space Age; `WITH_AWE=1` adds Alien Wildlife Enemies for the Space Age set), `dev/run-legacy.sh` (an old save loaded with this version) and `dev/run-mp.sh` (multiplayer join). `dev/mods/` holds the dev-only test mods. The filming scenes and test helpers are part of the mod (remote interfaces `diggy-v2` and `diggy-dev`) and cost nothing until a scene is started.

## 📄 License

[GNU GPL v3](LICENSE), derived from RedMew's GPL-3.0 Diggy scenario.

## 🙏 Credits

Diggy is built on other people's ideas and work. Thank you to all of them.

- **[RedMew's Diggy](https://github.com/Refactorio/RedMew/tree/develop/map_gen/maps/diggy)**, the scenario by the [RedMew](https://github.com/Refactorio/RedMew) community, is where it all started: a world of solid rock that you dig out by hand, and ceilings that come down when you take too much. This mod is a from-scratch reimagining of it, licensed GPL-3.0 like the original.
- **Simplex noise.** [scripts/lib/simplex.lua](scripts/lib/simplex.lua) is ported from RedMew's `map_gen/shared/simplex_noise.lua`, which comes from [lua-simplexnoise](https://github.com/thenumbernine/lua-simplexnoise) by Christopher E. Moore (thenumbernine), MIT License. Diggy uses it for ore veins and planet regions.
- **Caverns** come from [Warp Drive Machine](https://mods.factorio.com/mod/Warp-Drive-Machine) by [MFerrari](https://mods.factorio.com/user/MFerrari). Its cave loop, where a dig can break into a tunnel that winds outward and may end in a room, gave Diggy the idea. Diggy's caverns are written from scratch and contain none of its code.
- **The demolisher's chamber.** A demolisher that you dig up first breaks open a round chamber around itself, an idea from [The Cave](https://mods.factorio.com/mod/the-cave) by [behroozzx](https://mods.factorio.com/user/behroozzx). Only the idea came across; Diggy contains none of The Cave's code.
