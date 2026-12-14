"""The port's buildings and the harbour: a warehouse, the weigh house, an
almshouse court, a merchant ship moored, and the palisade across the
harbour mouth.

- pakhuis: a merchants' warehouse (RegionModels.SIZES "warehouse": 7 wide,
  18 deep, eaves 12). Four lofts over a ground floor under a steep roof,
  a spout gable (tuitgevel) to the street, the loading doors one above
  the other up the middle under a hoisting beam, small shuttered windows
  each side, no glass on the lofts. As the warehouses along Amsterdam's
  waterfront and outer canals: built to store, not to live in.
- waag: the weigh house (SIZES "waag": 22 x 14, eaves 9), standing free
  on the square by the water, as Amsterdam's on the Dam (pulled down in
  1808). Wide arches on the ground floor for the scales and the carts,
  the guild rooms above, a hipped roof with a small bell turret.
- hofje: an almshouse court (SIZES "hofje": 24 x 28): a row of one-room
  dwellings round three sides of a garden, a gatehouse with the regents'
  room over the passage on the street, a pump in the court. The hofjes of
  Haarlem and Amsterdam were built and endowed by merchants' widows,
  guilds and churches for old women of small means.
- fluit: a fluyt, the Dutch cargo ship of the 17th century (SIZES "fluit":
  35 long, 7 in the beam): a round, bellied hull pinched in at a narrow,
  high stern, three masts, the sails furled while she lies in harbour.
  The waterline is at z = 0.
- palisade: 6 m of the row of piles (paalwerk) that closed the harbour
  off from the open water, with a wale along the top.

Proportions and details are my reading of 17th-century prints and
surviving buildings in general, not of particular ones.
"""

import math

from mathutils import Matrix


def _roof(m, hw, y0, y1, eave, pitch, surface, over=0.3):
    rz = eave + hw * math.tan(pitch)
    ex = hw + over
    ez = eave - over * math.tan(pitch)
    v = [(-ex, y0, ez), (ex, y0, ez), (ex, y1, ez), (-ex, y1, ez), (0.0, y0, rz), (0.0, y1, rz)]
    r = m.mesh(v, [(0, 3, 5, 4), (1, 4, 5, 2)], surface)
    m.solidify(r, 0.12, 1.0)
    m.beam((0.0, y0, rz + 0.08), (0.0, y1, rz + 0.08), 0.3, 0.2, surface)
    return rz


