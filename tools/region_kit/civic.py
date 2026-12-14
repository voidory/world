"""The town hall and the village church.

The town hall on Zijlmonde's Dam is in the new classical manner of the
1650s, after Jacob van Campen's town hall in Amsterdam (built from 1648):
a long stone block on a rusticated plinth, two orders of pilasters, each
storey a tall window with a mezzanine window over it, the middle five bays
standing forward under a pediment, the corner bays a little, a hipped
roof and a domed lantern. Amsterdam's has seven small arched doors; this
one has five, in the middle bays. Its proportions are scaled to the
stand-in's 40 x 20 m block, not Amsterdam's 80 x 57 m.

The village church is a brick hall church of the late middle ages, as most
Holland village churches were (and are): a nave with buttresses between
tall pointed windows, a three-sided choir end, a slate roof, and a west
tower of three stages under an eight-sided spire. My reading of the type,
not a particular church.
"""

import math

# -- shapes -----------------------------------------------------------------------------------


def arch(w, h, pointed=False, n=6):
    """An arched opening's outline in the XZ plane, w wide, h tall to the
    crown, its foot at z = 0: round (a half circle) or pointed (two arcs
    struck from the far springing points)."""
    r = w / 2
    if not pointed:
        spring = h - r
        return [(-r, 0.0), (r, 0.0)] + [(r * math.cos(math.pi * k / n), spring + r * math.sin(math.pi * k / n))
                                         for k in range(n + 1)]
    spring = h - w * math.sqrt(3) / 2
    a60 = math.radians(60)
    right = [(-r + w * math.cos(a60 * k / n), spring + w * math.sin(a60 * k / n)) for k in range(n + 1)]
    left = [(r - w * math.cos(a60 * k / n), spring + w * math.sin(a60 * k / n)) for k in range(n - 1, -1, -1)]
    return [(-r, 0.0), (r, 0.0)] + right + left


def _lift(poly, x, z):
    return [(px + x, pz + z) for px, pz in poly]


def _scale(poly, s):
    return [(px * s, pz * s) for px, pz in poly]


# -- town hall --------------------------------------------------------------------------------

TW, TD, TH = 40.0, 20.0, 18.0       # RegionModels.SIZES["townhall"]
PLINTH = 1.2
BELT = 9.2                          # the cornice between the orders
CORNICE = 17.4


def _hall_window(m, x, y, z0, w, h, cap=True):
    """A tall sash-cross window in a stone wall facing +Y at y: the glass,
    a white cross frame, a moulded stone surround and a cornice over."""
    m.box((x - w / 2, y - 0.02, z0), (x + w / 2, y + 0.04, z0 + h), "glass", 0.0)
    m.box((x - 0.05, y, z0), (x + 0.05, y + 0.08, z0 + h), "frame", 0.0)
    zt = z0 + h * 0.7
    m.box((x - w / 2, y, zt - 0.05), (x + w / 2, y + 0.08, zt + 0.05), "frame", 0.0)
    f = 0.16
    for a, b in (((x - w / 2 - f, z0 - f), (x - w / 2, z0 + h + f)), ((x + w / 2, z0 - f), (x + w / 2 + f, z0 + h + f)),
                 ((x - w / 2 - f, z0 - f), (x + w / 2 + f, z0)), ((x - w / 2 - f, z0 + h), (x + w / 2 + f, z0 + h + f))):
        m.box((a[0], y, a[1]), (b[0], y + 0.12, b[1]), "stone_trim", 0.0)
    if cap:
        m.box((x - w / 2 - 0.35, y, z0 + h + f), (x + w / 2 + 0.35, y + 0.25, z0 + h + f + 0.22), "stone_trim", 0.0)
        m.box((x - w / 2 - 0.1, y - 0.01, z0 - f - 0.35), (x + w / 2 + 0.1, y + 0.1, z0 - f), "stone_dark", 0.0)


