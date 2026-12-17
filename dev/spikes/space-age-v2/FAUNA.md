# Round 3: the fauna, second pass (brief for every creature agent)

Read `BRIEF.md` in this folder first: the worktree, the rig, the harness rules,
the module seams and the report format all still apply. This file adds what
is new for the creature redesign. Date: 2026-12-16.

## What the user said (their words, lightly trimmed)

> I think the enemies are interesting, but could have more beauty to them.
> Like their models feel AI made. I want you to take a 2nd stab at the enemies
> models and looks and effects. Imagine all these enemies could be packaged as
> a separate mod. So put a lot more effort in them. Plus they aren't fancy in
> colors. They need to have other effect animations around them, like pulsing
> or lightning, or thumping, etc. Come up with creativity here.
> The enemies should have their own distinct passive and aggressive sound:
> passive sounds they make in general, an aggressive sound when aggravated,
> and attack sounds too.
> All monsters shouldn't damage walls (or should ignore them) but damage
> everything else, so they can't trigger a collapse.

The six creatures: **Magma Wyrm** (Vulcanus), **Mire Stalker** and **Mire
Skitterer** (Gleba), **Scrap Mimic**, **Scrap Skitter** and **Arc Wraith**
(Fulgora). Their behaviour (crossing out of the void, no rock mining, no
dying to collapses, no revealing map) stays; this round is about how they
look, move, glow and sound, and about walls.

## The quality bar

The first pass read as "procedural primitives": tubes, spheres and noise
textures, muted colours, no life around them. This time:

- **Design before modelling.** Write a short design sheet first (in your
  media folder, `v3/design.md`): silhouette sketches in words, a palette of
  2 to 3 main colours plus one emissive accent, what makes it read at a
  glance, and how its passive and aggressive states differ visually. Each
  creature needs a signature feature you can name in one line.
- **Shaped, not assembled.** Sculpted or carefully modelled forms with
  overlapping plates, tapering limbs, asymmetry and wear; no visible
  primitive seams. Use modifiers (subdivision, displace with authored
  masks, bevel), proper UVs or well-chosen procedural masks, roughness and
  normal detail at the scale the sprite actually shows.
- **Colour.** Rich, planet-true palettes with value contrast: Vulcanus
  obsidian, ember orange and sulphur yellow; Gleba wet greens, bruised
  purples, bioluminescent cyan or pink; Fulgora rust, painted scrap blues and
  reds, electric violet and white-blue. Emission maps on the accent parts so
  they glow in the dark of the cave.
- **Lighting and projection like Factorio.** Match the vanilla sprite
  camera and key light (compare in game: put your creature next to the
  vanilla enemy of its planet, the demolisher, the pentapods, a biter, at
  zoom 1 and zoom 2, and screenshot both). The bar: it belongs next to the
  vanilla Space Age enemies at the same finish.
- **Iterate on evidence.** Contact sheets of every direction and frame,
  in-game screenshots at zoom 1 and 2 on the region's floor, compared side
  by side with the vanilla enemy. Do at least three render, look, fix rounds.
  Keep every round's sheets in `v3/` (the user asks for earlier versions
  later).

## Effects (required)

Each creature gets at least two effect layers that live around it, and its
aggressive state must look different from its passive one. Ideas, pick and
invent: pulsing emissive veins synced to a light (draw_light with changing
intensity), heat shimmer and ember particles (Vulcanus), spore puffs and
bioluminescent ripples on the floor (Gleba), arcing lightning between its
own parts and to nearby metal (Fulgora), ground-thump shockwave rings and
dust on footfalls, trails, a warning glow before it strikes, a death effect
worth watching. Use animations and sprites with proper blend modes, render
objects (`rendering.draw_animation`, `draw_light`, `draw_sprite` with
`color`), trivial smoke or particle prototypes and explosions. Keep script
cost small: per-tick work only while the creature is out, and draw ahead
with time_to_live rather than every tick where you can.

## Sound (contract)

The sound agent builds the voices; you wire them. The names are fixed:

- `prototypes/v2/fauna_sounds.lua` returns `FS[creature][kind]`
  (SoundDefinitions for unit prototypes) and defines the sound prototypes
  `diggy-fauna-<creature>-<kind>` for scripts. Creatures: `wyrm`,
  `stalker`, `skitterer`, `mimic`, `scrapskitter`, `wraith`. Kinds: `idle`,
  `aggro`, `attack`, `death`. Until the real files land they fall back to
  vanilla biter sounds, so wire them now.
