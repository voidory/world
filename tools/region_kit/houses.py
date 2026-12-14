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


def cottage(m):
    """A fisherman's cottage behind the dunes: one room and a loft, brick
    under red pantiles, gables both ends, a chimney; nets hung to dry on
    poles beside it and a small boat turned over on trestles.
    SIZES["cottage"]: 5 x 8, eaves 2.4."""
    hw, hd, eave = 2.5, 4.0, 2.4
    pitch = math.radians(50)
    ridge = eave + hw * math.tan(pitch)
    m.box((-hw - 0.05, -hd - 0.05, 0.0), (hw + 0.05, hd + 0.05, 0.35), "brick_dark", 0.02)
    m.box((-hw, -hd, 0.35), (hw, hd, eave), "brick", 0.02)
    for y0, y1 in ((hd - 0.3, hd), (-hd, -hd + 0.3)):
        m.prism([(-hw, eave - 0.1), (hw, eave - 0.1), (0.0, ridge)], y0, y1, "brick", 0.02)
    ex = hw + 0.35
    roof = m.mesh([(-ex, -hd - 0.25, eave - 0.25), (ex, -hd - 0.25, eave - 0.25), (ex, hd + 0.25, eave - 0.25),
                   (-ex, hd + 0.25, eave - 0.25), (0.0, -hd - 0.25, ridge + 0.05), (0.0, hd + 0.25, ridge + 0.05)],
                  [(0, 3, 5, 4), (1, 4, 5, 2)], "tiles")
    m.solidify(roof, 0.08, 1.0)
    m.beam((0.0, -hd - 0.3, ridge + 0.12), (0.0, hd + 0.3, ridge + 0.12), 0.3, 0.18, "tiles")
    # Wind boards down the gables, white, a finial at the front.
    for y in (hd + 0.27, -hd - 0.27):
        for sd in (-1, 1):
            m.beam((sd * (ex + 0.05), y, eave - 0.3), (0.0, y, ridge + 0.1), 0.25, 0.05, "frame", up=(0, 1, 0))
    m.box((-0.06, hd + 0.25, ridge), (0.06, hd + 0.35, ridge + 0.6), "frame", 0.01)
    # Door, a cross window, a loft hatch; a small window at the side.
    m.box((-1.45, hd, 0.35), (-0.55, hd + 0.06, 2.1), "green", 0.01)
    m.box((-1.55, hd, 2.1), (-0.45, hd + 0.1, 2.2), "frame", 0.01)
    m.box((-1.6, hd, 0.2), (-0.4, hd + 0.35, 0.35), "stone", 0.02)
    m.window(1.0, hd, 0.95, 1.0, 1.15)
    m.box((-0.35, hd, eave + 0.45), (0.35, hd + 0.05, eave + 1.2), "green", 0.01)
    m.side_window(hw, -1.0, 1.0, 0.7, 0.8, 1)
    m.box((0.6, -1.6, ridge - 1.2), (1.2, -1.0, ridge + 0.8), "brick_dark", 0.02)
    m.box((0.52, -1.68, ridge + 0.8), (1.28, -0.92, ridge + 0.9), "stone", 0.02)
    # Nets drying on poles beside the house.
    for y in (-2.5, 0.5, 3.5):
        m.box((-4.55, y - 0.05, 0.0), (-4.45, y + 0.05, 2.3), "wood", 0.01)
    m.box((-4.53, -2.5, 2.15), (-4.47, 3.5, 2.2), "wood", 0.0)
    for y0, y1 in ((-2.4, 0.4), (0.6, 3.4)):
        net = m.mesh([(-4.5, y0, 2.15), (-4.5, y1, 2.15), (-4.5, y1 - 0.2, 0.6), (-4.5, y0 + 0.3, 0.4)], [(0, 1, 2, 3)], "net")
        m.solidify(net, 0.03, 0.0)
    # A small boat on trestles, keel up, tarred.
    for y in (-3.0, -0.6):
        m.box((3.3, y - 0.06, 0.0), (5.1, y + 0.06, 0.6), "wood", 0.01)
    hull = m.lathe([(0.0, 0.0), (0.55, 0.15), (0.75, 0.45), (0.8, 0.6), (0.0, 0.62)], "tar", (0, 0, 0), 10, True)
    from mathutils import Matrix
    hull.data.transform(Matrix.Translation((4.2, -1.8, 1.25)) @ Matrix.Diagonal((1.0, 2.6, -1.0, 1.0)))
    m.solidify(hull, 0.03, 0.0)


