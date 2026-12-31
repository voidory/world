# Look development

A test scene for choosing the art direction: a 17th-century Dutch front room
(voorhuis) and the canal street outside, built from boxes with every surface a
procedural shader (plaster, Delft tiles, marble, brick, wood, cobbles, a Turkish
carpet). Nothing here is game code.

## Godot

Needs the Forward+ renderer (VoxelGI, SSIL, volumetric fog):

```bash
godot --path . --rendering-method forward_plus -s lookdev/lookdev.gd -- <style> <out_dir> [day,street,diorama,night]
```

| Style | What it shows |
| --- | --- |
| `flat` | The project's current look: plain colours, sky ambient, no GI |
| `pbr` | Stylised realistic: procedural detail, runtime-baked VoxelGI, SSAO/SSIL, SSR, volumetric light, AgX tone mapping |
| `toon` | The same with cel-banded direct light, rim light and an ink-line pass; bounced light stays soft |
| `toy` | Toon colour on tactile materials, like a high-end dolls' house: bevelled furniture edges, clearcoat glints on tiles and lacquer, velvet sheen on the carpet, light through wax and leaves, clay micro-bump on plaster and brick, softer shadow bands with a cool tint, silhouette-only ink |

The `diorama` shot is the build-mode view (`diorama.png`), seen from the
street side: walls are sliced at 3.1 m (the facade at 1 m, so you can see in)
with dark section caps (poché) on the cut, the neighbouring houses shown as
cut shells with their floors, and the cobbled quay in front. A 24° lens from
high up, with depth of field.

`comparison.png` puts the four styles side by side (rows flat, pbr, toon,
toy; columns day, night, street).

### Notes from fixing artefacts

- **Floor stripes** came from the house's stone foundation, whose top sat at
  exactly the floor's height and z-fought with it. The foundation top is now
  2 cm lower. (SSR, shadow settings and fog slices were all ruled out first.)
- **Moiré** on brick, cobbles, Delft tiles and marble: each procedural
  pattern measures its own screen-space footprint with `fwidth` and fades its
  joints and veins to the average colour once they get finer than a pixel
  (`aband`, `pfade` in `scripts/art/look_materials.gd`).
- **No shadows from omni and spot lights** in script-mode runs: the root
  viewport has no positional shadow atlas unless one is set
  (`get_root().positional_shadow_atlas_size`).
- Edge wear: rounded boxes mark their bevels in the vertex colour, and wood
  and paint shaders lighten worn edges there.

The VoxelGI bakes at startup (about 0.5 s for the house on a software renderer),
the way a building game would re-bake after the player changes a room.

## Interior mockup

`mockup.gd` builds a finished, furnished 1663 voorhuis with the build-mode
interface over it, to set the game's tone. See [MOCKUP.md](MOCKUP.md) for the
shots, sources, review log and known weaknesses.

## Unreal

`unreal/build_lookdev_scene.py` rebuilds the same scene in Unreal Engine 5 from
`unreal/scene.json` (exported by `lookdev.gd` with style `export`), with Lumen,
sky atmosphere, volumetric fog and candles. It was written without access to
Unreal and is untested; see the instructions at the top of the script.
Materials there are flat colours: swap in Megascans to see Unreal at its best.

## Outdoors: the region's look

The region was still in the `flat` look. `lookdev/outdoor.gd` renders the real
region in each of three candidate looks (`RegionLook.STYLES`, set with the
`LOOK` environment variable) from three views: a long-house farm across its
ditch, the polder from higher up, and the street in Ameldorp.

```bash
LOOK=toy godot --path . --rendering-method forward_plus -s lookdev/outdoor.gd -- <out_prefix>
```

| Look | What it is |
| --- | --- |
| `flat` | The look so far: plain colours, Lambert light, a plain gradient sky |
| `toy` | The interiors' toy look taken outdoors: cel-banded light with a cool fill in the shade, a small hard highlight and rim, AgX, clean saturated colour, puffy cumulus, blue water |
| `painterly` | After the Dutch landscape painters: a low warm sun, light wrapped round forms and soft shadow edges, olive and umber greens, a big cloudy sky, dark peat water, more aerial haze |

`outdoor_looks.jpg` is the sheet (rows flat, toy, painterly). All three share
what isn't a matter of style: the parcels' own states (grazed, long hay, mown
in swathes, wet), reeds along the water's edge, small ground-coloured grass
tufts that fade out by 45 m, and the first building from the region's Blender
kit (`tools/region_kit`, the long house), whose brick, thatch and boards the
models shader draws in world space. The village houses are still stand-ins.
The shaders (`assets/shaders/ground`, `water`, `models`, `sky`, and the shared
`look_light` include) branch on the global `look_style`, so one set of shaders
serves all three. Rendered on a software renderer (lavapipe): SSIL, SSR and
shadows may differ on a GPU.

### Chosen: painterly, with detail

The painterly look is the region's default (`RegionWorld.look`). What made
the biggest difference in all three looks was detail, so that came next:

- **Surface kinds** in the vertex alpha, in eighths (`tools/region_kit/kit.py`):
  plain, dressed stone, brick, roof tiles, thatch, leaded glass, boards
  (and, later, slate and leaves). The
  models shader draws each in world space and fades it where it would
  shimmer: brick in running bond with lime joints, each brick its own shade,
  some overburnt; pantiles with their S-curve and courses, lichen low down;
  thatch strands down the slope, greyed and mossy in patches; small leaded
  panes that take the sky; lapped boards. Walls get damp and splashed dirt
  low down and rain streaks.
- **Ground surfaces** in the terrain's vertex alpha (`RegionGround.ground_colour`):
  town streets and quays paved in brick pavers, roads, tracks and yards
  pebbly with wet patches, meadows with small dark leaves and browner
  patches.
- **Kit houses**: three fronts on one body (`tools/region_kit/houses.py`): a
  stepped gable with white stone bands (speklagen), a neck gable with claw
  pieces and a pediment, and a boarded wooden village house; hoisting beams,
  stoops, shutters below and leaded lights above. Towns use the first two,
  villages all three, picked by place.
- **The farmyard**: a bench by the door, the pump and trough, a milk rack
  with churns, firewood against the byre, a post-and-rail fence.
- **Flowers** (daisies, buttercups) in the grass; fewer, finer reeds.
- **Distance**: kit buildings are drawn within 600 m of their 512 m block
  (`RegionProps.KIT_RANGE`); past that, the old stand-ins.

`painterly_detail.jpg`: the farm across its ditch, the polder, Ameldorp,
the farm's front, a neck-gabled house in Ameldorp, a street in Zijlmonde.
Town houses are stretched up to 1.6 times in height for a varied skyline,
which stretches their windows too; taller variants would be better.

### Landmarks and trees from the kit

