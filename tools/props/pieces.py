"""Period pieces, one function each. See propkit.py for conventions.

Each function documents what it is based on. Dimensions are from surviving
examples where known (seat heights 0.44-0.48 m, table heights 0.74-0.78 m)
and otherwise estimated from paintings.
"""

import math

from mathutils import Matrix

from propkit import line


def _smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def _front_plane(y0):
    """Matrix taking sweep coordinates (a, b, h) to (x=a, y=y0+h, z=b): a
    vertical plane facing the front (+Y), h towards the viewer."""
    return Matrix(((1, 0, 0, 0), (0, 0, 1, y0), (0, 1, 0, 0), (0, 0, 0, 1)))


def _rect(x0, z0, x1, z1):
    """A rectangle path, anticlockwise in (a, b): sweep `out` > 0 is inward."""
    return [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]


def _cushion(p, x0, x1, z0, z1, y0, bulge, mat, edge=0.22):
    """A 'kussen' panel: a raised, pillow-like panel of the kind that gives
    the kussenkast its name. Rises from its frame over the outer `edge`
    fraction and is nearly flat on top."""
    w, h = x1 - x0, z1 - z0
    k = min(w, h) * edge

    def f(u, v):
        x = x0 + w * u
        z = z0 + h * v
        d = min(x - x0, x1 - x, z - z0, z1 - z)
        rise = _smooth(d / k) ** 0.7
        return (x, y0 + 0.002 + bulge * rise, z)

    p.grid(f, 28, max(8, int(28 * h / w)), mat, thickness=0.006)


def _turn(z0, z1, beads, r_core, r_bead, r_end):
    """A turned section from z0 to z1: collars at the ends, then alternating
    balls and rings in between (the ball-and-ring turning of the period)."""
    L = z1 - z0
    p = [(0.0, z0), (r_end, z0), (r_end, z0 + 0.012 * L / 0.2), (r_core, z0 + 0.02 * L / 0.2)]
    n = beads
    for i in range(n):
        a = z0 + L * (0.1 + 0.8 * i / n)
        b = z0 + L * (0.1 + 0.8 * (i + 1) / n)
        m = (a + b) * 0.5
        w = b - a
        p += [(r_core, a + w * 0.08), (r_bead * 0.82, a + w * 0.22), (r_bead, m - w * 0.08),
              (r_bead, m + w * 0.08), (r_bead * 0.82, b - w * 0.22), (r_core, b - w * 0.08),
              (r_core * 0.85, b - w * 0.02), (r_core * 0.85, b)]
    p += [(r_core, z1 - 0.02 * L / 0.2), (r_end, z1 - 0.012 * L / 0.2), (r_end, z1), (0.0, z1)]
    return p


def _axis_profile(s, flat, r):
    """For a cloth stretched over an edge: given the unrolled coordinate s
    from the centre, return (offset from centre, drop below the top). Flat
    to `flat`, round over a quarter circle of radius r, then straight down."""
    a = abs(s)
    sign = 1.0 if s >= 0 else -1.0
    if a <= flat:
        return s, 0.0
    t = a - flat
    arc = math.pi * 0.5 * r
    if t <= arc:
        th = t / r
        return sign * (flat + r * math.sin(th)), r * (1.0 - math.cos(th))
    return sign * (flat + r), r + (t - arc)


def spaanse_stoel(p):
    """Spanish chair (Spaanse stoel), Holland c. 1640-1680. See
    _leather_chair."""
    _leather_chair(p)


def leuningstoel(p):
    """Armchair (leuningstoel), the same leather-and-nail type with arms:
    the chair of the master or mistress of the house, one or two to a
    room. Arms rest on turned supports rising from the front legs."""
    _leather_chair(p, W=0.6, D=0.5, arms=True)


def _leather_chair(p, W=0.48, D=0.43, arms=False):
    """Spanish chair (Spaanse stoel), Holland c. 1640-1680.

    The common good chair of the Dutch Republic: walnut or oak frame,
    leather seat and back fixed with brass nails, brass finials, a turned
    front stretcher. Seen in de Hooch's and Vermeer's interiors (e.g.
    Vermeer, The Music Lesson, c. 1662-65) and in the Rijksmuseum's
    collection. Leather was often tooled or gilded (goudleer).
    """
    SH, BH, S = 0.465, 1.10, 0.046
    hx, hy = W * 0.5, D * 0.5
    wood, leather = "walnut", "leather"
    xs = (-hx + S * 0.5, hx - S * 0.5)

    # Back posts: square stock with a turned section between seat and back.
    for x in xs:
        y = -hy + S * 0.5
        p.box((x - S / 2, y - S / 2, 0.0), (x + S / 2, y + S / 2, SH + 0.03), wood)
        p.lathe(_turn(SH + 0.03, 0.64, 2, 0.017, 0.024, 0.023), wood, base=(x, y, 0))
        p.box((x - S / 2, y - S / 2, 0.64), (x + S / 2, y + S / 2, BH - 0.02), wood)
        # Finial: a brass knop on a waisted stem.
        p.lathe([(0.0, BH - 0.02), (0.022, BH - 0.02), (0.024, BH - 0.012), (0.012, BH + 0.0),
                 (0.011, BH + 0.012), (0.02, BH + 0.024), (0.027, BH + 0.045), (0.024, BH + 0.062),
                 (0.012, BH + 0.074), (0.009, BH + 0.082), (0.013, BH + 0.09), (0.006, BH + 0.1),
                 (0.0, BH + 0.104)], "brass", base=(x, y, 0), seg=20)

    # Front legs: square blocks at foot and seat, a baluster between.
    for x in xs:
        y = hy - S * 0.5
        p.box((x - S / 2, y - S / 2, 0.0), (x + S / 2, y + S / 2, 0.2), wood)
        p.lathe([(0.0, 0.2), (0.021, 0.2), (0.021, 0.207), (0.015, 0.215), (0.019, 0.235),
                 (0.026, 0.275), (0.025, 0.305), (0.017, 0.33), (0.014, 0.345), (0.02, 0.356),
                 (0.021, 0.366), (0.0, 0.366)], wood, base=(x, y, 0), seg=20)
        p.box((x - S / 2, y - S / 2, 0.366), (x + S / 2, y + S / 2, SH - 0.02), wood)

    # Seat rails under the leather.
    rt, rb = SH - 0.025, SH - 0.085
    p.box((-hx + S, hy - S * 0.5 - 0.011, rb), (hx - S, hy - S * 0.5 + 0.011, rt), wood, 0.003)
    p.box((-hx + S, -hy + S * 0.5 - 0.011, rb), (hx - S, -hy + S * 0.5 + 0.011, rt), wood, 0.003)
    for x in xs:
        p.box((x - 0.011, -hy + S, rb), (x + 0.011, hy - S, rt), wood, 0.003)

    # Stretchers: the turned front one, square ones at the sides and back.
    p.lathe(_turn(-hx + S, hx - S, 3, 0.012, 0.021, 0.019), wood, base=(0, hy - S * 0.5, 0.16), axis="X")
    # (lathe along X runs from base.x + z0 to base.x + z1)
    for x in xs:
        p.box((x - 0.014, -hy + S, 0.075), (x + 0.014, hy - S, 0.11), wood, 0.003)
    p.box((-hx + S, -hy + S * 0.5 - 0.013, 0.2), (hx - S, -hy + S * 0.5 + 0.013, 0.235), wood, 0.003)

    # Leather seat: domed over its stuffing, rolled over the front and side
    # rails and hanging 4 cm, nailed along the hang.
    r, hang = 0.014, 0.045
    fx = hx + 0.004 - r
    fy_front = hy + 0.004 - r
    back_y = -hy + S
    arc = math.pi * 0.5 * r
    ex = fx + arc + hang
    ey = fy_front + arc + hang
    top = SH + 0.008

    def seat(u, v):
        sx = -ex + 2 * ex * u
        sy = back_y + (ey - back_y) * v
        x, dx = _axis_profile(sx, fx, r)
        if sy >= 0:
            y, dy = _axis_profile(sy, fy_front, r)
        else:
            y, dy = sy, 0.0
        # Dome of the stuffing, falling to the edges of the flat part.
        qx = min(abs(x) / fx, 1.0)
        qy = min(abs(y - (back_y + fy_front) * 0.5) / ((fy_front - back_y) * 0.5), 1.0)
        dome = 0.02 * (1 - qx ** 2.5) * (1 - qy ** 2.5)
        # Where both edges fall away (the front corners) the leather folds
        # rather than stretching to a point.
        drop = max(dx, dy) + 0.25 * min(dx, dy)
        return (x, y, top + dome - drop)

    p.grid(seat, 44, 36, leather, thickness=0.004)
    nail_z = top - r - hang + 0.014
    pts = [((x, fy_front + r + 0.004, nail_z), (0, 1, 0)) for x, _, _ in line((-hx + 0.03, 0, 0), (hx - 0.03, 0, 0), 0.03)]
    for sgn in (-1, 1):
        pts += [((sgn * (fx + r + 0.004), y, nail_z), (sgn, 0, 0)) for _, y, _ in line((0, back_y + 0.02, 0), (0, hy - 0.03, 0), 0.03)]
    p.nails(pts)

    # Back: two rails with the leather panel nailed to their front faces.
    yb = -hy + S * 0.5
    for z0, z1 in ((0.655, 0.695), (1.0, 1.05)):
        p.box((-hx + S, yb - 0.012, z0), (hx - S, yb + 0.012, z1), wood, 0.004)
    bw = hx - S + 0.002

    def back(u, v):
        x = -bw + 2 * bw * u
        z = 0.66 + (1.045 - 0.66) * v
        bulge = 0.006 * math.sin(math.pi * u) * math.sin(math.pi * v)
        return (x, yb + 0.014 + bulge, z)

    p.grid(back, 24, 14, leather, thickness=0.003)
    pts = []
    for z in (0.675, 1.026):
        pts += [((x, yb + 0.018, z), (0, 1, 0)) for x, _, _ in line((-bw + 0.015, 0, 0), (bw - 0.015, 0, 0), 0.028)]
    for sgn in (-1, 1):
        pts += [((sgn * (bw - 0.012), yb + 0.019, z), (0, 1, 0)) for _, _, z in line((0, 0, 0.71), (0, 0, 0.99), 0.045)]
    p.nails(pts)

    if arms:
        AZ = 0.68
        for x in xs:
            yf = hy - S * 0.5
            # Turned arm support from the front leg, through the seat corner.
            p.lathe([(0.0, SH - 0.02), (0.02, SH - 0.02), (0.02, SH + 0.03), (0.013, SH + 0.045),
                     (0.019, SH + 0.09), (0.022, SH + 0.12), (0.016, SH + 0.16), (0.012, SH + 0.18),
                     (0.018, AZ - 0.02), (0.0, AZ - 0.02)], wood, base=(x, yf, 0), seg=20)
            # The arm: flat on top, rounded off at the front in a knuckle.
            sgn = 1 if x > 0 else -1
            p.box((x - 0.026, -hy + S, AZ - 0.025), (x + 0.026, yf + 0.03, AZ + 0.008), wood, 0.01)
            p.lathe([(0.0, -0.03), (0.026, -0.03), (0.032, -0.005), (0.028, 0.02), (0.0, 0.03)], wood,
                    base=(x + sgn * 0.004, yf + 0.04, AZ - 0.01), axis="Y", seg=16)