def pakhuis(m):
    W, D, EAVE = 7.0, 18.0, 12.0
    hw, hd = W / 2, D / 2
    pitch = math.radians(58)
    m.box((-hw - 0.05, -hd - 0.05, 0.0), (hw + 0.05, hd + 0.05, 0.5), "brick_dark", 0.02)
    m.box((-hw, -hd, 0.5), (hw, hd - 0.3, EAVE), "brick", 0.02)
    rz = _roof(m, hw, -hd - 0.2, hd - 0.35, EAVE, pitch, "tiles")
    m.prism([(-hw, EAVE), (hw, EAVE), (0.0, rz)], -hd, -hd + 0.3, "brick", 0.0)
    y = hd - 0.3
    # The spout gable: the front wall carried up straight at the sides of
    # the roof to shoulders, then a narrow spout to above the ridge, capped
    # in stone; a small hood over the hoisting beam.
    sh = EAVE + 0.8
    spout = 1.5
    top = rz + 1.2
    poly = [(-hw, 0.0), (hw, 0.0), (hw, sh), (spout + 0.6, sh + (hw - spout - 0.6) * math.tan(pitch)),
            (spout, sh + (hw - spout) * math.tan(pitch)), (spout, top), (-spout, top),
            (-spout, sh + (hw - spout) * math.tan(pitch)), (-spout - 0.6, sh + (hw - spout - 0.6) * math.tan(pitch)), (-hw, sh)]
    m.prism(poly, y, y + 0.32, "brick", 0.0)
    m.box((-spout - 0.12, y - 0.02, top), (spout + 0.12, y + 0.42, top + 0.18), "stone_trim", 0.02)
    for s in (-1, 1):
        m.beam((s * hw, y + 0.35, sh), (s * (spout + 0.05), y + 0.35, sh + (hw - spout) * math.tan(pitch)), 0.22, 0.1, "stone_trim", up=(0, 1, 0))
    # Floors: the ground floor 3.2 m, the lofts 2.3 m.
    floors = [0.5, 3.7, 6.0, 8.3, 10.6, 12.9]
    yf = y + 0.32
    for i, z in enumerate(floors[:-1]):
        h = 2.5 if i == 0 else 1.75
        zz = z + (0.2 if i == 0 else 0.25)
        if zz + h > top - 0.5:
            break
        # The loading doors up the middle, two leaves, a segmental arch
        # of brick over each (here a band of dark brick).
        dw = 1.5 if i else 1.9
        m.box((-dw / 2, yf, zz), (dw / 2, yf + 0.06, zz + h), "green", 0.01)
        m.box((-0.02, yf + 0.06, zz), (0.02, yf + 0.08, zz + h), "dark", 0.0)
        m.box((-dw / 2 - 0.15, yf, zz + h), (dw / 2 + 0.15, yf + 0.08, zz + h + 0.3), "brick_dark", 0.0)
        # Shuttered windows either side, below the gable's shoulders.
        if zz + h < sh:
            for s in (-1, 1):
                x = s * 2.35
                m.box((x - 0.5, yf, zz + 0.25), (x + 0.5, yf + 0.06, zz + h - 0.1), "green", 0.01)
                m.box((x - 0.6, yf, zz + h - 0.1), (x + 0.6, yf + 0.08, zz + h + 0.15), "brick_dark", 0.0)
    m.box((-1.1, yf, 0.0), (1.1, yf + 0.3, 0.5), "stone", 0.02)
    # The hoisting beam and its hood, the rope down to the street.
    hz = top - 1.0
    m.beam((0.0, yf - 0.2, hz), (0.0, yf + 1.3, hz), 0.22, 0.25, "wood")
    m.prism([(-0.55, hz + 0.15), (0.55, hz + 0.15), (0.0, hz + 0.75)], yf, yf + 1.45, "wood", 0.0)
    m.box((-0.02, yf + 1.15, 1.2), (0.02, yf + 1.19, hz), "rope", 0.0)
    # Wall anchors.
    for x, z in ((-2.9, 4.6), (2.9, 4.6), (-2.9, 9.2), (2.9, 9.2)):
        m.box((x - 0.04, yf, z - 0.3), (x + 0.04, yf + 0.06, z + 0.3), "iron", 0.0)