- **Town hall** (`tools/region_kit/civic.py`): after Van Campen's in
  Amsterdam, scaled to the Dam's 40 x 20 m block: a rusticated plinth, two
  orders of pilasters, tall windows with mezzanine windows over them, the
  middle five bays forward under a pediment with figures, five arched
  doors, a leaded hipped roof, a lantern with a copper dome.
- **Village church**: a brick hall church with buttresses, pointed
  windows with tracery, a three-sided choir end, a slate roof with a
  sanctus turret, a west tower of three stages (blind arcade, clock,
  louvred belfry) under an eight-sided spire with corner pinnacles.
- **Polder mill** (`mills.py`): the eight-sided thatched body on its brick
  base, doors and hoods both sides, a boat-shaped cap with its beard board,
  the tail pole, struts and capstan wheel, posts round it; the sails, a
  stock each with its lattice, leading boards and cloth over part of it.
- **Stolp** (`farms.py`): the pyramid of thatch over tarred walls, a brick
  front with a raised gable through the roof, the barn door at the side,
  the farmyard things as at the long house.
- **Trees** (`trees.py`): broadleaf, fir, avenue lime, fruit tree, pollard
  willow: flared trunks forking into limbs, crowns of leaf clusters each
  covered in small two-sided sprays of leaf that break the outline (a new
  leaf surface, kind 0; slate is kind 1). About 1-3k triangles a tree.

`kit_landmarks.jpg`: the town hall, a church, a mill and a stolp in the
region; `kit_pieces.jpg`: each piece alone. The trees are the weakest of
the new pieces: better than the stand-ins' balls, but still clusters of
shapes; textured leaf cards would be the step after.

### The rest of the farms, houses and the town

- **River farm and geest farm** (`farms.py`): as `data/region_holland.json`
  has them for 1660, long houses (the river districts' T-house is mostly
  later): the long house is now one function of width, length, eaves,
  walls, byre and thatch. The river farm older and darker, its byre in
  green boards, with an open cart shed and a cart; the geest farm small and
  whitewashed, a kitchen garden in front, a well with its sweep.
- **Hall house**: the great half-hipped roof down over low framed walls,
  the big doors in the front gable to the green, the gable boarded, crossed
  boards at the peak, the family's end at the back with windows; a well
  sweep, a hay barrack and a dung heap.
- **Fisherman's cottage** (`houses.py`): brick, pantiles, gables both ends,
  nets on poles, a boat upturned on trestles.
- **Country house**: two storeys of brick, stone pilasters, the middle bay
  forward under a pediment, a stoop, a hipped slate roof. Its formal garden
  (box-edged compartments, yew cones, hornbeam hedges, a statue) is its own
  model, left off the house where a client wants the player to lay one out
  (the stand-in had the garden built in, under the player's work).
- **Town gate** (`civic.py`): a gatehouse with a vaulted passage, round
  towers with slate cones, the arms over the arch, a lantern. The town
  gate's model is now `town_gate`: the garden's gate piece had been drawn
  as the town gate, both being "gate".
- **Town tower**: four brick stages, buttresses stepping in, blind arcades,
  clocks, louvred bell openings, a stone gallery, an eight-sided lantern and
  a slate spire to 48.6 m.

`kit_pieces2.jpg`: each alone; `kit_farms_town.jpg`: a hall house, a river
farm, a cottage, a country house and a town gate in the region. Stand-ins
remain only for bridges, sluices and the far wood masses, and at distance.

Two fixes on the way: woods with no buildings in their 128 m cell never
loaded their trees, so their far masses stood close by (seen at the hall
house); and kit trees are drawn to 350 m (`RegionProps.KIT_RANGE_OF`), the
stand-in trees beyond, since there are many more of them than buildings.

### Leaves, bridges and sluices

- **Leaf cards** (`kit.blob(..., sprays=)`, `trees.py`): a crown is now a
  small dark core with leaf cards round it, tilted 30–60°, with normals
  bent out from the crown's centre so they light as one mass. The leaves
  are drawn on the cards by the shader (`models.gdshader`, kind 0): nine
  leaves along a stem, alternate, each with a vein and its own tint, the
  rest discarded; leaves grow a little at distance so the crown doesn't
  thin out. The willow has long narrow leaves and almost no core. The fir
  still has no cards.
- **Bridges** (`water.py`): brick, with three, five or nine arches chosen by
  span (under 45 m, under 70 m, beyond), stone cutwaters, dark arch rings,
  and a deck and parapets humping 1.4 m over the middle; collision follows
  the hump. The old stand-in was one stretched arch whose opening stood
  under the water on the wide crossings.
- **Sluices**: walls, mitre gates with balance beams, a walkway and rails
  (the gates still don't open).

`kit_water.jpg`: a kit bridge from the water, and a sluice.

A fix on the way: a bridge over a canal raised above the land sat on the
land, its deck 2.5 m under the canal's water; decks now stand at least
0.6 m over the water they cross (checked in `region_tests`). The hump is the
bridge's own, its ends flush with the road.

### Ramps and firs

- **Ramps**: where a deck stands over the dry ground beyond an end (a
  bridge lifted over a raised canal; a moat bridge from the dike at
  Zijlmonde down to the polder), the road ramps up to it, 1 in 12, as a
  raised bank (`RegionGround.F_RAMP`). Moat bridges from a dike now take
  the dike's crest for their deck (it had been added to the land, as for
  a road). Checked: the road meets every deck within 0.11 m at its dry
  ends. (One end, of a moat bridge east of Zijlmonde, stood over water:
  since fixed, see "Fixes" below.)
- **Fir**: its tiers are smaller dark cores with sprays of needles round
  their rims and tops (shape 2 in the leaf shader: a comb of needles both
  sides of the stem, swept forward, shortening to the tip).

`kit_ramp_fir.jpg`: the ramped moat bridge at Zijlmonde's gate, and the fir.

Checked: no barge route passes under a bridge.

### Sluices that open

A sluice is now a lock: brick walls, two pairs of mitre gates, and a
drawbridge carrying the dike's road over it, hinged under a portal on
one side. The gate leaves and the deck are their own kit models
(`sluice_leaf`, `sluice_deck`), placed by `RegionProps.sluice_parts`;
when a barge comes within 150 m the gates swing back against the walls
and the deck lifts (3 s), and they shut once it has gone. The deck's
collision moves with it.

A lock is 8 m wide at most (`RegionGround.LOCK_HALF`), as they were: the
sea-dike sluice on the Binnenzee route had been as wide as the channel,
about 50 m, which made a 50 m drawbridge and 25 m gate leaves. The dike
now dams the channel either side of the lock. (The mouth sluices here
are on streams, no wider than a lock.)

`kit_lock.jpg`: a sluice shut and open, and the Binnenzee route's.

### Locking through

A sluice where a channel runs on to open water at another level now
holds the difference: the ground keeps the open water's level up to the
lock's outer gates (`RegionGround.F_POOL`; it had run the channel's level
some 30 m past the dike), and leaves the chamber's water to the game,
which draws it at whatever level it's at. Three sluices do (the
Binnenzee route's, 0.0 m outside and 0.4 m in).

