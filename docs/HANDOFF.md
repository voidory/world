# Handoff: where the region stands and what to do next

Written for whoever picks the repo up next, human or agent. Read
`README.md` (the game and how to run it), `docs/PLAN.md` (the game's
decisions) and `lookdev/README.md` (how the region was built and why,
step by step, with renders) first.

## The bar

The player the region is built for knows Dutch history. So
**historical accuracy comes before liveliness**. Every claim about the
17th century in code comments or docs says where it comes from: a
source with a link, or "my reading" / "my own knowledge". Never invent
a number. If no source gives a figure, say so in the doc and choose a
value openly as a game value.

## Working on the repo

- **Engine:** Godot 4.6 stable (Forward+). Blender 4.0 builds the
  building and tree models. Neither needs installing; both are
  downloads:
  - Godot: unzip
    `https://github.com/godotengine/godot/releases/download/4.6-stable/Godot_v4.6-stable_linux.x86_64.zip`.
    The tests and smokes run headless, with no GPU.
  - Blender (only to add or change models): unpack
    `https://download.blender.org/release/Blender4.0/blender-4.0.2-linux-x64.tar.xz`.
  - No network either? Push a branch and let CI run the tests and
    smokes.
- **On a fresh checkout,** run `godot --headless --path . --import` once
  first. Without it the `class_name` lookups fail. If the home folder
  isn't writable (a sandbox), point `HOME` and `XDG_DATA_HOME` at a
  writable folder, because Godot keeps its user data there.
- **Unit tests** (about 45 s, currently 383 checks):
  `godot --headless --path . -s tests/run_tests.gd`. The region checks
  are in `tests/region_tests.gd`.