# ---------------------------------------------------------------------------
# Cupboards


def kussenkast(p):
    """Cushion cupboard (kussenkast), Holland c. 1660-1700.

    The great two-door cupboard of a well-off Dutch household, kept in the
    voorhuis or the best room to hold the household linen. Oak carcass,
    the front veneered in rosewood or walnut with ebony mouldings; the
    doors and frieze carry bulging 'cushion' panels; a heavy projecting
    cornice on top (where the porcelain garniture stood) and large ball
    feet below. The Rijksmuseum and Dutch regional museums hold examples;
    the proportions here are estimated (check against a measured piece).
    """
    W, D, H = 1.9, 0.7, 2.0
    oak, veneer, ebony = "oak", "walnut", "ebony"
    X = 0.87                   # carcass half width
    yb, yf = -0.33, 0.25       # carcass back and front
    # Ball feet.
    for x in (-0.72, 0.72):
        for y in (-0.2, 0.15):
            p.lathe([(0.0, 0.0), (0.05, 0.0), (0.085, 0.03), (0.095, 0.065), (0.085, 0.1),
                     (0.06, 0.12), (0.06, 0.13), (0.0, 0.13)], ebony, base=(x, y, 0), seg=24)
    # Plinth with a base moulding round front and sides.
    p.box((-X, yb, 0.13), (X, yf, 0.3), oak, 0.006)
    base_path = [(-X, yb), (-X, yf), (X, yf), (X, yb)]
    p.sweep(base_path, [(0.0, 0.13), (0.045, 0.13), (0.045, 0.155), (0.03, 0.165), (0.03, 0.2),
                        (0.015, 0.24), (0.008, 0.27), (0.0, 0.3)], ebony)
    # Body and the front frame.
    p.box((-X, yb, 0.3), (X, yf, 1.62), oak, 0.006)
    door_z0, door_z1 = 0.36, 1.56
    pil = 0.09
    xs_pil = (-X + pil * 0.5, 0.0, X - pil * 0.5)
    for xc in xs_pil:
        p.box((xc - pil / 2, yf, 0.3), (xc + pil / 2, yf + 0.025, 1.62), veneer, 0.004)
        # A flute-like inset and a moulded capital and base on each pilaster.
        p.box((xc - pil / 4, yf + 0.025, 0.42), (xc + pil / 4, yf + 0.03, 1.5), ebony, 0.002)
        for z0, z1 in ((0.3, 0.36), (1.54, 1.62)):
            p.box((xc - pil / 2 - 0.012, yf, z0), (xc + pil / 2 + 0.012, yf + 0.04, z1), ebony, 0.006)
    # Doors: each a moulded ebony frame round one tall cushion panel.
    for sgn in (-1, 1):
        x0 = (pil * 0.5 + 0.008) if sgn > 0 else (-X + pil + 0.008)
        x1 = (X - pil - 0.008) if sgn > 0 else (-pil * 0.5 - 0.008)
        p.box((x0, yf, door_z0), (x1, yf + 0.018, door_z1), veneer, 0.003)
        m = 0.05
        p.sweep(_rect(x0 + m, door_z0 + m, x1 - m, door_z1 - m),
                [(0.0, 0.018), (0.0, 0.03), (0.008, 0.04), (0.016, 0.04), (0.024, 0.032), (0.03, 0.022), (0.034, 0.018)],
                ebony, closed=True, xform=_front_plane(yf))
        _cushion(p, x0 + m + 0.03, x1 - m - 0.03, door_z0 + m + 0.03, door_z1 - m - 0.03, yf + 0.018, 0.07, veneer, edge=0.32)
        # Keyhole escutcheon near the meeting stiles.
        kx = x0 + 0.028 if sgn > 0 else x1 - 0.028
        p.box((kx - 0.012, yf + 0.018, 0.93), (kx + 0.012, yf + 0.022, 0.99), "brass", 0.002)
    # A key in the right-hand door as you face it (Blender -X).
    kx = -(pil * 0.5 + 0.036)
    p.tube([(kx, yf + 0.022, 0.955), (kx, yf + 0.07, 0.955)], 0.004, "iron")
    p.lathe([(0.0, 0.0), (0.016, 0.0), (0.018, 0.006), (0.016, 0.012), (0.0, 0.012)], "iron",
            base=(kx, yf + 0.07, 0.955), axis="Y", seg=12)
    # Frieze: one long cushion across the front, returned on the sides.
    p.box((-X, yb, 1.62), (X, yf + 0.01, 1.8), oak, 0.004)
    _cushion(p, -X + 0.03, X - 0.03, 1.64, 1.78, yf + 0.01, 0.06, veneer, edge=0.45)
    # Cornice: a heavy projecting moulding, front and sides.
    top_path = [(-X, yb), (-X, yf + 0.01), (X, yf + 0.01), (X, yb)]
    p.sweep(top_path, [(0.0, 1.8), (0.02, 1.8), (0.02, 1.815), (0.035, 1.825), (0.05, 1.85),
                       (0.075, 1.89), (0.085, 1.92), (0.095, 1.93), (0.1, 1.95), (0.1, 1.975),
                       (0.09, 1.985), (0.09, 2.0), (0.0, 2.0)], ebony)
    p.box((-X - 0.08, yb, 1.985), (X + 0.08, yf + 0.09, 2.0), oak, 0.003)


