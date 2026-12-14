"""Build the region's buildings as glTF files.

    blender -b -P tools/region_kit/build.py -- [name ...]

With no names, builds them all. Output: assets/region/<name>.glb.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import kit  # noqa: E402
import farms  # noqa: E402
import houses  # noqa: E402
import civic  # noqa: E402
import mills  # noqa: E402
import trees  # noqa: E402
import water  # noqa: E402
import harbour  # noqa: E402

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "region")
MODELS = dict(farms.MODELS)
for mod in (houses, civic, mills, trees, water, harbour):
    MODELS.update(mod.MODELS)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    os.makedirs(OUT, exist_ok=True)
    for name in args or sorted(MODELS):
        kit.reset()
        m = kit.Model(name)
        MODELS[name](m)
        print(f"built {name}: {m.finish(os.path.join(OUT, name + '.glb'))} triangles")


main()