- Play `idle` now and then while the creature is out and calm (every 4 to 10 s,
  varied), `aggro` once when it notices a target or is first hurt (and again
  now and then while hunting), `attack` on every bite, stomp, zap or slam,
  `death` on death. Real units: put them in the prototype
  (`attack_parameters.sound`, `dying_sound`, `working_sound` or ambient).
  Scripted creatures: `surface.play_sound{path=..., position=...}`.
- Do not edit `fauna_sounds.lua`; tell the sound agent (or me) what you need.

## Walls (contract)

Never use an engine `chain` delivery (chain-active-trigger): its jumps ignore
trigger target masks and visibly arc onto walls. Script the hops (the Arc
Wraith does: one timer per strike, at most 3 bolts). The seam check rejects it.

`prototypes/v2/fauna_damage.lua` adds the damage type **`diggy-fauna`**;
every wall, gate and ceiling support resists it 100% (data-final-fixes).
All your creatures' damage must be of that type: unit attacks
(`damage = {amount = n, type = "diggy-fauna"}`, also inside streams,
projectiles and explosions they create), and scripted hits
(`entity.damage(n, "enemy", "diggy-fauna", cause)`). So they wreck machines,
belts, turrets, poles and players, but a wall or pillar in their way only
gets gnawed harmlessly. Prefer AI that goes around or past walls to the
next target (`distraction` settings, attack-area commands on targets that
are not walls) over chewing on a wall forever. Check it in game: a creature
next to a wall line and a pillar, both stay at full health, nothing
collapses.

## Packaging as its own mod one day

Keep each creature self-contained so it could move to a general Space Age fauna
mod: its graphics in `graphics/v2/<creature>/`, prototypes in its own
`prototypes/v2/` file, script in its own `scripts/v2/` file(s), the shared
crossing engine (`scripts/v2/crosser.lua`) as the only shared code besides
`fauna_sounds` and `fauna_damage`. Every place that touches Diggy itself
(region lookup, support list, collapse immunity, noise summons) goes through
one small adapter section at the top of the creature's script, listed in
your notes.

## Roles: wave, flyer and boss per region (added after round 3)

The user: "for each biome make two types of enemies, one smaller, usually
used for wave attacks; the other boss-like, usually comes alone but can also
be in waves as progression / noise increases." Then: "make it 3 types of
enemies, each biome should have an enemy that mostly flies."

| region | wave enemy | flyer | boss |
|---|---|---|---|
| Vulcanus | Cinder Mite (`cindermite`) | Emberwing (`emberwing`) | Magma Wyrm (`wyrm`) |
| Gleba | Mire Skitterer (`skitterer`) | Bloat Fly (`bloatfly`) | Mire Stalker (`stalker`) |
| Fulgora | Scrap Skitter (`scrapskitter`) | Arc Wraith (`wraith`) | Scrap Mimic (`mimic`, also still an ambush among scrap) |
| Aquilo | Rime Crawler (`rimecrawler`) | Shard Harrier (`shardharrier`) | Glacier Hulk (`glacierhulk`) |
| Nauvis core | vanilla biters | none | none (start area) |

Flyers: mostly airborne, they come down from the dark ceiling (not out of
the walls) and pass over walls, rock and pillars, so walls don't stop them;
turrets do (they must be targetable by ordinary turrets). They never land on
or damage walls, supports or rock (diggy-fauna damage only), never reveal map
or chart, and never fly off into unopened void for long: they stay over open
cave around their target and leave back up into the ceiling dark.

Each region module registers its summoners in `scripts/lib/fauna.lua`
(`fauna.register(region, {wave = fn(surface, pos, size) -> count, flyer =
fn(surface, pos, size) -> count, boss = fn(surface, pos, tier) -> started})`)
from its `register(bus)`; where one region's creatures live in several
modules, the orchestrator does the registration. The noise director decides
wave size, flyer share, boss chance and escorts from the zone's noise and the
enemy evolution; summoners only make what they are asked for. Sound keys for
every creature already exist in `fauna_sounds.lua` (placeholders until the
sound agent delivers).

## Round 6: shiny, angle-shifting colour (all twelve creatures)