def kist(p):
    """Oak chest (kist), 16th-17th century. By the 1660s an old-fashioned
    piece for a voorhuis (linen had moved into cupboards), but chests
    survived in every house. Panelled front with arched panels, iron lock
    plate and side handles, moulded lid."""
    W, D, H = 1.2, 0.55, 0.62
    oak = "oak"
    hx, hy = W / 2 - 0.02, D / 2 - 0.02
    p.box((-hx, -hy, 0.0), (hx, hy, 0.08), oak, 0.006)            # plinth
    p.box((-hx + 0.01, -hy + 0.01, 0.08), (hx - 0.01, hy - 0.01, 0.56), oak, 0.004)
    # Front: stiles and three arched panels.
    yf = hy - 0.01
    for i in range(3):
        x0 = -hx + 0.07 + i * (2 * hx - 0.14) / 3 + 0.02
        x1 = x0 + (2 * hx - 0.14) / 3 - 0.04
        p.box((x0, yf, 0.15), (x1, yf + 0.008, 0.49), oak, 0.002)
        arch = [(x0 + 0.02, 0.17), (x1 - 0.02, 0.17)]
        for k in range(9):
            t = k / 8.0
            arch.append(((x0 + x1) / 2 + (x1 - x0 - 0.04) / 2 * math.cos(t * math.pi), 0.4 + 0.05 * math.sin(t * math.pi)))
        p.sweep(arch, [(0.0, 0.008), (0.0, 0.016), (0.006, 0.02), (0.012, 0.012), (0.012, 0.008)], oak,
                closed=True, xform=_front_plane(yf))
    # Lid, moulded edge, iron hinges' straps over the top.
    p.box((-W / 2, -D / 2, 0.56), (W / 2, D / 2, 0.6), oak, 0.008)
    p.sweep([(-W / 2, -D / 2), (-W / 2, D / 2), (W / 2, D / 2), (W / 2, -D / 2)],
            [(0.0, 0.56), (0.008, 0.562), (0.014, 0.572), (0.014, 0.586), (0.008, 0.596), (0.0, 0.6)], oak)
    for x in (-0.38, 0.38):
        p.box((x - 0.02, -D / 2 - 0.004, 0.45), (x + 0.02, -D / 2 + 0.0, 0.6), "iron", 0.002)
        p.box((x - 0.02, -D / 2, 0.6), (x + 0.02, D / 2 - 0.08, 0.605), "iron", 0.002)
    # Lock plate and hasp.
    p.box((-0.06, D / 2 - 0.012, 0.42), (0.06, D / 2 - 0.006, 0.54), "iron", 0.003)
    p.box((-0.012, D / 2 - 0.006, 0.47), (0.012, D / 2 + 0.002, 0.6), "iron", 0.002)
    # Side handles: iron rings in plates.
    for sgn in (-1, 1):
        p.box((sgn * (W / 2 - 0.015), -0.05, 0.4), (sgn * (W / 2 - 0.009), 0.05, 0.46), "iron", 0.002)
        ring = [(sgn * (W / 2 - 0.0) + sgn * 0.004, 0.06 * math.cos(t / 12 * math.pi), 0.43 - 0.05 * math.sin(t / 12 * math.pi)) for t in range(13)]
        p.tube(ring, 0.006, "iron", seg=8)


# ---------------------------------------------------------------------------
# Tables and what goes on them


def _bulb_leg(p, x, y, z0, z1, wood):
    """A cup-and-cover bulb (bolpoot) leg, carved with gadroons below the
    waist and acanthus-like lobes above, as on Dutch draw-leaf tables."""
    L = z1 - z0

    def z(t):
        return z0 + L * t
    prof = [(0.0, z(0.0)), (0.036, z(0.0)), (0.038, z(0.04)), (0.03, z(0.07)), (0.034, z(0.1)),
            (0.06, z(0.18)), (0.08, z(0.28)), (0.086, z(0.38)), (0.082, z(0.48)), (0.07, z(0.54)),
            (0.088, z(0.56)), (0.088, z(0.6)), (0.074, z(0.63)), (0.064, z(0.7)), (0.046, z(0.77)),
            (0.03, z(0.82)), (0.028, z(0.86)), (0.04, z(0.9)), (0.042, z(0.95)), (0.036, z(1.0)), (0.0, z(1.0))]

    def lobes(t, h):
        k = (h - z0) / L
        if 0.12 < k < 0.53:
            return 1.0 - 0.07 * (0.5 - 0.5 * math.cos(16 * t)) * math.sin((k - 0.12) / 0.41 * math.pi)
        if 0.62 < k < 0.8:
            return 1.0 - 0.06 * (0.5 - 0.5 * math.cos(8 * t)) * math.sin((k - 0.62) / 0.18 * math.pi)
        return 1.0
    p.lathe(prof, wood, base=(x, y, 0), seg=48, rmod=lobes)


def tafel_bolpoten(p):
    """Draw-leaf table with bulb legs (tafel met bolpoten), Holland c.
    1600-1660. Oak; the cup-and-cover bulbs carved with gadroons; leaves
    that pull out from under the top; low stretchers. The table under the
    carpet in countless Dutch interiors. By the 1660s old-fashioned but
    respectable."""
    W, D, TH = 1.4, 0.85, 0.76
    oak = "oak"
    lx, ly, S = 0.58, 0.31, 0.075
    for x in (-lx, lx):
        for y in (-ly, ly):
            p.box((x - S / 2, y - S / 2, 0.0), (x + S / 2, y + S / 2, 0.11), oak, 0.006)
            _bulb_leg(p, x, y, 0.11, 0.57, oak)
            p.box((x - S / 2, y - S / 2, 0.57), (x + S / 2, y + S / 2, 0.685), oak, 0.004)
    # Floor stretchers, all round.
    for y in (-ly, ly):
        p.box((-lx, y - 0.025, 0.02), (lx, y + 0.025, 0.085), oak, 0.004)
    for x in (-lx, lx):
        p.box((x - 0.025, -ly, 0.02), (x + 0.025, ly, 0.085), oak, 0.004)
    # Frieze (apron) with a bead at its lower edge.
    for y in (-ly, ly):
        p.box((-lx, y - 0.016, 0.585), (lx, y + 0.016, 0.685), oak, 0.003)
        p.box((-lx, y + (0.016 if y > 0 else -0.022), 0.585), (lx, y + (0.022 if y > 0 else -0.016), 0.6), oak, 0.003)
    for x in (-lx, lx):
        p.box((x - 0.016, -ly, 0.585), (x + 0.016, ly, 0.685), oak, 0.003)
    # The two draw leaves, stowed under the top.
    for sgn in (-1, 1):
        p.box((0.01 * sgn if sgn > 0 else -0.69, -0.4, 0.69), (0.69 if sgn > 0 else -0.01, 0.4, 0.712), oak, 0.004)
    # Top, with a moulded edge.
    p.box((-W / 2, -D / 2, 0.715), (W / 2, D / 2, TH), oak, 0.008)