def _hall_face(m, half, y, bays, depth, doors=()):
    """One face of the town hall, facing +Y at y, its bays across 2 x half:
    each bay stands forward by depth[i]. Bays in doors get an arched door
    where the lower main window would be."""
    bw = 2 * half / bays
    for i in range(bays):
        x0 = -half + i * bw
        d = depth[i]
        if d > 0:
            m.box((x0, y - 0.1, PLINTH), (x0 + bw, y + d, CORNICE), "stone", 0.02)
            m.box((x0 - 0.05, y, 0.0), (x0 + bw + 0.05, y + d + 0.3, PLINTH), "stone_dark", 0.03)
        yf = y + d
        xc = x0 + bw / 2
        if i in doors:
            poly = _lift(arch(1.5, 3.3), xc, PLINTH - 0.4)
            m.prism(poly, yf - 0.05, yf + 0.04, "dark", 0.0)
            m.prism(_lift(arch(1.9, 3.6), xc, PLINTH - 0.4), yf - 0.06, yf + 0.02, "stone_trim", 0.0)
            m.box((xc - 1.1, yf, PLINTH - 0.4), (xc + 1.1, yf + 0.9, PLINTH - 0.2), "stone_dark", 0.02)
            m.box((xc - 1.1, yf, PLINTH - 0.2), (xc + 1.1, yf + 0.6, PLINTH), "stone_dark", 0.02)
        else:
            _hall_window(m, xc, yf, PLINTH + 1.3, 1.5, 3.4)
        _hall_window(m, xc, yf, PLINTH + 5.8, 1.3, 1.2, cap=False)
        _hall_window(m, xc, yf, BELT + 1.2, 1.5, 3.4)
        _hall_window(m, xc, yf, BELT + 5.6, 1.3, 1.2, cap=False)
    # Pilasters at the bay ends, two orders, with bases and capitals.
    for i in range(bays + 1):
        x = -half + i * bw
        d = max(depth[max(i - 1, 0)], depth[min(i, bays - 1)])
        yf = y + d
        for z0, z1 in ((PLINTH, BELT), (BELT + 0.5, CORNICE)):
            m.box((x - 0.36, yf, z0), (x + 0.36, yf + 0.2, z1), "stone_trim", 0.02)
            m.box((x - 0.46, yf, z0), (x + 0.46, yf + 0.28, z0 + 0.3), "stone_trim", 0.02)
            m.box((x - 0.5, yf, z1 - 0.55), (x + 0.5, yf + 0.32, z1), "stone_trim", 0.04, 1)
    # The belt cornice and the main cornice, run along each depth.
    for i in range(bays):
        x0 = -half + i * bw
        yf = y + depth[i]
        m.box((x0 - 0.02, yf - 0.1, BELT), (x0 + bw + 0.02, yf + 0.35, BELT + 0.5), "stone_trim", 0.05, 1)
        m.box((x0 - 0.02, yf - 0.1, CORNICE), (x0 + bw + 0.02, yf + 0.45, CORNICE + 0.6), "stone_trim", 0.05, 1)
        m.box((x0 - 0.02, yf - 0.1, CORNICE + 0.6), (x0 + bw + 0.02, yf + 0.7, CORNICE + 1.0), "stone_trim", 0.05, 1)


def _statue(m, x, y, z, h=2.2):
    """A standing figure on a pedestal, in stone; a lathe, which is all a
    statue is at forty metres."""
    m.box((x - 0.45, y - 0.45, z), (x + 0.45, y + 0.45, z + 0.5), "stone_trim", 0.04)
    m.lathe([(0.0, 0.0), (0.42, 0.02), (0.36, 0.35 * h), (0.24, 0.55 * h), (0.32, 0.7 * h), (0.18, 0.78 * h),
             (0.17, 0.86 * h), (0.13, 0.9 * h), (0.12, 1.0 * h), (0.0, 1.02 * h)], "stone_trim", (x, y, z + 0.5), 8)


