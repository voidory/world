# Interior mockup: a voorhuis, Amsterdam, 1663

`mockup.gd` builds one finished room the way the game might ship it: a
merchant's front hall (voorhuis) with a back room seen through the doorway,
the street and canal outside, and the build-mode interface over a section cut.
It exists to set the tone for the game and to be approved or argued with.
It is not game code: nothing here is interactive.

![contact sheet](mockup/contact_sheet.png)

| Shot | File |
| --- | --- |
| Build mode: section cut, commission card, style note, catalogue, placement ghost | `mockup/ui.png` |
| Doorkijkje through the voorhuis into the back room (after de Hooch) | `mockup/hero.png` |
| Windows on the left, sun through leaded glass (after Vermeer) | `mockup/side.png` |
| Still life on the table | `mockup/detail.png` |
| Evening: hearth, candles and chandelier | `mockup/evening.png` |
| The diorama without the interface | `mockup/diorama.png` |

```bash
# Catalogue icons first (the interface uses them), then the shots.
godot --path . --rendering-method forward_plus -s lookdev/mockup.gd -- <out_dir> icons
godot --path . --rendering-method forward_plus -s lookdev/mockup.gd -- <out_dir> hero,detail,side,evening,diorama,ui
```

Each shot takes one to two minutes on a software Vulkan renderer (lavapipe).
`MOCK_DEBUG=sun|spots|nogi|none` isolates the light sources, for lighting work.
`scripts/art/mesh_kit.gd` (class `MeshKit`) holds the shape builders: lathe, tube,
superellipsoid blob, table carpet drape, pleated cloth, ribbon, extrusion,
frustum.

## What is in the room

All of it is procedural: no textures, no imported meshes.

- **Shell.** Floor of white and black marble laid diagonally (honed, slightly
  uneven slabs); red tiles in the back room. Lime-plastered walls with a
  skirting of Delft tiles under an oak rail. Two oak cross windows
  (kruiskozijnen): leaded upper lights with a heraldic roundel, casements
  below, inside shutters (one pair closed), an iron hook to open them. A street
  door with a leaded fanlight. Ceiling of moerbalken on carved corbels
  (sleutelstukken) with joists over them.
- **Fireplace.** Delft-tiled cheeks, cast-iron fireback, Tuscan columns, a
  sloping hood with a seascape on it, a pleated red valance with braid and
  fringe, andirons and logs. In the evening, coals and flames.
- **Furniture.** A kussenkast on bun feet with a five-piece porcelain
  garniture; a table with bulb legs under a Lotto-type carpet that falls in
  folds to the floor; three Spanish chairs (walnut, tooled leather, brass nails
  and finials), one with a velvet cushion; a stoof with its fire pot; a virginal
  with its painted lid propped, an ebony mirror above; a lute on a chair.
- **Walls.** A wall map of Holland on rods, two portraits, a still life, a
  landscape, all in ebony frames tipped forward from the wall.
- **Light fittings.** A brass chandelier (six arms) and a candlestick on the
  table.
- **Still life.** A linen napkin, a pewter plate, a lemon peeled in a spiral
  that hangs over the plate's rim, a knife, a roemer of white wine, a pewter
  jug, bread on a Delft dish, a folded letter with a red seal.
- **Small things.** A goldfinch in a cage by the window, red slippers by the
  doorway with a broom against the wall, a green serge curtain on an iron rod.
- **Back room.** A box bed (bedstee) behind doors, a plate rack, a bucket, a
  rush chair, and a maid with a jug, framed by the doorway.
- **Outside.** Cobbled quay, stone bollards, the canal; across it a quay with
  lindens and gabled house fronts in haze. The neighbouring houses appear as
  cut shells in build mode, furnished as a family room and a merchant's store.

Modelling rules followed: no bare boxes on furniture (bevelled edges, worn
lighter where hands and feet rub); turned parts are lathed from real profiles;
cloth is draped or pleated, not flat; tiles and marble slabs each tilt a
little; one window has its shutters closed, the other open, so not everything
repeats.

