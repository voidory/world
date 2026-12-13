"""Build period furniture as glTF files.

    blender -b -P tools/props/build.py -- [name ...]

With no names, builds every piece. Output goes to assets/props/<name>.glb.
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import propkit  # noqa: E402
import pieces  # noqa: E402
import fixtures  # noqa: E402

pieces.PIECES.update(fixtures.PIECES)

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "props")


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    names = args or sorted(pieces.PIECES)
    os.makedirs(OUT, exist_ok=True)
    for name in names:
        propkit.reset()
        piece = propkit.Piece(name)
        pieces.PIECES[name](piece)
        tris = piece.finish(os.path.join(OUT, name + ".glb"))
        print(f"built {name}: {tris} triangles")


main()