def waag(m):
    W, D, EAVE = 22.0, 14.0, 9.0
    hw, hd = W / 2, D / 2
    m.box((-hw - 0.2, -hd - 0.2, 0.0), (hw + 0.2, hd + 0.2, 0.6), "stone_dark", 0.03)
    m.box((-hw, -hd, 0.6), (hw, hd, EAVE - 0.4), "brick", 0.02)
    m.box((-hw - 0.25, -hd - 0.25, EAVE - 0.4), (hw + 0.25, hd + 0.25, EAVE), "stone_trim", 0.04)
    m.box((-hw - 0.08, -hd - 0.08, 4.6), (hw + 0.08, hd + 0.08, 4.85), "stone_trim", 0.02)
    # Stone quoins at the corners.
    for sx in (-1, 1):
        for sy in (-1, 1):
            for k in range(8):
                z = 0.6 + k * 1.05
                a = 0.9 if k % 2 else 0.6
                xa, xb = sorted((sx * (hw + 0.05), sx * (hw - a)))
                ya, yb = sorted((sy * (hd + 0.05), sy * (hd - (0.6 if k % 2 else 0.9))))
                m.box((xa, ya, z), (xb, yb, z + 0.5), "stone", 0.01)
    # The arches: five along each long side, three at the ends, open and
    # dark inside, stone voussoirs (a band) round each.
    def arches(face, n, span, along_x):
        step = span / n
        for i in range(n):
            c = -span / 2 + step * (i + 0.5)
            w = step * 0.62
            pts = [(c - w / 2, 0.6), (c + w / 2, 0.6)]
            for k in range(9):
                a = math.pi * k / 8
                pts.append((c + w / 2 * math.cos(a), 3.0 + w / 2 * math.sin(a)))
            pts = pts[:2] + pts[2:]
            ring = [(c + (w / 2 + 0.3) * math.cos(math.pi * k / 8), 3.0 + (w / 2 + 0.3) * math.sin(math.pi * k / 8)) for k in range(9)]
            start = len(m.parts)
            if along_x:
                yy = face * hd
                y0, y1 = sorted((yy, yy + face * 0.06))
                m.prism([(x, z) for x, z in [pts[0], pts[1]] + pts[3:]], y0 - face * 0.02, y1, "dark", 0.0)
                for k in range(8):
                    m.beam((ring[k][0], yy + face * 0.05, ring[k][1]), (ring[k + 1][0], yy + face * 0.05, ring[k + 1][1]), 0.28, 0.08, "stone_trim", up=(0, 1, 0))
            else:
                m.prism([(x, z) for x, z in [pts[0], pts[1]] + pts[3:]], -0.04, 0.04, "dark", 0.0)
                for k in range(8):
                    m.beam((ring[k][0], 0.06, ring[k][1]), (ring[k + 1][0], 0.06, ring[k + 1][1]), 0.28, 0.08, "stone_trim", up=(0, 1, 0))
                for ob in m.parts[start:]:
                    ob.data.transform(Matrix.Translation((face * hw, 0, 0)) @ Matrix.Rotation(-face * math.pi / 2, 4, "Z"))
    arches(1, 5, W - 2.0, True)
    arches(-1, 5, W - 2.0, True)
    arches(1, 3, D - 2.0, False)
    arches(-1, 3, D - 2.0, False)
    # The upper floor: cross windows over each arch.
    for face in (1, -1):
        for i in range(5):
            x = -(W - 2.0) / 2 + (W - 2.0) / 5 * (i + 0.5)
            m.window(x, face * hd, 5.4, 1.3, 2.3, face=face, shutters=False)
    for side in (-1, 1):
        for i in range(3):
            yv = -(D - 2.0) / 2 + (D - 2.0) / 3 * (i + 0.5)
            m.side_window(side * hw, yv, 5.4, 1.3, 2.3, side)
    # The town's arms in stone over the middle arch on the front.
    m.box((-1.0, hd, 7.4), (1.0, hd + 0.15, 8.5), "stone", 0.03)
    m.box((-0.6, hd + 0.15, 7.6), (0.6, hd + 0.2, 8.3), "oxblood", 0.0)
    # A hipped roof, slate; a bell turret on the ridge.
    ex, ey = hw + 0.35, hd + 0.35
    rise = 5.0
    rx = ex - ey * 0.8
    ez = EAVE
    v = [(-ex, -ey, ez), (ex, -ey, ez), (ex, ey, ez), (-ex, ey, ez), (-rx, 0.0, ez + rise), (rx, 0.0, ez + rise)]
    roof = m.mesh(v, [(0, 1, 5, 4), (2, 3, 4, 5), (1, 2, 5), (3, 0, 4)], "slate")
    m.solidify(roof, 0.15, 1.0)
    m.beam((-rx - 0.1, 0.0, ez + rise + 0.1), (rx + 0.1, 0.0, ez + rise + 0.1), 0.25, 0.2, "iron")
    tz = ez + rise - 0.3
    m.lathe([(1.2, 0.0), (1.2, 1.0), (1.3, 1.05), (1.3, 1.2)], "wood", (0, 0, tz), 8, False, math.pi / 8)
    for k in range(8):
        a = math.pi / 8 + math.tau * k / 8
        m.box((math.cos(a) * 1.05 - 0.08, math.sin(a) * 1.05 - 0.08, tz + 1.2), (math.cos(a) * 1.05 + 0.08, math.sin(a) * 1.05 + 0.08, tz + 2.6), "frame", 0.0)
    m.lathe([(1.35, 0.0), (1.25, 0.25), (0.9, 0.9), (0.35, 1.5), (0.15, 2.0), (0.06, 2.8), (0.0, 2.9)], "slate", (0, 0, tz + 2.6), 8, True)
    m.lathe([(0.38, 0.0), (0.38, 0.5), (0.0, 0.55)], "copper", (0, 0, tz + 1.5), 8)
    m.box((-0.03, -0.03, tz + 5.5), (0.03, 0.03, tz + 6.4), "gilt", 0.0)
    for x in (-rx + 0.4, rx - 0.4):
        m.box((x - 0.4, -0.5, ez + rise - 1.6), (x + 0.4, 0.5, ez + rise + 1.2), "brick", 0.02)