### Scale check

| Item | Size | Target |
| --- | --- | --- |
| Doorway to the back room | 2.15 m | 2.0–2.2 m |
| Street door | 2.35 m, fanlight above | deliberately tall: a canal-house street door, not an inner door |
| Chair seat | 0.47 m (0.52 m with cushion) | about 0.45 m |
| Table top | 0.76 m | about 0.75 m |
| Ceiling | 3.8 m | a tall voorhuis; usual for a merchant's house |
| Window sill | 0.78 m | |

### Lighting

The street faces south-west. In the afternoon the sun comes in through the
leaded windows and lays long patches across the floor and the table carpet,
with the lead cames printed in shadow. Glass that is transparent casts no
shadow in Godot, so each light of glass has a shadow-only twin cut out with an
alpha scissor. Soft spotlights stand in for sky light through the windows; the
back room gets its own sky light, so the doorway glows. The VoxelGI is
re-baked whenever the room changes, as a building game would. In the evening
the hearth and the candles are the only sources.

## Sources

How sure I am of each, in brackets.

- **Tables carry carpets, floors do not.** Turkish carpets over tables are
  everywhere in Dutch genre painting (Vermeer, de Hooch, Metsu, Ter Borch).
  This is the general consensus of the literature on Dutch interiors. (Sure.)
  The game's style note says so in brief.
- **"Lotto" carpets**, yellow arabesque lattice on red, from the Ushak region,
  named after Lorenzo Lotto, who painted them. They appear in Dutch paintings
  as table covers. (Sure.) The pattern here is drawn from memory of the type,
  not copied from a particular carpet. (A guess in its details.)
- **Johannes Vermeer**, *The Music Lesson* (c. 1662–65): a virginal with a
  painted, inscribed lid, a mirror above it, a carpet over the table, a white
  jug, a viola da gamba on the floor. *The Art of Painting* and *Officer and
  Laughing Girl* show wall maps on rods: Visscher's Seventeen Provinces and
  Berckenrode's Holland and West Friesland. Lion-head chairs and lower inside
  shutters recur in his rooms. (Sure.)
- **Pieter de Hooch**: the doorkijkje, a view through one room into a brighter
  one beyond, and marble or tiled floors (e.g. *Interior with Women beside a
  Linen Chest*, 1663). (Sure.)
- **Carel Fabritius**, *The Goldfinch* (1654): the bird on its perch, here put
  in a cage. (Sure about the painting; the cage is my licence.)
- **Samuel van Hoogstraten** (attributed), *The Slippers* (c. 1658), Louvre:
  slippers left in a doorway, a broom against the wall, an empty room. (Sure
  about the painting.)
- **Rembrandt's 1656 inventory** lists Spanish chairs with velvet seats, an
  ebony-framed mirror and many paintings in black frames. (From memory: check
  the transcription before quoting it in the game.)
- **Rembrandthuis, Amsterdam**: a reconstructed 1630s–50s house; box beds, a
  tiled fireplace with a valance, a kitchen with a plate rack. (Sure.)
- **John Michael Montias**, inventory studies of Delft and Amsterdam
  households, for which rooms held which furniture. (A general source, not
  consulted for specific facts here.)
- **Petronella Oortman's dolls' house** (Rijksmuseum, c. 1686–1710): the
  "toy" look and the furnishing of a rich household. It is about 25 years
  later than 1663. (Sure.)
- **Stoof**: a wooden foot warmer with holes, over an earthenware pot of
  embers. (Sure.) **Roemer**: green glass with prunts on the stem. (Sure.)

### Guesses and licences, flagged

- The **kussenkast** with full cushion panels is mostly a later form (about
  1660–1700); in 1663 it is new and fashionable rather than usual.
- A **five-piece garniture** (kaststel) on a cupboard is mostly a 1680s-and-
  later convention. Here it is early.