def tafeltje(p):
    """Small side table (tafeltje), oak or walnut, c. 1650-1680: turned
    baluster legs, a drawer in the frieze, low stretchers. For a candle,
    a jug, sewing, a game of cards."""
    W, D, H = 0.7, 0.5, 0.72
    wood = "walnut"
    lx, ly, S = 0.29, 0.19, 0.045
    for x in (-lx, lx):
        for y in (-ly, ly):
            p.box((x - S / 2, y - S / 2, 0.0), (x + S / 2, y + S / 2, 0.09), wood, 0.004)
            p.lathe([(0.0, 0.09), (0.02, 0.09), (0.024, 0.1), (0.018, 0.12), (0.022, 0.2), (0.034, 0.3),
                     (0.034, 0.34), (0.024, 0.4), (0.016, 0.46), (0.024, 0.49), (0.024, 0.52), (0.0, 0.52)],
                    wood, base=(x, y, 0), seg=24)
            p.box((x - S / 2, y - S / 2, 0.52), (x + S / 2, y + S / 2, 0.68), wood, 0.004)
    for y in (-ly, ly):
        p.box((-lx, y - 0.014, 0.04), (lx, y + 0.014, 0.07), wood, 0.003)
    p.box((-0.012, -ly, 0.04), (0.012, ly, 0.07), wood, 0.003)
    for y in (-ly, ly):
        p.box((-lx, y - 0.012, 0.56), (lx, y + 0.012, 0.68), wood, 0.003)
    for x in (-lx, lx):
        p.box((x - 0.012, -ly, 0.56), (x + 0.012, ly, 0.68), wood, 0.003)
    # Drawer front and a turned knob.
    p.box((-0.18, ly + 0.012, 0.575), (0.18, ly + 0.02, 0.665), wood, 0.003)
    p.lathe([(0.0, 0.0), (0.008, 0.0), (0.012, 0.012), (0.008, 0.02), (0.0, 0.022)], "brass",
            base=(0, ly + 0.02, 0.62), axis="Y", seg=12)
    p.box((-W / 2, -D / 2, 0.68), (W / 2, D / 2, H), wood, 0.007)


def turks_tapijt(p):
    """A Turkish carpet laid over a table (Lotto pattern, Ushak). Dutch
    households kept their costly carpets on tables, not floors; painters
    show them hanging in heavy folds to the floor or caught up at the
    corners. Modelled draped over the 1.4 x 0.85 m draw-leaf table; the
    origin is on the table top."""
    TX, TY = 0.7, 0.425      # half table top
    r = 0.025                # roll over the table edge
    drop = 0.42
    ex = TX + math.pi * 0.5 * r + drop
    ey = TY + math.pi * 0.5 * r + drop

    def f(u, v):
        sx = -ex + 2 * ex * u
        sy = -ey + 2 * ey * v
        x, dx = _axis_profile(sx, TX, r)
        y, dy = _axis_profile(sy, TY, r)
        d = max(dx, dy) + 0.25 * min(dx, dy)
        # Heavy folds where the cloth hangs; the corners fall in a cone.
        hang = _smooth((d - r) / 0.12)
        fold = 0.022 * hang * (math.sin(sy * 19.0) if dx > dy else math.sin(sx * 17.0))
        if dx > dy:
            x += math.copysign(fold + 0.01 * hang, x)
        else:
            y += math.copysign(fold + 0.01 * hang, y)
        corner = min(dx, dy)
        if corner > 0.0:
            x += math.copysign(0.05 * _smooth(corner / 0.3), x)
            y += math.copysign(0.05 * _smooth(corner / 0.3), y)
        return (x, y, 0.004 - d)

    p.grid(f, 72, 56, "carpet", thickness=0.006, uv_norm=True)


# ---------------------------------------------------------------------------
# Pictures, maps, mirrors


def _frame(p, W, H, fw, depth, canvas_mat, ripple=0.0, mat="ebony"):
    """A picture in a Dutch black frame: ebonised pearwood, a stepped
    profile with an ogee, optionally ripple-moulded (golflijst). Origin at
    the bottom centre, the back against the wall at y = -depth/2."""
    yb = -depth / 2
    x0, x1 = -W / 2 + fw, W / 2 - fw
    z0, z1 = fw, H - fw
    # Canvas, a little behind the frame's sight edge.
    p.grid(lambda u, v: (x0 - 0.004 + (x1 - x0 + 0.008) * u, yb + 0.012, z0 - 0.004 + (z1 - z0 + 0.008) * v),
           6, 6, canvas_mat, uv_norm=True, thickness=0.004)
    prof = [(0.004, 0.012), (0.0, 0.022), (-0.006, 0.026), (-fw * 0.25, 0.028), (-fw * 0.4, depth * 0.85),
            (-fw * 0.6, depth), (-fw * 0.8, depth * 0.85), (-fw * 0.92, depth * 0.5), (-fw, depth * 0.45),
            (-fw, 0.0), (0.004, 0.0)]

    def rip(s, k):
        return ripple * math.sin(s * math.tau / 0.012) if (ripple and k in (3, 4, 5)) else 0.0
    p.sweep(_rect(x0, z0, x1, z1), prof, mat, closed=True, xform=_front_plane(yb), hmod=rip if ripple else None,
            step=0.002 if ripple else 0.0, smooth=True, angle=50.0)


def schilderij_landschap(p):
    """A landscape on panel in a black frame (cf. Jan van Goyen, Salomon
    van Ruysdael, 1640s-60s: the cheapest and commonest kind of painting
    in Dutch houses)."""
    _frame(p, 0.8, 0.6, 0.075, 0.06, "canvas")


def schilderij_zeegezicht(p):
    """A seascape (zeegezicht), the classic chimney-piece subject in a
    trading city, in a ripple-moulded black frame."""
    _frame(p, 1.0, 0.7, 0.085, 0.06, "canvas_sea", ripple=0.0012)


def schilderij_portret(p):
    """A family portrait, ebonised frame with ripple moulding."""
    _frame(p, 0.65, 0.8, 0.08, 0.06, "canvas_portrait", ripple=0.0012)


def spiegel(p):
    """A mirror in a broad ebony frame with ripple mouldings, c. 1650-70.
    Venetian or Dutch plate glass was dear; a mirror this size was a
    luxury, hung near a window to throw the light."""
    _frame(p, 0.55, 0.7, 0.12, 0.06, "mirror", ripple=0.0015)


def wandkaart(p):
    """A wall map on rods (cf. the Blaeu/Visscher wall maps in Vermeer's
    Officer and Laughing Girl and The Art of Painting): engraved,
    hand-coloured sheets pasted on linen, with black-painted rods and
    turned knobs at top and bottom, hung from a cord on a nail."""
    W, H = 1.2, 0.85
    yb = -0.02
    # The paper sags a little between the rods and ripples along its width.
    def f(u, v):
        x = -W / 2 + 0.04 + (W - 0.08) * u
        z = 0.05 + (H - 0.1) * v
        y = yb + 0.012 + 0.006 * math.sin(math.pi * v) + 0.003 * math.sin(u * 9.0 + v * 2.0)
        return (x, y, z)
    p.grid(f, 40, 20, "map", thickness=0.0015, uv_norm=True)
    for z in (0.05, H - 0.05):
        p.lathe([(0.0, -W / 2), (0.016, -W / 2), (0.022, -W / 2 + 0.015), (0.012, -W / 2 + 0.03),
                 (0.014, -W / 2 + 0.04), (0.014, W / 2 - 0.04), (0.012, W / 2 - 0.03), (0.022, W / 2 - 0.015),
                 (0.016, W / 2), (0.0, W / 2)], "ebony", base=(0, yb + 0.016, z), axis="X", seg=16)
    # Cord up to a nail.
    p.tube([(-W / 2 + 0.06, yb + 0.016, H - 0.05), (0.0, yb + 0.006, H + 0.08), (W / 2 - 0.06, yb + 0.016, H - 0.05)],
           0.0025, "linen", seg=6)


