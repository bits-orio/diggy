# Diggy Space Age v2 spike: shared brief for every feature agent

Read this whole file before starting. It is the only shared context.

## What this is

Diggy (`info.json` name `diggy`, Factorio 2.1.25 + Space Age) is a cave mod:
the world is black void (`out-of-map` tiles) with a frontier of rock entities
(`diggy-rock`, `diggy-rock-<planet>`); mining rock opens floor, and the
ceiling collapses (rubble) where walls do not support it. The owner (Shobhit)
asked for a second round of Space Age features, each to be shown in a Claude
artifact with real in-game video **with game sound**. You build one feature
for real in the spike worktree, with Blender-made art, and film it.

Their requirements, verbatim where it matters:

1. All planetary conditions on the same surface, in organic quadrants (done:
   `scripts/planets.lua`, `planets.region_at` / `planets.theme(surface, x, y)`;
   Nauvis core ~62 tiles, east Fulgora, south Gleba, west Vulcanus, north
   Aquilo, wandering borders).
2. A bigger, animated, detailed rocket-chute structure meant for the rocket
   silo opening; supports a bigger ceiling radius; a tech that must be
   researched before the rocket silo; placing a silo elsewhere fails with
   exactly: "Rocket silo can only be placed inside of a rocket chute structure".
3. Fulgora: lightning only where hidden ceiling holes let sunlight in (owner
   of this: the orchestrator, `scripts/v2/skylights.lua`).
4. Vulcanus: the demolisher must not mine rocks for the player (no free
   mining), must not die from rocks or collapses, must not expose map beyond
   already-open cave. It comes in from anywhere through the rock boundary,
   shows part of itself while destroying everything in its way, exits through
   another rock boundary: from black void, back into black void.
5. Same for Gleba creatures (pentapods and "spider thingies").
6. Gameplay must be challenging: Fulgora needs enemies.
7. Noise: mining and factory activity makes noise that attracts enemies;
   efficiency makes machines quieter (orchestrator owns `scripts/v2/noise.lua`).
8. Lava spills: limited BFS (8-12 tiles), slow, with warning, and a way to
   clean up / recover ore (orchestrator).
9. Wall tiers gated by planet techs and planet materials, new Blender models.
10. Videos with game sound.
11. If the demolisher spec is impossible, a custom demolisher-like enemy with
    a proper Blender model with segments and joints is welcome.
12. Don't be shy making new Blender models for enemies and structures.
13. Blender models must be **extremely detailed and high quality with proper
    textures**, with sprites for every angle the way Factorio wants them.

## Where things are

- Worktree: `/home/shobhitg/src/mods/diggy-sa-v2` (branch
  `spike/space-age-v2`). Never commit, push, stash or switch branches.
- Factorio 2.1.25: `~/factorio-2.1/bin/x64/factorio`; data in
  `~/factorio-2.1/data/{base,space-age,...}` (read vanilla prototypes and
  sounds there); API docs as JSON: `~/factorio-2.1/doc-html/runtime-api.json`
  and `prototype-api.json` (grep them; never guess an API).
- Blender 5.3.1 headless: `/home/shobhitg/.local/bin/blender -b -P script.py -- args`.
  GPU Cycles (OptiX) on an RTX card with ~90 GB VRAM free. Reference style of
  the previous round (camera, oblique stretch, shadow catcher):
  `/home/shobhitg/src/mods/diggy/dev/spikes/space-age-mocks/blender/assets.py`
  and `post.py`. That round's models were judged "not interesting enough":
  go far beyond them.
- Media root (durable, the owner keeps everything): `/data/src/mts-promo-media/diggy-space-age-v2/<your-feature>/`
  (renders, contact sheets, screenshots, videos, notes).

## How the mod is wired for v2 (use these seams; do not edit others' files)

- **Events**: `scripts/lib/bus.lua`. Write `scripts/v2/<feature>.lua` that
  returns a table with `register(bus)`; inside, call
  `bus.on(defines.events.X, fn, filters?)`, `bus.nth(n, fn)`, `bus.tick(fn)`,
  `bus.init(fn)` (storage setup; idempotent, runs on init and config change),
  `bus.remote(name, fn)` (functions land in remote interface `diggy-v2`).
  Then add your module name to `MODULES` in `scripts/v2/modules.lua` (one
  line). Never call `script.on_event`/`on_nth_tick` directly.