- The **fireplace columns** and the hood's proportions are a plausible
  composite, not copied from one fireplace.
- The **virginal's case paint** and lid painting are guessed.
- The **corbels'** ogee profile is generic.
- **Prices** in the catalogue are placeholders, not researched.
- The **client**, "Weduwe Aeltje Corsten", is fictional, and so are her brief
  and the budget.
- The **street name** (Herengracht) only sets the scene; the house is not a
  real address.

## Review log

Each round I rendered every shot, then looked at it as harshly as I could:
scale, floating or intersecting objects, z-fighting, repetition, empty areas,
light that comes from nowhere, readability of the interface, anachronisms.

**Iteration 0.**
- Lighting was flat because the window spot lights failed to aim. They were
  aimed before they entered the scene tree; now they use
  `look_at_from_position`.
- The corbels read as arches.
- The beams were pale.
- The carpet motifs were too large.
- Several lathe and blob meshes were inside out (wrong winding).

**Iteration 1.**
- Cold, washed-out blue cast.
- The chandelier dominated the shot.
- The kast looked like plastic.
- The carpet looked like a picnic cloth.
- The lemon peel was missing: its points were offset twice.
- Glass artefacts on the roemer.
- The diorama was blown out.
- The map faced the wall.
- The paintings tipped the wrong way.
- One chair blocked the doorway.
- The lute was a half-spindle.

**Iteration 2.**
- Fixed the peel; added the pith.
- Folded napkin.
- Wick and drip on the candle.
- Ushak-type carpet, finer and quieter.
- Duller oak lacquer.
- Neighbouring houses as shells, with the quay and canal.
- The diorama's exposure now comes from the sun only.
- Remaining:
  - the roemer showed tiles inside its bowl (transparency and depth of field);
  - the shutters stood up through the facade cut;
  - the placement ghost's footprint was hard to see;
  - pale blue water patches;
  - the walls looked lilac.

**Iteration 3.**
- Shutters and the curtain belong to the facade, so they are cut at facade
  height.
- The canal water got its own darker, rougher material.
- Stronger blue ghost with a filled footprint.
- Green serge curtain on window A.
- Warmer plaster.
- Ebony less glossy and walnut cushions on the kast: the black lacquer read
  as televisions.
- The roemer is now opaque green glass with a wine surface. Transparent glass
  this small broke depth of field.
- Napkin and letter are thin creased sheets, not slabs.
- The letter has address lines.
- The candlestick moved out of the detail shot's foreground.

**Iteration 4.**
- *The big one.* The room still looked flat and evenly lit. Isolating the
  lights (`MOCK_DEBUG`) showed two causes:
  1. Spot and omni lights cast **no shadows at all**: script-mode runs leave
     the root viewport without a positional shadow atlas.
  2. Sky light through two large windows floods the room evenly.
- The fixes:
  - set the atlas;
  - turn the house so the afternoon sun comes through the street windows;
  - add the lead-came shadow twins;
  - weaker and nearer sky spots;
  - a separate back-room light;
  - lower exposure;
  - thinner room fog (the haze was greying everything).
- The carpet became a Lotto type with abrash banding and hand-knotted wobble.
- New Vermeer-style side shot.

**Iteration 5.**
- Hearth flames were white eggs: they are now noise-shaped billboards, yellow
  at the root and red at the tips.
- Coals glow through a grey crust.
- The build-mode diorama was milky: volumetric fog and glow are off there, and
  the sun is lower.
- Tighter framing, so the empty neighbouring houses take less of the screen.

**Iteration 6 (external review).** Hero, side and detail failed review;
UI and evening passed. Changes:
- *Carpet.* Rewritten as a knotted pile, not a print:
  - knots 3 mm, each jittered in position and colour;
  - soft, slightly ragged motif edges;
  - Lotto field, a yellow lattice outlined dark on brick red, with a border
    of yellow cartouches and ivory rosettes on indigo between guard stripes;
  - abrash bands;
  - worn back to the warp where it rolls over the table edge (found from
    the surface normal), plus faded patches;
  - stronger velvet sheen;
  - a knotted warp fringe on both short ends.