def buitenplaats(m):
    """A merchant's country house, in the classical manner of the 1650s and
    60s: two storeys of brick on a stone plinth, stone pilasters at the
    corners and either side of the middle bay, which stands a little
    forward under a pediment; a hipped slate roof with chimneys at the
    ends; cross windows, shuttered below; a stoop up to the door. The
    garden behind is its own model (buitenplaats_garden), left off where
    the player lays out the garden. SIZES["buitenplaats"]: 14 x 12, eaves 7."""
    hw, hd, eave = 7.0, 6.0, 7.0
    m.box((-hw - 0.15, -hd - 0.15, 0.0), (hw + 0.15, hd + 0.15, 0.9), "stone_dark", 0.03)
    m.box((-hw, -hd, 0.9), (hw, hd, eave - 0.5), "brick", 0.02)
    m.box((-hw - 0.2, -hd - 0.2, eave - 0.5), (hw + 0.2, hd + 0.2, eave), "stone_trim", 0.04)
    m.box((-hw - 0.05, -hd - 0.05, 3.85), (hw + 0.05, hd + 0.05, 4.05), "stone_trim", 0.02)
    # Middle bay forward, pilasters.
    m.box((-2.6, hd - 0.1, 0.9), (2.6, hd + 0.35, eave - 0.5), "brick", 0.02)
    for x, y in ((-hw, hd), (hw, hd), (-2.6, hd + 0.35), (2.6, hd + 0.35), (-hw, -hd), (hw, -hd)):
        sy = 1 if y > 0 else -1
        ya, yb = sorted((y, y + sy * 0.18))
        m.box((x - 0.3, ya, 0.9), (x + 0.3, yb, eave - 0.5), "stone_trim", 0.02)
    # Pediment over the middle bay, an oval window in it.
    m.prism([(-2.9, eave), (2.9, eave), (0.0, eave + 1.9)], hd - 0.2, hd + 0.4, "stone", 0.0)
    for sd in (-1, 1):
        m.beam((sd * 3.1, hd + 0.5, eave), (0.0, hd + 0.5, eave + 2.05), 0.3, 0.25, "stone_trim", up=(0, 0, 1))
    m.prism([(0.45 * math.cos(a), eave + 0.8 + 0.32 * math.sin(a)) for a in [k * math.tau / 12 for k in range(12)]],
            hd + 0.35, hd + 0.45, "glass", 0.0)
    # Windows: five bays front and back, three at the ends.
    for face, y in ((1, hd), (-1, -hd)):
        for i, x in enumerate((-5.4, -3.6, 0.0, 3.6, 5.4) if face > 0 else (-5.4, -2.7, 0.0, 2.7, 5.4)):
            yy = y + (0.35 if face > 0 and abs(x) < 2.6 else 0.0) * face
            if face > 0 and x == 0.0:
                continue
            m.window(x, yy, 1.5, 1.15, 1.9, face=face, shutters=True)
            m.window(x, yy, 4.6, 1.15, 1.75, face=face, shutters=False)
    for side in (-1, 1):
        for y in (-3.0, 0.0, 3.0):
            m.side_window(side * hw, y, 1.5, 1.05, 1.9, side)
            m.side_window(side * hw, y, 4.6, 1.05, 1.75, side)
    # The door in the middle bay, a window over it, the stoop with steps.
    yf = hd + 0.35
    m.box((-0.75, yf, 0.9), (0.75, yf + 0.07, 3.3), "oxblood", 0.01)
    for a, b in (((-1.0, 0.9), (-0.75, 3.55)), ((0.75, 0.9), (1.0, 3.55)), ((-1.0, 3.3), (1.0, 3.55))):
        m.box((a[0], yf, a[1]), (b[0], yf + 0.15, b[1]), "stone_trim", 0.02)
    m.box((-1.2, yf, 3.55), (1.2, yf + 0.35, 3.75), "stone_trim", 0.03)
    m.window(0.0, yf, 4.6, 1.15, 1.75, shutters=False)
    for k in range(4):
        m.box((-1.6, yf, 0.0), (1.6, yf + 2.0 - k * 0.45, 0.9 - k * 0.22), "stone", 0.02)
    for sd in (-1, 1):
        m.box((sd * 1.6 - 0.12, yf, 0.0), (sd * 1.6 + 0.12, yf + 2.0, 1.4), "stone_trim", 0.02)
    # The roof, hipped, and two chimneys.
    ez = eave
    ex, ey = hw + 0.35, hd + 0.35
    rise = 4.5
    rx = ex - ey * 0.75
    v = [(-ex, -ey, ez), (ex, -ey, ez), (ex, ey, ez), (-ex, ey, ez), (-rx, 0.0, ez + rise), (rx, 0.0, ez + rise)]
    roof = m.mesh(v, [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], "slate")
    m.solidify(roof, 0.15, 1.0)
    m.beam((-rx - 0.1, 0.0, ez + rise + 0.1), (rx + 0.1, 0.0, ez + rise + 0.1), 0.25, 0.2, "iron")
    for x in (-rx + 0.3, rx - 0.3):
        m.box((x - 0.45, -0.6, ez + rise - 1.5), (x + 0.45, 0.6, ez + rise + 1.4), "brick", 0.02)
        m.box((x - 0.55, -0.7, ez + rise + 1.4), (x + 0.55, 0.7, ez + rise + 1.55), "stone_trim", 0.02)


