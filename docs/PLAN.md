# Plan

## The game

A calm construction game about **interior and exterior design**. You're a
designer who travels between towns on one continuous island, finds clients,
takes commissions (rooms, houses, gardens) and trades along the way. Other
concerns can grow later, but design stays at the centre.

The game is **researched**: it teaches real interior (and some exterior)
design history through what clients ask for, what the catalogue offers and
short style notes. It starts in one period, the **Dutch Republic, c.
1650–1680**, the earliest period where furnishing a home is a rich design
problem with good sources (probate inventories, dolls' houses, genre
paintings, surviving houses). Other periods and regions come later, likely as
towns with their own styles.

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

Look development came next (`lookdev/`): the same Dutch room rendered flat,
stylised-realistic, toon and "toy" toon in Godot, with an Unreal 5 version
scripted for comparison. Toy toon won. Then a full mockup of one commission
(`lookdev/mockup.gd`, sources and review log in `lookdev/MOCKUP.md`) set the
design tone: a 1663 Amsterdam front room in five shots plus the build-mode
interface. Its tone is approved; polish continues in the milestones below.

## Decisions so far

| Decision | Choice | Why |
| --- | --- | --- |
| Perspective | 3D, third person on foot; a separate build mode with its own camera (proposal) | Exploring on foot; a spring-arm camera doesn't work inside small rooms |
| World structure | One continuous island with several towns and countryside between | Travel and trade are part of the game |
| Scope | Solo developer, single player | |
| Setting | Dutch Republic, c. 1650–1680, first; more periods and regions later | Earliest period that's fun to furnish, and well documented |
| Engine | Godot 4.6, Forward+ renderer | Compared against Unreal 5 in lookdev: for a stylised look Godot gets there, stays free and quick to iterate, and runs headless for tests. Forward+ is needed for VoxelGI, SSIL and volumetric fog, so the game needs a real GPU |
| Art direction | "Toy toon", like a high-end dolls' house: toon colour and banded direct light, tactile materials (clearcoat glints, velvet sheen, light through wax and leaves, clay micro-texture), bevelled furniture edges, silhouette-only ink lines, procedural surface detail | Detailed but not realistic; 17th-c. Dutch dolls' houses (Oortman, Brandt) make it fit the period |
| Lighting | Physically motivated light in a cartoon world: sun through windows, candles and fires with shadows; bounced light from runtime VoxelGI per house, re-baked when a build is committed (about 0.5 s on a software renderer) | "Realistic in the cartoon sense when you stand in it". SDFGI was too dark indoors; at most a few VoxelGI volumes are visible at once, which suits one house at a time |
| Build-mode view | Diorama: cut away everything above the room, high narrow lens (about 32°), depth of field, dark section caps on cut walls | Reads like a dolls' house; it's also where the materials show best |
| Houses in the world | Every job's house stands at a real address in the region; build mode opens over the region at its door (no scene change), and the street shows the house as the work left it. The town's other houses change with the period's taste over the years. Houses can be walked into at full scale as well as seen cut away. Houses are written as researched types with variants (plan, date, district; width, details, condition), facades put together from shared parts so taste drift is a change of data | The user's answers in the building-design round. One house (the merchant Mol's, on the Oude Kade) is the proof of concept |
| One look | Interiors move to the region's painterly look, build mode included (replacing "toy toon" for interiors once done; until then build mode draws the toy materials under the region's sun) | The user's answer in the same round |
| Interface | One neutral panel style for every town and period (`GameUI`): Instrument Sans, near-white panels that turn dark over a dark scene, one teal accent plus state colours that always carry a mark (✓ fine, ! allowed but unusual, ✕ not possible). Panels fold to their title; the interface scales with the window from a 1280×720 base. English for the interface, period terms only in the content (piece names, room names, notes) | The user's answers in the UI polish round: panels stay constant and readable whatever the setting; the teaching sits in the content, not the chrome. (Replaced the mockup's parchment-and-ink panels) |
| World map | One continuous, square map (16 × 16 km), with time flowing on it: the career's years move on, houses age, taste shifts on the same streets. The north half is the Dutch side, a fictional slice of Holland from the North Sea to the sandy uplands (dunes; the old dune ridges with Spaarnhem; the Grootmeer and the peat; Zijlmonde on the inland sea; a drained lake; the river Lecht with country houses; heath and village greens). A great river across the middle is the leeway where it meets the south: Brabant and Flanders over the 1648 border, sketched now and built later. Not an island | The user's answers in the map rounds: realism (towns of one region together with their landscape and countryside), smooth exploration, one continuous world with neighbours by land, Flanders/Brabant first, and a square map |
| Unlocking | Start in Zijlmonde and its farmland; reputation and connections open the rest: as the name spreads, clients further away send for you, and the barge or cart route to the next town or zone opens | Starts small, grows with the career; extends the reputation gates the districts already have |
| Travel | Walk in third person within unlocked areas; towing barge and cart between towns along real routes. No map-click teleport | Keeps the landscape in view between jobs |
| Rural building | Farmhouses first (house and barn under one roof, in the types of each zone); cottages, country houses and village buildings later | The user's choice for the first rural step |
| Terraforming | Kept, but only on plots the player owns or is working on, and it costs money | The user's answer: free shaping of your own ground, not of the whole region |
| Props | Modelled in Blender from Python (`tools/props/`), one documented function per researched piece; exported as glTF and re-shaded with the toy materials at load | No modelling experience needed to add or change a piece; bevels, turnings and mouldings beat the code-built mockup props |
| Region work | Yards and gardens first: raising and ditching farmyards, orchards, hay barracks, and classical country-house gardens, judged by goals read off the ground and the garden. Farmhouse interiors later | The user's choice for the region's first commissions; uses the works and plots that exist and teaches garden history |
| Town board | Inside Zijlmonde's town hall; the region is the game's hub and main scene | The user's choice: one career, one purse, one reputation |
| Region look | Painterly (after the Dutch landscape painters: low warm sun, wrapped light, olive greens, big skies, dark water) with as much surface detail as the shaders can draw; buildings from a scripted Blender kit, stand-ins at distance | The user's choice from a side-by-side of flat, toy and painterly (lookdev/outdoor_looks.jpg); the detail is what they saw improve most |
| Commissions | Full renovation in stages: furnish first (phase 1), then walls, doors, windows, finishes and fixtures (phase 2), then spec houses to sell (phase 3) | Answers to the pre-build questions |
| Placement | Grid (25 cm, quarter turns) or free (15° turns, backs up to walls), toggled with G | Both, by toggle |
| Renovation scope | The whole house, every storey, with stairs between them | Answer to the phase 2 questions |
| Walls | Partitions drawn freely on the 25 cm grid; party walls, facade and back wall fixed. A faint "period plan" shows how houses of the time were usually laid out, so following it or breaking from it is a choice. Deviations cost only when they defeat what the norm was for (light, a way through, heat); otherwise they are remarked on, not penalised | The user's answer: free walls plus a soft nudge towards the period's norm |
| Facade | Researched choices: gable type, decoration, window and door types, each dated and noted | Keeps the facade in period and teachable |
| Renovation client | A newly rich merchant buys an old house of c. 1600 and wants it brought up to the 1660s | The renovation then *is* the history lesson (the voorhuis shrinking for a side room, the best room moving upstairs, stepped gables giving way to neck gables, leaded cross windows to casements) |
| Judging | No pass/fail checklist: goals plus a taste fit, read as reactions in the client's voice; fee and reputation scale with satisfaction | A soft system that later carries taste drift |
| Taste drift | Taste follows the documented timeline of 1660–1680 (a curve per feature, sourced), with each district lagging the leading edge; sales nudge a district a little along the curve, capped, never off what the sources support. The year moves on two per job | The user's answer: history first, player nudges second |
| Places | Fictional towns and districts modelled on real ones (Zijlmonde on Amsterdam, Spaarnhem on Haarlem), each saying what it is modelled on | The user's answer; keeps the history honest without claiming real addresses |
| Spec houses | Bought on credit, renovated within a lender's allowance, sold unfurnished to the district's buyers, who offer by their means and the house's appeal; wait a season for other buyers while interest runs | Staging is modern, so furnishing stays with commissions. Credit at 4% from a fictional lender is an estimate to check; prices are game-scaled |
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
- **Look development**: four rendering styles compared, toy toon chosen;
  procedural materials with distance filtering; diorama camera.