- *Drape.* Heavier: bigger roll over the edge, irregular folds deepening
  into cones at the corners, an uneven hem, buckled pooling on the floor.
- *Fireplace.*
  - Brick back sooted from the top down, with an arched cast-iron fireback
    in relief (border, shield, crown, date).
  - Soot on the tiled cheeks.
  - Ash bed with a few coals glowing by day.
  - Charred logs on the andirons and a split one fallen in the ash.
  - Andirons 15% smaller and set back.
  - Evening flames are eleven noise-torn billboards in two layers.
- *Kussenkast.* The black slots are gone. Bulging walnut cushions on doors,
  stiles, drawers and frieze, each in an ebony ripple moulding; a deep coved
  cornice under a projecting top.
- *Daylight.*
  - Exposure 0.85 → 0.74, sky ambient halved, window fill weaker, GI bounce
    stronger.
  - Warmer limewash, grime at the skirting, soot under the ceiling.
  - Walls now fall off away from the windows; the sun patches are the
    brightest thing in frame.
- *Paintings.*
  - Portrait: dark ground lit behind the head, a three-quarter face
    modelled from the left, long hair, a flat white collar.
  - Marine: low horizon, a heaped sky, whitecaps, three ships.
  - Tonal river landscape, a breakfast still life.
  - All with yellowed varnish, craquelure and a sheen.
- *Windows.* The far side of the canal: quay, lindens, gabled brick
  houses with white frames and stone bands, in distance haze. Leaded glass
  darkens towards the cames and has seeds (bubbles).
- *Corbels.* Now 0.22 m out and 0.33 m tall, an S-curve on a short post;
  they were 0.36 × 0.8 m quarter-circles.
- *Hero.* Reframed from beside the fireplace: the hood and valance as a
  repoussoir on the left, the table and a chair in the middle, the doorway
  with a maid against the lit back room. The camera is tilted up so the
  chandelier is whole in frame (two renders to get there).
- *Neighbours' sacks* first rendered as white snowballs (linen); they are now
  hessian, sack-shaped.
- *Detail.*
  - The roemer's highlights are small and sharp (lower specular).
  - The loaf has crust, flour, pores, a slashed top showing crumb, and a
    torn-off piece.
  - The letter is off-white with a fold shadow.
  - Contact shadows under the plates, jug, glass, dish and candlestick.
- *Figure.* A maid in the toy style: turned body, red wool skirt with fold
  ridges, white apron, black jak, collar and cap, holding a pewter jug,
  1.62 m tall. She works because the dolls'-house look excuses the turned
  forms; up close her face is blank.
- *Neighbours.* The left plot is a family room: table, benches, box bed,
  cupboard, hearth, cradle. The right is a merchant's store: casks, sacks,
  crates, a counter with scales.

**Iteration 7 (external review, round 3).** Five points failed. Each fix
was checked on cropped, zoomed renders. The before/after crops are in
`mockup/review/`.

- *Carpet top surface.*
  - The field is redrawn as a Lotto arabesque on a 15 cm repeat. Each
    cell holds serrated leaves with hooked tips, outlined dark brown,
    with a red midrib. Thin wavy vines run along the cell borders, and
    there are small rosettes.
  - The design is sampled once per 3.2 mm knot, so edges step at knot
    scale. Where a knot is partly covered, its colour is dithered by a
    per-knot hash, so edges fray.
  - Each knot is shaded as a tuft. The abrash is stronger, with two dye
    bands across the warp.
  - Wear: the pile is worn pale along both sitting sides, under the
    plates and where the cloth rolls over the table edge, and the warp
    shows through there.
  - Wool sheen at grazing angles.
  - Crops: `review/carpet_before.png`, `review/carpet_after.png`.