# ---------------------------------------------------------------------------
# Light, warmth, porcelain


def koperen_kroon(p):
    """A Dutch brass chandelier (koperen kroon), c. 1650: a turned baluster
    stem ending in a large polished ball that throws the light back into
    the room, six S-scrolled arms with drip pans and nozzles, small
    ornamental scrolls above, hung by a ring. (Cf. the chandelier in
    Vermeer's Art of Painting; many survive in Dutch churches.) The top of
    the piece is the ceiling (z = 0.9)."""
    TOP = 0.9
    brass = "brass"
    p.lathe([(0.0, 0.0), (0.008, 0.0), (0.012, 0.015), (0.008, 0.03), (0.016, 0.045), (0.05, 0.07),
             (0.085, 0.11), (0.095, 0.15), (0.088, 0.19), (0.06, 0.225), (0.025, 0.245), (0.018, 0.26),
             (0.03, 0.27), (0.03, 0.285), (0.016, 0.3), (0.02, 0.35), (0.032, 0.39), (0.036, 0.43),
             (0.042, 0.45), (0.042, 0.47), (0.024, 0.49), (0.018, 0.55), (0.028, 0.6), (0.034, 0.62),
             (0.034, 0.635), (0.018, 0.65), (0.014, 0.75), (0.024, 0.77), (0.024, 0.785), (0.012, 0.8),
             (0.012, 0.83), (0.0, 0.83)], brass, seg=32)
    # Hanging ring.
    ring = [(0.0, 0.03 * math.sin(t / 16 * math.tau), 0.86 + 0.03 * math.cos(t / 16 * math.tau)) for t in range(17)]
    p.tube(ring, 0.005, brass, seg=8)
    p.tube([(0, 0, 0.83), (0, 0, 0.83)], 0.01, brass)
    for i in range(6):
        a = i / 6 * math.tau
        c, s = math.cos(a), math.sin(a)
        # Main arm: a cubic S from the collar out, down and up to the pan.
        P0, P1, P2, P3 = (0.04, 0.46), (0.2, 0.5), (0.18, 0.22), (0.34, 0.27)
        pts = []
        for k in range(25):
            t = k / 24
            r = (1 - t) ** 3 * P0[0] + 3 * (1 - t) ** 2 * t * P1[0] + 3 * (1 - t) * t * t * P2[0] + t ** 3 * P3[0]
            z = (1 - t) ** 3 * P0[1] + 3 * (1 - t) ** 2 * t * P1[1] + 3 * (1 - t) * t * t * P2[1] + t ** 3 * P3[1]
            pts.append((r * c, r * s, z))
        pts.append((0.355 * c, 0.355 * s, 0.3))
        p.tube(pts, [0.009 - 0.003 * k / 25 for k in range(26)], brass, seg=10)
        # Drip pan, nozzle and a candle.
        bx, by = 0.355 * c, 0.355 * s
        p.lathe([(0.0, 0.295), (0.01, 0.295), (0.05, 0.31), (0.056, 0.318), (0.05, 0.315), (0.01, 0.305),
                 (0.0, 0.305)], brass, base=(bx, by, 0), seg=24)
        p.lathe([(0.0, 0.305), (0.016, 0.305), (0.018, 0.33), (0.021, 0.345), (0.018, 0.35), (0.0, 0.35)],
                brass, base=(bx, by, 0), seg=16)
        p.lathe([(0.0, 0.345), (0.012, 0.345), (0.012, 0.47), (0.006, 0.475), (0.0, 0.475)], "wax",
                base=(bx, by, 0), seg=12)
        # Small ornamental scroll above, between the arms.
        a2 = a + math.tau / 12
        c2, s2 = math.cos(a2), math.sin(a2)
        sc = []
        for k in range(16):
            t = k / 15
            r = 0.035 + 0.11 * t
            z = 0.62 - 0.05 * math.sin(t * math.pi) + 0.06 * t * t
            sc.append((r * c2, r * s2, z))
        for k in range(8):
            t = k / 7 * math.pi * 1.4
            r = 0.145 - 0.02 * math.sin(t)
            sc.append((r * c2, r * s2, 0.68 - 0.02 * (1 - math.cos(t))))
        p.tube(sc, 0.0045, brass, seg=8)
    p.lathe([(0.0, TOP - 0.004), (0.02, TOP - 0.004), (0.02, TOP), (0.0, TOP)], brass)


def kandelaar(p):
    """A brass candlestick with a drip pan halfway up the stem ('kraag'),
    Dutch, c. 1640-60, with a tallow candle."""
    p.lathe([(0.0, 0.0), (0.06, 0.0), (0.062, 0.008), (0.05, 0.014), (0.03, 0.03), (0.016, 0.05),
             (0.012, 0.075), (0.014, 0.09), (0.05, 0.094), (0.056, 0.1), (0.05, 0.104), (0.013, 0.106),
             (0.011, 0.14), (0.014, 0.15), (0.011, 0.16), (0.012, 0.18), (0.016, 0.19), (0.016, 0.2),
             (0.012, 0.2), (0.0, 0.2)], "brass", seg=28)
    p.lathe([(0.0, 0.19), (0.0105, 0.19), (0.0105, 0.29), (0.004, 0.296), (0.0, 0.297)], "wax", seg=14)
    p.tube([(0, 0, 0.296), (0.0, 0.001, 0.305)], 0.0012, "ebony", seg=5)


def stoof(p):
    """Foot warmer (stoof): an open-sided wooden box with a pierced top and
    an earthenware fire pot of glowing peat inside, set under the skirts.
    Every Dutch woman had one; de Hooch and Vermeer paint them often."""
    S, H = 0.26, 0.2
    oak = "oak"
    h = S / 2
    for x in (-h, h - 0.016):
        p.box((x, -h, 0.0), (x + 0.016, h, H - 0.012), oak, 0.003)
    p.box((-h, -h, 0.0), (h, -h + 0.016, H - 0.012), oak, 0.003)
    # The front is open above a low rail, to slide the pot in.
    p.box((-h, h - 0.016, 0.0), (h, h, 0.04), oak, 0.003)
    p.box((-h + 0.004, -h + 0.004, 0.0), (h - 0.004, h - 0.004, 0.012), oak, 0.002)
    # Pierced lid: the holes are drawn by the shader over 0..1 UVs.
    p.quad((-h, -h, H - 0.012), (h, -h, H - 0.012), (h, h, H - 0.012), (-h, h, H - 0.012), "stoof", thickness=0.012)
    p.lathe([(0.0, 0.012), (0.06, 0.012), (0.075, 0.03), (0.08, 0.07), (0.074, 0.09), (0.068, 0.09),
             (0.07, 0.07), (0.0, 0.07)], "earthen", seg=24)
    p.lathe([(0.0, 0.07), (0.066, 0.07), (0.05, 0.085), (0.0, 0.09)], "ember", seg=16)