The barge works the lock (`RegionTravel._lock_goal`): it waits short of
the gates, the drawbridge lifts and the chamber is brought to its side's
level, its gates open, it goes in, they shut, the water rises or falls
(0.25 m/s), the far gates open and it goes on; behind it the gates shut
and the deck comes down. Each gate pair and the deck move on their own
(`RegionProps.work_lock`). Its height in and near the lock follows the
chamber's water. The smoke run takes it through and back.

`kit_lock_through.jpg`: the barge in the chamber, the water down at the
sea's level.

### Fixes: the sea dike over the moat, the pier, lock ends

- East of Zijlmonde the sea dike crosses the moat's mouth at a slant;
  as a moat crossing it was a bridge, 88 m long, one end in the water. A
  dike over a moat is still a bridge (the road into the town at the
  gate), but where the bridge's end would stand in water it's a sluice
  in the dike instead, a sea sluice holding the moat's level against the
  sea's.
- Through a dike at a slant a lock is longer, as long as the dike is
  wide along the channel at its walls; it had been cut only as long as
  the dike was wide straight across, leaving dike earth over its ends.
- A pier running out over the sea crossed the moat's line, which runs
  on under the sea floor; that made a 34 m bridge over the sea (and,
  for a moment here, a sluice). Crossings out in open water now build
  nothing and the pier stays whole.
- The chamber's patch without ground water ran 4 m past the gates
  (rounded ends); it stops at them now, so there's no hole in the water
  outside a lock.
- The drawbridge and its portal are true to size, 5 m wide (the portal
  its own model, `sluice_portal`); they had been stretched with the
  lock's length, 20 m at the long sea sluice.
- A barge waits short of a lock another barge is working.

`kit_sluices_fixed.jpg`: two sluices with the true-size portal, and the new sea sluice through the dike east of Zijlmonde.

Tests: every lock opens onto water at both ends; beside each lock the
dike (along its own line, at a slant) is dry; the smoke run has a barge
wait for another's lock.

### Fixes: dike slopes at locks, the drawbridge, the slanted crossing

- Beside a dike's lock the dike stood in the channel as a sheer cliff
  (2.2 m to -2.2 m within 2 m): the dike only held back the channel's
  cut along its crest, its slopes were cut down to the channel's bed.
  Now the dike's own segments near the lock dam the channel slopes and
  all (`RegionGround.F_DAM`), outside the lock's cut. Checked: beside
  every dike lock no drop steeper than 1.5 m in 1 m (now 0.7).
- The drawbridge waits to lift while someone stands on it
  (`RegionProps.on_deck`); the barge waits with it.
- Where the dike crosses a lock at a slant (the sea sluice east of
  Zijlmonde) the road's line ran out over the chamber past the deck;
  the ground off each end of the deck is now flat at the crest, so the
  way over is square to the drawbridge.

`kit_dike_locks.jpg`: the Binnenzee lock from above, the dike sloping into the water and the road square onto the deck; the sea sluice through the dike.

Checked and not a bug: Zijlmonde's moat bridge and its gate are on one
line (0.6 m off), the gate turned 8°; it only looked askew from the
camera's angle.

### Towns in blocks

Zijlmonde and Spaarnhem were single rows of houses along each canal and
street, with 50-80 m of bare ground behind them. They're now built from
a plan (`RegionLayout.town_plans`, `RegionSites._town_blocks`):

- ring streets between the canal rings and beyond them, and straight
  cross streets out from the Dam (Spaarnhem: rings round its market,
  lanes out to the walls), paved; bridges where the cross streets meet
  the canals;
- along each canal and ring street a terrace of houses wall to wall,
  narrow (5.5-9.5 m) and deep (11-21 m), the canal houses the larger and
  taller, gables to the street;
- behind each a walled garden out to the middle of the block, often with
  a fruit tree; the town's ground is garden where it isn't street, quay
  or square;
- brick quay walls with a stone kerb along the canals, limes along the
  quays; squares before the churches and the town hall.

`kit_town_blocks.jpg`: a canal with its quay and limes; the blocks and gardens from above; Spaarnhem's rings round its market; the Dam.

Then the corners and the river:

- houses face the cross streets between the terraces' corners, so each
  block is closed all round; the gardens beside them stop short of them;
- the Amel through Zijlmonde and the Spaar through Spaarnhem run between
  brick quays (`RegionLayout.quayed`), lined with houses facing the water,
  limes along the quays; outside the towns their banks still slope;
- houses keep off the country roads that run into the towns (a cart's
  stop in Spaarnhem had been inside one; a test now checks every stop).

`kit_town_corners.jpg`: Zijlmonde from above, the blocks closed by the cross streets' houses and the Amel between quays; the Amel's houses from behind, their gardens; a cross street.

Not yet: the harbour, market buildings (weigh house, fish market).

### Zijlmonde's old core

The whole town had been laid out in concentric rings, which is wrong for
an Amsterdam-like port: there the medieval core is long and thin, its
streets and *burgwal* canals parallel to the river, and the 17th-century
canal ring is a planned half-moon outside it (UNESCO urban heritage atlas,
Amsterdam; Wikipedia, *Walls of Amsterdam*). Now (`RegionLayout._town_core`):

- the core is built from offset lines along the Amel, alternating streets
  and two burgwallen, with narrow alleys across every 50–60 m and a street
  across every third, the blocks built solid (houses 5.5–8.5 m wide,
  as deep as the block);
- the canal ring starts outside it. Between the merchants' canals the
  gardens meet back to back with no street between them;
- an old church with a tower by the river, a second church with no tower
  across the water, and a church with a tower on the ring;
- country roads stop at the core's edge and its own streets take over.
  Before this, a road through the core kept whole rows of houses off it;
- houses are now tested as rotated footprints (no two may cut into each
  other by more than 0.5 m). The test showed that the old check had let
  hundreds overlap.

`kit_old_core.jpg`: the core and ring from above; from over the Dam.
Still bare: the waterfront on either side of the Dam. That comes with
the harbour.

### The port

`tools/region_kit/harbour.py`, placed by `RegionSites` (`_harbour`, and
in `_town_blocks`):