- **Smoke runs:** `tests/{region,proto,renovation,career}_smoke.gd`, run
  the same way. Afterwards delete `career.json` and `region.save` from
  Godot's user data folder (`~/.local/share/godot/app_userdata/RPG
  World/`), or the next run starts from that save.
- **CI** (`.github/workflows`) runs the unit tests and the smokes on
  every push. The region smoke's "set down at Spaarnhem" check used to
  fail now and then on CI. The ground at the landing hadn't streamed in
  yet, so the player fell through and was sent back to the start.
  `RegionTravel._alight` now builds the ground and collision there
  first. If it fails again, its message says why.
- **Screenshots:** `xvfb-run -a godot --path . -s tools/region_shot.gd --
  out x z yaw pitch arm [x z yaw pitch arm ...]`, with `NOHUD=1` to hide
  the HUD. It writes `out_0.png`, `out_1.png`, and so on.
  - Yaw 0 puts the camera south of the point looking north; 180 puts it
    north looking south.
  - Pitch -89 with arm 330 gives a top-down view of about 600 m.
  - Each shot takes minutes on a CPU-only machine.
  - **No GPU or Xvfb on your machine?** Use the `render` workflow
    (`.github/workflows/render.yml`). It renders on GitHub's runners with
    software Vulkan and uploads the PNGs:

    ```
    gh api -X POST repos/voidory/world/actions/workflows/render.yml/dispatches \
      -f ref=main -f "inputs[shots]=7650 1500 0 -89 340  7450 1100 200 -30 200"
    # find the run, wait for it to finish, then fetch the artifact
    gh api "repos/voidory/world/actions/workflows/render.yml/runs?per_page=1" --jq '.workflow_runs[0].id'
    gh api repos/voidory/world/actions/runs/RUN_ID/artifacts --jq '.artifacts[0].id'
    gh api repos/voidory/world/actions/artifacts/ARTIFACT_ID/zip > shots.zip
    ```

    - `ref` can be any pushed branch, to render work before it's merged.
    - Shots come back as `shot_0.png`, `shot_1.png`, and so on.
    - Each shot takes about 20 minutes on the runner (software
      rendering), so ask for a few at a time; the job stops at 3 hours.
    - Look at the renders before calling visual work done.
- **Models:** `blender -b -P tools/region_kit/build.py -- name ...`
  writes `assets/region/name.glb`. The game reads the .glb files at run
  time, so they need no import step. Every kit model also needs:
  - a far-view stand-in in `RegionModels.stand_in`;
  - a footprint in `RegionModels.SIZES` (used for collision and by the
    tests);
  - a draw distance in `RegionProps.RANGE`.
- **Throwaway debug scripts:** `extends SceneTree`, then
  `RegionLayout.load_file()`, `L.generate()`, `RegionGround.new(L)` (which
  builds the sites too). Delete them afterwards.

### How the region is built

1. **`RegionLayout`** draws the plan: a 16 m cover grid plus lines for
   waters, roads, settlements, town plans, canals and streets.
2. **`RegionSites`** places every building and tree as a site dict.
3. **`RegionGround`** builds the 1 m ground from the lines and adds
   bridges and sluices where lines cross.
4. **`RegionProps`** draws the sites as multimeshes.

### Gotchas

- **Changing the layout ripples.** `shore_y` and the Amel's mouth feed
  the whole river, and the sites share one random number generator.
  Change either and towns, locks and test sample points far away move.
  The harbour work hit this: a lock 4 km south broke. Keep fixed what
  others depend on, such as the Amel's mouth (see `shore_y`).
- **Town buildings must not overlap.** The test turns every footprint
  into a rotated rectangle and checks it against its neighbours. New
  kinds of town building need a `SIZES` entry and must go through
  `RegionSites._take` / `_cuts`.
- **Chunks are built on worker threads** in the region
  (`TerrainWorld.threaded`). A worker builds a chunk's mesh, water and
  plants from a `TerrainSnapshot` (the 3 x 3 storage chunks around it), so
  everything `TerrainChunk.compute` and `Vegetation.compute_chunk` call must
  only read: the snapshot and the source (`RegionGround.fill`,
  `ground_colour`, `water_table`, `density`). Never make these cache or
  write anything, and never change the layout or ground after generation.
  Something new built per chunk goes through `add_chunk_builder`.
  `region_tests` checks that a snapshot build equals a direct one.
- **Look shaders write linear colour.** A `vec3` written to `ALBEDO` in
  `LookMaterials` or a `.gdshader` is linear; a colour picked by eye or
  taken from the kit's vertex colours (`kit.py`) is sRGB. Convert it
  (about c^2.2), or the result comes out pale: the house brick did.
- **Houses at an address** (`RegionSites.ADDRESSES`) are drawn by
  `RegionHouses` from the career's `house_at`, never by the kit
  (`RegionProps` skips sites with an `address`). Build mode in the region
  works in the house's own frame: anything new in it that reads the mouse
  or places the camera must convert through the house's transform, as
  `RenovationTools.floor_point` and `Placer.room_ray` do.
- **Street shells are built on worker threads** (`RegionStreet`,
  `HouseView.shell`). In shell mode `HouseView` only fills arrays per
  material (`_bake_arrays`, `MeshKit.extrude_arrays`): no `Mesh`, no
  `Node`, no reading back from the rendering server, all of which either
  break or stall a worker. Model parts (`SHELL_PARTS`) are read once on the
  main thread in `warm_shell`. `LookMaterials` and `PropLibrary` lock their
  caches. Anything new drawn in a shell must keep to this; `_node` asserts.
- **Measure before guessing** (F3 in the region, `PerfOverlay`). A new
  system with per-frame work wraps its `_process` in `Perf.begin()` /
  `Perf.note("name", t)` so it shows there; worker jobs report with
  `Perf.note_worker`. Nothing the HUD or a `_process` calls each frame may
  build a house, load a file or walk every site: cache it.
- **Kit models near are per 128 m cell** under their block's stand-ins
  (`RegionProps._kit_group`, HLOD through `visibility_parent`); buildings
  cast shadows from the stand-in, trees (`TREE_KITS`) from themselves. A
  new kit kind that should keep its own shadow goes in `TREE_KITS`.
- **Barges, carts and their stops.** Moored ships and the palisade keep
  out of the barge's lane (`RegionLayout.BARGE_OFF`). Tests check that no
  stop is inside a building and that nothing blocks a route.

## Landing work

- Branch from the current `origin/main`, not a stale local copy.
- Before merging, rebase onto (or merge in) the latest main and rerun the
  unit tests and the region smoke on that state. Branches cut from the
  same base can each pass and still break together. #4's sea-dike test
  broke once #5's canal landed, and git showed no conflict.
- Prefer one open region PR at a time. `region_layout.gd`,
  `region_sites.gd` and `region_tests.gd` are touched by almost every
  task.
- Render the merged result, not only the branch, when the change is
  visible.

## Next, in order

- **Performance** (the user's call: it felt laggy everywhere on a mid
  GPU). First pass done (lookdev README, "Where the frame went"): ask the
  user for an F3 report (Shift+F3) from where it still lags before
  cutting more. Untouched so far: the far terrain mesh, the region's load
  time, avenue trees' shadows.

0. **Building design in the world** (the user's direction; the merchant
   Mol's house on the Oude Kade is the proof of concept, done: see lookdev
   README, "The merchant's house on the Oude Kade"). Next steps, each its
   own branch:
   - **Walk inside and one look**: done (lookdev README, "Walking into
     the merchant's house"): collision, the front door, stairs by E,
     furniture kept in `HouseData.furniture`, the brick on the kit's
     palette. Still open: one shared shader for kit and house materials;
     stairs you can climb on foot (needs step handling in `Player`).
   - **The street over the years**: done (lookdev README, "The old
     canals over the years"): every quay house in the old core without an
     address is a generated house (`StreetHouses`, `data/street_1660.json`)
     drawn as a shell in 64 m blocks on worker threads (`RegionStreet`).
     Fronts follow the taste curves and drift when the years pass after a
     job; your finished work nudges the district. Still open: a
     commission at any of these houses (the data is a full `HouseData`
     already, so it is RegionHouses' path); sources for the type sizes and
     drift rates, which are game estimates.
   - **Clients on the canals**: done (lookdev README, "Clients on the
     canals"): five hand-written clients (`data/clients_1660.json`, those
     with "commission" and "street_house") live in generated canal houses
     and ask a few at a time, on the board and at their doors. A new one
     is data only: the brief must use the judge's goals
     (`RenovationJudge.judge`), and `region_tests` checks that each starts
     with work to do. The drift rate stays as it is until the user has
     played it.
   - **Stairs on foot**: done. Walk into the foot or head of a stair and
     `Player` carries you along its treads (`RegionHouses.stairs` gives
     each a "path"); any way but back goes on, back turns you round. The
     steps aren't climbed with physics: these stairs run at about 45-60
     degrees, nearer ladders than staircases, and a capsule on steps that
     steep snags or slides. E at either end still jumps you to the other.
   - **One light**: done. Houses in the region use `LookMaterials`
     "region", lit and graded by `look_light.gdshaderinc` as the kit
     models are. Still separate: the palettes (house `BODIES` vs kit
     vertex colours and kinds); merge them only if renders show a gap.
   - **Headroom**: far terrain in LOD tiles, wood canopy per block, tree
     shadows from stand-ins below high (lookdev README, "Headroom for
     weather and seasons", with how to add mist and seasons cheaply).
     Still to measure on a real GPU: leaf overdraw (alpha-tested cards)
     and SSIL/SSR cost at high.
   - **Clean screen** (`region_hud.gd`, `tool_controller.gd`
     `needs_work_mode`): no tools or dig ring while walking; Q (or 1-4) takes
     them out on ground you may work, leaving it puts them away. Arrival
     captions, prompts as Label3D by their thing, purse toasts, first-time
     hints in user://settings.cfg, F2 fuller screen. Smoke: "no tools while
     you walk", "his name hangs by the door". Next: the study verb and the
     sketchbook (journal, ledger, map with pins).
   - **Study and sketchbook**: `study.gd` (entries from the sourced data,
     dating a front by eye, picking what's in view and in sight),
     `region_world.study()`, `region_book.gd` (Work, Notes, Ledger, Map),
     `region_map_view.gd`, a pin and compass in `region_hud.gd`;
     `Career.notes` saves what's studied. Tests: `tests/study_tests.gd`,
     smoke "studying Grietje's front", "a canal house read by eye", "the
     sketchbook opens", "a pin puts the compass up". Studying counts
     (README): a kind known in full +1 reputation, a client's place read
     before hand-in +1 on a good hand-in, live fashion in build mode for
     what you've studied. Balance unplayed: 8 kinds could give +8 in all,
     which opens the second zone (10) early if a player studies hard.
     Trees (willow, avenue, fruit) study from gardens_1660.json; the map
     draws roads and dikes. Open: no farmhouse details to study yet (farm
     parts: hay barrack, byre, yard); garden pieces you or clients place
     aren't sites, so they can't be studied.
   - **Day and mist** (`region_day.gd`, keyframes KEYS; the sky's stars;
     `day_night` global for lit windows in `look_materials.gd`). Tests:
     `tests/day_tests.gd`, smoke "mist at dawn". Open: no seasons (the
     sun's hours are early May / early August); farms and the kit models
     have no lit windows; the water is near black at night (it mirrors the
     dark sky); Amsterdam's 1669 street lamps could come to Zijlmonde's
     streets in the 1670s; light levels judged on llvmpipe renders, to
     check on a real GPU.
   - **Plants' cost** (measured at the spawn dike, triangles a frame
     with shadows, llvmpipe counts): reeds were 252k of 1.01M (187k of
     it their shadows); now 32k of 784k. Blades are one sheet drawn from
     both sides (`plants.gdshader`, the models' shader with cull off, via
     `models_body.gdshaderinc`); reeds beyond 45 m switch to a blade-a-
     triangle version with no shadow (`Vegetation.REED_NEAR`). Tufts (2k)
     and flowers (7k) were already cheap: vertex-colour gradients, no
     textures, normals up, no shadows.
   - **Seasons** (`region_season.gd`: the sun by date, looks by month,
     frost; globals `season`, `season_grass`, `season_leaf` declared in
     `look_light.gdshaderinc`; `region_ice.gd`, a slab under the player
     on frozen water; `Player.on_ice` skating; frost checks in
     `RegionTravel.refusal`, `RegionPlots.frozen`, `RegionGarden.place`).
     Water meshes carry a vertex colour: black where it never freezes
     (sea, Binnenzee). Tests in `day_tests.gd`, smoke "held winter".
     Open: winters are all the same (no mild ones, no thaw spells);
     distant low-detail street houses take no roof snow; no skaters,
     ice fairs (koek-en-zopie stalls), kolf players or tents yet;
     skaters (`region_skaters.gd`, up to 18 round you by day, models
     `skater_0..4`, `push_sledge`, `sleigh` in `region_models.gd`) have
     no collision and don't avoid each other or you; firs aren't told apart in
     the far stand-ins, so they go bare too.

Each item says where to work and what test proves it.

1. **Mills: finish the drainage picture.** The density is done (see "Done
   recently", with sources). Still open:
   - Mills in the river-clay basins (`Cover.BASIN`): no figure found yet.
     The clay (-0.4 m) is not lowered either: find its level first.
   - A thin strip between two waters shows the plan's 16 m cells as a
     stepped edge.
2. **Liveliness.** This needs no Blender. Every kit model has a stand-in
   built in code in `RegionModels` (`_person` around line 700, `_ship`
   around line 344). New figures can be written the same way and tested
   headless. A Blender kit version can follow later, built by a CI job if
   the local machine has no Blender.
   - people on streets and quays (`person` is already used in
     `region_world.gd`);
   - boats on the canals;
   - cattle in the meadows;
   - ships riding at their moorings (now static `ship` sites from
     `RegionSites._harbour`).

   Keep it within the performance budget: the region smoke prints build
   times, and the walkable chunks stream in. Use MultiMeshes for crowds
   and herds, as `RegionProps` does.
3. **Small follow-ups from review:**
   - The Middelwijde test's floor of 120 houses is tuned to today's seed.
     A check that houses line the crossroads' arms would survive
     unrelated layout changes better.
   - The crossroads plan fits a drained-lake village (Middenbeemster sits
     where the Beemster's main roads cross). That is unsourced reviewer
     knowledge: add a source or a "my own reading" note in the code.

## Done recently, for context

- Lag: shorter draw ranges (near terrain 200 m, kit buildings 300 m, no
  ground shadows), then chunks built on worker threads. The main thread's
  worst streaming frame went from about 32 ms to under 2 ms on a run
  across the map (see lookdev README, "Cheaper settings" and "Chunks on
  worker threads").

- Towns in blocks: terraces, walled gardens, quays, corner houses.
- Zijlmonde's old core runs along the Amel inside the canal ring, with
  burgwallen and churches.
- The port: warehouses, the weigh house, hofjes, a palisade and fluyts,
  and the straightened front.
- A canal behind Zijlmonde's waterfront, lined with warehouses, joining
  the canal ring's ends (PRs #1, #5).
- The sea dike inside the town is paved as a street up to the house
  fronts (PRs #2, #4).
- Spaarnhem runs long along the Spaar, with church and market off the
  river (PR #3).
- Drainage mills at a sourced density (`RegionLayout._wijde_gang`,
  `_peat_mills`; test `_mill_density`; `lookdev/README.md`). The Wijde,
  about 322 ha, has one gang of three mills at its corner by the Amel,
  about 107 ha a mill. The peat is cut into polders of about 300 ha, each
  with a mill at its outlet on the boezem (14 mills, about 290 ha a mill).
  Sources (read in full, Dec 2026):
  - **Beemster, a drained lake:** 7,100 ha. Mills "steeg van 21 in 1608
    naar 26 (in twee trappen) in 1609 en 30 in 1610, 41 in 1611 en 43 in
    1612", with a third stage added in 1610/11 and a fourth in 1632 (49
    mills). That is about 165 ha a mill in 1612. H. Renes, "Op het water
    herwonnen: het droogmakerijenlandschap van de Beemster",
    *Tijdschrift voor Historische Geografie* 1998-3, citing Bouman 1853,
    p. 131, and Van de Ven 1993, p. 131.
    https://journal-archive.aup.nl/tijdschrift-voor-historische-geografie/1998/Renes_H._-_Op_het_water_herwonnen._het_droogmakerijenlandschap_van_de_Beemster_-_jaargang_1998-3.pdf
  - **Starnmeer, a drained lake near the Wijde's size:** "aangelegd van
    1632 tot 1643 ... (oppervlakte circa 575 hectare)". At its making it
    had "twee kapitale vijzelmolens, zij het in combinatie met twee
    vertrouwde schepradmolens", so 4 mills, about 144 ha a mill. Its
    pumping stands "in die hoek" where the polder is deepest. A.J.
    Thurkow, *Tijdschrift voor Historische Geografie* 1988-1.
    https://journal-archive.aup.nl/tijdschrift-voor-historische-geografie/1988/Thurkow_A.J._-_Droogmakerijen_-_jaargang_1988-1.pdf
  - **Peat polders near The Hague (Delfland):** the Veenpolder, 795 ha,
    had one mill. It "had niet voldoende capaciteit om de hele polder te
    bemalen", so a second was added "in 1654 midden in de polder". The
    Binkhorstpolder, 220 ha, had one mill from 1461, rebuilt mid-polder
    in 1621 because the edge mill "kon deze de polder nauwelijks droog
    houden". That is about 220 to 400 ha a mill around 1654. *Historisch
    Voorburg* 27 (2021) no. 1, "Vierhonderd jaar Voorburgse
    poldermolen", local history from the Delfland archive.
    https://www.historischeverenigingvoorburg.nl/download/hv27-1-molen-de-vlieger.pdf/9ddf94002694c76ca8ce4d3c1cc9a894
  - **Weaker, from Wikipedia (nl, "Schermer (droogmakerij)"), citing
    Keunen 1981 and Schilstra 1971:** 52 mills drained the Schermer
    (1633-35). They stood in gangs of 5 lower, 5 middle and 6 upper
    mills, plus 14 section mills, one to each section. No area is given
    there; other pages say about 4,770 ha (unverified).
- The inland peat mill lets out by a molensloot on kades to the
  Grootmeer (`RegionLayout._molensloot`, test `_molensloten`). Source: a
  Delfland mill of 1621 "loosde via een molensloot" (*Historisch
  Voorburg* 2021).
- The Wijde's gang has its waters: a tocht to the lower mill, two
  basins on kades between the stages (-3.30 and -1.95 m), and a race
  through the ring dike into the ringvaart, about 1.35 m a stage
  (`RegionLayout.gang_waters`, test `_wijde_gang_waters`).
- The peat lies below its boezem (-1.0 against -0.6 m), held off by
  kades along every river, canal, wetering and mere through it. Polder
  ditches stop at the kades. Test: `_peat_below_boezem`. See
  `lookdev/README.md`. Sinking as the reason for mills is the reviewer's
  own knowledge, unverified.
- The countryside (PR #6): the spawn looks north to Zijlmonde; the
  Breede meanders; Middelwijde is a crossroads village; Lechtsluis is a
  compact sluice cluster and Lechtveen a ribbon along the river.

The lookdev README has each step's renders and sources.