def _jar(p, x, h, r):
    """A covered baluster jar (dekselvaas), Chinese blue-and-white or Delft."""
    s = h / 0.38
    p.lathe([(0.0, 0.0), (r * 0.6, 0.0), (r * 0.62, 0.01 * s), (r * 0.58, 0.02 * s), (r * 0.8, 0.07 * s),
             (r, 0.16 * s), (r * 0.94, 0.22 * s), (r * 0.7, 0.27 * s), (r * 0.5, 0.29 * s), (r * 0.5, 0.31 * s),
             (r * 0.56, 0.315 * s), (r * 0.58, 0.33 * s), (r * 0.42, 0.36 * s), (r * 0.15, 0.37 * s),
             (r * 0.12, 0.375 * s), (r * 0.16, 0.385 * s), (r * 0.08, 0.395 * s), (0.0, 0.4 * s)],
            "kraak", base=(x, 0, 0), seg=32)


def _beaker(p, x, h, r):
    """A beaker vase (bekervaas): trumpet mouth, bulging middle."""
    s = h / 0.3
    p.lathe([(0.0, 0.0), (r * 0.62, 0.0), (r * 0.66, 0.012 * s), (r * 0.56, 0.05 * s), (r * 0.66, 0.1 * s),
             (r * 0.72, 0.13 * s), (r * 0.5, 0.17 * s), (r * 0.58, 0.24 * s), (r, 0.3 * s),
             (r * 0.94, 0.3 * s), (r * 0.52, 0.24 * s), (r * 0.42, 0.18 * s), (0.0, 0.18 * s)],
            "kraak", base=(x, 0, 0), seg=32)


def kastgarnituur(p):
    """A cupboard garniture (kastgarnituur): three covered jars and two
    beakers set along the cornice of a cupboard, Chinese export porcelain
    (kraak, then Transitional ware) or, from the 1660s, Delftware made to
    imitate it."""
    _jar(p, 0.0, 0.38, 0.11)
    for sgn in (-1, 1):
        _beaker(p, sgn * 0.33, 0.3, 0.075)
        _jar(p, sgn * 0.62, 0.32, 0.09)



# ---------------------------------------------------------------------------
# More seating


def biezen_stoel(p):
    """Rush-seated chair (biezen stoel): turned posts in ash or alder, a
    ladder back of three slats, a woven rush seat. Cheap and everywhere,
    but a kitchen or back-room chair: not for callers in a good voorhuis."""
    W, D, SH = 0.44, 0.4, 0.44
    wood, rush = "wood", "broom"
    hx, hy = W / 2 - 0.02, D / 2 - 0.02
    for x in (-hx, hx):
        p.lathe([(0.0, 0.0), (0.019, 0.0), (0.019, 0.9), (0.016, 0.91), (0.021, 0.93), (0.012, 0.95), (0.0, 0.955)],
                wood, base=(x, -hy, 0), seg=16)
        p.lathe([(0.0, 0.0), (0.019, 0.0), (0.019, SH + 0.02), (0.022, SH + 0.035), (0.012, SH + 0.055), (0.0, SH + 0.06)],
                wood, base=(x, hy, 0), seg=16)
    # Turned rungs: two at the front, one at each side and back.
    for z in (0.12, 0.25):
        p.lathe([(0.0, -hx), (0.009, -hx), (0.012, 0.0), (0.009, hx), (0.0, hx)], wood, base=(0, hy, z), axis="X", seg=10)
    for x in (-hx, hx):
        p.lathe([(0.0, -hy), (0.009, -hy), (0.011, 0.0), (0.009, hy), (0.0, hy)], wood, base=(x, 0, 0.18), axis="Y", seg=10)
    p.lathe([(0.0, -hx), (0.009, -hx), (0.011, 0.0), (0.009, hx), (0.0, hx)], wood, base=(0, -hy, 0.18), axis="X", seg=10)
    # Ladder back: three slats, gently curved.
    for z in (0.6, 0.71, 0.82):
        p.grid(lambda u, v, z=z: (-hx + 2 * hx * u, -hy - 0.012 * math.sin(math.pi * u), z + 0.06 * v), 12, 2, wood, thickness=0.012)
    # Rush seat: woven over rails from the four corners towards the middle.
    for x0, y0, x1, y1 in ((-hx, -hy, hx, -hy), (hx, -hy, hx, hy), (hx, hy, -hx, hy), (-hx, hy, -hx, -hy)):
        p.tube([(x0, y0, SH - 0.01), (x1, y1, SH - 0.01)], 0.016, rush, seg=8)

    def seat(u, v):
        # Rush is wound round the rails from the four corners inwards, so
        # the seat is four triangles meeting on the diagonals, each ridged
        # parallel to its own rail.
        x = -hx + 2 * hx * u
        y = -hy + 2 * hy * v
        e = min(x + hx, hx - x, y + hy, hy - y)
        ridge = 0.0035 * abs(math.sin(e * math.pi / 0.011))
        seam = abs(abs(x / hx) - abs(y / hy))
        ridge *= _smooth(seam / 0.06)
        d = 0.012 * (1 - (2 * u - 1) ** 2) * (1 - (2 * v - 1) ** 2)
        return (x, y, SH - 0.002 + d + ridge)
    p.grid(seat, 72, 72, rush, thickness=0.01)


def bank(p):
    """A joined bench (bank), oak: a plank seat on turned legs with
    stretchers, set against a wall with loose cushions on it."""
    W, H, D = 1.6, 0.45, 0.4
    oak = "oak"
    lx, ly = W / 2 - 0.1, D / 2 - 0.06
    for x in (-lx, lx):
        for y in (-ly, ly):
            p.lathe([(0.0, 0.0), (0.024, 0.0), (0.024, 0.06), (0.018, 0.08), (0.028, 0.16), (0.03, 0.22),
                     (0.02, 0.28), (0.016, 0.3), (0.024, 0.32), (0.024, 0.41), (0.0, 0.41)], oak, base=(x, y, 0), seg=20)
    for y in (-ly, ly):
        p.box((-lx, y - 0.015, 0.33), (lx, y + 0.015, 0.41), oak, 0.003)
        p.box((-lx, y - 0.015, 0.05), (lx, y + 0.015, 0.09), oak, 0.003)
    for x in (-lx, lx):
        p.box((x - 0.015, -ly, 0.05), (x + 0.015, ly, 0.09), oak, 0.003)
    p.box((-W / 2, -D / 2, 0.41), (W / 2, D / 2, H), oak, 0.008)


def kussen(p):
    """A loose seat cushion (kussen), velvet or tapestry stuffed with wool,
    with a cord welt and tassels at the corners. Cushions were counted in
    inventories and made a hard chair or bench fit for callers."""
    hx, hy, h = 0.2, 0.19, 0.09

    def top(u, v):
        x = -hx + 2 * hx * u
        y = -hy + 2 * hy * v
        q = (1 - abs(2 * u - 1) ** 3) * (1 - abs(2 * v - 1) ** 3)
        return (x * (1 - 0.04 * q), y * (1 - 0.04 * q), h * 0.5 + h * 0.5 * q ** 0.6)

    def bottom(u, v):
        x, y, z = top(1 - u, v)
        return (x, y, h - z)
    p.grid(top, 20, 20, "velvet", thickness=0.004)
    p.grid(bottom, 20, 20, "velvet", thickness=0.004)
    ring = [(-hx, -hy), (hx, -hy), (hx, hy), (-hx, hy), (-hx, -hy)]
    pts = []
    for (ax, ay), (bx, by) in zip(ring, ring[1:]):
        pts += [(ax + (bx - ax) * t / 10, ay + (by - ay) * t / 10, h * 0.5) for t in range(10)]
    pts.append(pts[0])
    p.tube(pts, 0.006, "gilt", seg=6, cap=False)
    for x, y in ring[:4]:
        p.lathe([(0.0, 0.0), (0.006, 0.0), (0.014, -0.02), (0.016, -0.04), (0.012, -0.05), (0.0, -0.052)],
                "gilt", base=(x * 1.02, y * 1.02, h * 0.5), seg=10)


# ---------------------------------------------------------------------------
# Learning and music