- **Warehouses** (*pakhuizen*): four lofts over a ground floor, a spout
  gable, loading doors up the middle under a hoisting beam, shuttered
  windows with no glass, no garden behind. Over half the buildings on the
  waterfront are warehouses, nearly half along the river by the Dam, a
  fifth on the core's burgwallen and a quarter on the outermost canal
  (where Amsterdam's Prinsengracht and Brouwersgracht had theirs). The
  shares are my judgement, not sourced counts.
- **The waterfront** along the sea dike, as Amsterdam's Zeedijk and
  Nieuwendijk: the buildings on the sea side face the dike's street
  with their backs to the harbour. There was no quay along the front
  until the 19th century (from my own knowledge; I haven't checked it
  against a source).
- **The front is straightened**: the shoreline's small bays are levelled
  out along the town (`RegionLayout.shore_y`). The Amel's mouth stays
  where it was, so the river and everything south of the town is
  unchanged.
- **The harbour**: a palisade of piles (*paalwerk*) 130 m out with three
  openings (one before the river's mouth), fluyts moored inside, more
  lying out in the roads. All are kept clear of the barge's lane.
- **The weigh house** (*waag*) standing free on the Dam across the river
  from the town hall, arches below for the scales, as Amsterdam's on
  the Dam (pulled down in 1808).
- **Almshouse courts** (*hofjes*): five in each town, on the outer
  streets: one-room dwellings round a garden with a pump, behind a
  gatehouse with the regents' room over the passage.

The models are my reading of 17th-century prints and surviving
buildings in general, not of particular ones. Weigh houses stood by the
market and the water (Karl Kiem's book on Dutch weigh houses); hofjes
were courtyard almshouses, many built in the 17th century (DASH,
https://doi.org/10.7480/dash.01.4522).

`kit_port.jpg`: the models; the waterfront and harbour from over the
water; the weigh house; a hofje; fluyts moored off the front.

Still bare: a band of open ground between the waterfront row and the
ends of the canal ring. In Amsterdam another street ran there,
parallel to the front.

### The opening view at spawn

The player starts on the Amel's east dike, on the dike crest about a
kilometre south of Zijlmonde (`RegionWorld.start_point`). The position
was already right (dry, raised, in the start zone), but nothing aimed
the camera: a fresh spawn used the player's default yaw (0, due north),
so the opening shot could face empty polder.

Now `RegionWorld.start_yaw` turns the fresh spawn to face Zijlmonde's
skyline up the river. Zijlmonde's church towers carry no draw range
(like all towers, churches and mills), so they stand on the horizon
from the dike. From the chosen spawn the town sits about 1.1 km north
and only a few degrees off due north, so the yaw is small (about 0.17
rad). Spawn and view, for a render: position (7836, 2756), yaw 0.169
rad, facing Zijlmonde's towers to the north.

My own knowledge (not checked against a particular source): coming up a
river dike toward a walled Holland town, what a traveller of the period
saw first were the church towers rising over the flat polder, so that
is what the opening view faces. A saved game still restores its own
camera yaw; only a fresh start is aimed.

Game values (no historical figure to source): the test in
`tests/region_tests.gd` treats "dry raised ground" as ground at least
0.5 m above its water and above +0.3 m, and requires the landmark to
lie within 5 degrees of the view direction and within 2000 m. The 5
degree bound is deliberately tight so the old default yaw (about 10
degrees off the town) fails and only the aimed yaw passes.

### The great river's meander

The Breede ran almost dead straight: `_breede_line()` in
`scripts/region/region_layout.gd` set the centre line to
`9450 + 300*noise + 150*sin(x/760)`, a combined wander of only about
470 m peak-to-trough over the 16 km width, so it read as a ruled line
rather than a river.

My own knowledge (not checked against a particular source): great
lowland rivers in a delta wander in broad meanders across their valley,
not in a straight cut. No source gives a figure for this fictional
river, so the shape is chosen openly as game values. The new centre
line layers a long primary bend (amplitude 820 m, wavelength about
16 km, one big sweep across the map), a shorter sine (amplitude 240 m,
wavelength about 7 km) and a low-frequency noise term (amplitude 220 m)
so the course is a meander rather than a repeating sine. The mean stays
at y ~9450, and the measured peak-to-trough swing is about 1720 m
(centre range y ~8386 to ~10109).

That keeps the whole river band inside the 16 km x 16 km map (centre
+/- `breede_half` + the 580 m dikes stays within 0..16000) and well
clear of every town: the northern towns sit at y under ~3630 and Werpen
in the south at y over ~12600, so the river never comes near a town
polygon. The ripple checks still hold: the Lecht still branches within
700 m of the Breede at its start (now about 544 m, since the Lecht's
first row is tied to `breede_y` there and both move together), and the
1648 border still runs south of `breede_y + 1500`.

Game value (no historical figure to source): the meander test in
`tests/region_tests.gd` samples `breede_y(x)` across the width and
requires the peak-to-trough swing to be at least 1000 m, a threshold
set well above the old ~470 m so the near-straight form fails and the
meander passes; it also checks the band stays in-map and the course
enters no town polygon.

For a render: a top-down view of the whole map (centre about
(8000, 8000), looking straight down) shows the full sweep of the bend
across the middle. For an oblique shot of the meander, place the camera
near (5000, 7000) looking south-east toward the river centre around
(4350, 10100) where the course bows farthest south, or near
(11000, 7300) looking south toward the up-stream bend at about
(11010, 8390) where the course rises farthest north.

### Middelwijde's street plan

Middelwijde (data id `wijdemeer`) is the village "laid out at the
crossroads in the middle of the drained lake" (its note in
`data/region_holland.json`). It sits at the centroid of the drained
Wijde polder, at about (9702, 3651).

`RegionSites._villages()` lines village houses gable-end along any road
that crosses the village polygon and only falls back to a scatter grid
when no road passes through. The drained-lake builder (`_drained_grid`)
already lays grid roads through the polder, and the pair that runs
through the polder centre happened to pass through Middelwijde's blob,
so the houses did line a crossroads rather than scattering. But that
crossroads was an incidental by-product of the farm-plot grid (those
roads are clipped to the polder interior and serve the plots, not the
village), not a street the village was given on purpose.

`RegionLayout._villages()` now lays Middelwijde its own crossroads: two
straight streets (`kind "road"`) meeting at the green in the middle,
aligned to the same 9 degree polder-grid axes (`u` and its orthogonal
`v`) the drained plots run on, so the village street continues the grid
rather than cutting across it. Each arm spans the blob radius plus a
little (210 + 30 m), so houses line most of its length. With the two
streets the village holds about 146 houses, all within 19 m of a
street, the arms reaching about 210 m each side of the green.

My own knowledge (not checked against a particular source): a polder
crossroads village fronts its two through roads, the houses standing
gable-end to the street with the church on the green at the meeting of
the two streets; that is the form the streets give here.

Game values (no historical figure to source): the check in
`tests/region_tests.gd` treats a house as "lining" a street if it
stands within 19 m of it (the 13 m road edge plus a few metres), and
requires at least 70% of the houses to line a street and each street
arm to carry houses at least 120 m from the green. Those bounds are set
so the old scatter fallback fails them: that fallback fills a two-row
block only about +/-12 m across and +/-96 m along a single axis, with
no second street arm, so it reaches neither the 120 m on both arms nor
the 70% lining the check requires.

For a render: a top-down view centred on (9702, 3651) looking straight
down, about 600 m across, shows the crossroads with the church on the
green and the houses lining both streets out to the polder plots. The
polder's corn mill stands just north-east at about (9962, 3591).

### Lechtsluis and Lechtveen: two Lecht villages, two forms

Both villages sit on the Lecht (data ids `lechtsluis` and `lechtveen`,
kind `river`, place `lecht`). They shared the same round `_blob` in
`RegionLayout._villages()`, so they came out the same size and shape
and read as clones. The Lecht dikes run past both, so `RegionSites`
lined a few houses along the dikes of each the same way, which only
reinforced the copied look.

The source (`data/region_holland.json`) now tags each with a `form`,
keeping the difference authoritative and per-village (it does not touch
any other `river` village):

- **Lechtsluis** (`form: "sluice"`), at about **(12224, 1883)** near the
  mouth where the Lecht meets the Binnenzee (the shore here is at about
  y 1140, so the village stands a few hundred metres up from the water
  behind the sluice). It is "where the Lecht meets the Binnenzee: a
  sluice, a lock and a fort." Form: a tight, compact cluster, about half
  the area of the old round village, its long axis set **across** the
  river (radii 95 m along the river, 185 m across, turned to the Lecht's
  local tangent). No through street, so `RegionSites` falls back to its
  scatter cluster, which is exactly the tight knot a sluice-and-fort
  hamlet should read as. About 13 houses, drawn broad across the lock.

- **Lechtveen** (`form: "ribbon"`), at about **(12116, 4783)** up the
  Lecht between the country houses. It is "a river village between
  country houses." Form: a long, narrow **ribbon drawn out along** the
  river (radii 320 m along, 105 m across, turned to the Lecht's tangent),
  with its own street laid down the middle on the same tangent (reach
  320 + 30 m), so `RegionSites` lines its houses in a single row the way
  a ribbon village reads. About 61 houses strung along the street.

My own knowledge (no source for these fictional places, so every size,
aspect and angle above is a labelled game value): a sluice-and-fort
hamlet at a river mouth is a tight knot of houses hugging the lock and
dam, set broad across the water; a ribbon river village strung between
buitenplaatsen is a single line of houses drawn out along the bank.
That is the contrast the two forms give here.

How they now differ, measured: each blob's extent along the Lecht's
local tangent versus across it gives an elongation ratio (along /
across) of about **0.53 for Lechtsluis** (broad across, area ~56,000
m²) and about **3.1 for Lechtveen** (long along, area ~102,000 m²). The
check `_lecht_villages_differ` in `tests/region_tests.gd` requires the
sluice ratio below 0.9, the ribbon above 1.6, and the two to differ by
at least 1.0 (all game values). A round blob scores ~1.0 on both, so if
either village reverts to the default `_blob` the check fails.

For a render, compare the two with top-down views looking straight
down, about 700 m across each:
- Lechtsluis: centred on **(12224, 1883)** — a compact cluster broad
  across the river, the church on its green.
- Lechtveen: centred on **(12116, 4783)** — a long ribbon of houses
  lining a single street up the Lecht.

### Drainage mills at a sourced density

![The Wijde's gang of three, and a peat polder's mill on its boezem](mills.jpg)

Top: the Wijde (a drained lake, about 322 ha) is kept dry by **one gang of
three mills** at its corner nearest the Amel: the lower mill on the polder
floor, the middle at the dike's foot, the upper on the dike by the
ringvaart. Bottom: a peat polder's mill at its outlet on a river.

Sources, read in full (quotes and links in `docs/HANDOFF.md`):
- Beemster, 7,100 ha: 43 mills in three stages in 1612, about 165 ha a
  mill (Renes, *Tijdschrift voor Historische Geografie* 1998, citing
  Bouman 1853).
- Starnmeer, about 575 ha: four mills standing together in its deepest
  corner, about 144 ha a mill (Thurkow, *TvHG* 1988).
- Delfland peat polders: the Veenpolder, 795 ha, had one mill, found too
  few, and got a second in 1654; the Binkhorstpolder, 220 ha, had one
  (*Historisch Voorburg* 2021).

Game values drawn from them:
- **The Wijde: 3 mills, about 107 ha a mill.** That is a bit denser than
  the Beemster and Starnmeer ratios. The Wijde lies as deep as they do,
  and a gang needs a mill for each stage whatever the area.
- **The peat: cut into polders of about 300 ha** (`PEAT_HA_PER_MILL`),
  each with one mill 22 m back from its river, canal, wetering or mere.
  That gives 14 mills, about 290 ha a mill. One polder has no boezem
  water of its own; its mill stands at the polder's edge nearest one.
- **No mills in the river-clay basins:** no figure was found.

Checked by `_mill_density` in `tests/region_tests.gd`. The Wijde must
have 100-200 ha a mill, with its mills within 100 m of each other. Each
peat polder must be 150-450 ha, its mill on its own peat, clear of
villages and at least 200 m from any other mill.

Not drawn yet:
- the small basins between a gang's stages;
- the ditch (tocht) that carries water to the one mill standing back
  from the water.

The peat stands at -0.3 m, just above the boezem (-0.6 m), so as the
ground is drawn the mills lift water downhill. By 1650 the peat polders
had sunk below their boezem, which is why they needed mills. That is my
own knowledge, unverified here. Lowering the peat touches ditches, dikes
and every height test, so it is left for its own change.

### The peat below its boezem, behind kades

![A wetering between kades over the sunken peat; the Grootmeer's kade with the polder ditches stopping at it](peat_kades.jpg)

The peat fields now lie at **-1.0 m** (`RegionLayout.PEAT_LEVEL`). That
is 0.4 m below the boezem at -0.6 m, so the polder mills lift the water
up into it. By the 17th century the drained peat had shrunk and sunk
below its outlet water, which is why the polders needed mills. That is
my own knowledge, unverified here, and both heights are game values.

- **Kades:** every river, canal, wetering and mere through the peat is
  held off it by a low kade with its crown at -0.2 m
  (`RegionLayout._peat_kades`, at the plan's 16 m cells). The 1 m ground
  adds a crown along each channel (the `bank` in
  `RegionGround.CHANNELS`) and along each mere's shore (`F_SHORE`).
- **Ditches:** a polder ditch stops at the kade. Its water is the
  polder's (about -1.3 m), not set by the ground it is cut into.
- **Yards:** each yard is levelled at the mean of the land under it, so
  a yard on a kade's flank is flat too.
- **Unchanged:** the marsh (unembanked, -0.3 m) and the clay (-0.4 m).

Checked by `_peat_below_boezem` in `tests/region_tests.gd`. Over 265
walks out from boezem water across the peat, the land must rise at least
0.2 m above the boezem before it falls to the fields. No boezem water may
stand on land beyond the bank. The fields must average at least 0.25 m
below the boezem (they come out at -1.01 m). With the kades switched
off, this check fails, and so do the Amel dike and dry-spawn checks.

Known flaw: a thin strip of land between two waters shows the plan's
16 m grid as a stepped edge.

### The Wijde's gang: tocht, basins and race

![The gang from above, tocht to race; and from the polder floor, the basins raised on their kades](gang_basins.jpg)

The three mills now spread across the band inside the ring dike. They
stand 105, 55 and 10 m in from the dike's crest
(`RegionLayout.GANG_MILLS`), and each lifts the water a stage
(`GANG_LEVELS`, `gang_waters`, cut by `RegionGround`'s `F_BASIN`):

- a **tocht** at the polder ditches' level (-4.65 m) brings the water
  to the lower mill;
- **basin 1** (-3.30 m) lies between the lower and middle mills, on
  kades;
- **basin 2** (-1.95 m) stands about 2.3 m above the polder floor, on
  kades with 1:2 flanks;
- a **race** at the boezem (-0.6 m) runs from the upper mill through
  the ring dike, under its road in a culvert, into the ringvaart.

Each stage lifts about 1.35 m, a third of the way from the polder ditches
to the boezem. That figure is a game value. The one sourced fact behind
it is from Renes 1998: the Beemster's gang needed a fourth stage once its
ground had sunk by up to a metre, so one stage lifted well under a
polder's depth.

Checked by `_wijde_gang_waters` in `tests/region_tests.gd`:
- each water stands at its level and above the one before;
- its kades stand above its water on both sides;
- a mill stands between each pair of waters;
- the upper basin stands more than 1.5 m above the polder floor.

### The inland mill's molensloot

![The molensloot on its kades running from the inland mill; its mouth on the Grootmeer](molensloot.jpg)

One peat polder has no boezem water of its own, so its mill stands at
its edge nearest the boezem. It now lets its water out by a
**molensloot** (`RegionLayout._molensloot`, `mill_waters`): a ditch at
the boezem's level (-0.6 m), on kades over the sunken peat, about 750 m
straight to the Grootmeer. The handoff had called this a "tocht". A
tocht carries polder water *to* a mill; what is needed here carries the
lifted water *away*, at boezem level.

Source: Delfland's Binnenmolen, built mid-polder in 1621, "loosde via
een molensloot op de Broeksloot", and the Nieuwe Veenmolen of 1654 was
"via een haaks op de Schenk gelegen molensloot verbonden met een vaart"
(*Historisch Voorburg* 2021). Drawn straight, as a dug ditch; its width
(5 m) is a game value.

Its kades stop at open water, so the mouth opens into the mere. The
first version had them run on as a spit that shut the mouth.

Checked by `_molensloten` in `tests/region_tests.gd`:
- along the sloot, water stands at the boezem level, with kades above it
  on both sides;
- metre by metre from 60 m up the sloot into the mere, the water is
  unbroken. The shut-mouth version fails this.

The same mouth check now covers the Wijde gang's race into the
ringvaart. It starts past the ring dike's road, which crosses on a
culvert.

### Cheaper settings for the lag (before above, after below)

`perf_settings.jpg`: the opening view toward Zijlmonde and a garden at
about 650 m from the town's houses, with the old settings above and the
new below. Measured on the spawn view and a 20 s run (performance
monitors, so independent of the GPU): draw calls 674 → 340, triangles
4.1 M → 2.0 M, loaded terrain chunks 344 → 172, nodes 10.5 k → 8.6 k.

- Near 1 m terrain reaches 200 m (was 300); the far view's hole follows it
  (`view_distance - 20`). The ditch pattern beyond 180 m is the far view's.
- One chunk built per frame (was 2): a chunk costs about 28 ms of main
  thread (13 ms mesh and collision, 10 ms vegetation), so this halves the
  worst hitch while walking but doesn't remove it. Building chunks on worker
  threads is the real fix (next section).
- Ground chunks cast no sun shadows (`TerrainWorld.ground_shadows`); they
  still receive them. Dikes lose their own shadow on the field below.
- Kit buildings hand over to their stand-ins at 300 m (was 600), kit trees at
  200 m (was 350); stand-ins and other props draw over shorter ranges (houses
  3.5 km, was 6 km). In Zijlmonde about 7 M triangles of kit houses lay
  within the old 600 m, before frustum culling.

### Chunks on worker threads

No picture: the ground looks the same. A test checks it is built the same,
vertex for vertex and plant for plant. Streamed chunks are now built on
`WorkerThreadPool` (up to 3 at once) from a `TerrainSnapshot`: the mesh,
the water and the plants. The main thread only hands the finished arrays
to the engine, up to 2 chunks a frame. The chunk underfoot, `load_around`
and edits are still built at once. A build that an edit overtakes is
dropped and asked for again.

On a 20 s run across the map, the main thread's time in terrain streaming
per frame (this container's CPU):

| | mean | p95 | worst | frames over 8 ms |
|---|---|---|---|---|
| on the main thread | 3.7 ms | 22.8 ms | 31.6 ms | 123 of 900 |
| on workers | 0.7 ms | 1.3 ms | 1.8 ms | 0 |

Both loaded about 124 chunks, and no chunk within 64 m of the player was
ever missing.

### The merchant's house on the Oude Kade, worked on in place

`house_in_place.jpg`: top left, the merchant Mol's house of c. 1600 on a
canal of Zijlmonde's old core, drawn from its data (stepped gable,
sandstone bands, cross windows) in the row of kit houses; top right, build
mode opened over the region at his door; bottom left, its facade view;
bottom right, back out on the quay with the door's prompt.

- **The address** (`RegionSites.ADDRESSES`, `_addresses`): the core canal
  house nearest the town hall whose plot is within 0.3 m of 6 m wide and at
  least 11 m deep, made exactly 6 x 11 m with its front where it was. No
  random draws, so nothing else moves. It is about 75 m from the town hall.
- **The house on the street** (`RegionHouses`): drawn by the same
  `HouseView` as build mode (exterior, no little street), as the career
  holds it: the work in hand, else as left after the job, else as Mol's
  data has it. The kit's stand-in takes over past 300 m.
- **Build mode in place**: the renovation scene added under the region at
  the house's frame, lit by the region's sun and sky (only the house's
  VoxelGI is its own). Its camera and picking work in the house's frame.
  The walker, the region's tools and HUD wait. The quay trees within 25 m
  and the two neighbours step aside while it is open. Esc or "Out onto the
  street" keeps the work with the job and puts you back at the door.
- **Not yet**: the house is still drawn in the toy materials (its pale
  brick and white bands stand out against the kit's darker brick), and
  furniture placed in it isn't kept when you step out mid-job (a
  commission's furnishing isn't part of its house data yet). Walking
  inside at full scale is the next step.

### Walking into the merchant's house

`walk_inside.jpg`: top left, Mol's house on the quay, its brick now the
kit's brick; top right, his voorhuis furnished in build mode (a table under
a Turkish table carpet, two Spanish chairs) and found as left when you walk
in, the front door swung open on the right; bottom left, the voorhuis and
its spiral stair from the walker's camera; bottom right, the first floor,
reached by the stair.

- **In at the door** (`RegionHouses`): the street house is solid as drawn
  (a trimesh per mesh: walls, floors, windows, stairs, roof, furniture);
  the kit box it used to have is gone. The front door hangs on its left
  jamb and swings in when you come within 2.6 m, but only for the house
  you're working on or have done; a stranger's stays shut and you knock.
  Indoors the camera comes in to 2.4 m and the walker narrows from 0.4 to
  0.3 m, so the 1 m doors let you by.
- **Stairs**: E at the foot or the head of a stair takes you up or down
  (a teleport; the spiltrap is far too steep for the walker). The foot and
  head are found from the stair's footprint, clear of walls, other
  fixtures and the hole in the floor above.
- **Work from inside**: E anywhere in the house you're working on opens
  build mode, and stepping out of it puts you back where you stood.
- **Its own floor**: the ground floor lies 5 cm over the highest ground
  under the house, and the ground under it is locked: no digging, no grass
  through the tiles.
- **Furniture kept with the house** (`HouseData.furniture`, room key ->
  pieces): stored when you step out mid-job and when you hand over, put
  back when you go in again, and drawn in the street house. A room whose
  walls have moved since loses its furniture, as in build mode.
- **One look, so far**: the house brick was written in linear values that
  read as sRGB (0.56/0.21/0.12 shows as a pale salmon). It now uses the
  kit's brick palette (`tools/region_kit/kit.py`) converted to linear, in
  every style, so the house matches its neighbours. The rest of the toy
  materials read close enough under the region's sun in these renders; a
  single shared shader for kit and house is not done.

### The old canals over the years

`street.jpg`: top, along Mol's canal and back the other way, both quays
lined with generated canal houses; bottom left, one of them from across
the street; bottom right, the same from the pavement, looking up.

- **Every quay house in the old core is a house** (`StreetHouses`,
  `data/street_1660.json`): 284 in Zijlmonde and Spaarnhem, each a valid
  `HouseData` with a type from its plot width (smal, huis, breed), storey
  heights, a brick partition between voorhuis and back room, a spiltrap,
  a hearth, a front door, windows in bays, a hijsdeur in the gable, and
  a year it was built in. The front (gable, windows, door, decoration) is
  what taste favoured in its district in that year, plainer where the
  owner has less money. The type sizes, the building curve and the drift
  rates are my game estimates, not sourced figures.
- **Fronts drift as the years pass.** When a job moves the year on, each
  owner may bring a part of the front up to date (a fixed chance per
  year and part, seeded per house, so a save reloads the same street).
  Twenty years on from 1663, 176 of the 284 fronts have changed in some part, and
  halsgevels have gone from 27 to 71 among the trapgevels. A finished commission nudges
  its district's taste (`Taste.nudge_after_sale`), so the street drifts
  further towards what you built.
- **Drawn cheaply** (`RegionStreet`): the houses are cut into 64 m
  blocks, and each block is one mesh per material, built on worker
  threads and drawn to 300 m; past that the kit's stand-in boxes take
  over. A shell is the house's outside only: walls, windows, doors, the
  gable and the roof, no inner plaster, no floors, no faces against the
  neighbours or the ground. The glass is opaque and dark, the room behind
  it unlit, so nobody sees through an empty house. Collision stays the
  kit's box.
- **The numbers** (this container, software rendering, so only relative
  figures mean anything): about 2,800 triangles a house, 796k for the
  whole street, 419 draw calls across 50 blocks; the street's worker time
  about 4.5 s in all, and placing a finished block at most about 7 ms on
  the main thread.
- **Not done**: a commission at one of these houses (its data is already
  a full `HouseData`, so it would take Mol's path through `RegionHouses`);
  a near version with rooms you can see into; sources for the figures
  above.

### Where the frame went (F3)

There is no picture for this one: it is about cost. Press **F3** in the
region for the overlay, **Shift+F3** to copy its report (also written to
`user://perf_report.txt`), and **F4** while it is open to step the graphics
quality (high, medium, low; kept in `user://settings.cfg`).

The overlay shows frame time and GPU time, the renderer's draw calls and
triangles, each system's main-thread milliseconds (`Perf.note`), worker
time, what is still streaming in, set-up times, and the last hitches with
the GPU time of the frame and any script that took a quarter of it.

Measured here on a scripted walk from the spawn to Mol's canal (software
rendering in this container, so the counts and script times mean
something, the frame times do not):

| | before | after |
|---|---|---|
| HUD script, every frame | ~9–12 ms | ~0.1–0.5 ms |
| triangles at Mol's canal | 9.8M | 3.5M |
| of those, shadow passes | 7.2M | 2.0M |
| draw calls there | 346 | 424 |
| terrain planning, standing still | ~1.4 ms a frame | 0 |
| UI tone probe | whole scene again every 0.4 s, read back synchronously | only after the view moves, at most 1/s, no SSAO/SSIL/SSR, read back asynchronously |

- **The HUD**: asking for the door prompt rebuilt Mol's whole house from
  its saved data every frame (`RegionHouses.door`). The door point is now
  cached and cleared when the house is redrawn.
- **Kit models near**: they were one multimesh per 512 m block, so in
  town every kit building in the block was drawn, behind you too, and again
  into each of the sun's four shadow cascades. They are now in 128 m cells
  under the block's stand-ins (`visibility_parent`, Godot's HLOD), so the
  view and each cascade cull cell by cell; the swap to stand-ins happens
  where it did. Buildings cast their shadows from their stand-ins (tens to
  a few hundred triangles against thousands); trees keep their own shadows for the
  dappled shade. Side by side the canal views match.
- **Quality**: high is the look as it was. Medium turns off SSIL and SSR
  and uses two shadow cascades to 100 m. Low also turns off SSAO and MSAA
  (FXAA instead), shadows to 60 m, and renders 3D at 77 % with FSR.
- **Not done**: the far terrain (about 550k triangles in two draws) and
  the 18 s region load in this container (layout 6 s, ground, far view and
  props about 2–3 s each) are untouched; the overlay's set-up line shows
  them on your machine.

## Clients on the canals

![Grietje Pieters waits at her door on the Oude Kade](canal_client.jpg)

Five hand-written clients now live in canal houses of the old cores:
four on the Oude Kade in Zijlmonde and one on the Turfkade in Spaarnhem
(`data/clients_1660.json`, the entries with `commission` and
`street_house`). All of them are fictional; no names are taken from real
Amsterdam or Haarlem families.

| Client | House | Wants (judge goals) | Reputation | From |
|---|---|---|---|---|
| Grietje Pieters, linen-draper's widow | smal, 1604 | new front | 0 | 1663 |
| Jan Hendricksz Brouwer, cooper | huis, 1611 | front room | 3 | 1663 |
| Neeltje Claes and Willem Backer, newly-weds | huis, 1598 | best room | 6 | 1665 |
| Jacob Teunisz, grain factor (Spaarnhem) | huis, 1608 | front + front room | 10 | 1665 |
| Abraham de Coster, wine merchant | breed, 1626 | the whole house | 15 | 1667 |

- **Where they live.** A client's house isn't drawn by hand. It is the
  n-th quay house of their type (by width, as in `street_1660.json`),
  counting out from the town hall (`RegionSites.all_addresses`). It is
  generated as its neighbours are, but with the client's building year
  (`StreetHouses.make`, `address_houses`). The career keeps that house
  as `base_houses`, unsaved; build mode works on a copy, and the
  finished house is kept in `houses` as Mol's is.
- **How they ask.** At most three ask at once, those needing the least
  reputation first (`Career.street_offers`). They are listed on the board
  and stand at their doors. The door prompt says what they want, and E
  knocks: with your hands free, that takes the job and they say their
  piece; E again goes in. A client you lack the reputation for says so; a
  client whose year hasn't come yet keeps the door shut.
- **Prices.** Budgets and fees are game estimates, scaled from Mol's
  (budget 1000, fee 160, for five goals) to the size of each job, and
  checked against `building_1660.json` prices: a neck gable is 90, so
  Grietje's 320 pays for the gable, windows and a door.
- `region_tests` checks that each client's house starts with their
  goals unmet, since a generated house could happen to satisfy one
  already.

## Stairs on foot

Walking into the foot or head of a stair now takes you along it, tread by
tread, at a slow walk (`Player._climb`, 1.6 m/s along the treads). There
are two kinds:

- **steektrap**: about 3 m deep and rising a full storey;
- **spiltrap**: a spiral round a post in a 1.5 m square.

On the stair, any direction but back carries you on, and back turns you
round once per press. That way the spiral works however the camera faces.

The climb follows a path, not physics on the steps. These stairs are steep
by modern standards (the Getty case study on Our Lord in the Attic says
"steep 17th-century stairs"), and a 0.4 m capsule on 0.2 m treads at that
angle snags or slides. A path keeps the climb calm and predictable.

E at either end still takes you straight to the other end, for anyone who'd
rather not walk it.

## One light for houses and kit

![The Oude Kade before (top) and after (bottom)](one_light.jpg)

The full houses and the street fronts used to be lit with the
interior-scene toy light (`LookMaterials` "toy": hard cel bands, its own
fill), while every kit model beside them used the region's light. So a
canal house read as a different game from its neighbours.

They now share one lighting model and one grade:

- `LookMaterials` has a style "region": the same material bodies, the brick
  courses, plaster and paint all as before, with `look_light.gdshaderinc`'s
  `light()` and its new `lk_grade()`.
- The region's houses, the street fronts and build mode over the region use
  that style. The kit models (`models.gdshader`) use the same function, so
  changing the look (`LOOK=toy|painterly|flat`) moves
  every building together.

Build mode on its own (the prototype and the standalone renovation scene)
keeps the toy light, which was made for its diorama lighting.

The colour palettes are not merged. A material is still a material body
(`BODIES`) on the house side and a vertex colour plus surface kind on the
kit side. In the render above, the remaining difference is the brick colour
itself, not the light.

## Headroom for weather and seasons

Measured at four fixed views (counts from Godot's render info, at
1280x720 under llvmpipe: the counts hold on any GPU, the times here don't).

| View | Triangles | Draws | Shadow triangles (high / medium) |
|---|---|---|---|
| Spawn on the dike | 1328k → 817k | 204 → 208 | 281k / 84k |
| Oude Kade quay | 2883k → 2394k | 1718 → 759 | 3456k / 882k |
| Open polder | 922k → 416k | 233 → 242 | 115k / 42k |

What changed:

- **Far terrain in tiles.** The far view was one 500 x 500 grid, 553k
  triangles drawn whole from every view, plus a ring past the map that
  discarded its pixels across the whole map. It is now 2 km tiles, each
  with three levels of detail (31, 125 and 500 m quads, switching at 3 and
  7.5 km), with skirts to hide the cracks between levels. The ring is 24
  tiles round the map with a real hole. The far view is now 42-53k
  triangles, and the aerial renders are unchanged.
- **Wood canopy per 512 m block.** Woods far off were one multimesh per
  128 m cell, drawn at any distance: from the quay, over a thousand draws.
  Now there is one per block, and a cell's masses are hidden, by zeroing
  their transforms, where its trees are loaded.
- **Tree shadows by quality.** On high, trees cast their own shadows, the
  dappled shade under the limes. On medium and low they cast their
  60-triangle stand-in's shadow instead, so the shadow pass at the quay
  drops from 3.5M to 0.9M triangles.

### Building mist and seasons cheaply

This is my own reasoning from how Godot renders, not measured on your GPU:

- **Morning mist**: use the environment's height fog (fog density plus
  `fog_height` / `fog_height_density`). It is computed in the shading we
  already do, so it costs next to nothing, and it lies low over the polders
  the way ground mist does. Volumetric fog is the expensive route (a 3D
  grid computed every frame); keep it as a high-quality extra if at all.
  Mist cards (big soft quads) cost overdraw; use a few, not fields of them.
- **Seasons**: one global shader value (like `look_style`) read by the
  shaders that already exist: ground and leaf colour, leaf cards thinning
  in autumn (fewer leaf pixels, so cheaper), snow on surfaces that face up
  (roofs, ground) from the normal. That is a few instructions per pixel,
  with no new draws. New geometry (bare-branch trees for winter) is the
  part with a real cost; it is mostly content work.
- What would eat the headroom: more alpha-tested leaves, more shadow
  casters, and screen-space effects stacked on top (SSIL and SSR are on in
  high). F3 shows the GPU time for each quality level, so measure it on
  your machine before and after each effect.
