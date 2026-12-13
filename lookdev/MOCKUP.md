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
`mesh_kit.gd` (class `MeshKit`) holds the shape builders: lathe, tube,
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
  rush chair.
- **Outside.** Cobbled quay, stone bollards, the canal, and the neighbouring
  houses, shown as cut shells in build mode.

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

## Known weaknesses

- **The carpet is too crisp and too even.** It reads as a printed tablecloth,
  not a knotted carpet: there is no pile depth, no wear along the table edge,
  and no fringe on the short ends.
- **The day walls are still a cool white.** The sky ambient tints them; a
  painter's voorhuis would be warmer and darker away from the windows.
- **No people.** De Hooch's and Vermeer's rooms are never empty, and the room
  lacks a figure for scale.
- **The neighbouring houses in build mode are empty boxes.** They read as
  "not your commission", but they are bland.
- **The chandelier is cropped in the hero shot.** I kept it as a framing
  choice; it can be argued.
- **Bread, napkin and the kast's cornice** are simpler than the pewter, the
  roemer and the chairs.
- **The section cut is approximate.** Rotated meshes crossing the cut are
  hidden rather than sliced, so a tall rotated object vanishes whole.
- **The interface is a static mockup.** Fonts are Caladea with a DejaVu
  fallback; the parchment is a flat colour, not a texture.
- **Lavapipe only.** Not checked on a real GPU, where speed and some effects
  (SSR, volumetric fog) will differ.
