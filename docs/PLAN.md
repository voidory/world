# Plan

## The game

A calm construction game about **interior and exterior design**. You're a
designer who travels between towns on one continuous island, finds clients,
takes commissions (rooms, houses, gardens) and trades along the way. Other
concerns can grow later, but design stays at the centre.

- **Exploration** is how you find work: clients, plots, shops, materials and
  styles. That's what justifies a detailed world.
- **Travel** is frequent and part of the game, so the countryside between
  towns matters, not just the towns.
- **Trade** feeds design rather than being a separate economy game
  (proposal): each town makes what its land gives (timber from forest towns,
  stone from the hills, clay and brick by rivers, goods by the harbour), and
  carrying materials and furniture between towns is how you afford a brief.
- **Each town has its own style** (proposal): its architecture, furniture
  and clients' taste follow its region, so travelling unlocks new styles.

## How we got here

The world came first, before the game was decided. Terrain, water,
streaming and editing are theme-neutral and carry over: terrain editing
becomes garden and plot work, the generator's rivers, coasts and biomes
choose where towns sit, and the navmesh is ready for clients and passers-by.

## Decisions so far

| Decision | Choice | Why |
| --- | --- | --- |
| Perspective | 3D, third person on foot; a separate build mode with its own camera (proposal) | Exploring on foot; a spring-arm camera doesn't work inside small rooms |
| World structure | One continuous island with several towns and countryside between | Travel and trade are part of the game |
| Scope | Solo developer, single player | |
| Engine | Godot 4.6 | Free, quick to iterate, good enough for a stylised 3D world |
| Art | Stylised / low-poly | 3D art is the bottleneck for a solo developer; CC0 packs (Kenney, Quaternius) |
| World size | Today 1 km (1025² heights at 1 m), streamed in 32 m chunks. Several towns need about 2–3 km (proposal) | Generation and streaming scale; distant buildings will need simplified versions |
| Player changes | Heightmap terraforming (dig trenches, level, fill) plus building. **No tunnels.** | Heightmap is enough; voxels would be a much heavier system |
| Limits | Commissions: you change only the plot or rooms you're hired for, within the client's budget. Soil is still conserved within a plot | Protected zones and footprint locks become "everything outside the commission" |
| Slopes | Edits can't make walls steeper than 40°; player walks 45°, NPC navmesh 35° | You can always walk out of what you dig; deep trenches still stop NPCs; deep holes must be wide, like real excavation |
| Terrain tech | Custom chunked heightmap for now | Full control of the edit layer and save format, and testable headless. Terrain3D is still an option for *authoring* |
| World source | Seeded generator (noise + erosion) writes `WorldData`; hand-sculpting goes on top | Quick to iterate on the whole island; hand work goes where it pays (sites, landmarks) |
| Water | Lakes and rivers are static surfaces from generation | Water that reacts to digging matters less in towns; garden ponds may still want it |

## Milestones

Done:

- **Editing pipeline**: dig, level, build, save, load; vegetation clearing,
  per-chunk navmesh re-baking, 40° wall limit.
- **World base**: generated island with erosion, lakes, rivers with water,
  biomes, spawn; chunk streaming.

Next, in the order proposed:

1. **Core loop prototype**: one client with a brief and budget, one house,
   a build mode (snapped walls, floors, doors, windows, a dozen furniture
   pieces, a camera that sees into rooms), and the client checking the
   result against the brief. This is the biggest unknown: it decides whether
   the game is fun and what plots and buildings towns must supply.
2. **Towns and roads**: grow the island, choose town sites from the terrain
   (river mouths, lake shores, confluences, hills), lay out roads with bridges
   between them, and mark each town's area and plots.
3. **One town properly**: streets, plots, building shells from modular kits,
   simplified distant buildings, a few clients. Two or three smaller villages after.
4. **Trade and travel**: regional goods and prices, carrying things between
   towns, faster ways to travel (cart, boat), whether there's fast travel.
5. **Vertical slice**: one town and its surroundings at final quality.

## Open questions

- **Setting**: modern, historical or fantasy? Decides the art kits more
  than anything else.
- **New builds or renovation?** Do commissions mostly renovate existing
  buildings, build new on empty plots, or both?
- **How players build**: snap pieces to a grid (walls, floors, roofs), or
  draw outlines that the game turns into walls?
- **How strict clients are**: a must-have checklist, a taste score that never
  fails you, or something between. Judging needs to recognise rooms (enclosed
  space, function from furniture, style), and what it can detect limits
  what briefs can ask for.
- **Scope**: one town done properly plus two or three villages to start, and
  more only when the generator and kits make them cheap.
- **Travel**: how the player gets around (on foot, cart, boat) and whether
  fast travel exists. Frequent travel needs to stay pleasant.
- Should water react to edits (garden ponds, channels)? Lower priority now.

- Ground already steeper than 40° can't be cut into. That's 5% of the
  generated island's land (mostly mountain flanks), up from under 0.5% on the
  old test island. Once there are sculpted cliffs, decide whether to keep that, or let
  cut slopes slump to 40° instead (soil slides down; more physical, but it
  changes ground the player didn't touch).

- No alpine biome appears at seed 2027 (the peak is 68 m, below the alpine
  line). Taller mountains bring back the steep-ground problem above; decide
  whether the island wants real high country.

## Known limits of the prototype

- The aim ray only hits terrain. Buildings block the view but can't be targeted.
- Raising ground under the player relies on physics to push them out.
- Placeholder catalogue (boxes); `BuildingPlacer.CATALOG` is where real scenes go.
- Nothing uses the navmesh yet: it's ready for the first NPC or creature.
- Plants regrow if ground is put back to exactly its original height (easy to
  do by refilling a hole). Fine for now; a growth timer would make it deliberate.
- The aim ray stops at tree trunks, so you can't dig right behind a tree.
- Water doesn't react to edits: digging a lake's shore doesn't drain it, and
  a trench beside a river stays dry. The player also walks along river and
  lake beds (no swimming yet).
- Where a river joins a lake its bed can step down steeply (under water).
- Chunk builds cost about 5 ms each on the dev container (mesh, collision,
  plants). One per frame is fine for walking; fast travel would want
  threaded builds.
