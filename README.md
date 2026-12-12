# RPG World

A 3D, single-player, exploration-heavy RPG prototype in **Godot 4.6**. World
first, game second: the map is built to be explored *and reshaped*. Players dig
trenches, level ground and build, limited by an economy rather than hard rules.

See [`docs/PLAN.md`](docs/PLAN.md) for the plan and the design decisions so far.

## Running it

1. Install Godot 4.6 (standard build, not .NET).
2. In the project manager, **Import** this folder (`project.godot`), then press **F5**.

| Input | Action |
| --- | --- |
| WASD / mouse | Move / look (third person) |
| Shift / Space | Sprint / jump |
| 1 · 2 · 3 · 4 | Dig · Raise · Flatten · Build |
| Left mouse | Use tool (hold for terrain tools) |
| Mouse wheel | Brush size |
| T / R | Build mode: next building / rotate |
| F5 / F9 | Save / load |
| Esc | Release / capture mouse |

Trees and grass clear wherever you dig or build. A navigation mesh for future
NPCs re-bakes in the background after each edit: to see it, turn on
**Debug > Visible Navigation** in the editor before running.

Walls you dig or raise are capped at 40°, so you can always walk back out
(the player handles 45°). Deeper holes therefore have to be wider; the HUD says
so when you hit the limit. NPCs' navmesh climbs only 35°, so deep trenches still
stop them while shallow ditches don't. Ground that's already steeper than 40°
can't be cut into. Building pads are exempt: foundations act as retaining walls.

Digging gives **soil** (m³), and raising or filling ground spends it. Flatten
levels to the height where you started the stroke. Buildings cost **stone** and
level the ground under them. The obelisk sits in a protected zone, so you can't
dig or build there.

## Tests

```bash
godot --headless --path . --import          # first time: builds the class cache
godot --headless --path . -s tests/run_tests.gd
```

The tests check soil accounting, dig/raise limits, flattening, protected zones,
seamless chunk borders, collision following edits, the 40° wall limit (and
walking out of a pit), vegetation clearing and
regrowing, navmesh chunks joining up and following edits (trenches cut paths,
buildings are carved out), building placement and locking, and a full
save/load round trip. CI runs them on every push.

`tests/screenshot.gd` renders the scene to PNG (needs a display or `xvfb-run`).

## Layout

```
scenes/            main.tscn (world), player.tscn
scripts/terrain/   TerrainWorld (heights, edits, soil, save data), TerrainChunk (mesh + collision)
scripts/player/    Player (third-person controller)
scripts/tools/     ToolController (aiming, dig/raise/flatten/build)
scripts/building/  BuildingPlacer (catalogue, validity, levelling, footprint locks)
scripts/economy/   Inventory
scripts/save/      SaveSystem (stores only what changed)
scripts/world/     main, ProtectedZone, InputSetup (default key bindings),
                   Vegetation (grass/trees per chunk), TerrainNavigation (navmesh per chunk)
scripts/ui/        HUD
tests/             headless test suite, screenshot tool
```

## How the terrain works

One global height grid (1 m spacing), split into 32 m chunks. Each chunk has an
`ArrayMesh` and a `HeightMapShape3D`. Heights come in two layers:

- **base**: the authored world. It's noise plus an island shape for now; set
  `heightmap_image` on the Terrain node to use a sculpted heightmap instead.
- **delta**: the player's edits. Only chunks with edits are saved.

Every edit goes through one place (`TerrainWorld._commit`). That function clamps
to the dig and raise limits, scales the fill to the soil the player can afford,
and rebuilds only the chunks it touched. It then emits `chunk_changed`, which
vegetation and navigation listen to; building footprint locks emit it too.

- **Vegetation** is derived, never saved: each chunk has a fixed, seeded list
  of candidate spots, and a plant shows only where the ground is unedited, not
  under a building, above the waterline and not too steep. Trees get trunk
  colliders.
- **Navigation** has one `NavigationRegion3D` per chunk. Each bakes from its own
  terrain plus a margin of its neighbours', clipped to the chunk
  (`filter_baking_aabb` + `border_size`), so chunk navmeshes meet edge to edge.
  Buildings and trunks are projected obstructions. A changed chunk re-bakes
  asynchronously after 0.4 s of quiet, so a held brush doesn't queue a bake
  every frame.