def townhall(m):
    hx, hy = TW / 2, TD / 2
    # The plinth, rusticated, and the block.
    m.box((-hx - 0.4, -hy - 0.4, 0.0), (hx + 0.4, hy + 0.4, PLINTH), "stone_dark", 0.04)
    for z in (0.4, 0.8):
        m.box((-hx - 0.42, -hy - 0.42, z - 0.03), (hx + 0.42, hy + 0.42, z + 0.03), "dark", 0.0)
    m.box((-hx, -hy, PLINTH), (hx, hy, TH), "stone", 0.02)
    # Front and back: 13 bays, the middle five forward under the pediment,
    # the corners a little. The doors in the front's middle bays.
    long_depth = [0.5] + [0.0] * 3 + [1.2] * 5 + [0.0] * 3 + [0.5]
    for k, ang in enumerate((0.0, math.pi)):
        start = len(m.parts)
        _hall_face(m, hx, hy, 13, long_depth, doors=range(4, 9) if k == 0 else ())
        # The pediment: a stone triangle over the middle bays, its raking
        # cornices, a figure on each corner and on the top.
        pw = 5 * TW / 13 + 0.6
        yp = hy + 1.2
        z0 = CORNICE + 1.0
        zt = z0 + 3.6
        m.prism([(-pw / 2, z0), (pw / 2, z0), (0.0, zt)], yp - 2.0, yp - 0.05, "stone", 0.0)
        for s in (-1, 1):
            m.beam((s * (pw / 2 + 0.3), yp + 0.2, z0 + 0.05), (0.0, yp + 0.2, zt + 0.25), 0.7, 0.4, "stone_trim")
        # Sculpture in the tympanum: a cartouche and two reclining figures.
        m.blob((0.0, yp - 0.1, z0 + 1.5), (0.9, 0.3, 0.8), "stone_trim", 1, 0.2, 3 + k)
        for s in (-1, 1):
            m.blob((s * 2.8, yp - 0.1, z0 + 0.7), (1.6, 0.35, 0.5), "stone_trim", 1, 0.3, 5 + k + s)
        _statue(m, 0.0, yp - 0.2, zt + 0.2, 2.6)
        for s in (-1, 1):
            _statue(m, s * pw / 2, yp - 0.2, z0, 2.0)
        m.turn(start, ang)
    # The ends: six bays, the corner bays forward to meet the front's.
    for ang in (-math.pi / 2, math.pi / 2):
        start = len(m.parts)
        _hall_face(m, hy, hx, 6, [0.5, 0.0, 0.0, 0.0, 0.0, 0.5])
        m.turn(start, ang)

    # The roof, hipped and leaded, and its chimneys.
    ez = CORNICE + 1.0
    ex, ey = hx + 0.3, hy + 0.3
    rise = 5.0
    rx = ex - ey
    v = [(-ex, -ey, ez), (ex, -ey, ez), (ex, ey, ez), (-ex, ey, ez), (-rx, 0.0, ez + rise), (rx, 0.0, ez + rise)]
    roof = m.mesh(v, [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], "slate")
    m.solidify(roof, 0.2, 1.0)
    m.beam((-rx - 0.2, 0.0, ez + rise + 0.15), (rx + 0.2, 0.0, ez + rise + 0.15), 0.35, 0.3, "slate")
    for x in (-13.0, 13.0):
        for y in (-5.5, 5.5):
            m.box((x - 0.5, y - 0.9, ez + 1.0), (x + 0.5, y + 0.9, ez + rise + 1.4), "stone", 0.03)
            m.box((x - 0.6, y - 1.0, ez + rise + 1.4), (x + 0.6, y + 1.0, ez + rise + 1.6), "stone_trim", 0.03)

    # The lantern: a square base on the ridge, an eight-sided drum with
    # arched openings and paired columns, a copper dome, a small lantern
    # and a vane: up to some 32 m, a landmark over the roofs.
    zb = ez + rise - 0.6
    m.box((-3.6, -3.6, zb - 1.0), (3.6, 3.6, zb + 1.4), "stone", 0.03)
    m.box((-3.8, -3.8, zb + 1.4), (3.8, 3.8, zb + 1.7), "stone_trim", 0.04)
    zd = zb + 1.7
    m.lathe([(3.0, 0.0), (3.0, 4.0)], "stone", (0, 0, zd), 8, False, math.pi / 8)
    apo = 3.0 * math.cos(math.pi / 8)
    for k in range(8):
        start = len(m.parts)
        m.prism(_lift(arch(1.1, 2.6), 0.0, zd + 0.7), apo - 0.05, apo + 0.03, "dark", 0.0)
        for s in (-1, 1):
            m.lathe([(0.17, 0.0), (0.14, 3.4)], "stone_trim", (s * 0.95, apo + 0.15, zd + 0.2), 6)
        m.turn(start, math.pi / 2 + k * math.pi / 4)
    m.lathe([(3.35, 0.0), (3.35, 0.3), (3.15, 0.5)], "stone_trim", (0, 0, zd + 3.8), 8, False, math.pi / 8)
    prof = [(3.1, 0.0)]
    for k in range(1, 8):
        a = math.pi / 2 * k / 8
        prof.append((3.1 * math.cos(a), 3.0 * math.sin(a)))
    prof += [(0.7, 3.0), (0.0, 3.0)]
    m.lathe(prof, "copper_green", (0, 0, zd + 4.3), 16)
    m.lathe([(0.7, 0.0), (0.7, 1.4), (0.9, 1.5), (0.0, 2.3)], "copper_green", (0, 0, zd + 7.2), 8)
    m.lathe([(0.0, 0.0), (0.25, 0.1), (0.3, 0.3), (0.06, 0.55), (0.04, 1.6), (0.0, 1.7)], "gilt", (0, 0, zd + 9.4), 8)
    m.mesh([(0.05, 0.0, zd + 10.6), (1.0, 0.0, zd + 10.75), (0.05, 0.0, zd + 11.0)], [(0, 1, 2)], "gilt")


