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