The user: "I generally prefer all enemies to be relatively easily visible and
shiny. Choose effects from iridescence, goniochromism, neochrome, oil-slick,
pearlescent, colour-shift, chameleon, holographic, such that each angle shows
a different shiny colour based on the theme. Make every enemy group follow a
different pattern, whatever makes sense for them as enemies and for their
planet."

How: real angle-dependent shading, not painted gradients. Blender 5.3's
Principled BSDF has **Thin Film Thickness / Thin Film IOR** (thin-film
interference: the hue shifts with the viewing angle); vary the thickness
across the body with a noise or curvature mask so colours sweep over curved
shells, and use Layer Weight / Fresnel driven ramps for pearlescent and
holographic looks. Because each sprite direction is rendered from a different
angle, each facing then genuinely shows different colours, and curved
surfaces show a sweep within a single frame. Keep each creature's glow and
emissive accents; the sheen goes on the hard surfaces.

| family | effect | palette sweep |
|---|---|---|
| Vulcanus (Cinder Mite, Emberwing, Magma Wyrm) | rainbow obsidian + heat-tint goniochrome | glassy black with a thin-film sheen gold -> magenta -> blue-violet; hard plates and edges in temper colours (straw, bronze, purple, steel blue) like heat-tinted metal; magma glow unchanged |
| Gleba (Mire Skitterer, Bloat Fly, Mire Stalker) | jewel-beetle chameleon + oil-slick | chitin with structural colour emerald -> teal -> violet -> copper; wet membranes and the stalker's shell carry an oil-slick sheen; bioluminescence unchanged |
| Fulgora (Scrap Skitter, Arc Wraith, Scrap Mimic) | holographic + neochrome | holographic foil diffraction across the painted scrap panels (full-spectrum sweep per angle), neochrome (rainbow anodised) metal on legs, claws and bolts; the wraith's bell as holographic glass with a prismatic rim |
| Aquilo (Rime Crawler, Shard Harrier, Glacier Hulk) | pearlescent + opal | mother-of-pearl shells (soft pink, mint, lavender sheen), opal play-of-colour flashes inside crystals and ice, prismatic dispersion on ice edges; cyan / violet glow unchanged |

Readability rules: bright specular highlights and rim light, saturated
sheen, clear value contrast against the planet's floor by day and at dusk
(check both at zoom 1 and 2). The calm and aggressive looks stay distinct.

Evidence required: a contact sheet of all directions of one pose per
creature showing the hue genuinely changing with direction, plus in-game
comparison stills (before/after, beside the vanilla enemies). Budgets and
script cost are unchanged (this is art only); keep every previous round's
renders.

## Round 7: they get faster when mad (all creatures); the wyrm burns lava red

The user: "Generally, for all the enemies, they become scarier if the speed at
which they attack you increases a little bit, a tiny bit, when they get mad."
And for the Magma Wyrm: "whenever it's angry and aggroed its veins should
glow closer to lava red instead of orange or gold."

- **Mad means the aggressive / hunting state** each creature already has.
  When mad: attack cooldown about 12% shorter (x 0.88) and movement about 8%
  faster than calm, nothing more (a tiny bit, as asked). Where a creature
  already has calm and aggressive twin prototypes, set the numbers on the
  aggressive twin. Where it has only one prototype (or the calm one never
  attacks), add the twin and swap at the moment it turns hostile, where your
  script already notices that (AI command completion, warcry, first hit,
  attack start); no new event handlers, no per-tick work. Scripted attackers
  (the wyrm's bites, the stalker's stomps if scripted, the hulk's pound
  timing) shorten their own interval the same way.
- **Show the anger, a little (the user, after the above): "A little bit of
  visual change to represent how mad they are is a good idea in general."**
  On top of today's calm/aggressive difference, the mad state should read as
  angrier at a glance: glow a notch hotter and brighter, its pulse faster,
  and one small family-fitting cue (Vulcanus: more embers and heat haze;
  Gleba: spores puffing and the glow flickering; Fulgora: more sparks
  crackling over the plates; Aquilo: frost mist and glints bursting off the
  crystals). Subtle, not a costume change. Prototype-level: the aggressive
  twin's glow tint, animation speed and stateless or working visualisations;
  no per-tick script.