# -- church -----------------------------------------------------------------------------------

# RegionModels.SIZES["church"]: 10 wide, 26 long, eaves 8; the tower at
# the front (+Y here), the nave behind it, the choir end at the back.
CW = 10.0
NAVE0, NAVE1 = -9.0, 9.0           # the straight run of the nave
EAVE = 8.0
TOWER_Y = 12.0
TOWER = 6.0


def _church_window(m, x, y, z0, w, h):
    """A tall pointed window facing +Y at y: brick reveal in stone, leaded
    glass, a mullion and a little tracery at the head."""
    m.prism(_lift(arch(w + 0.4, h + 0.25, True), x, z0 - 0.15), y - 0.05, y + 0.06, "stone", 0.0)
    m.prism(_lift(arch(w, h, True), x, z0), y - 0.04, y + 0.08, "glass", 0.0)
    spring = h - w * math.sqrt(3) / 2
    m.box((x - 0.05, y, z0), (x + 0.05, y + 0.12, z0 + spring + 0.2), "stone_trim", 0.0)
    for k in range(1, 4):
        z = z0 + spring * k / 4
        m.box((x - w / 2, y + 0.02, z - 0.025), (x + w / 2, y + 0.1, z + 0.025), "iron", 0.0)
    # Two small arches under the head, and a round light over them.
    for s in (-1, 1):
        m.prism(_lift(arch(w / 2 - 0.08, 0.45, True, 3), x + s * w / 4, z0 + spring - 0.1), y + 0.02, y + 0.12, "stone_trim", 0.0)
    m.prism(_lift(arch(0.36, 0.36, False, 6), x, z0 + spring + 0.4), y + 0.02, y + 0.11, "stone_trim", 0.0)
    m.box((x - w / 2 - 0.3, y, z0 - 0.3), (x + w / 2 + 0.3, y + 0.25, z0 - 0.12), "stone", 0.02)


def _buttress(m, x, y, side):
    """A stepped buttress against a side wall (side +1: the +X wall)."""
    a, b = (x, x + 0.8 * side) if side > 0 else (x - 0.8, x)
    m.box((min(a, b), y - 0.4, 0.0), (max(a, b), y + 0.4, 4.5), "brick", 0.02)
    a2 = x + 0.5 * side
    m.box((min(x, a2), y - 0.35, 4.5), (max(x, a2), y + 0.35, 7.0), "brick", 0.02)
    m.box((min(a, b) - 0.02, y - 0.42, 4.3), (max(a, b) + 0.02, y + 0.42, 4.5), "stone", 0.02)


