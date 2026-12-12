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

The `diorama` shot is the build-mode view: everything above the ceiling cut
away, a 32° lens from high up, and depth of field (`diorama.png`).

The VoxelGI bakes at startup (about 0.5 s for the house on a software renderer),
the way a building game would re-bake after the player changes a room.

## Unreal

`unreal/build_lookdev_scene.py` rebuilds the same scene in Unreal Engine 5 from
`unreal/scene.json` (exported by `lookdev.gd` with style `export`), with Lumen,
sky atmosphere, volumetric fog and candles. It was written without access to
Unreal and is untested; see the instructions at the top of the script.
Materials there are flat colours: swap in Megascans to see Unreal at its best.
