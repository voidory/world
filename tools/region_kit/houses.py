"""Village and town houses: three fronts on one body (RegionModels.SIZES
"house": 6 wide, 9 deep, eaves at 4.5 m; town rows stretch them).

- house_a: a stepped gable (trapgevel) in brick, with bands of white stone
  across the front (speklagen), the Dutch Renaissance front of the first
  half of the century; red pantiles.
- house_b: a neck gable (halsgevel) with stone claw pieces and a pediment,
  the classical front that came in from the 1640s (Philips Vingboons's
  houses in Amsterdam); buff brick, blue-grey glazed tiles.
- house_c: a wooden village house, boarded and painted, the gable boarded
  too, red pantiles: Waterland and Zaan villages built in wood.

Proportions and details (shutters below, leaded lights above, a hoisting
beam in the gable, the off-centre door) are my reading of 17th-century
fronts in general, not of particular houses.
"""

import math

W, D, EAVE = 6.0, 9.0, 4.5
PITCH = math.radians(55)
HW, HD = W / 2, D / 2
RIDGE = EAVE + HW * math.tan(PITCH)


def _roof_z(x):
    return EAVE + (HW - abs(x)) * math.tan(PITCH)


def _body(m, wall, roof, back_gable=True):
    m.box((-HW - 0.05, -HD - 0.05, 0.0), (HW + 0.05, HD + 0.05, 0.4), "brick_dark", 0.02)
    m.box((-HW, -HD, 0.4), (HW, HD - 0.25, EAVE), wall, 0.02)
    if back_gable:
        m.prism([(-HW, EAVE), (HW, EAVE), (0.0, RIDGE)], -HD, -HD + 0.3, wall, 0.0)
    over = 0.3
    ez = EAVE - 0.1
    ex = HW + over
    yf = HD - 0.32
    yb = -HD - 0.25
    v = [(-ex, yb, ez - over * math.tan(PITCH) + 0.1), (ex, yb, ez - over * math.tan(PITCH) + 0.1),
         (ex, yf, ez - over * math.tan(PITCH) + 0.1), (-ex, yf, ez - over * math.tan(PITCH) + 0.1),
         (0.0, yb, RIDGE + 0.05), (0.0, yf, RIDGE + 0.05)]
    v = [(x, y, z + 0.0) for x, y, z in v]
    f = [(0, 3, 5, 4), (1, 4, 5, 2)]
    r = m.mesh(v, f, roof)
    m.solidify(r, 0.12, 1.0)
    m.bevel(r, 0.03, 1)
    m.beam((0.0, yb, RIDGE + 0.12), (0.0, yf, RIDGE + 0.12), 0.32, 0.22, roof)
    # Gutters along the eaves.
    for s in (-1, 1):
        m.beam((s * (ex - 0.05), yb, EAVE - 0.35), (s * (ex - 0.05), yf, EAVE - 0.35), 0.16, 0.16, "wood")
    # A chimney on the ridge towards the back.
    m.box((-0.35, -HD + 1.2, RIDGE - 1.2), (0.35, -HD + 1.9, RIDGE + 1.2), "brick", 0.02)
    m.box((-0.42, -HD + 1.13, RIDGE + 1.2), (0.42, -HD + 1.97, RIDGE + 1.3), "stone_trim", 0.01)


def _front_openings(m, door_col, y, shutters=True):
    # Door off-centre, under a fanlight; a stone step.
    dx = -1.55
    m.box((dx - 0.5, y, 0.4), (dx + 0.5, y + 0.07, 2.35), door_col, 0.01)
    m.window(dx, y, 2.45, 0.9, 0.45, shutters=False, cross=False)
    for a, b in (((dx - 0.62, 0.4), (dx - 0.5, 2.95)), ((dx + 0.5, 0.4), (dx + 0.62, 2.95))):
        m.box((a[0], y, a[1]), (b[0], y + 0.1, b[1]), "frame", 0.01)
    m.box((dx - 0.7, y, 0.15), (dx + 0.7, y + 0.5, 0.4), "stone", 0.02)
    # Ground floor: a broad cross window with shutters below.
    m.window(1.15, y, 0.95, 1.7, 1.9, shutters=shutters)
    # Upper floor: two cross windows.
    for x in (-1.4, 1.35):
        m.window(x, y, 3.1, 1.05, 1.25, shutters=False)


def _hoist(m, y, z):
    """The hoisting beam at the top of the gable, and the loft door below."""
    m.beam((0.0, y - 0.2, z), (0.0, y + 0.9, z), 0.18, 0.2, "wood")
    m.box((-0.45, y, z - 1.5), (0.45, y + 0.06, z - 0.25), "green", 0.01)