def church(m):
    hw = CW / 2
    apse = [(hw, NAVE0), (hw, NAVE0 - 1.5), (2.07, NAVE0 - 4.0), (-2.07, NAVE0 - 4.0), (-hw, NAVE0 - 1.5), (-hw, NAVE0)]
    # Footing, walls, the three-sided choir end.
    m.box((-hw - 0.1, NAVE0 - 0.1, 0.0), (hw + 0.1, NAVE1, 0.5), "brick_dark", 0.02)
    m.box((-hw, NAVE0, 0.5), (hw, NAVE1, EAVE), "brick", 0.02)
    m.extrude(apse, 0.0, EAVE, "brick", 0.02)
    m.box((-hw - 0.15, NAVE0, EAVE - 0.35), (hw + 0.15, NAVE1, EAVE), "brick_dark", 0.02)
    # Buttresses and windows down both sides, four bays.
    for side in (-1, 1):
        for y in (NAVE0, -4.5, 0.0, 4.5):
            _buttress(m, side * hw, y, side)
        for y in (-6.75, -2.25, 2.25, 6.75):
            start = len(m.parts)
            _church_window(m, -side * y, hw, 2.4, 1.9, 4.8)
            m.turn(start, -side * math.pi / 2)
    # Windows in the choir end, a buttress at each corner of it.
    for (ax, ay), (bx, by) in zip(apse[1:-1], apse[2:]):
        cx, cy = (ax + bx) / 2, (ay + by) / 2
        ang = math.atan2(by - ay, bx - ax)
        start = len(m.parts)
        if math.hypot(bx - ax, by - ay) > 3.0:
            _church_window(m, 0.0, 0.0, 2.4, 1.6, 4.6)
            m.turn(start, ang)
            for ob in m.parts[start:]:
                ob.data.transform(_translate(cx, cy, 0.0))
    for x, y in apse[2:4]:
        start = len(m.parts)
        _buttress(m, 0.0, 0.0, 1)
        m.turn(start, math.atan2(y - (NAVE0 - 1.5), x))
        for ob in m.parts[start:]:
            ob.data.transform(_translate(x, y, 0.0))

    # The roof: slate, gabled at the tower, hipped round the choir end.
    ez = EAVE - 0.1
    ridge = ez + 6.0
    ex = hw + 0.45
    yr = NAVE0 - 1.5
    yw = NAVE1 + 0.15
    v = [(-ex, yw, ez), (ex, yw, ez), (ex, yr, ez), (2.3, NAVE0 - 4.45, ez), (-2.3, NAVE0 - 4.45, ez), (-ex, yr, ez),
         (0.0, yw, ridge), (0.0, yr, ridge)]
    roof = m.mesh(v, [(1, 2, 7, 6), (5, 0, 6, 7), (2, 3, 7), (3, 4, 7), (4, 5, 7)], "slate")
    m.solidify(roof, 0.18, 1.0)
    m.beam((0.0, yr - 0.2, ridge + 0.15), (0.0, yw, ridge + 0.15), 0.3, 0.25, "iron")
    # The west gable, either side of the tower.
    m.prism([(-hw, EAVE), (hw, EAVE), (0.0, ridge + 0.2)], NAVE1 - 0.3, NAVE1 + 0.1, "brick", 0.02)
    # A ridge turret over the choir for the sanctus bell.
    m.box((-0.5, yr + 1.3, ridge - 0.6), (0.5, yr + 2.3, ridge + 1.3), "wood", 0.02)
    m.lathe([(0.75, 0.0), (0.0, 2.2)], "slate", (0.0, yr + 1.8, ridge + 1.3), 8, False, math.pi / 8)

    # The tower: three stages of brick, stone bands, corner pilasters, a
    # door at its foot, a clock, louvred belfry openings, and the spire.
    t = TOWER / 2
    y0, y1 = TOWER_Y - t, TOWER_Y + t
    m.box((-t - 0.15, y0 - 0.15, 0.0), (t + 0.15, y1 + 0.15, 0.6), "brick_dark", 0.02)
    m.box((-t, y0, 0.6), (t, y1, 18.0), "brick_dark", 0.02)
    for z in (6.0, 12.0):
        m.box((-t - 0.12, y0 - 0.12, z), (t + 0.12, y1 + 0.12, z + 0.35), "stone", 0.03)
    # Corner pilasters, wrapping each corner.
    for sx in (-1, 1):
        for sy in (-1, 1):
            xa, xb = sorted((sx * (t + 0.2), sx * (t - 0.6)))
            ya, yb = sorted((TOWER_Y + sy * (t + 0.2), TOWER_Y + sy * (t - 0.6)))
            m.box((xa, ya, 0.6), (xb, yb, 18.0), "brick_dark", 0.02)
    m.box((-t - 0.4, y0 - 0.4, 18.0), (t + 0.4, y1 + 0.4, 18.5), "stone", 0.04)
    for k, ang in enumerate((0.0, math.pi / 2, math.pi, -math.pi / 2)):
        start = len(m.parts)
        # The belfry: two louvred pointed openings on each face.
        for s in (-1, 1):
            m.prism(_lift(arch(1.1, 3.6, True), s * 1.2, 13.2), t - 0.05, t + 0.04, "dark", 0.0)
            m.prism(_lift(arch(1.4, 3.85, True), s * 1.2, 13.05), t - 0.06, t + 0.02, "stone", 0.0)
            for j in range(6):
                z = 13.5 + j * 0.42
                m.beam((s * 1.2 - 0.5, t - 0.02, z + 0.1), (s * 1.2 + 0.5, t - 0.02, z + 0.1), 0.06, 0.25, "wood",
                       up=(0, 1, 1))
        # A blind arcade on the middle stage, and the clock on the front.
        for j in range(3):
            x = -1.7 + j * 1.7
            m.prism(_lift(arch(1.0, 3.2, True), x, 7.0), t - 0.02, t + 0.01, "brick", 0.0)
        if k != 2:
            disc = [(1.05 * math.cos(2 * math.pi * i / 16), 10.4 + 1.05 * math.sin(2 * math.pi * i / 16)) for i in range(16)]
            m.prism(disc, t, t + 0.1, "gilt", 0.0)
            m.prism(_lift(_scale([(px, pz - 10.4) for px, pz in disc], 0.82), 0.0, 10.4), t + 0.05, t + 0.12, "tiles_blue", 0.0)
            m.beam((0.0, t + 0.14, 10.4), (0.0, t + 0.14, 11.15), 0.06, 0.03, "gilt")
            m.beam((0.0, t + 0.14, 10.4), (0.5, t + 0.14, 10.1), 0.06, 0.03, "gilt")
        m.turn(start, ang)
        for ob in m.parts[start:]:
            ob.data.transform(_translate(0.0, TOWER_Y, 0.0))
    # West door in the tower's foot, facing the road.
    m.prism(_lift(arch(1.6, 3.4, True), 0.0, 0.6), y1 - 0.05, y1 + 0.05, "oxblood", 0.0)
    m.prism(_lift(arch(2.2, 3.8, True), 0.0, 0.45), y1 - 0.06, y1 + 0.12, "stone", 0.0)
    m.box((-1.3, y1, 0.0), (1.3, y1 + 0.8, 0.45), "stone", 0.02)
    # The spire: eight-sided slate on the square tower, small pinnacles at
    # the corners, a ball and a gilt cock.
    m.lathe([(3.5, 0.0), (2.9, 0.8), (0.12, 12.0), (0.0, 12.2)], "slate", (0.0, TOWER_Y, 18.5), 8, False, math.pi / 8)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.lathe([(0.35, 0.0), (0.35, 0.5), (0.0, 1.8)], "stone", (sx * (t - 0.1), TOWER_Y + sy * (t - 0.1), 18.5), 4, False, math.pi / 4)
    top = 18.5 + 12.0
    m.lathe([(0.03, 0.0), (0.03, 0.6), (0.22, 0.75), (0.0, 1.0)], "gilt", (0.0, TOWER_Y, top), 8)
    m.lathe([(0.03, 0.0), (0.03, 0.9)], "iron", (0.0, TOWER_Y, top + 1.0), 4)
    m.mesh([(-0.4, TOWER_Y, top + 1.5), (0.45, TOWER_Y, top + 1.45), (0.25, TOWER_Y, top + 1.85), (-0.15, TOWER_Y, top + 1.9)],
           [(0, 1, 2, 3)], "gilt")