- *Bread.*
  - Three oven-opened scores, drawn in the loaf's own space, with pale
    crumb and singed ears.
  - Darker crust browning, darkest on the crown.
  - Flour only on the crown.
  - The torn piece now lies on the cloth in front of the dish, crumb
    towards the camera, with crumbs scattered. The roemer moved 15 cm
    so it no longer hides the loaf.
  - Crops: `review/bread_before.png`, `review/bread_after.png`.
- *Day walls.* Four changes:
  - limewash albedo (0.9, 0.85, 0.76) → (0.56, 0.47, 0.34), a warm
    ochre-grey
  - VoxelGI energy 1.15 → 0.8
  - window sky-fill spots 1.5/0.6 → 0.85/0.35
  - day exposure 0.74 → 0.64, with the sun raised 3.0 → 3.6 so the
    patches stay the brightest wall value

  Measured on the final images (mean sRGB of a box, then Rec. 709
  luminance):

  | Shot, box | Before | After |
  |---|---|---|
  | side, wall left of portrait (550,150)–(650,250) | 195,188,186 · 74 % | 158,142,129 · 57 % |
  | side, low wall (560,400)–(620,450) | 187,180,181 · 71 % | 148,133,122 · 53 % |
  | side, hood (1000,230)–(1100,280) | – | 129,120,116 · 48 % |
  | side, sun patch on wall (brightest 40 px box, 760,330) | – | 80 % |
  | hero, back wall (850,150)–(950,250) | – | 122,102,81 · 41 % |
  | hero, back wall low (1000,450)–(1100,520) | – | 101,87,73 · 35 % |

  The hero camera moved, so its old boxes are not comparable. The old
  hero back wall measured 50–57 %.
- *Hero composition.*
  - The camera now sits just inside the street door, at 1.18 m (seated
    eye height), aimed at the maid through the doorway.
  - A new chair drawn up to the hearth is the dark repoussoir in the
    left foreground. Behind it, the hearth's tiles and columns.
  - The maid stands centred in the doorway.
  - The ceiling takes about 8 % of the frame (it was about 25 %).
- *Interface.*
  - The dark-green object at the right edge was the family plot's box
    bed: a solid 2.3 m `green_paint` block that the section cut showed
    as a slab. It is now an open oak bedstede: base, sides, back, the
    rails above and below the opening, a made bed with a bolster and a
    red blanket. The cut shows it as panels round a bed.
  - The white cradle blob is now a walnut cradle on rockers with a
    hood, a blanket and a pillow.
  - Crops: `review/ui_right_before.png`, `review/ui_right_after.png`.

## Known weaknesses

- **Carpet.**
  - The knot stepping fades out with distance, as intended, so in the
    hero and side shots the field reads as a clean printed lattice.
  - The border motif is still drawn, not knotted.
  - The leaves are serrated arabesques, but simpler than a real Lotto
    and more symmetrical.
- **The maid** is a turned doll. Her face is blank and she has no hands
  worth the name. Fine in the hero shot; she would fail a close-up.
- **The neighbouring houses' furniture** is blocky, deliberately less
  detailed than the commission.
- **Hero shot.**
  - The chandelier and the sea picture are cut by the top edge.
  - The hood is still the lightest wall surface in the frame.
- **A render hang:** one icon run hung once on lavapipe (a deadlock,
  idle CPU); the rerun went through. Run shots under `timeout`.
- **Fireplace.** The soot on the brick back is a gradient, not deposits,
  and the fireback relief is painted shading, not geometry.
- **The far canal houses** repeat one window scheme, and their gables are
  simple.
- **The section cut is approximate.** Rotated meshes crossing the cut are
  hidden rather than sliced.
- **The interface is a static mockup.**
- **Day walls.** The side shot's upper wall, lit by the window fill, is
  57 %, a little above the 40–55 % target. The bread's shaded side still
  reads as mid tan in strong sun.
- **Lavapipe only.** Not checked on a real GPU.
- **Facts to check.** The Rembrandt inventory details are from memory;
  check before quoting.