def hofje(m):
    W, D = 24.0, 28.0
    hw, hd = W / 2, D / 2
    eave = 3.0
    wing = 5.5  # depth of the dwellings' range
    pitch = math.radians(50)
    # The court: grass, a shell path round, box-edged beds, a pump.
    m.box((-hw + wing, -hd + wing, 0.0), (hw - wing, hd - 7.5, 0.05), "shell", 0.0)
    for cx in (-3.0, 3.0):
        for cy in (-2.8, 3.6):
            m.box((cx - 2.2, cy - 2.4, 0.0), (cx + 2.2, cy + 2.4, 0.09), "grass", 0.0)
            for a, b in (((cx - 2.2, cy - 2.4), (cx + 2.2, cy - 2.1)), ((cx - 2.2, cy + 2.1), (cx + 2.2, cy + 2.4)),
                         ((cx - 2.2, cy - 2.4), (cx - 1.9, cy + 2.4)), ((cx + 1.9, cy - 2.4), (cx + 2.2, cy + 2.4))):
                m.box((a[0], a[1], 0.0), (b[0], b[1], 0.35), "box", 0.08)
    m.box((-0.25, 0.2, 0.0), (0.25, 0.7, 1.6), "wood", 0.02)
    m.beam((0.0, 0.45, 1.4), (0.0, -0.4, 1.1), 0.08, 0.08, "iron")
    # The ranges: left, right and back, one storey under tiles, a door and
    # a window for each dwelling, a chimney to every second one.
    def range_(x0, x1, y0, y1, along_y, face):
        m.box((x0, y0, 0.0), (x1, y1, 0.35), "brick_dark", 0.02)
        m.box((x0, y0, 0.35), (x1, y1, eave), "brick", 0.02)
        if along_y:
            cx = (x0 + x1) / 2
            whw = (x1 - x0) / 2
            start = len(m.parts)
            _roof(m, whw, y0 - 0.2, y1 + 0.2, eave, pitch, "tiles", 0.35)
            for ob in m.parts[start:]:
                ob.data.transform(Matrix.Translation((cx, 0, 0)))
            n = int((y1 - y0) // 3.6)
            for i in range(n):
                yy = y0 + (y1 - y0) / n * (i + 0.5)
                xx = x1 if face > 0 else x0
                st = len(m.parts)
                m.box((-1.25, 0.0, 0.35), (-0.45, 0.06, 2.3), "green", 0.01)
                m.window(0.6, 0.0, 0.9, 1.0, 1.2, shutters=True)
                for ob in m.parts[st:]:
                    ob.data.transform(Matrix.Translation((xx, yy, 0)) @ Matrix.Rotation(-face * math.pi / 2, 4, "Z"))
                if i % 2 == 0:
                    rz = eave + whw * math.tan(pitch)
                    m.box((cx - 0.3, yy - 0.3, rz - 1.0), (cx + 0.3, yy + 0.3, rz + 0.9), "brick", 0.02)
        else:
            cy = (y0 + y1) / 2
            whw = (y1 - y0) / 2
            start = len(m.parts)
            _roof(m, whw, x0 - 0.2, x1 + 0.2, eave, pitch, "tiles", 0.35)
            for ob in m.parts[start:]:
                ob.data.transform(Matrix.Translation((0, cy, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
            n = int((x1 - x0) // 3.6)
            for i in range(n):
                xx = x0 + (x1 - x0) / n * (i + 0.5)
                m.box((xx - 1.25, y1, 0.35), (xx - 0.45, y1 + 0.06, 2.3), "green", 0.01)
                m.window(xx + 0.6, y1, 0.9, 1.0, 1.2, shutters=True)
                if i % 2 == 0:
                    rz = eave + whw * math.tan(pitch)
                    m.box((xx - 0.3, cy - 0.3, rz - 1.0), (xx + 0.3, cy + 0.3, rz + 0.9), "brick", 0.02)
    range_(-hw, -hw + wing, -hd, hd - 7.5, True, 1)
    range_(hw - wing, hw, -hd, hd - 7.5, True, -1)
    range_(-hw + wing, hw - wing, -hd, -hd + wing, False, 1)
    # The street range: two storeys, the gate passage in the middle with
    # the regents' room over it, a stone frame and a tablet over the gate;
    # dwellings either side facing the street.
    y0, y1 = hd - 7.5, hd
    e2 = 6.0
    m.box((-hw, y0, 0.0), (hw, y1, 0.35), "brick_dark", 0.02)
    for xa, xb in ((-hw, -1.6), (1.6, hw)):
        m.box((xa, y0, 0.35), (xb, y1 - 0.3, e2), "brick", 0.02)
    m.box((-1.6, y0, 3.2), (1.6, y1 - 0.3, e2), "brick", 0.02)
    m.box((-1.6, y0, 0.0), (1.6, y1, 0.06), "stone", 0.0)
    for s in (-1, 1):
        m.box((s * 1.6 - 0.25, y1 - 0.3, 0.0), (s * 1.6 + 0.25, y1, 3.4), "stone", 0.02)
    m.box((-1.85, y1 - 0.3, 3.2), (1.85, y1, 3.55), "stone", 0.02)
    m.box((-1.3, y1 - 0.3, 3.8), (1.3, y1 + 0.05, 4.9), "stone_trim", 0.02)
    m.prism([(-1.6, 5.4), (1.6, 5.4), (0.0, 6.3)], y1 - 0.3, y1 + 0.05, "stone", 0.01)
    m.box((-1.4, y1 - 0.3, 0.06), (1.4, y1 - 0.24, 3.1), "oxblood", 0.0)
    rz = _roof(m, 3.75, -hw - 0.2, hw + 0.2, e2, pitch, "tiles", 0.35)
    for ob in m.parts[-2:]:
        ob.data.transform(Matrix.Translation((0, (y0 + y1) / 2, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
    for s in (-1, 1):
        m.prism([(-3.75, e2), (3.75, e2), (0.0, rz)], 0.0, 0.3, "brick", 0.0)
        m.parts[-1].data.transform(Matrix.Translation((s * hw - (0.3 if s > 0 else 0.0), (y0 + y1) / 2, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"))
    yf = y1 - 0.3
    for x in (-9.5, -5.5, 5.5, 9.5):
        m.box((x - 1.4, yf, 0.35), (x - 0.6, yf + 0.06, 2.35), "green", 0.01)
        m.window(x + 0.6, yf, 0.95, 1.1, 1.4, shutters=True)
        m.window(x, yf, 3.6, 1.1, 1.4, shutters=False)
    m.window(-3.0, yf, 3.6, 1.0, 1.4, shutters=False)
    m.window(3.0, yf, 3.6, 1.0, 1.4, shutters=False)
    for x in (-8.0, 8.0):
        m.box((x - 0.35, (y0 + y1) / 2 - 0.35, rz - 1.0), (x + 0.35, (y0 + y1) / 2 + 0.35, rz + 1.0), "brick", 0.02)


def _hull_section(t):
    """The fluyt's hull at station t (0 stern .. 1 bow): half beam at the
    waterline, half beam at the rail, rail height, keel depth."""
    # Round in the middle, pinched hard at the stern above the water.
    b = math.sin(math.pi * min(1.0, 0.15 + t * 0.92)) ** 0.6
    hw = 3.5 * b
    top = 0.25 + 0.75 * (1.0 - (2 * t - 1.0) ** 2) ** 0.4
    rail = hw * (0.4 + 0.25 * top) if t > 0.15 else hw * 0.45
    if t < 0.12:
        rail = 0.9 + 3 * t
    rz = 3.2 + (2.6 if t < 0.12 else 0.0) + 1.4 * (t - 0.6) ** 2 * 3.0
    return hw, rail, rz, 3.0 * (0.3 + 0.7 * min(1.0, t * 6.0, (1.0 - t) * 5.0))


def fluit(m):
    L = 34.0
    n = 18
    sections = []
    for i in range(n + 1):
        t = i / n
        y = -L / 2 + L * t
        hw, rail, rz, keel = _hull_section(t)
        hw = max(hw, 0.25)
        rail = max(rail, 0.25)
        # Bottom to rail: keel, bilge, waterline (fullest), tumble-home, rail.
        # The fluyt's tumblehome: the sides bulge at the waterline and lean
        # far in to narrow rails.
        ring = [(0.0, -keel), (hw * 0.55, -keel * 0.85), (hw * 0.95, -keel * 0.4), (hw, 0.0),
                (hw * 0.93, rz * 0.4), (rail, rz)]
        sections.append((y, ring))
    verts = []
    for y, ring in sections:
        pts = [(-x, z) for x, z in reversed(ring)] + [(x, z) for x, z in ring[1:]]
        verts += [(x, y, z) for x, z in pts]
    k = 11
    faces = []
    for i in range(n):
        for j in range(k - 1):
            a = i * k + j
            faces.append((a, a + 1, a + k + 1, a + k))
    faces.append(tuple(range(k)))
    faces.append(tuple(range(n * k + k - 1, n * k - 1, -1)))
    hull = m.mesh(verts, faces, "tar", smooth=True)
    m.solidify(hull, 0.15, 1.0)
    # A strake of wale above the waterline, the upper works brown.
    vu = []
    for y, ring in sections:
        hw = ring[3][0]
        r = ring[5]
        vu.append((y, hw, r))
    for s in (-1, 1):
        for i in range(n):
            ya, ha, ra = vu[i]
            yb, hb, rb = vu[i + 1]
            for z0, z1, sf in ((0.7, 1.1, "oxblood"), (2.1, 2.4, "wood")):
                wa = m.mesh([(s * (ha * 0.99 + 0.1), ya, z0), (s * (hb * 0.99 + 0.1), yb, z0), (s * (hb * 0.96 + 0.1), yb, z1), (s * (ha * 0.96 + 0.1), ya, z1)],
                            [(0, 1, 2, 3)], sf)
                m.solidify(wa, 0.08, 0.0)
    # The deck, a little below the rails.
    dv = []
    for y, ring in sections[1:-1]:
        dv.append((y, ring[5][0] * 0.95, ring[5][1] - 0.6))
    for i in range(len(dv) - 1):
        ya, ha, za = dv[i]
        yb, hb, zb = dv[i + 1]
        m.mesh([(-ha, ya, za), (ha, ya, za), (hb, yb, zb), (-hb, yb, zb)], [(0, 1, 2, 3)], "wood")
    # The stern: a narrow, high transom, carved and painted, a lantern.
    ys = -L / 2 + 0.6
    m.box((-1.3, ys - 0.3, 3.6), (1.3, ys + 0.3, 7.2), "wood", 0.03)
    m.box((-1.0, ys - 0.35, 4.6), (1.0, ys - 0.25, 6.6), "green", 0.0)
    m.box((-0.5, ys - 0.38, 5.2), (0.5, ys - 0.32, 6.0), "gilt", 0.0)
    m.lathe([(0.0, 0.0), (0.25, 0.1), (0.3, 0.6), (0.0, 0.9)], "gilt", (0, ys + 0.2, 7.2), 6)
    # A rudder.
    m.box((-0.12, -L / 2 - 0.5, -2.5), (0.12, -L / 2 + 0.2, 3.5), "tar", 0.02)
    # The masts: main, fore and mizzen, with tops, yards and the sails
    # furled on them; the bowsprit.
    def mast(y, h, yards):
        m.lathe([(0.32, -1.0), (0.26, h * 0.6), (0.18, h * 0.62)], "wood", (0, y, 2.6), 8, True)
        m.lathe([(0.17, 0.0), (0.12, h * 0.4)], "wood", (0, y, 2.6 + h * 0.6), 6, True)
        m.box((-0.9, y - 0.7, 2.6 + h * 0.6 - 0.15), (0.9, y + 0.7, 2.6 + h * 0.6 + 0.1), "wood", 0.02)
        for f, wy in yards:
            z = 2.6 + h * f
            m.beam((-wy, y, z), (wy, y, z), 0.18, 0.18, "wood")
            m.beam((-wy * 0.92, y + 0.18, z - 0.3), (wy * 0.92, y + 0.18, z - 0.3), 0.55, 0.45, "canvas")
        # Shrouds down to the rails, as dark lines.
        hwr = _hull_section((y + L / 2) / L)[1]
        for s in (-1, 1):
            for dy in (-0.6, 0.0, 0.6):
                m.beam((s * hwr, y + dy - 0.4, 3.4), (s * 0.4, y + dy * 0.3, 2.6 + h * 0.6), 0.05, 0.05, "rope")
    mast(1.5, 30.0, [(0.32, 6.5), (0.58, 4.6), (0.85, 2.6)])
    mast(10.0, 25.0, [(0.32, 5.4), (0.58, 3.8), (0.85, 2.2)])
    mast(-9.5, 17.0, [(0.55, 3.4)])
    m.beam((0.0, L / 2 - 2.0, 3.6), (0.0, L / 2 + 7.0, 6.6), 0.32, 0.32, "wood")
    for a, b in (((0, L / 2 + 6.5, 6.4), (0, 10.0, 2.6 + 25.0 * 0.95)), ((0, 10.0, 2.6 + 25 * 0.9), (0, 1.5, 2.6 + 30.0 * 0.95)),
                 ((0, 1.5, 2.6 + 30 * 0.9), (0, -9.5, 2.6 + 17.0 * 0.95))):
        m.beam(a, b, 0.05, 0.05, "rope")
    # A pennant at the main masthead.
    m.mesh([(0.0, 1.5, 2.6 + 30.0 * 1.0), (0.0, -3.0, 2.6 + 30.0 * 0.985), (0.0, 1.5, 2.6 + 30.0 * 0.97)], [(0, 1, 2)], "oxblood")


def palisade(m):
    """6 m along X, the water at z = 0: piles from the bottom to 1.3 m above
    it, a wale bolted along them."""
    x = -3.0
    k = 0
    while x < 3.0:
        h = 1.3 + 0.12 * ((k * 7) % 3)
        m.lathe([(0.17, -3.5), (0.16, h - 0.1), (0.0, h)], "wood_old", (x + 0.2, 0.0, 0.0), 6, True, k * 0.4)
        x += 0.42
        k += 1
    m.box((-3.0, 0.15, 0.7), (3.0, 0.38, 0.95), "wood", 0.02)


MODELS = {"pakhuis": pakhuis, "waag": waag, "hofje": hofje, "fluit": fluit, "palisade": palisade}