def _translate(x, y, z):
    from mathutils import Matrix
    return Matrix.Translation((x, y, z))


def gate(m):
    """A town gate in the wall: a brick gatehouse with a vaulted passage
    through it (the way runs along Y), a round tower with a slate cone at
    each side, stone bands, the town's arms over the arch on both faces,
    a hipped roof and a small open lantern with a bell. 12 x 8 m on the
    ground; the stand-in's collision is the two halves either side of
    the 4 m passage."""
    hx, hy, top = 4.2, 4.0, 10.0
    pw, ph = 2.0, 4.4                 # half the passage's width; its springing height
    for sd in (-1, 1):
        xa, xb = sorted((sd * pw, sd * hx))
        m.box((xa, -hy, 0.0), (xb, hy, top), "brick", 0.02)
    m.box((-pw, -hy, ph + pw), (pw, hy, top), "brick", 0.02)
    arc = [(pw * math.cos(math.pi * k / 10), ph + pw * math.sin(math.pi * k / 10)) for k in range(11)]
    m.prism([(pw, ph + pw + 0.01), (pw, ph)] + arc[1:-1] + [(-pw, ph), (-pw, ph + pw + 0.01)], -hy, hy, "brick", 0.0)
    m.box((-pw + 0.02, -hy, -0.02), (pw - 0.02, hy, 0.04), "stone_dark", 0.0)
    for face in (-1, 1):
        y = face * hy
        ya, yb = sorted((y, y + face * 0.15))
        # The arch in stone, its keystone, a panel with the arms over it.
        for k in range(10):
            a0, a1 = math.pi * k / 10, math.pi * (k + 1) / 10
            p = [((pw + 0.05) * math.cos(a0), ph + (pw + 0.05) * math.sin(a0)), ((pw + 0.55) * math.cos(a0), ph + (pw + 0.55) * math.sin(a0)),
                 ((pw + 0.55) * math.cos(a1), ph + (pw + 0.55) * math.sin(a1)), ((pw + 0.05) * math.cos(a1), ph + (pw + 0.05) * math.sin(a1))]
            m.prism(p, ya, yb, "stone", 0.0)
        for sd in (-1, 1):
            xa, xb = sorted((sd * (pw + 0.05), sd * (pw + 0.55)))
            m.box((xa, ya, 0.0), (xb, yb, ph), "stone", 0.01)
        m.box((-1.0, ya, 7.4), (1.0, yb, 9.0), "stone_trim", 0.02)
        m.prism([(-0.55, 7.65), (0.55, 7.65), (0.55, 8.6), (0.0, 8.8), (-0.55, 8.6)], min(ya, yb) - 0.02 * face, max(ya, yb) + 0.06 * face if face > 0 else max(ya, yb), "oxblood", 0.0)
        # Doors, opened back into the passage.
        for sd in (-1, 1):
            xa, xb = sorted((sd * (pw - 0.02), sd * (pw - 0.14)))
            yy = face * (hy - 0.4)
            y0, y1 = sorted((yy, yy - face * 1.9))
            m.box((xa, y0, 0.05), (xb, y1, ph + 0.5), "oxblood", 0.01)
    for z in (3.2, top - 0.3):
        m.box((-hx - 0.08, -hy - 0.08, z), (hx + 0.08, hy + 0.08, z + 0.3), "stone", 0.02)
    # Round towers either side, with slit windows and slate cones.
    for sd in (-1, 1):
        cx = sd * (hx + 0.6)
        m.lathe([(2.4, 0.0), (2.3, 1.0), (2.2, 12.0)], "brick", (cx, 0.0, 0.0), 16, True)
        m.lathe([(2.35, 0.0), (2.35, 0.35)], "stone", (cx, 0.0, 12.0), 16, True)
        m.lathe([(2.5, 0.0), (0.12, 5.2), (0.0, 5.4)], "slate", (cx, 0.0, 12.35), 16, True)
        m.lathe([(0.03, 0.0), (0.03, 0.9), (0.15, 1.0), (0.0, 1.2)], "gilt", (cx, 0.0, 17.7), 6)
        for k, z in ((0, 4.5), (1, 8.0), (2, 4.5), (3, 8.0)):
            a = math.pi / 2 * k + (math.pi / 4 if sd > 0 else -math.pi / 4)
            r = 2.24
            p = (cx + r * math.cos(a), r * math.sin(a))
            start = len(m.parts)
            m.box((-0.12, -0.05, z), (0.12, 0.12, z + 1.1), "dark", 0.0)
            m.turn(start, a - math.pi / 2)
            for ob in m.parts[start:]:
                ob.data.transform(_translate(p[0], p[1], 0.0))
    # The roof over the gatehouse, and its lantern.
    ez = top
    ex, ey = hx + 0.25, hy + 0.25
    rise = 3.6
    rx = ex - ey
    v = [(-ex, -ey, ez), (ex, -ey, ez), (ex, ey, ez), (-ex, ey, ez), (-rx, 0.0, ez + rise), (rx, 0.0, ez + rise)]
    roof = m.mesh(v, [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], "slate")
    m.solidify(roof, 0.12, 1.0)
    zl = ez + rise - 0.3
    m.box((-0.8, -0.8, zl), (0.8, 0.8, zl + 0.4), "wood", 0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((sx * 0.7 - 0.08, sy * 0.7 - 0.08, zl + 0.4), (sx * 0.7 + 0.08, sy * 0.7 + 0.08, zl + 2.0), "wood", 0.01)
    m.lathe([(0.0, -0.4), (0.35, -0.35), (0.42, 0.0), (0.0, 0.0)], "copper", (0.0, 0.0, zl + 1.6), 8)
    m.lathe([(1.05, 0.0), (0.8, 0.5), (0.15, 2.2), (0.0, 2.6)], "slate", (0.0, 0.0, zl + 2.0), 8, False, math.pi / 8)
    m.lathe([(0.03, 0.0), (0.03, 0.8), (0.14, 0.9), (0.0, 1.1)], "gilt", (0.0, 0.0, zl + 4.5), 6)


def tower(m):
    """The great tower of the town's church, seen across the polders: four
    brick stages with corner buttresses stepping in, blind arcades, tall
    louvred openings for the bells, a stone gallery, an eight-sided stone
    lantern and a slate spire, some 47 m in all. After the big brick
    towers of Holland's town churches in general. SIZES["tower"]: 8 x 8."""
    t = 4.0
    m.box((-t - 0.2, -t - 0.2, 0.0), (t + 0.2, t + 0.2, 0.8), "stone_dark", 0.03)
    m.box((-t, -t, 0.8), (t, t, 24.0), "brick_dark", 0.02)
    for z in (8.0, 16.0):
        m.box((-t - 0.15, -t - 0.15, z), (t + 0.15, t + 0.15, z + 0.4), "stone", 0.03)
    for sx in (-1, 1):
        for sy in (-1, 1):
            for z0, z1, d in ((0.0, 8.0, 0.9), (8.0, 16.0, 0.6), (16.0, 23.0, 0.35)):
                xa, xb = sorted((sx * (t - 0.9), sx * (t + d)))
                ya, yb = sorted((sy * (t - 0.9), sy * (t + d)))
                m.box((xa, ya, z0), (xb, yb, z1), "brick_dark", 0.02)
                m.box((xa - 0.03, ya - 0.03, z1 - 0.25), (xb + 0.03, yb + 0.03, z1), "stone", 0.02)
    for ang in (0.0, math.pi / 2, math.pi, -math.pi / 2):
        start = len(m.parts)
        for j in range(3):
            x = -2.0 + j * 2.0
            m.prism(_lift(arch(1.3, 5.0, True), x, 2.0), t - 0.03, t + 0.01, "brick", 0.0)
            m.prism(_lift(arch(1.0, 4.6, True), x, 9.5), t - 0.03, t + 0.01, "brick", 0.0)
        for sd in (-1, 1):
            m.prism(_lift(arch(1.5, 5.6, True), sd * 1.25, 16.9), t - 0.05, t + 0.04, "dark", 0.0)
            m.prism(_lift(arch(1.8, 5.85, True), sd * 1.25, 16.75), t - 0.06, t + 0.02, "stone", 0.0)
            for j in range(9):
                z = 17.2 + j * 0.42
                m.beam((sd * 1.25 - 0.7, t - 0.02, z + 0.1), (sd * 1.25 + 0.7, t - 0.02, z + 0.1), 0.06, 0.25, "wood", up=(0, 1, 1))
        disc = [(1.3 * math.cos(math.tau * i / 16), 13.0 + 1.3 * math.sin(math.tau * i / 16)) for i in range(16)]
        m.prism(disc, t, t + 0.1, "gilt", 0.0)
        m.prism([(px * 0.82, 13.0 + (pz - 13.0) * 0.82) for px, pz in disc], t + 0.05, t + 0.12, "tiles_blue", 0.0)
        m.beam((0.0, t + 0.14, 13.0), (0.0, t + 0.14, 13.9), 0.07, 0.03, "gilt")
        m.beam((0.0, t + 0.14, 13.0), (0.6, t + 0.14, 12.6), 0.07, 0.03, "gilt")
        m.turn(start, ang)
    # The gallery: a stone cornice and a balustrade round the top.
    m.box((-t - 0.4, -t - 0.4, 24.0), (t + 0.4, t + 0.4, 24.5), "stone", 0.04)
    for sd in (-1, 1):
        for vertical in (False, True):
            for k in range(12):
                u = -t - 0.2 + (2 * t + 0.4) * (k + 0.5) / 12
                x, y = (sd * (t + 0.2), u) if vertical else (u, sd * (t + 0.2))
                m.box((x - 0.07, y - 0.07, 24.5), (x + 0.07, y + 0.07, 25.3), "stone_trim", 0.0)
            a, b = ((sd * (t + 0.2), -t - 0.4), (sd * (t + 0.2), t + 0.4)) if vertical else ((-t - 0.4, sd * (t + 0.2)), (t + 0.4, sd * (t + 0.2)))
            m.box((min(a[0], b[0]) - 0.12, min(a[1], b[1]) - 0.12, 25.3), (max(a[0], b[0]) + 0.12, max(a[1], b[1]) + 0.12, 25.5), "stone", 0.01)
    # The lantern: eight-sided stone, tall openings, a cornice.
    zl = 24.5
    m.lathe([(3.4, 0.0), (3.4, 0.5), (3.0, 0.6), (3.0, 8.0)], "stone", (0, 0, zl), 8, False, math.pi / 8)
    apo = 3.0 * math.cos(math.pi / 8)
    for k in range(8):
        start = len(m.parts)
        m.prism(_lift(arch(1.1, 5.0, True), 0.0, zl + 1.4), apo - 0.05, apo + 0.03, "dark", 0.0)
        m.turn(start, math.pi / 2 + k * math.pi / 4)
    m.lathe([(3.3, 0.0), (3.3, 0.35), (3.0, 0.45)], "stone_trim", (0, 0, zl + 8.0), 8, False, math.pi / 8)
    m.lathe([(3.0, 0.0), (0.15, 13.5), (0.0, 13.8)], "slate", (0, 0, zl + 8.4), 8, False, math.pi / 8)
    tz = zl + 8.4 + 13.6
    m.lathe([(0.04, 0.0), (0.04, 0.6), (0.3, 0.8), (0.0, 1.1)], "gilt", (0, 0, tz), 8)
    m.lathe([(0.04, 0.0), (0.04, 1.0)], "iron", (0, 0, tz + 1.1), 4)
    m.mesh([(-0.5, 0.0, tz + 1.6), (0.55, 0.0, tz + 1.55), (0.3, 0.0, tz + 2.05), (-0.2, 0.0, tz + 2.1)], [(0, 1, 2, 3)], "gilt")


MODELS = {"townhall": townhall, "church": church, "town_gate": gate, "tower": tower}
