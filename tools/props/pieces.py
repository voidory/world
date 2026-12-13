"""Period pieces, one function each. See propkit.py for conventions.

Each function documents what it is based on. Dimensions are from surviving
examples where known (seat heights 0.44-0.48 m, table heights 0.74-0.78 m)
and otherwise estimated from paintings.
"""

import math

from propkit import line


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
    """Spanish chair (Spaanse stoel), Holland c. 1640-1680.

    The common good chair of the Dutch Republic: walnut or oak frame,
    leather seat and back fixed with brass nails, brass finials, a turned
    front stretcher. Seen in de Hooch's and Vermeer's interiors (e.g.
    Vermeer, The Music Lesson, c. 1662-65) and in the Rijksmuseum's
    collection. Leather was often tooled or gilded (goudleer).
    """
    W, D, SH, BH, S = 0.48, 0.43, 0.465, 1.10, 0.046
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


PIECES = {
    "spaanse_stoel": spaanse_stoel,
}