def buitenplaats_garden(m):
    """The country house's formal garden, behind it (-Y): a shell-gravel
    ground, four compartments edged in clipped box round flowers with
    cones of yew at the corners, tall hornbeam hedges down the sides, a
    statue closing the middle walk. After the box-edged parterres of
    Holland gardens of the 1650s-60s (data/gardens_1660.json); laid out to
    the stand-in's 26 x 30 m."""
    y0, y1 = -7.0, -37.0
    m.box((-12.0, y1, 0.0), (12.0, y0, 0.04), "shell", 0.0)
    for cx in (-6.0, 6.0):
        for cy in (-14.5, -28.5):
            bx, by = 4.6, 5.8
            m.box((cx - bx + 0.3, cy - by + 0.3, 0.0), (cx + bx - 0.3, cy + by - 0.3, 0.12), "soil", 0.02)
            for a, b in (((cx - bx, cy - by), (cx + bx, cy - by + 0.4)), ((cx - bx, cy + by - 0.4), (cx + bx, cy + by)),
                         ((cx - bx, cy - by), (cx - bx + 0.4, cy + by)), ((cx + bx - 0.4, cy - by), (cx + bx, cy + by))):
                m.box((a[0], a[1], 0.0), (b[0], b[1], 0.42), "box", 0.12, 2)
            # An inner figure of box, and flowers in the beds.
            m.box((cx - 0.2, cy - by + 1.2, 0.0), (cx + 0.2, cy + by - 1.2, 0.32), "box", 0.1, 1)
            m.box((cx - bx + 1.2, cy - 0.2, 0.0), (cx + bx - 1.2, cy + 0.2, 0.32), "box", 0.1, 1)
            for k in range(16):
                qx = cx + (-1 if k % 2 else 1) * (1.2 + (k // 4) * 0.75)
                qy = cy + (-1 if (k // 2) % 2 else 1) * (1.4 + ((k * 3) % 4) * 0.9)
                m.blob((qx, qy, 0.22), (0.22, 0.22, 0.15), "flowers" if k % 3 else "leaf_light", 1, 0.3, k + cx + cy)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    m.lathe([(0.0, 0.0), (0.4, 0.15), (0.32, 0.9), (0.0, 1.9)], "box", (cx + sx * bx, cy + sy * by, 0.0), 8)
    for sd in (-1, 1):
        m.box((sd * 12.0 - 0.6, y1, 0.0), (sd * 12.0 + 0.6, y0 + 1.0, 2.4), "hornbeam", 0.35, 2)
    for xa, xb in ((-12.6, -1.5), (1.5, 12.6)):
        m.box((xa, y1 - 0.6, 0.0), (xb, y1 + 0.6, 2.4), "hornbeam", 0.35, 2)
    m.box((-0.5, y1 + 2.0, 0.0), (0.5, y1 + 3.0, 1.1), "stone", 0.04)
    m.lathe([(0.0, 0.0), (0.35, 0.02), (0.3, 0.8), (0.2, 1.2), (0.26, 1.5), (0.15, 1.7), (0.12, 1.95), (0.0, 2.0)],
            "stone_trim", (0.0, y1 + 2.5, 1.1), 8)


MODELS = {"house_a": house_a, "house_b": house_b, "house_c": house_c, "cottage": cottage,
          "buitenplaats": buitenplaats, "buitenplaats_garden": buitenplaats_garden}