- **Magma Wyrm:** calm veins dim amber-orange; hunting veins deep lava red, a
  saturated crimson-red with a bright core, instead of yellow-white or gold.
  Embers, light and the heat bloom follow the same red when hunting.

## Round 8: the sound shows the mood

The user: "Do you think the sounds should also indicate the degree of
passive/anger/madness an enemy is at?" Agreed as a calm/mad switch (a
graded scale would need per-creature state in script, which costs CPU).

- **Calm:** the idle voice is 15 % quieter and 6 % lower (a quarter was near-silent in game)
  (`FS[c].idle` is already shaded), every 6 to 8 s.
- **Turning mad:** the aggro call, once (unit `warcry`, or the script that
  swaps to the mad twin).
- **Mad:** the mad twin's `working_sound` is `FS.voice(c, true)`: the
  creature's seamless agitated loop (`<c>_agitated_*.ogg`). Until that
  file exists, it falls back to the idle at 12 % higher pitch and full
  volume, about every 2.5 s. Loops play at 0.92 (raised 3 dB after the first film, where the bites covered them). Attacks use `FS[c].attack_mad` (6 % higher).
- **Boss tell:** wyrm, stalker, mimic and glacier hulk play
  `diggy-fauna-<c>-tell` as they break out (crosser warning, walker
  warning, the mimic heap's `preparing_sound`, hulk warning), audible
  from 3x as far.
- All prototype settings; the only script changes are which sound name an
  existing call plays. No new handlers, no new per-tick work.

## CPU: the hard constraint (added after the user's follow-up)

The mod runs under MTS with often 8 actively playing teams and 12 inactive
teams that still have bases, all on one server. Every script cost is
multiplied by that, so:

- **No runtime filtering where a prototype can do it.** No
  `on_entity_damaged` handlers, no per-hit Lua, no per-entity scans. Put
  behaviour in prototypes: damage types and resistances, trigger target
  masks, unit AI settings, `working_sound`/`ambient_sounds`, animations with
  `animation_speed`, working visualisations, light in the sprite's
  `draw_as_light` layer, `created_effect`, explosions and trivial smoke from
  triggers. Script only what the engine cannot express.
- **Idle is free.** With no creature out, your handlers must cost nothing:
  no per-tick work; on_nth_tick only for genuinely rare checks; early-return
  before any API call.
- **Out of sight is cheap.** Effects that only look nice (render objects,
  lights, extra particles) are drawn only within about a screen of a
  connected player; nothing visual is updated for inactive teams' bases.
  Prefer one long-lived animated render object over many short-lived ones,
  and never update render objects every tick if an animation can do it.
- **Bounded work per tick.** Anything that walks lists does a fixed budget
  per call, round-robin, so it doesn't grow with the number of teams.
- Measure: the bus has a profiler (`remote.call("diggy-v2", "bus_profile",
  ticks)` logs `BUS_PROF <module> calls=n Duration` per module; see
  `PERF.md` and `perf-run.sh`). Report your module's ms per 3600 ticks with
  nothing out and with one creature out.

## Budgets

- Video memory: at most about 120 MB per creature at high graphics, all
  sheets together (measure it: sum of sprite sheet sizes in RGBA). The old
  Gleba stalker alone took about 350 MB; fewer, better frames beat many
  frames. 16 directions are enough for walkers; segments may need more.
- Script: no new per-tick cost while no creature is out.
- GPU: Blender on the RTX card is fine (Basalt is not running); three agents
  render at the same time, so keep each Blender job's samples sensible and
  don't hold the GPU with idle sessions.
- Run heavy jobs with `taskset -c 2-31`. Before each Factorio client:
  `free -m`; stop launching if under 8 GB would remain.

## Media

New takes go to your creature folder's `v3/` subfolder under
`/data/src/mts-promo-media/diggy-space-age-v2/`, old takes stay where they
are. Videos with game sound and ALT mode on (BRIEF.md has the rig and the
checks). Required: a close-up of each creature passive then aggressive (so
the effects and sounds both show), its attack on buildings next to an
intact wall line, and a vanilla-comparison still. Captions in
`v3/captions.txt`. Use a unique rig name.

## Report

As in BRIEF.md, plus: the design sheet's one-line signature per creature,
video memory per creature (measured), the effects list, how walls were
checked, the adapter seam for packaging, and anything that still falls
short of the bar (be honest; the user will look closely).
