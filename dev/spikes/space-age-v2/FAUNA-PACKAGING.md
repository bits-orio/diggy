# Packaging the fauna as its own mod (not cave-specific)

> **Done 2026-12-16.** The creatures are now the mod **Alien Wildlife
> Enemies (AWE)**, `alien-wildlife-enemies`, in
> `~/src/mods/alien-wildlife-enemies` (its README has the host contract).
> Diggy depends on it optionally (`"? alien-wildlife-enemies"`). Names
> below are the plan's; as built: prefix `awe-`, damage type
> `awe-wildlife`, target type `awe-protected`, mod-data `awe-host-rules`
> (Diggy's: `prototypes/v2/awe_host_rules.lua`), host remote `awe-host`
> (Diggy's: `scripts/v2/awe_host.lua`), public remote `awe`, dev remote
> `awe-dev`. Diggy's collapses spare every `awe-` entity
> (`collapse.spared`). The cave filming scenes are thin wrappers in
> `scripts/v2/fauna_demo.lua` that carve a pocket and call `awe-dev`.
> `fauna-seam-check.sh` became AWE's `dev/seam-check.sh` and Diggy's
> `dev/awe-split-check.sh`. Without AWE, Diggy's noise director sends
> biters everywhere and suggests AWE once per save.

The user: "plan for all the enemies to be packaged as a separate mod. It
doesn't have to be a separate mod yet, but code it such that it can be
extracted easily." Then: "does it have to be branded as cave related at all?
Such enemies could be used in any Factorio Space Age game. Only thing we need
to provide is some kind of interface by which it could be told what kind of
entities shouldn't be damaged or targeted, or alternatively what to aim for."

So: a general **Space Age fauna** mod (name to be chosen; no "cave" in it):
three enemies per planet (wave, flyer, boss) that work in any Space Age game.
Diggy is one *host* that customises where they come from and what they leave
alone. With no host, the fauna mod runs on its own defaults.

## What the fauna mod contains

- Creatures and their summoners: `scripts/v2/{wyrm,gleba*,fulgora*,cinder*,emberwing*,aquilo*}.lua`
- The crossing engine `scripts/v2/crosser.lua` (bosses that pass through)
- The registry `scripts/lib/fauna.lua` (wave / flyer / boss per planet)
- Generic libs (copied): `scripts/lib/{bus,hash,simplex,eyes}.lua`
- Prototypes: creature files, `fauna_sounds.lua`, `fauna_damage*.lua`;
  graphics `graphics/v2/<creature>/`; sounds `sound/v2/fauna/`; Blender
  sources `dev/spikes/space-age-v2/blender/<creature>/`
- A default host (`fauna_host.lua` replacement, see below) and a default
  director for games without a host.

Stays in Diggy: regions, rock, collapse, caverns, the noise director,
Diggy's `fauna_host.lua` implementation, its rules file
`prototypes/v2/fauna_host_data.lua`, and the `*_demo.lua` filming code.

## The interface a host provides (all optional)

**Data stage, "don't hurt / aim for" rules.** Any mod publishes one or more
`mod-data` prototypes with `data_type = "fauna-host-rules"`; the fauna mod
merges all of them (`fauna_damage_final.lua`). Fields:

| field | meaning |
|---|---|
| `protected_types` | entity types never damaged or targeted (default: wall, gate) |
| `protected_names` | entity names never damaged or targeted |
| `unharmed_prefixes` | simple-entity name prefixes immune to fauna damage only (Diggy's rock) |
| `preferred_types` | what to aim for first, in order |

How it is enforced, with zero runtime cost: protected entities get their own
trigger target type (`fauna-protected`), every enemy attack trigger (units,
worms, pentapods, and what they fire) targets only the other types (melee
made a tiny area hit, since direct hits ignore masks), and the fauna's own
damage type is resisted 100% by protected entities.

**Runtime, the host functions** (`scripts/v2/fauna_host.lua` today, a remote
interface `fauna-host` after the split; hot ones stay local):

| function | Diggy's answer | default (no host) |
|---|---|---|
| `is_open(surface, x, y)` *hot* | open cave floor | walkable land tile |
| `region(surface, x, y)` | planet region on the cave surface | `surface.planet.name` |
| `too_shallow(surface, x, y)` | inside the Nauvis start area | within N tiles of spawn |
| `emerge_point(surface, near, how, min_r, max_r)` | wall: the foot of a rock face; ceiling: open floor (flyers drop) | out of players' sight on land; flyers from the map's edge |
| `pick_target(surface, pos, r, force)` | preferred types from the rules, else the nearest military target | same, from the merged rules |
| `rock_names()`, `spare(name)`, `is_spared`, `find_pool`, `carve`, `open_blob` | Diggy specifics (collapse immunity, demo carving) | no-ops |

**Runtime, the summoners** the fauna mod exposes (`scripts/lib/fauna.lua`
today, remote interface `fauna` after the split): `wave(region, si, x, y,
size)`, `flyer(region, si, x, y, size)`, `boss(region, si, x, y, tier)`.
Diggy's noise director calls them; a game without a host uses the fauna
mod's default director (pollution and evolution driven raids per planet).

## Rules for creature code (enforced before every test run)

`dev/spikes/space-age-v2/fauna-seam-check.sh` (in `PRE_TESTS`) fails if a
fauna file requires anything outside `scripts.v2.fauna_host`,
`scripts.v2.crosser`, its own modules, `scripts.lib.{hash,simplex,eyes,fauna,bus}`,
its prototypes or `util`, or touches `planets.`, `collapse.`, `world.`,
`mirror.`, `caverns.` or `support_table.` directly. New host needs go into
`fauna_host.lua` as a named function first. Spawn points come from
`host.emerge_point`, targets from `host.pick_target`.

## Still cave-shaped (to generalise at extraction)

- Creature modules that predate `emerge_point` find rock faces themselves
  (`gleba.edge_near`, Fulgora's `rock_face_spot`) and the crossing engine
  plans entry and exit through rock; at extraction these call
  `host.emerge_point` and the default host supplies open-world points.
- Prototype names, the damage type (`diggy-fauna`) and storage keys carry a
  `diggy-` prefix; the split renames them with a `migrations/*.json`.
- Diggy-specific behaviour (no rock mining, no map reveal, collapse
  immunity) is expressed through host functions and stays true in Diggy.

## Extraction checklist

1. New mod with the contents above; `space-age` dependency.
2. Default `fauna_host.lua` (open world) in the fauna mod; Diggy registers
   its implementation as the `fauna-host` remote and the fauna mod uses it
   when present (cold calls) while keeping hot calls local.
3. `scripts/lib/fauna.lua` becomes the `fauna` remote; default director in
   the fauna mod, switched off when a host director registers.
4. Rename prototypes, damage type, mask; migration file.
5. Seam check (no Diggy names left), smoke tests of both mods, multiplayer
   join test with creatures out.
