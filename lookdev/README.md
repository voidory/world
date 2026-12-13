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