- **Prototypes**: `prototypes/v2/<feature>.lua`, plus one line in `FILES` of
  `prototypes/v2/init.lua`. Guard Space Age content with `if mods["space-age"]`.
  The mod must still load without Space Age.
- **Graphics**: `graphics/v2/<feature>/...` → `__diggy__/graphics/v2/<feature>/...`.
- **Ceiling supports**: one row in `scripts/lib/support_table.lua`
  (strength multiple, reach bonus; total reach is capped at 10).
- **Collapse immunity**: `require("scripts.collapse").SPARED_NAMES[name] = true`
  from your module's main chunk: collapses never crush those entities.
- **Regions**: `require("scripts.planets").region_at(x, y, seed)` gives
  `nil` (Nauvis core), "vulcanus", "fulgora", "gleba", "aquilo";
  `planets.theme(surface, x, y)` gives the theme table (wall rock name, floor
  tiles...). Diggy surfaces: `planets.is_diggy(surface)`.
- **Locale**: plain-string `localised_name`/`localised_description` are fine
  in the spike, or your own `locale/en/v2-<feature>.cfg`.
- **Enemy hook for the noise system**: an enemy module exports
  `M.summon(surface, position, intensity)` (intensity 1..3), which starts an
  encounter near `position` if it can and returns true. Also expose it as a
  remote `bus.remote("summon_<feature>", function(surface_index, x, y, intensity) ... end)`.
- **Demo hook for filming**: expose `bus.remote("demo_<feature>", function(player_index, variant) ... end)`
  that builds a self-contained demo scene around the player (clear area, build
  props, start the action), so the orchestrator can re-film it later.
- Who owns what (don't touch other owners' files; if you need a change there,
  say so in your report):
  - orchestrator: `control.lua`, `scripts/planets.lua`, `scripts/world.lua`,
    `scripts/lava.lua`, `scripts/v2/skylights.lua`, `scripts/v2/noise.lua`,
    `scripts/v2/lava2.lua`, `scripts/lib/*` (except adding rows to
    `support_table.lua`), `scripts/collapse.lua` (except `SPARED_NAMES`).
  - chute agent: `scripts/chute.lua`, `scripts/v2/chute*.lua`,
    `prototypes/v2/chute*.lua`, `graphics/v2/chute/`, and the old
    `diggy-chute` block in `prototypes/planets.lua` (may delete it).
  - wyrm agent: `scripts/v2/crosser.lua`, `scripts/v2/wyrm*.lua`,
    `prototypes/v2/wyrm*.lua`, `graphics/v2/wyrm/`.
  - gleba agent: `scripts/v2/gleba*.lua`, `prototypes/v2/gleba*.lua`,
    `graphics/v2/gleba/` (reads `crosser.lua`, may ask for changes).
  - walls agent: `scripts/v2/walls*.lua`, `prototypes/v2/walls*.lua`,
    `graphics/v2/walls/`.
  - fulgora agent: `scripts/v2/fulgora*.lua`, `prototypes/v2/fulgora*.lua`,
    `graphics/v2/fulgora/`.
  Shared one-line lists (`modules.lua`, `prototypes/v2/init.lua`,
  `support_table.lua`): re-read right before editing, add only your line.

## Factorio rules learned the hard way

- Lua 5.2: no `//`, no `~`/`>>` (use `bit32`), no `goto` games. No `require`
  outside the main chunk. Deterministic only: no `os.*`, no `math.random`
  without `game.create_random_generator`; prefer `scripts/lib/hash.lua`
  (`hash.roll(seed, x, y, stream)`). All state in `storage`. Multiplayer-safe.
- Render colours are premultiplied alpha. `LuaEntity.active` is read-only;
  use `disabled_by_script`. Event filters reject unknown entity names: guard
  with `prototypes.entity[name]`. Mods can't write another mod's runtime
  settings at runtime.