def virginaal(p):
    """A virginal (virginaal) on its stand, Antwerp (Ruckers workshop) type,
    c. 1640: a rectangular case with the keyboard set to the left (a
    'spinett' virginal), the outside painted, the inside of the lid lined
    with printed papers and a Latin motto, the soundboard painted with
    flowers. Vermeer's Music Lesson shows one with the lid open."""
    W, D = 1.7, 0.5
    paint, wood = "green_paint", "walnut"
    z0, z1 = 0.6, 0.86      # case bottom and top
    hx, hy = W / 2, D / 2
    # Stand: four turned legs and rails.
    for x in (-hx + 0.08, hx - 0.08):
        for y in (-hy + 0.06, hy - 0.06):
            p.lathe([(0.0, 0.0), (0.025, 0.0), (0.025, 0.05), (0.016, 0.07), (0.028, 0.2), (0.03, 0.3),
                     (0.018, 0.42), (0.024, 0.46), (0.024, 0.52), (0.0, 0.52)], wood, base=(x, y, 0), seg=20)
    p.box((-hx + 0.06, -hy + 0.04, 0.52), (hx - 0.06, hy - 0.04, 0.6), wood, 0.004)
    for y in (-hy + 0.06, hy - 0.06):
        p.box((-hx + 0.08, y - 0.012, 0.08), (hx - 0.08, y + 0.012, 0.11), wood, 0.003)
    # Case: bottom, walls.
    t = 0.014
    p.box((-hx, -hy, z0), (hx, hy, z0 + 0.02), paint, 0.003)
    p.box((-hx, -hy, z0), (hx, -hy + t, z1), paint, 0.003)
    p.box((-hx, -hy, z0), (-hx + t, hy, z1), paint, 0.003)
    p.box((hx - t, -hy, z0), (hx, hy, z1), paint, 0.003)
    # Front wall, with the keyboard well cut into it on the left.
    # Seen from the player, +X is to the left: the keys sit left of centre.
    kx0, kx1 = -0.15, 0.55
    p.box((-hx, hy - t, z0), (kx0, hy, z1), paint, 0.003)
    p.box((kx1, hy - t, z0), (hx, hy, z1), paint, 0.003)
    p.box((kx0, hy - t, z0), (kx1, hy, z0 + 0.1), paint, 0.003)
    # Keyboard: naturals and sharps drawn by the key shader.
    kz = z0 + 0.1
    p.box((kx0, hy - 0.16, z0 + 0.02), (kx1, hy - t, kz - 0.004), "walnut", 0.002)
    p.quad((kx0, hy - 0.16, kz), (kx1, hy - 0.16, kz), (kx1, hy - t + 0.004, kz), (kx0, hy - t + 0.004, kz), "keys",
           uvs=((0, 1), (1, 1), (1, 0), (0, 0)), thickness=0.008)
    # Soundboard, painted, with a dark rose; and the papered inner walls.
    p.quad((-hx + t, -hy + t, z1 - 0.06), (kx0, -hy + t, z1 - 0.06), (kx0, hy - t, z1 - 0.06), (-hx + t, hy - t, z1 - 0.06), "cream", thickness=0.004)
    p.lathe([(0.0, 0.0), (0.04, 0.0), (0.04, 0.003), (0.0, 0.003)], "gilt", base=(-0.45, 0.02, z1 - 0.06), seg=24)
    p.quad((kx0, -hy + t, z1 - 0.06), (hx - t, -hy + t, z1 - 0.06), (hx - t, hy - 0.16, z1 - 0.06), (kx0, hy - 0.16, z1 - 0.06), "cream", thickness=0.004)
    for y in (-hy + t + 0.001, hy - t - 0.001):
        p.quad((-hx + t, y, z1 - 0.06), (hx - t, y, z1 - 0.06), (hx - t, y, z1), (-hx + t, y, z1), "paper", thickness=0.002)
    # Strings, as a few gleams across the soundboard.
    for i in range(10):
        y = -hy + 0.05 + i * 0.03
        p.tube([(-hx + 0.05, y, z1 - 0.045), (kx0 + 0.2, y, z1 - 0.045)], 0.0008, "brass", seg=4)
    # Lid, hinged at the back, standing open; papered inside.
    ang = math.radians(78)
    c, s_ = math.cos(ang), math.sin(ang)

    def lid(dy):
        y = -hy - dy * c
        z = z1 + dy * s_
        return y, z
    ya, za = lid(0.0)
    yb2, zb = lid(D)
    p.quad((-hx, ya + 0.006, za), (hx, ya + 0.006, za), (hx, yb2 + 0.006, zb), (-hx, yb2 + 0.006, zb), "paper", thickness=0.004)
    p.quad((-hx, ya - 0.012, za), (hx, ya - 0.012, za), (hx, yb2 - 0.012, zb), (-hx, yb2 - 0.012, zb), paint, thickness=0.012)


def luit(p):
    """A lute (luit) lying on its back on a table: a pear-shaped body of
    staved ribs, a spruce soundboard with a carved rose, a fretted neck
    and the pegbox bent back. A fashionable instrument in the 1660s (cf.
    Vermeer, Woman with a Lute, c. 1662-63)."""
    L, Wd = 0.48, 0.32
    top = 0.15
    yc = -0.149   # body centre, so the whole lute is centred on its origin

    def r_at(v):
        t = (v - 0.0) / L
        return Wd * 0.5 * math.sin(math.pi * min(max(t, 0.0), 1.0) ** 0.75)

    def bowl(u, v):
        y = yc - L * 0.55 + L * v
        r = r_at(L * v)
        th = math.pi * u
        return (r * math.cos(th), y, top - r * math.sin(th) * 0.9)
    p.grid(bowl, 22, 20, "walnut", thickness=0.003)

    def board(u, v):
        y = yc - L * 0.55 + L * v
        r = r_at(L * v)
        return (-r + 2 * r * u, y, top)
    p.grid(board, 10, 20, "wood", thickness=0.003)
    p.lathe([(0.0, 0.0), (0.045, 0.0), (0.045, 0.002), (0.0, 0.002)], "ebony", base=(0, yc + 0.02, top), seg=24)
    p.box((-0.07, yc - 0.17, top), (0.07, yc - 0.155, top + 0.012), "ebony", 0.003)
    # Neck and pegbox.
    yn0, yn1 = yc - L * 0.55 + L, yc - L * 0.55 + L + 0.26
    p.mesh([(-0.03, yn0, top - 0.03), (0.03, yn0, top - 0.03), (0.024, yn1, top - 0.025), (-0.024, yn1, top - 0.025),
            (-0.03, yn0, top + 0.012), (0.03, yn0, top + 0.012), (0.024, yn1, top + 0.012), (-0.024, yn1, top + 0.012)],
           [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], "ebony", smooth=False)
    # The pegbox bends back; lying on its back, the lute rests on the bowl
    # and the pegbox's tip, so the tip stays just above the table.
    a, pl = math.radians(55), 0.15
    pb = [(0.0, yn1, top), (0.0, yn1 + pl * math.cos(a), top - pl * math.sin(a))]
    p.tube(pb, 0.022, "walnut", seg=8)
    for k in range(5):
        t = 0.2 + k * 0.16
        py = yn1 + pl * math.cos(a) * t
        pz = top - pl * math.sin(a) * t
        p.tube([(-0.05, py, pz), (0.05, py, pz)], 0.004, "ebony", seg=6)
    for i in range(6):
        x = -0.02 + i * 0.008
        p.tube([(x * 1.6, yc - 0.162, top + 0.013), (x, yn1, top + 0.014)], 0.0006, "linen", seg=4)


# ---------------------------------------------------------------------------
# Small things