- **Design-tone mockup**: one researched commission, five shots and the
  build-mode interface (`lookdev/mockup/`).

- **Core loop, phase 1 (furnishing)**: `scenes/prototype.tscn`. The
  widow's voorhuis as a diorama with a camera-following section cut;
  a 25-piece researched catalogue modelled in Blender; grid/free
  placement with wall, chimney-breast and host rules; the build-mode
  interface; the widow's visit with reactions in her voice, fee and
  reputation.

Next, in the order proposed:

1. **Core loop, phase 2 (done, merged)**: the whole
   house as data (`scripts/house/`, `data/building_1660.json`,
   `data/houses/`), in steps: (a) house data and builder; (b) build mode
   across storeys and outside; (c) tools for walls, openings, finishes,
   room uses, fixtures and facade, with costs; (d) the period plan, the
   merchant client and a renovation judge; (e) Blender pieces for windows,
   doors, fireplaces, box bed, stairs, gable ornaments; (f) furnishing the
   renovated rooms. All six steps are done. The judge charges for deviations
   that defeat light, passage or heat (a dark or unreachable living room,
   a best room without a fire) and mostly just remarks on ones that are merely
   unusual (a plan unlike the period's weighs 4% for this client; an old
   gable kept costs fashion, not comfort).
   Known limits of phase 2: windows, inside doors and stairs are still
   drawn in code (front doors, fireplaces, the box bed and the neck
   gable's ornaments are Blender models); the bell gable has no stone
   ornaments yet; fixtures taller than the cut stand above the cut walls
   (the usual cutaway convention); a room whose walls move loses its
   furniture without a refund; only rectangular rooms can be furnished;
   the merchant's judge ignores the furniture; undo covers the building
   works only; fixture proportions are estimated from paintings, not
   measured.
   **Phase 3 (done, merged)**: (a) the taste
   timeline, fictional towns and districts, judges reading taste by
   district and year; (b) the market (listings, buyers, offers, credit)
   and the career state; (c) the town board; (d) spec houses in the
   renovation scene. Known limits of phase 3: the economy is untuned
   (fixing a cheap fault, like the craftsman's missing hearth, can make
   60% on the price); two commissions only, and they don't come back;
   no new listings appear as the years pass; the board is a page of
   cards, not a place; the furnishing judge (the widow) ignores the
   timeline; the career has one save slot. Next: play the loop and
   decide whether it is fun before towns.
2. **The region (replaces "towns and roads")**. The steps: (a) a layout
   generator for the whole 16 × 16 km world, reviewed as a 2D map before
   any 3D: zones from coast to inland, coastline and dunes, the rivers and
   their dikes, polder blocks with ditch grids, town and village sites,
   roads, towpaths and waterways, farm plots; (b) terrain on demand from
   the layout: a coarse view of the whole region, 1 m detail per chunk,
   edits saved; (c) the start zone at full detail: Zijlmonde's site, its
   polders and a village, walkable; (d) unlocking by reputation and the
   barge and cart routes; (e) distant views (stand-ins for far towers,
   mills and tree lines).
   - (a) is done: `RegionLayout`, `docs/region/region_map.png`, the south
     only sketched (the Breede, the border, Werpen). Its limits: towns
     are outlines with canal rings, not streets and plots; the sand has no
     field parcels or brook valleys; the geest has no bulb or garden
     plots; some peat is left without strips (read as wild peat); the
     inland sea has no harbour works yet.
   - (b) is done: `TerrainWorld` takes its base from a `TerrainSource`
     per chunk; `RegionGround` makes the 1 m ground (channels, ditches,
     dikes and roads, water levels, ground kinds); `RegionFar` is the far
     view; `scenes/region.tscn` is walkable with the player starting on
     the Amel dike. Its limits: towns and villages are flat raised
     ground; crossings are dams, not bridges; one tree model (a pine);
     farms and mills not placed; sluices are steps in the water where the
     boezem meets the Binnenzee or the Lecht; the scene takes about 8 s to
     build, mostly the layout (cache it); streaming builds two chunks a
     frame, which may hitch on slow machines (untested on a real GPU).
   - (c) is done: `RegionSites` places every building and work from the
     layout (farms by type on raised yards, polder and corn mills, village
     houses and churches, Zijlmonde's and Spaarnhem's gates, towers and
     canal houses, bridges, sluices, about 3,500 pollard willows);
     `RegionModels` makes their low-poly stand-ins; `RegionProps` streams
     them in 128 m cells, landmarks and town roofs always up; the ground
     raises yards and the ramparts and cuts channels on under bridges;
     `RegionPlots` sells six farmyards near the start, and on land you own
     you may dig, raise and level, paid by the cubic metre (game values
     in `data/region_holland.json` under `works`). Its limits: the models
     were stand-ins (since replaced near the player by the Blender kit,
     `tools/region_kit`); the towns are rows of houses
     along canals and arc streets, with no plots, squares or harbour
     works; the Binnenzee barge locks through the sea dike; the
     barge can't pass them yet; only the farmyards near the start are for
     sale, and buying one gives you the land, not the house's use.
   - (d) is done: `RegionZones` keeps which zones are open; each zone but
     the start has a contact (fictional, in the data) living in a zone
     opened before it, who introduces you once your reputation reaches the
     zone's number. Opening a zone puts its farmyards up for sale and lets
     its barge or cart take you in. `RegionTravel` runs five routes from the
     layout's waters and roads (the trekschuit to Spaarnhem, the Binnenzee
     barge to Lechtsluis, carts to the Wijde, the coast and the sand): walk
     to a stop, E to board and pay, ride, set down at the far end. Its
     limits, and choices to revisit: locked zones are open to walk into
     (only buying, working and the routes are barred), which is gentle but
     makes the lock soft; the boat or cart is waiting wherever you call it
     (no timetable); rides go 2 to 3 times a trekschuit's walking pace;
     barges have no towing horse (no barge route passes under a bridge); the
     Binnenzee barge waits out in the water off Zijlmonde's harbour; talking
     is one line, not a conversation; reputation is only earned on the town
     board so far, not in the region.
   - (e) done: distant views. Every building and tree is drawn from the
     start in 512 m batches with a fade-out range by size (willows 1.8 km,
     trees 2.5–3 km, houses 5–6 km, landmarks always), so towers and mills
     show across the polder. Trees behind farms, along roads on the higher
     ground, scattered by landscape, and woods on the sand and dune edge:
     canopy masses far off, single trees within about 500 m. Limits: one
     broadleaf and one fir shape; no collision on trees; about 1,450 batches (cheap by range, untested on
     a real GPU); build time up to about 9 s.
   - (f) done: the region's own work. The town board moves into
     Zijlmonde's town hall on the Dam (E at its doors; "Out into
     Zijlmonde" brings you back), and the region becomes the main scene.
     Yard and garden commissions from people in the country, on the board
     and at their doors: a farmer's yard raised and ditched with an
     orchard and a hay barrack; trees, orchard and kitchen beds round a
     stolp; a classical garden round a country house on the Lecht. Works
     and pieces (12, now 13: fruit and avenue trees, willows, box edging, hedges,
     paths, kitchen beds, hay barrack, footbridge, gate, pavilion, statue)
     are paid from the client's budget; the judge reads each goal off the
     ground and the garden, symmetry about the house's axis included. Dug
     ground in the polders fills to the ditch level. The island's pines and
     prisms are gone from the region; grass is tufts. Limits: three
     clients; no garden taste curve by year yet (the 1670s broderie beds
     are only a note); pieces can't be moved; the region rebuilds (about
     9 s, no loading screen) each time you go in or out of the town hall.
   - (g) done: the town board opens as a panel over the region (no
     rebuild; Esc or "Out into Zijlmonde" closes it, and you're still at
     the town hall's door). Seven region clients, three open from the
     start (an innkeeper's limes and hedge, a fisherman's willows, the
     farmer's yard), placed off town houses and contacts' doors and 100 m
     apart. Garden taste by year: curves for nine garden features, read at
     the client's district year, for clients who follow fashion (the
     refiner and the brewer), worth up to 0.15 satisfaction either way. A
     broderie bed piece. Anchors: box parterres at court from the 1630s
     (Honselaarsdijk), broderie on the Vecht by the 1670s (Vijverhof),
     general by the late 1680s (Het Loo); the curves' shapes between are
     my reading. Limits: grass through beds; village plots overlap the
     neighbours; loading a save still rebuilds with no loading screen.
   - Next: a loading screen (or caching the layout, which is 5 s of the
     9 s build); moving placed pieces; farmhouse interiors as region work.
3. **One town properly**: streets, plots, building shells from modular kits,
   simplified distant buildings, a few clients. Two or three smaller villages after.
4. **Trade and travel**: regional goods and prices, carrying things between
   towns, faster ways to travel (cart, boat), whether there's fast travel.
5. **Vertical slice**: one town and its surroundings at final quality.

Alongside, as an art track:

- **Props pipeline**: settle hand-modelled versus kitbashed props, then
  replace the mockup's code-built pieces, starting with what's seen closest
  (table carpet, chairs, cupboard, tableware).
- **Plains and ground lookdev**: the open country is most of what you see
  in the region, and today each ground kind is one flat colour with a
  faint tint. Early, before the vertical slice: a ground shader with close
  detail (grass, ruts on the tracks, bare yard earth) and soft blends
  between kinds; dense short grass near the player, reed and rushes on
  ditch edges, rougher growth on dike slopes; each parcel its own state
  (hay meadow or pasture, mown or not, cattle or sheep, hay stacks and
  barns), which breaks up the green cheapest; and the haze, sky and far
  colours tuned for the flat light of the low countries.
- **Mockup polish carried over** (`lookdev/MOCKUP.md` lists them): the torn
  bread piece, the cropped chandelier in the hero shot, the maid's blank
  face, blocky neighbouring furniture, the carpet's clean look at a
  distance, objects that vanish whole at the section cut instead of being
  sliced.
- **Check on a real GPU**: every render so far came from a software
  renderer; confirm the look and the VoxelGI re-bake time on real hardware.

## Open questions

- **The map (settled, see Decisions)**: what remains open is how the
  16 × 16 km world is made: a coarse layout (zones, coast, river, dikes,
  polder blocks, towns, villages, roads and waterways) for the whole map,
  with 1 m terrain detail generated per chunk on demand and only edits
  saved; and how distant towns, towers and mills are drawn cheaply over a
  flat landscape where the horizon is far.
- **Which periods and regions next**, and whether they're separate towns,
  separate eras of one town, or both.
- **Research accuracy**: facts the game states (inventories, dates, prices)
  need checking against sources before they ship; some mockup details are
  from memory and flagged in `MOCKUP.md`.
- **Taste curves**: the yearly values in `data/taste_1660.json` are the
  game's reading of the sources, not measurements. Dates of first
  appearance are the firmest part; the shapes between them are estimates
  to check against dated house surveys.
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

### Build-mode prototype (phase 1)

- The house shell is still drawn from fixed numbers that match
  `RoomSpec.voorhuis()`; phase 2 (renovation) has to drive walls, doors
  and windows from the room data instead.
- Catalogue prices are estimates (said once in the header of
  `data/catalogue_1660.json`); each entry's `source` ends with how sure
  it is. Check prices against inventories before shipping.
- Prop proportions are from paintings and general knowledge, not measured
  pieces; each function in `tools/props/pieces.py` says what it rests on.
- The carpet is modelled to drape the draw-leaf table only (smaller tables
  refuse it); other tables would need their own drape.
- No level-of-detail versions yet: the frames with ripple mouldings and the
  leather chairs are 20-30k triangles each, fine for one room, too many
  for a street of furnished houses.
- Mirrors and green glass use simple stand-in materials (the mirror
  reflects only screen space and sky).
- Lighting re-bakes on every committed change and after the cut walls
  change; on the software renderer this is slow, so check on a real GPU.
- The client's reactions are rules in `judge.gd`, not yet data; a second
  client will show which parts should move into the client file.
