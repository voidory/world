"""The polder mill: an eight-sided thatched drainage mill on a low brick
base, its cap turned to the wind by a tail pole and a capstan wheel, the
sails sweeping down nearly to the ground (a ground sailer, grondzeiler).
The sails are their own model, turned in the game about the hub.

Proportions follow the stand-in (RegionModels._mill_body): base 4.8 m in
radius, the body narrowing to 2.6 m at 12.6 m, the shaft at 13.2 m. The
sail lattice on the trailing side of each stock, the leading boards, and
the cloth spread over part of the lattice are as in paintings of working
mills (Ruisdael's Mill at Wijk, c. 1670, for one); the measurements are
mine.
"""

import math

HUB = (0.0, 3.3, 13.2)          # RegionModels.sail_hub(), front = +Y here


def mill_body(m):
    ph = math.pi / 8            # flats, not corners, to the four sides
    # The brick base and its stone sill, the thatched body over it.
    m.lathe([(4.85, 0.0), (4.65, 1.6), (4.6, 1.62)], "brick", (0, 0, 0), 8, False, ph)
    m.lathe([(4.75, 1.55), (4.75, 1.72), (4.45, 1.78)], "stone", (0, 0, 0), 8, False, ph)
    body = m.lathe([(4.45, 1.7), (2.65, 12.6), (0.0, 12.6)], "thatch_old", (0, 0, 0), 8, False, ph)
    m.bevel(body, 0.12, 2)
    # Doors on both sides (one is always clear of the sails), with a small
    # thatched hood over each; little windows up the body.
    slope = (4.45 - 2.65) / 10.9
    for side in (-1, 1):
        x = side * 4.45 * math.cos(ph) - side * 0.02
        xa, xb = sorted((x, x + side * 0.12))
        m.box((xa, -0.55, 0.2), (xb, 0.55, 2.05), "green", 0.01)
        m.box((xa - 0.02, -0.65, 2.05), (xb + 0.02, 0.65, 2.15), "frame", 0.01)
        ha, hb = sorted((x - side * 0.2, x + side * 0.75))
        hood = m.prism([(-0.8, 2.15), (0.8, 2.15), (0.0, 2.75)], -0.4, 0.4, "thatch_old", 0.03)
        hood.data.transform(_rot_z(math.pi / 2))
        hood.data.transform(_move(x + side * 0.3, 0.0, 0.0))
        for z, w in ((5.2, 0.5), (8.6, 0.45)):
            r = 4.45 - slope * (z - 1.7)
            xw = side * (r * math.cos(ph) - 0.02)
            xa, xb = sorted((xw, xw + side * 0.1))
            m.box((xa, -w / 2, z), (xb, w / 2, z + 0.55), "glass", 0.0)
            m.box((xa - 0.02, -w / 2 - 0.07, z - 0.07), (xb + 0.02, w / 2 + 0.07, z), "frame", 0.0)
    # The ring the cap turns on.
    m.lathe([(2.85, 12.35), (2.85, 12.6), (2.7, 12.62)], "wood", (0, 0, 0), 16, False)

    # The cap: a boat-shaped hood of thatch along the shaft, a boarded
    # front (the beard) with a white date board, the windshaft out through
    # it to the hub, its iron head.
    prof = [(-2.45, 12.55), (2.45, 12.55), (2.45, 13.1), (2.1, 13.75), (1.4, 14.3), (0.6, 14.58), (0.0, 14.62),
            (-0.6, 14.58), (-1.4, 14.3), (-2.1, 13.75), (-2.45, 13.1)]
    cap = m.prism(prof, -2.9, 2.75, "thatch_old", 0.0)
    m.bevel(cap, 0.12, 2)
    m.prism([(x * 1.04, 12.5 + (z - 12.55) * 1.04) for x, z in prof], 2.75, 2.95, "green", 0.02)
    m.box((-0.7, 2.95, 13.95), (0.7, 3.0, 14.3), "frame", 0.01)
    m.box((-2.6, -3.0, 12.4), (2.6, 3.05, 12.6), "wood", 0.02)
    m.beam((0.0, 2.2, 13.13), (0.0, HUB[1] - 0.35, HUB[2]), 0.62, 0.62, "wood")
    m.box((-0.45, HUB[1] - 0.4, HUB[2] - 0.45), (0.45, HUB[1] + 0.1, HUB[2] + 0.45), "iron", 0.04)

    # The tail: the pole down the back from the cap, two struts, a beam
    # across, and the capstan wheel at its foot, chained in turn to the
    # posts set round the mill.
    foot = (0.0, -8.5, 0.6)
    m.beam((0.0, -2.6, 12.6), foot, 0.32, 0.32, "wood")
    for s in (-1, 1):
        m.beam((s * 2.3, -2.7, 12.5), (0.0, -6.6, 4.6), 0.2, 0.2, "wood")
    m.beam((-2.4, -2.8, 12.45), (2.4, -2.8, 12.45), 0.25, 0.25, "wood")
    wc = (0.0, -8.75, 1.35)
    rad = 1.05
    for k in range(10):
        a0, a1 = 2 * math.pi * k / 10, 2 * math.pi * (k + 1) / 10
        p0 = (wc[0] + rad * math.cos(a0), wc[1], wc[2] + rad * math.sin(a0))
        p1 = (wc[0] + rad * math.cos(a1), wc[1], wc[2] + rad * math.sin(a1))
        m.beam(p0, p1, 0.12, 0.12, "wood", up=(0, 1, 0))
        if k % 2 == 0:
            m.beam(wc, p0, 0.07, 0.07, "wood", up=(0, 1, 0))
    for k in range(10):
        a = 2 * math.pi * (k + 0.5) / 10
        x, y = 9.5 * math.sin(a), -9.5 * math.cos(a)
        if abs(x) < 2.5 and y > 0:
            continue
        m.box((x - 0.13, y - 0.13, 0.0), (x + 0.13, y + 0.13, 0.75), "wood", 0.03)


def sails(m):
    """Four sails about the origin (the hub), in the plane across the
    shaft (Blender XZ; Godot XY). Each: a stock, the lattice of bars on
    its trailing side between two rails, boards on the leading side, and
    the cloth spread over the inner part of the lattice."""
    for k in range(4):
        start = len(m.parts)
        m.beam((0.0, 0.0, -0.3), (0.0, 0.0, 12.3), 0.36, 0.3, "wood", up=(0, 1, 0))
        z0, z1 = 1.8, 12.1
        m.beam((2.15, 0.12, z0), (2.15, 0.12, z1), 0.09, 0.12, "wood", up=(0, 1, 0))
        m.beam((0.25, 0.14, z0), (0.25, 0.14, z1), 0.06, 0.08, "wood", up=(0, 1, 0))
        n = 24
        for j in range(n):
            z = z0 + (z1 - z0) * (j + 0.5) / n
            m.beam((0.05, 0.16, z), (2.25, 0.16, z), 0.06, 0.06, "wood", up=(0, 1, 0))
        m.box((-0.62, 0.06, z0), (-0.18, 0.12, z1), "wood", 0.01)
        # The cloth, set over the inner two thirds of the lattice.
        m.box((0.2, 0.2, z0 + 0.1), (1.55, 0.24, z1 - 0.1), "canvas", 0.0)
        m.turn(start, k * math.pi / 2, axis="Y")


def _rot_z(a):
    from mathutils import Matrix
    return Matrix.Rotation(a, 4, "Z")


def _move(x, y, z):
    from mathutils import Matrix
    return Matrix.Translation((x, y, z))


MODELS = {"mill_body": mill_body, "sails": sails}
