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

Each item says where to work and what test proves it.

1. **Drainage mills at a sourced density.** Polder mills come from
   `RegionLayout` (`mills.append`, around line 454: Wijde ring only) and
   are placed by `RegionSites._mills`.
   - **Research first.** No reliable count of mills per area has been
     found yet. A popular claim of over 1000 mills in Holland is
     unverified. The sites tried from a sandboxed agent (molendatabase.nl,
     Wikipedia) answered 403. Research from a machine with web access, or
     ask the owner for a figure.
   - **If there's a sourced figure,** e.g. the area one mill could drain,
     place mills per polder or peat district along its outlet water,
     with the source in a comment. If not, pick a game value and say so
     in `lookdev/README.md`.
   - **Test:** mill counts per district, each mill on a dike or ditch
     outlet, none in a town.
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
- The countryside (PR #6): the spawn looks north to Zijlmonde; the
  Breede meanders; Middelwijde is a crossroads village; Lechtsluis is a
  compact sluice cluster and Lechtveen a ribbon along the river.

The lookdev README has each step's renders and sources.