- Sprite conventions: 64 px per tile at high-res with `scale = 0.5`; Factorio's
  look is an orthographic camera tilted so the ground plane is stretched
  √2 vertically relative to a 45° render (see `assets.py`'s `render()` and
  `post.py`). Orientation 0 = north, clockwise. RotatedSprite /
  RotatedAnimation sheet order and `line_length` / `direction_count` /
  `frame_count` rules: read them in `prototype-api.json` before laying out a
  sheet. Keep any single sheet ≤ 4096 px per side (split with `stripes` or
  `filenames` + `lines_per_file`). Shadows: separate `draw_as_shadow` layers
  are best; a baked shadow from the shadow catcher is acceptable for scripted
  render objects.
- Directions: render every angle Factorio needs (units: 16 or 32
  directions; rotated sprites for script-drawn segments: 32 or 64). Rotate the
  model, not the camera, so the light stays fixed (top-left sun, like
  vanilla).
- Quality bar for models: real modelling (bevels, subdivision, greebles,
  panel lines, bolts, cables, wear), procedural PBR materials (noise/voronoi
  colour variation, roughness variation, bump/normal detail, edge wear via
  pointiness or AO, dirt in crevices, emissive glows where it fits). 128+
  samples with denoise. Make a contact sheet PNG of every sprite set and look
  at it yourself before using it. Iterate until it looks like it belongs in
  Space Age.
- Vanilla sounds are fine to use (`__space-age__/sound/...`,
  `__base__/sound/...`): look in `~/factorio-2.1/data/*/sound/`.

## Testing and filming (mandatory rules)

- Waiting on a background job: wait on its process id (`while kill -0 $PID; do sleep 5; done`), never on `until ! pgrep -f "<text>"`: pgrep -f matches the waiting shell's own command line, so such loops never end (it happened twice in this spike). If you must match by name, write the pattern so it can't match itself, e.g. `"[b]lender -b -P"`.

- Load the `factorio-client-testing` skill before launching Factorio. Its
  rules apply: private Xvfb display only, never the user's desktop or
  `~/.factorio`, runners decide pass/fail, clean up what you start.
- Leave two cores free: prefix heavy commands (Factorio, Blender, ffmpeg)
  with `taskset -c 2-31`; ffmpeg `-threads 28` at most.
- Before every graphical client: `free -m`; do not launch if under 8 GB of
  RAM would remain (a client at high quality takes ~3 GB). Stop it as soon as
  you're done.
- Headless smoke test (must pass before you report):
  `HARNESS_RUN=.run/t-<feature> dev/run-tests.sh base space-age`.
- Graphical client with sound: `dev/spikes/space-age-v2/rig.sh` (read its
  header). Use your own rig name (= your feature). `rig.sh start <feature>`,
  `rig.sh lua <feature> '<lua>'`, `rig.sh snap ...` (game screenshot),
  `rig.sh record <feature> <secs> <out.mp4>` (realtime video + game audio),
  `rig.sh stop <feature>`. The world it creates is a fresh Diggy Nauvis with
  the organic regions, player at 0,0. Use `game.player.teleport` /
  `remote.call("diggy-dev", ...)` (see control.lua) and your demo remote.
  The first `/c` command of a session needs repeating (achievements prompt):
  `rig.sh lua` handles it.
- Every screenshot and video has ALT mode on:
  `game.player.game_view_settings.show_entity_info = true`; check one frame
  per session visually. For films hide the GUI:
  `local s = game.player.game_view_settings; s.show_controller_gui=false;
  s.show_minimap=false; s.show_research_info=false; s.show_side_menu=false;
  s.show_quickbar=false; s.show_shortcut_bar=false; s.show_alert_gui=false`
  and `game.player.clear_console()`; zoom with `game.player.zoom = 0.6`.
  Make sure the sound you want is audible in the recording (check with
  `ffmpeg -i x.mp4 -af volumedetect -f null -`), and watch a few frames.
- Films: 15-40 s, 1280x720, one clear idea each, with the action happening on
  screen. Put them in your media folder with a one-line caption each in
  `captions.txt`.

## Your report (final message)

What you built (files), how it works in 5-10 lines, remote calls to demo it,
media produced (paths + captions), test results (smoke test output), known
gaps, and anything you need from the orchestrator. No commits.