def house_a(m):
    _body(m, "brick", "tiles")
    y = HD - 0.3
    # The stepped gable: steps rising clear of the roof line, stone caps.
    xs = [HW, 2.35, 1.7, 1.05, 0.45]
    poly = [(-HW, 0.0), (HW, 0.0)]
    right = []
    z = EAVE
    for i, x in enumerate(xs):
        nxt = xs[i + 1] if i + 1 < len(xs) else 0.0
        top = _roof_z(nxt) + 0.45 if i + 1 < len(xs) else RIDGE + 0.9
        right += [(x, z), (x, top)]
        z = top
    right.append((0.0, z))
    poly += right[:-1]
    left = [(-x, zz) for x, zz in reversed(right[:-1])]
    poly += left
    m.prism(poly, y, y + 0.3, "brick", 0.0)
    for i, (x, zz) in enumerate(right[:-1]):
        if i % 2 == 1:
            nxt = right[i + 1][0] if i + 1 < len(right) - 1 else 0.0
            for sgn in (-1, 1):
                a, b = sorted((sgn * (x + 0.06), sgn * (nxt - 0.02 if nxt else 0.0)))
                m.box((a, y - 0.04, zz), (b, y + 0.36, zz + 0.1), "stone_trim", 0.01)
    # Bands of white stone across the brick (speklagen).
    for zz in (1.0, 2.9, 4.4, 6.1):
        half = HW if zz < EAVE else HW - (zz - EAVE) / math.tan(PITCH) - 0.2
        m.box((-half, y + 0.29, zz), (half, y + 0.33, zz + 0.12), "stone_trim", 0.0)
    # Relieving arches (here, stone blocks) over the upper windows.
    for x in (-1.4, 1.35):
        m.box((x - 0.62, y + 0.3, 4.4), (x + 0.62, y + 0.34, 4.48), "stone_trim", 0.0)
    _front_openings(m, "green", y + 0.3)
    m.window(0.0, y + 0.3, 5.3, 0.8, 0.9, shutters=False)
    _hoist(m, y + 0.3, RIDGE + 0.3)
    for x, zz in ((-2.2, 3.9), (2.2, 3.9), (-1.0, 6.6), (1.0, 6.6)):
        m.box((x - 0.04, y + 0.3, zz - 0.25), (x + 0.04, y + 0.36, zz + 0.25), "iron", 0.0)


def house_b(m):
    _body(m, "brick_buff", "tiles_blue")
    y = HD - 0.3
    neck = 1.35
    shoulder = EAVE + 0.5
    top = RIDGE + 0.6
    poly = [(-HW, 0.0), (HW, 0.0), (HW, EAVE), (HW, shoulder), (neck, shoulder), (neck, top - 0.9),
            (0.0, top), (-neck, top - 0.9), (-neck, shoulder), (-HW, shoulder), (-HW, EAVE)]
    m.prism(poly, y, y + 0.3, "brick_buff", 0.0)
    # Claw pieces: stone scrolls filling the shoulders, curving up to the neck.
    for s in (-1, 1):
        pts = [(s * HW, shoulder)]
        for k in range(9):
            a = math.pi / 2 * k / 8
            pts.append((s * (neck + (HW - neck) * (1 - math.sin(a))), shoulder + (top - 0.9 - shoulder) * (1 - math.cos(a)) * 0.95))
        pts.append((s * neck, shoulder))
        if s < 0:
            pts.reverse()
        m.prism(pts, y + 0.02, y + 0.26, "stone", 0.0)
    # The pediment and a cornice under it.
    m.prism([(-neck - 0.15, top - 0.95), (neck + 0.15, top - 0.95), (0.0, top + 0.1)], y + 0.25, y + 0.4, "stone", 0.01)
    m.box((-neck - 0.2, y + 0.2, top - 1.05), (neck + 0.2, y + 0.45, top - 0.92), "stone", 0.01)
    m.box((-HW, y + 0.2, shoulder - 0.08), (HW, y + 0.42, shoulder + 0.05), "stone", 0.01)
    # Pilaster strips either side of the neck.
    for s in (-1, 1):
        m.box((s * neck - 0.12, y + 0.28, shoulder), (s * neck + 0.12, y + 0.36, top - 1.05), "stone_trim", 0.0)
    _front_openings(m, "oxblood", y + 0.3)
    m.window(0.0, y + 0.3, 5.6, 0.9, 1.2, shutters=False)
    _hoist(m, y + 0.3, top - 1.1)


def house_c(m):
    _body(m, "green", "tiles")
    y = HD - 0.3
    # Boarded gable over the front, a white finial at its peak, white
    # barge boards.
    m.prism([(-HW, 0.0), (HW, 0.0), (HW, EAVE), (0.0, RIDGE), (-HW, EAVE)], y, y + 0.22, "green", 0.0)
    for s in (-1, 1):
        m.beam((s * (HW + 0.15), y + 0.3, EAVE - 0.1), (0.0, y + 0.3, RIDGE + 0.15), 0.28, 0.08, "frame", up=(0, 1, 0))
    m.box((-0.08, y + 0.22, RIDGE - 0.6), (0.08, y + 0.34, RIDGE + 0.8), "frame", 0.01)
    m.box((-HW - 0.02, y + 0.2, 0.4), (-HW + 0.12, y + 0.3, EAVE), "frame", 0.0)
    m.box((HW - 0.12, y + 0.2, 0.4), (HW + 0.02, y + 0.3, EAVE), "frame", 0.0)
    _front_openings(m, "oxblood", y + 0.22)
    m.window(0.0, y + 0.22, 5.3, 0.8, 0.8, shutters=False)
    for side in (-1, 1):
        m.side_window(side * HW, 0.0, 1.0, 1.0, 1.2, side)


MODELS = {"house_a": house_a, "house_b": house_b, "house_c": house_c}
