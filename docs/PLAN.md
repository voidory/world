# Plan

## Approach

Build the world before deciding what the game is about, but lock in the
decisions that shape a map first. The world gets built in layers, coarse to
fine, and detailed art comes last.

## Decisions so far

| Decision | Choice | Why |
| --- | --- | --- |
| Perspective | 3D, third person | Exploration-heavy |
| Scope | Solo developer, single player | |
| Engine | Godot 4.6 | Free, quick to iterate, good enough for a stylised 3D world |
| Art | Stylised / low-poly | 3D art is the bottleneck for a solo developer; CC0 packs (Kenney, Quaternius) |
| World size | Target 1–2 km across (prototype: 256 m) | Dense over huge; every site needs several states |
| Player changes | Heightmap terraforming (dig trenches, level, fill) plus building. **No tunnels.** | Heightmap is enough; voxels would be a much heavier system |
| Limits | Economy (soil is conserved: digging gives it, filling spends it; stone for buildings), protected zones, footprint locks | Changes stay meaningful; the authored world is protected |
| Slopes | Edits can't make walls steeper than 40°; player walks 45°, NPC navmesh 35° | You can always walk out of what you dig; deep trenches still stop NPCs; deep holes must be wide, like real excavation |
| Terrain tech | Custom chunked heightmap for now | Full control of the edit layer and save format, and testable headless. Terrain3D is still an option for *authoring* (export its heightmap into `heightmap_image`) |

## Milestones

1. **Movement**: walking, jumping and climbing over grey-box terrain feels good with no art. Decide how the player gets around (climbing? gliding? a mount?). *Status: basic controller in place; movement verbs not decided.*
2. **Editing pipeline**: dig, level, build, save, load all work end to end. *Status: done: mesh, collision, soil, buildings, saves, vegetation clearing, per-chunk navmesh re-baking, and a 40° limit on edited walls.*
3. **World layout**: sculpt a heightmap (Gaea, or noise plus erosion), add biomes, water and landmarks with long sightlines, and mark the protected zones.
4. **Sites, history, factions**: what used to be here, and why the land needs changing. Authored change sites (state swaps, variant choices) placed next to the free editing.
5. **Pick the game**: theme and stakes. Decide how to handle players building past cliffs and gates (current lean: allow it, but make it expensive).
6. **Vertical slice**: one region at final quality.

## Open questions

- Movement verbs (milestone 1). These shape how the terrain gets sculpted.
- Should water react to edits? Trenches that carry water (irrigation, moats,
  draining a marsh) would tie digging to the world, but simulating water is
  real work. Decide before milestone 4.
- Do buildings do anything yet (sightlines, storage, NPCs), or are they cosmetic?
  The design rule: every change should feed back into exploration.

- Ground already steeper than 40° can't be cut into (under 0.5% of the island
  today). Once there are sculpted cliffs, decide whether to keep that, or let
  cut slopes slump to 40° instead (soil slides down; more physical, but it
  changes ground the player didn't touch).

## Known limits of the prototype

- The aim ray only hits terrain. Buildings block the view but can't be targeted.
- Raising ground under the player relies on physics to push them out.
- Placeholder catalogue (boxes); `BuildingPlacer.CATALOG` is where real scenes go.
- Nothing uses the navmesh yet: it's ready for the first NPC or creature.
- Plants regrow if ground is put back to exactly its original height (easy to
  do by refilling a hole). Fine for now; a growth timer would make it deliberate.
- The aim ray stops at tree trunks, so you can't dig right behind a tree.