def vogelkooi(p):
    """A birdcage (vogelkooi) with a canary, hung by a window: a turned
    wooden base and top ring, brass wires and a domed top. Cages hang in
    de Hooch's courtyards and doorways and in many Leiden genre paintings.
    Hung on a wall; origin at the bottom, centred 0.15 m from the wall."""
    r, h = 0.12, 0.28
    p.lathe([(0.0, 0.0), (r + 0.015, 0.0), (r + 0.02, 0.015), (r + 0.012, 0.03), (r, 0.035), (0.0, 0.035)],
            "walnut", seg=32)
    p.lathe([(r - 0.004, h - 0.006), (r + 0.008, h - 0.006), (r + 0.008, h + 0.006), (r - 0.004, h + 0.006)],
            "walnut", seg=32)
    n = 22
    for i in range(n):
        a = i / n * math.tau
        c, s = math.cos(a), math.sin(a)
        pts = [(r * c, r * s, 0.03), (r * c, r * s, h)]
        for k in range(1, 9):
            t = k / 8 * math.pi * 0.5
            pts.append((r * math.cos(t) * c, r * math.cos(t) * s, h + 0.11 * math.sin(t)))
        p.tube(pts, 0.0014, "brass", seg=4, cap=False)
    p.tube([(0, 0, h + 0.11), (0, 0, h + 0.13)], 0.004, "brass", seg=6)
    ring = [(0.0, 0.015 * math.sin(t / 12 * math.tau), h + 0.145 + 0.015 * math.cos(t / 12 * math.tau)) for t in range(13)]
    p.tube(ring, 0.003, "brass", seg=6)
    # Wall bracket the cage hangs from.
    p.tube([(0, -0.15, h + 0.24), (0, -0.02, h + 0.24), (0, 0, h + 0.2), (0, 0, h + 0.16)], 0.005, "iron", seg=6)
    p.box((-0.03, -0.155, h + 0.18), (0.03, -0.145, h + 0.3), "iron", 0.002)
    # Perch and the canary.
    p.tube([(-r, 0, 0.11), (r, 0, 0.11)], 0.004, "wood", seg=6)
    p.lathe([(0.0, -0.035), (0.012, -0.025), (0.016, -0.005), (0.014, 0.012), (0.008, 0.024), (0.0, 0.028)],
            "lemon", base=(0.01, 0.0, 0.135), axis="X", seg=12)
    p.lathe([(0.0, -0.011), (0.011, -0.004), (0.01, 0.006), (0.0, 0.011)], "lemon", base=(0.037, 0.0, 0.142), axis="X", seg=10)
    p.mesh([(0.05, -0.002, 0.143), (0.05, 0.002, 0.143), (0.058, 0.0, 0.141)], [(0, 1, 2)], "brass", smooth=False)
    p.quad((-0.024, -0.008, 0.135), (-0.024, 0.008, 0.135), (-0.06, 0.012, 0.12), (-0.06, -0.012, 0.12),
           "lemon", thickness=0.003)


def tinnen_kan(p):
    """A pewter flagon (tinnen kan) with a hinged lid, thumbpiece and
    handle: the everyday jug of Dutch still lifes (Claesz, Heda)."""
    # Baluster body: swelling low, narrowing to the neck, a flared lip.
    p.lathe([(0.0, 0.0), (0.058, 0.0), (0.061, 0.007), (0.053, 0.015), (0.06, 0.045), (0.066, 0.085),
             (0.062, 0.12), (0.05, 0.16), (0.04, 0.185), (0.042, 0.2), (0.047, 0.208), (0.046, 0.212),
             (0.0, 0.212)], "pewter", seg=32)
    p.lathe([(0.0, 0.212), (0.05, 0.212), (0.05, 0.218), (0.038, 0.228), (0.02, 0.238), (0.012, 0.246),
             (0.0, 0.248)], "pewter", seg=28)
    p.tube([(-0.042, 0.0, 0.192), (-0.088, 0.0, 0.185), (-0.104, 0.0, 0.14), (-0.095, 0.0, 0.09), (-0.066, 0.0, 0.06)],
           [0.008, 0.009, 0.009, 0.008, 0.006], "pewter", seg=10)
    p.lathe([(0.0, -0.008), (0.012, -0.004), (0.014, 0.004), (0.006, 0.012), (0.0, 0.014)], "pewter",
            base=(-0.062, 0.0, 0.232), axis="Y", seg=10)


def roemer(p):
    """A roemer: green Rhenish or Dutch forest glass, a hollow stem
    studded with raspberry prunts, a spun foot and an ovoid bowl, with a
    little white wine. The wine glass of Dutch still lifes."""
    g = "glass_green"
    p.lathe([(0.0, 0.0), (0.035, 0.0), (0.036, 0.004), (0.031, 0.006), (0.032, 0.01), (0.027, 0.012),
             (0.028, 0.016), (0.022, 0.02), (0.02, 0.07), (0.022, 0.075), (0.018, 0.08), (0.0, 0.08)], g, seg=28)
    pts = []
    for row, z in enumerate((0.03, 0.05)):
        for k in range(6):
            a = (k + 0.5 * row) / 6 * math.tau
            pts.append(((0.021 * math.cos(a), 0.021 * math.sin(a), z), (math.cos(a), math.sin(a), 0)))
    p.nails(pts, mat=g, r=0.006, h=0.005)
    p.lathe([(0.0, 0.08), (0.014, 0.08), (0.03, 0.095), (0.038, 0.12), (0.036, 0.145), (0.03, 0.16),
             (0.028, 0.16), (0.034, 0.145), (0.035, 0.12), (0.028, 0.097), (0.0, 0.085)], g, seg=28)
    p.lathe([(0.0, 0.086), (0.026, 0.096), (0.033, 0.115), (0.0, 0.115)], "wax", seg=20)


def delfts_bord(p):
    """A Delftware dish (Delfts bord) on a small wooden plate stand,
    tin-glazed earthenware painted in blue after Chinese porcelain."""
    R = 0.15
    a = math.radians(72)
    ca, sa = math.cos(a), math.sin(a)
    prof = [(0.0, 0.0), (0.06, 0.0), (0.065, -0.006), (0.1, -0.012), (0.105, -0.016), (R, -0.024),
            (R, -0.028), (0.104, -0.02), (0.07, -0.012), (0.066, -0.009), (0.0, -0.004)]
    # Stand the dish up, tilted back against its stand.
    verts = []
    ob = p.lathe(prof, "kraak", seg=48)
    rot = Matrix.Rotation(-a, 4, "X")
    ob.data.transform(Matrix.Translation((0, -0.01, R + 0.012)) @ rot)
    p.box((-0.07, -0.04, 0.0), (0.07, 0.05, 0.015), "walnut", 0.003)
    p.box((-0.06, 0.03, 0.015), (0.06, 0.04, 0.03), "walnut", 0.003)
    p.tube([(0.0, -0.03, 0.015), (0.0, -0.06, 0.2)], 0.005, "walnut", seg=6)


PIECES = {
    "spaanse_stoel": spaanse_stoel,
    "leuningstoel": leuningstoel,
    "biezen_stoel": biezen_stoel,
    "bank": bank,
    "kussen": kussen,
    "virginaal": virginaal,
    "luit": luit,
    "vogelkooi": vogelkooi,
    "tinnen_kan": tinnen_kan,
    "roemer": roemer,
    "delfts_bord": delfts_bord,
    "kussenkast": kussenkast,
    "kist": kist,
    "tafel_bolpoten": tafel_bolpoten,
    "tafeltje": tafeltje,
    "turks_tapijt": turks_tapijt,
    "schilderij_landschap": schilderij_landschap,
    "schilderij_zeegezicht": schilderij_zeegezicht,
    "schilderij_portret": schilderij_portret,
    "spiegel": spiegel,
    "wandkaart": wandkaart,
    "koperen_kroon": koperen_kroon,
    "kandelaar": kandelaar,
    "stoof": stoof,
    "kastgarnituur": kastgarnituur,
}
