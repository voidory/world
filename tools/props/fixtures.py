"""Built-in fixtures for the renovation (phase 2): fireplaces, the kitchen
hearth and the box bed. Same conventions as pieces.py: metres, Blender
Z-up, front facing +Y, origin on the floor at the centre of the footprint,
the back against the wall at y = -D/2.

Each model stops at a fixed height (TOP below). The house builder carries
the chimney breast or the panelling on up to the ceiling itself, since that
depends on the storey.

Sources are given per piece; proportions are estimated from paintings and
surviving rooms, not measured (check against a measured drawing).
"""

import math

from pieces import _cushion, _front_plane, _frame, _rect

# Height each model is built to; the house adds the rest up to the ceiling.
TOP = {"schouw_kap": 2.4, "schoorsteen_klassiek": 2.6, "keukenschouw": 2.3, "bedstede": 2.3}


def _frustum(p, x0, y0, z0, x1, y1, z1, mat, inset_x, back_y):
    """A hood: a rectangle (x0..x1, back_y..y0) at z0 rising to a smaller
    one (x0+inset..x1-inset, back_y..y1) at z1, open nowhere."""
    b = [(x0, back_y, z0), (x1, back_y, z0), (x1, y0, z0), (x0, y0, z0)]
    t = [(x0 + inset_x, back_y, z1), (x1 - inset_x, back_y, z1), (x1 - inset_x, y1, z1), (x0 + inset_x, y1, z1)]
    v = b + t
    f = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    p.mesh(v, f, mat, smooth=False)


def _column(p, x, y, z0, z1, r, mat, capital="tuscan"):
    """A column with base, shaft with a slight entasis, and capital."""
    h = z1 - z0
    prof = [(0.0, 0.0), (r * 1.45, 0.0), (r * 1.45, 0.035), (r * 1.3, 0.05), (r * 1.3, 0.07), (r * 1.1, 0.085),
            (r, 0.1)]
    n = 8
    for i in range(1, n + 1):
        t = i / n
        zz = 0.1 + (h - 0.24) * t
        prof.append((r * (1.0 - 0.14 * t * t), zz))
    top = h - 0.14
    prof += [(r * 0.95, top + 0.02), (r * 1.08, top + 0.03), (r * 0.9, top + 0.045), (r * 1.15, top + 0.08),
             (r * 1.35, top + 0.1), (r * 1.4, top + 0.1)]
    prof += [(r * 1.4, h), (0.0, h)]
    p.lathe(prof, mat, base=(x, y, z0), seg=20)
    if capital == "ionic":
        # Volutes: two scrolls either side of the capital, seen from the front.
        for s in (-1, 1):
            p.lathe([(0.0, 0.0), (r * 0.45, 0.0), (r * 0.5, 0.01), (r * 0.5, r * 0.7), (r * 0.45, r * 0.72), (0.0, r * 0.72)],
                    mat, base=(x + s * r * 1.05, y - r * 0.36, z0 + h - 0.14), axis="Y", seg=14)
        p.box((x - r * 1.5, y - r * 1.5, z0 + h - 0.03), (x + r * 1.5, y + r * 1.5, z0 + h), mat, 0.004)


def _plates(p, xs, y, z, r=0.11, mat="delft"):
    """Dishes standing on a shelf, leaning back against the wall."""
    for x in xs:
        p.lathe([(0.0, 0.0), (r * 0.5, 0.0), (r * 0.55, 0.008), (r * 0.9, 0.012), (r, 0.02), (r * 0.98, 0.024),
                 (r * 0.85, 0.016), (r * 0.5, 0.012), (0.0, 0.012)], mat, base=(x, y, z + r), axis="Y", seg=24)


def _valance(p, x0, x1, y, z_top, drop, mat, pleat=0.05, fringe=None):
    """A mantel cloth hanging from the shelf front, softly pleated."""
    w = x1 - x0

    def f(u, v):
        x = x0 + w * u
        z = z_top - drop * v
        return (x, y + 0.012 * (1.0 + math.sin(x / pleat * math.tau)) * (0.4 + 0.6 * v), z)
    p.grid(f, max(16, int(w / pleat * 4)), 4, mat, thickness=0.006)
    if fringe:
        p.box((x0, y - 0.004, z_top - drop - 0.03), (x1, y + 0.03, z_top - drop), fringe, 0.004)


def schouw_kap(p):
    """Hooded fireplace (schouw met kap), Holland c. 1600-1650.

    The fireplace of the older house: a projecting plastered hood (kap)
    carried on a moulded mantel beam (schouwbalk), the beam on two columns
    or corbels, a cloth (schoorsteenkleed) hung from the mantel shelf to
    catch the smoke, an iron fireback against the tiled back wall. Seen in
    many interiors by Pieter de Hooch and Emanuel de Witte; the Vermeer
    house type. Proportions estimated."""
    W, D = 2.25, 1.0
    yb, yf = -D / 2, D / 2
    # Hearth: stone slab, tiled back, iron fireback.
    p.box((-W / 2, yb, 0.0), (W / 2, yf, 0.04), "stone", 0.006)
    p.box((-0.88, yb, 0.04), (0.88, yb + 0.01, 1.45), "delft", 0.0)
    p.box((-0.42, yb + 0.01, 0.04), (0.42, yb + 0.035, 0.72), "fireback", 0.006)
    p.lathe([(0.0, 0.0), (0.21, 0.0), (0.21, 0.025), (0.0, 0.025)], "fireback", base=(0.0, yb + 0.01, 0.72), axis="Y", seg=20)
    # Firedogs and a few logs on the ash.
    p.box((-0.5, yb + 0.05, 0.04), (0.5, yb + 0.55, 0.045), "ash", 0.0)
    for x in (-0.28, 0.28):
        p.box((x - 0.015, yb + 0.1, 0.04), (x + 0.015, yb + 0.42, 0.07), "iron", 0.004)
        p.tube([(x, yb + 0.42, 0.04), (x, yb + 0.42, 0.3)], 0.016, "iron")
        p.lathe([(0.0, 0.0), (0.03, 0.0), (0.034, 0.02), (0.0, 0.05)], "brass", base=(x, yb + 0.42, 0.3), seg=12)
    for k, (x0, x1) in enumerate(((-0.34, 0.3), (-0.3, 0.36))):
        p.tube([(x0, yb + 0.2 + 0.07 * k, 0.1 + 0.05 * k), (x1, yb + 0.24 + 0.06 * k, 0.1 + 0.05 * k)], 0.045, "bark", seg=10)
    # Columns carrying the beam.
    for x in (-0.92, 0.92):
        p.box((x - 0.12, yf - 0.36, 0.04), (x + 0.12, yf - 0.12, 0.16), "stone", 0.006)
        _column(p, x, yf - 0.24, 0.16, 1.45, 0.075, "stone")
    # Mantel beam with a moulded front and a shelf over it.
    beam = [(-W / 2 + 0.04, yb), (-W / 2 + 0.04, yf - 0.06), (W / 2 - 0.04, yf - 0.06), (W / 2 - 0.04, yb)]
    p.box((-W / 2 + 0.04, yb, 1.45), (W / 2 - 0.04, yf - 0.06, 1.62), "oak", 0.006)
    p.sweep(beam, [(0.0, 1.45), (0.02, 1.47), (0.02, 1.5), (0.035, 1.54), (0.04, 1.6), (0.0, 1.62)], "oak")
    p.box((-W / 2, yb, 1.62), (W / 2, yf, 1.67), "oak", 0.006)
    # The cloth.
    _valance(p, -W / 2 + 0.02, W / 2 - 0.02, yf + 0.004, 1.665, 0.2, "serge_red", fringe="gilt")
    # Plates and a jug on the shelf.
    _plates(p, (-0.8, -0.45, 0.45, 0.8), yb + 0.2, 1.67, 0.12, "delft")
    p.lathe([(0.0, 0.0), (0.05, 0.0), (0.07, 0.06), (0.06, 0.14), (0.04, 0.18), (0.045, 0.21), (0.0, 0.21)],
            "pewter", base=(0.0, yb + 0.35, 1.67), seg=18)
    # Hood rising back to the wall.
    _frustum(p, -W / 2 + 0.03, yf - 0.08, 1.67, W / 2 - 0.03, yb + 0.5, 2.4, "plaster", 0.22, yb)
    p.box((-W / 2 + 0.25, yb, 2.36), (W / 2 - 0.25, yb + 0.52, 2.4), "oak", 0.004)


def schoorsteen_klassiek(p):
    """Classical chimneypiece (schoorsteenmantel), Amsterdam c. 1640-1670.

    The fireplace of the new style: marble columns on pedestals carry an
    entablature, over it an overmantel framing a painting
    (schoorsteenstuk) between pilasters. After designs by Philips
    Vingboons (chimneypiece 1639, Rijksmuseum) and the 1650s-60s rooms of
    Amsterdam canal houses. Proportions estimated."""
    W, D = 2.0, 0.75
    yb, yf = -D / 2, D / 2
    p.box((-W / 2, yb, 0.0), (W / 2, yf, 0.035), "marble_white", 0.004)
    # Fire opening: slips, fireback, a little ash.
    p.box((-0.66, yb, 0.035), (0.66, yb + 0.02, 1.25), "marble_white", 0.0)
    p.box((-0.38, yb + 0.02, 0.035), (0.38, yb + 0.045, 0.7), "fireback", 0.004)
    p.lathe([(0.0, 0.0), (0.19, 0.0), (0.19, 0.025), (0.0, 0.025)], "fireback", base=(0.0, yb + 0.02, 0.7), axis="Y", seg=20)
    p.box((-0.42, yb + 0.05, 0.035), (0.42, yb + 0.4, 0.04), "ash", 0.0)
    # Jambs and columns.
    for s in (-1, 1):
        x = s * 0.79
        p.box((x - 0.14, yb, 0.035), (x + 0.14, yf - 0.32, 1.25), "marble_white", 0.004)
        p.box((x - 0.12, yf - 0.32, 0.035), (x + 0.12, yf - 0.08, 0.34), "marble_white", 0.006)
        p.box((x - 0.13, yf - 0.33, 0.34), (x + 0.13, yf - 0.07, 0.37), "marble_white", 0.006)
        _column(p, x, yf - 0.2, 0.37, 1.27, 0.07, "marble_white", capital="ionic")
    # Entablature: architrave, frieze, cornice, returned at the sides.
    X = W / 2 - 0.02
    path = [(-X, yb), (-X, yf - 0.06), (X, yf - 0.06), (X, yb)]
    p.box((-X, yb, 1.27), (X, yf - 0.06, 1.52), "marble_white", 0.004)
    p.sweep(path, [(0.0, 1.27), (0.01, 1.27), (0.01, 1.32), (0.0, 1.33), (0.0, 1.49), (0.015, 1.5), (0.03, 1.52),
                   (0.05, 1.55), (0.065, 1.58), (0.07, 1.6), (0.0, 1.6)], "marble_white")
    # Overmantel: a panelled breast with a painting between pilasters.
    oy = yb + 0.34
    p.box((-0.86, yb, 1.6), (0.86, oy, 2.5), "walnut", 0.004)
    for s in (-1, 1):
        x = s * 0.76
        p.box((x - 0.06, oy, 1.6), (x + 0.06, oy + 0.035, 2.46), "walnut", 0.004)
        p.box((x - 0.035, oy + 0.035, 1.68), (x + 0.035, oy + 0.042, 2.38), "ebony", 0.002)
        p.box((x - 0.075, oy, 2.38), (x + 0.075, oy + 0.05, 2.46), "walnut", 0.006)
    # The painting: a landscape in a black frame, hung on the breast.
    frame_y = oy + 0.03
    import bpy  # noqa: F401  (pieces' frame works in absolute coordinates)
    before = len(p.parts)
    _frame(p, 1.2, 0.72, 0.07, 0.05, "canvas", mat="ebony")
    for ob in p.parts[before:]:
        for v in ob.data.vertices:
            v.co.y += frame_y
            v.co.z += 1.7
    # Cornice over it all.
    p.sweep([(-0.88, yb), (-0.88, oy + 0.02), (0.88, oy + 0.02), (0.88, yb)],
            [(0.0, 2.46), (0.015, 2.47), (0.03, 2.5), (0.05, 2.54), (0.06, 2.57), (0.06, 2.6), (0.0, 2.6)], "walnut")


def keukenschouw(p):
    """Kitchen hearth (keukenschouw), Holland, 17th century.

    An open fire on a low brick hearth against a back wall of white and
    Delft tiles; a wide hood on a beam, the beam's shelf lined with plates
    and a linen valance; a pot on a hook and chain (haal) over the fire.
    After the kitchen of Our Lord in the Attic, Amsterdam (Getty, on its
    peat fire and tiled walls) and kitchen scenes of the 1650s-60s.
    Proportions estimated."""
    W, D = 2.0, 1.0
    yb, yf = -D / 2, D / 2
    # Raised brick hearth and the tiled back.
    p.box((-0.92, yb, 0.0), (0.92, yf - 0.15, 0.14), "firebrick", 0.006)
    p.box((-W / 2, yb, 0.0), (W / 2, yb + 0.01, 1.6), "delft", 0.0)
    p.box((-0.4, yb + 0.01, 0.14), (0.4, yb + 0.035, 0.75), "fireback", 0.004)
    # Side piers.
    for s in (-1, 1):
        p.box((s * W / 2 - (0.08 if s > 0 else 0.0), yb, 0.0), (s * W / 2 + (0.0 if s > 0 else 0.08), yf - 0.05, 1.6), "plaster", 0.004)
    # Peat fire: a heap of dark sods and embers.
    for i, (x, y) in enumerate(((-0.12, -0.2), (0.08, -0.22), (-0.02, -0.1), (0.15, -0.08), (-0.18, -0.06))):
        p.box((x - 0.07, y - 0.04, 0.14), (x + 0.07, y + 0.04, 0.2 + 0.02 * (i % 2)), "dark" if i % 2 else "ember", 0.01)
    # Hook and chain, a pot over the fire.
    p.tube([(0.0, -0.17, 1.6), (0.0, -0.17, 0.62)], 0.008, "iron", seg=6)
    p.lathe([(0.0, 0.0), (0.09, 0.0), (0.15, 0.05), (0.17, 0.14), (0.16, 0.24), (0.14, 0.27), (0.15, 0.29), (0.0, 0.29)],
            "iron", base=(0.0, -0.17, 0.33), seg=20)
    p.tube([(-0.15, -0.17, 0.6), (0.0, -0.17, 0.66), (0.15, -0.17, 0.6)], 0.006, "iron", seg=6)
    # Beam, shelf, plates, valance.
    p.box((-W / 2, yb, 1.6), (W / 2, yf - 0.05, 1.76), "oak", 0.006)
    p.box((-W / 2, yb, 1.76), (W / 2, yf, 1.8), "oak", 0.004)
    _plates(p, (-0.78, -0.48, -0.18, 0.18, 0.48, 0.78), yb + 0.16, 1.8, 0.12, "delft")
    p.lathe([(0.0, 0.0), (0.04, 0.0), (0.06, 0.05), (0.05, 0.12), (0.03, 0.15), (0.0, 0.15)], "earthen",
            base=(0.62, yb + 0.38, 1.8), seg=14)
    p.lathe([(0.0, 0.0), (0.05, 0.0), (0.065, 0.08), (0.05, 0.16), (0.035, 0.19), (0.0, 0.19)], "pewter",
            base=(-0.62, yb + 0.38, 1.8), seg=14)
    _valance(p, -W / 2 + 0.01, W / 2 - 0.01, yf + 0.004, 1.795, 0.16, "linen", pleat=0.04)
    _frustum(p, -W / 2, yf - 0.06, 1.8, W / 2, yb + 0.48, 2.3, "plaster", 0.2, yb)


def bedstede(p):
    """Box bed (bedstede), Holland, 17th century.

    A bed built into the wall like a cupboard: a panelled oak front with
    an opening hung with curtains, a drawer below, a frieze and cornice
    above. In the 1600 house it stood in the inner hearth room; by the
    1660s the better houses moved beds upstairs. Cf. the box beds in
    interiors by Pieter de Hooch and preserved in Dutch regional
    museums. Proportions estimated."""
    W, D = 1.75, 1.25
    yb, yf = -D / 2, D / 2
    X = W / 2
    # Carcass: back, sides, bottom, top.
    p.box((-X, yb, 0.0), (X, yb + 0.03, 2.3), "oak", 0.004)
    for s in (-1, 1):
        p.box((s * X - (0.04 if s > 0 else 0.0), yb, 0.0), (s * X + (0.0 if s > 0 else 0.04), yf, 2.3), "oak", 0.004)
    p.box((-X, yb, 0.0), (X, yf, 0.06), "oak", 0.004)
    # Front: plinth with a drawer, posts, frieze and cornice.
    fy = yf - 0.04
    p.box((-X, fy, 0.06), (X, yf, 0.55), "oak", 0.004)
    p.box((-0.6, yf, 0.12), (0.6, yf + 0.018, 0.48), "oak", 0.004)
    p.sweep(_rect(-0.56, 0.16, 0.56, 0.44), [(0.0, 0.0), (0.0, 0.012), (0.01, 0.018), (0.018, 0.012), (0.02, 0.0)],
            "ebony", closed=True, xform=_front_plane(yf + 0.018))
    for x in (-0.25, 0.25):
        p.lathe([(0.0, 0.0), (0.012, 0.0), (0.02, 0.012), (0.012, 0.025), (0.0, 0.025)], "brass",
                base=(x, yf + 0.036, 0.3), axis="Y", seg=12)
    for s in (-1, 1):
        p.box((s * X - (0.13 if s > 0 else 0.0), fy, 0.55), (s * X + (0.0 if s > 0 else 0.13), yf, 1.95), "oak", 0.004)
        xa = s * X - (0.105 if s > 0 else -0.025)
        p.box((xa, yf, 0.65), (xa + 0.08, yf + 0.015, 1.85), "walnut", 0.006)
    p.box((-X, fy, 1.95), (X, yf, 2.18), "oak", 0.004)
    _cushion(p, -X + 0.06, X - 0.06, 1.98, 2.15, yf, 0.03, "walnut", edge=0.45)
    p.sweep([(-X, yb), (-X, yf), (X, yf), (X, yb)],
            [(0.0, 2.18), (0.015, 2.19), (0.03, 2.22), (0.045, 2.26), (0.05, 2.3), (0.0, 2.3)], "oak")
    # Inside: straw mattress, sheet, bolster and pillow, a red coverlet.
    p.box((-X + 0.04, yb + 0.03, 0.55), (X - 0.04, fy, 0.72), "linen", 0.04)
    p.box((-X + 0.06, yb + 0.06, 0.72), (X - 0.06, fy - 0.1, 0.78), "wool_red", 0.025)
    p.lathe([(0.0, 0.0), (0.1, 0.0), (0.12, 0.05), (0.12, 0.95), (0.1, 1.0), (0.0, 1.0)], "linen",
            base=(-X + 0.18, yb + 0.07, 0.83), axis="Y", seg=16)
    # Curtains, gathered to the sides of the opening.
    for s in (-1, 1):
        x_out = s * (X - 0.13)
        x_in = s * (X - 0.42)

        def f(u, v, x_out=x_out, x_in=x_in):
            x = x_out + (x_in - x_out) * u * (0.55 + 0.45 * v * v)
            return (x, fy - 0.02 - 0.03 * math.sin(u * math.pi * 6) ** 2, 1.93 - 1.3 * v)
        p.grid(f, 24, 6, "serge_green", thickness=0.005)
    p.tube([(-X + 0.13, fy - 0.03, 1.93), (X - 0.13, fy - 0.03, 1.93)], 0.008, "iron", seg=6)


# -- gable ornaments -----------------------------------------------------------
# Built for a 6 m house (neck half-width 1.15 m, claw span 2.15 m, claw
# height 1.23 m); the house builder scales them to the gable it dresses.
# Back on the facade at y = 0, front towards the street (+Y).

CLAW_SPAN, CLAW_H, NECK_HW = 2.15, 1.23, 1.15


def _spiral(cx, cz, r0, r1, turns, start, y, n=48):
    pts = []
    for i in range(n + 1):
        t = i / n
        a = start + turns * math.tau * t
        r = r0 + (r1 - r0) * t
        pts.append((cx + r * math.cos(a), y, cz + r * math.sin(a)))
    return pts


def klauwstuk(p):
    """Claw piece (klauwstuk), the right-hand one, as seen from the street.

    Sandstone scrollwork filling the shoulder of a neck gable between the
    party wall and the neck: a moulded band along the curve, a big volute
    at the foot, a small one under the neck. After the neck gables of
    Philips Vingboons (Herengracht 168, 1638, the oldest surviving) and
    the many that followed in the 1650s-60s (Grachtenmuseum Amsterdam).
    Simplified: the carved leafwork of real pieces is left out."""
    S, H = CLAW_SPAN, CLAW_H
    n = 24
    path = []
    for i in range(n + 1):
        t = i / n
        path.append((S * (1.0 - t) ** 1.8, H * t))
    p.sweep(path, [(-0.03, 0.0), (-0.03, 0.05), (-0.01, 0.085), (0.04, 0.1), (0.11, 0.09), (0.15, 0.05), (0.15, 0.0)],
            "stone", xform=_front_plane(0.0), smooth=True, angle=50.0)
    # Volute at the foot, curling inwards and up.
    p.tube(_spiral(S - 0.26, 0.24, 0.2, 0.05, 1.3, -math.pi * 0.5, 0.07), [0.05 - 0.025 * i / 48 for i in range(49)],
           "stone", seg=10)
    p.lathe([(0.0, 0.0), (0.06, 0.0), (0.06, 0.06), (0.0, 0.08)], "stone", base=(S - 0.26, 0.0, 0.24), axis="Y", seg=14)
    p.box((S - 0.5, 0.0, 0.0), (S, 0.12, 0.06), "stone", 0.01)
    # Small scroll under the neck.
    p.tube(_spiral(0.14, H - 0.16, 0.1, 0.03, 1.1, 0.0, 0.06), 0.03, "stone", seg=8)
    # A hanging garland of fruit between the two, the usual filling.
    pts = [(S - 0.55, 0.11, 0.42), (S * 0.55, 0.11, 0.3), (0.35, 0.11, 0.7)]
    for i in range(7):
        t = i / 6
        x = pts[0][0] + (pts[2][0] - pts[0][0]) * t
        z = 0.42 - 0.22 * math.sin(t * math.pi) + 0.28 * t
        p.lathe([(0.0, 0.0), (0.045, 0.01), (0.05, 0.05), (0.04, 0.09), (0.0, 0.1)], "stone", base=(x, 0.03, z), axis="Y", seg=10)


def fronton(p):
    """Pediment crowning a neck gable: an entablature on the neck, a
    triangular pediment over it with an oculus. Sandstone, as on the neck
    gables of the 1640s-60s (Grachtenmuseum Amsterdam). Base at the top of
    the neck, centred."""
    B = NECK_HW + 0.14
    # Entablature.
    p.box((-B, 0.0, 0.0), (B, 0.1, 0.12), "stone", 0.006)
    p.sweep([(-B - 0.04, 0.0), (-B - 0.04, 0.12), (B + 0.04, 0.12), (B + 0.04, 0.0)],
            [(0.0, 0.08), (0.02, 0.09), (0.04, 0.1), (0.05, 0.12), (0.0, 0.12)], "stone")
    # Raking cornices.
    apex = 0.7
    path = [(-B - 0.04, 0.12), (0.0, apex), (B + 0.04, 0.12)]
    p.sweep(path, [(0.0, 0.0), (0.0, 0.13), (-0.04, 0.13), (-0.07, 0.1), (-0.08, 0.06), (-0.08, 0.0)], "stone",
            xform=_front_plane(0.0))
    # Tympanum and oculus.
    p.mesh([(-B, 0.02, 0.12), (B, 0.02, 0.12), (0.0, 0.02, apex - 0.06), (-B, 0.08, 0.12), (B, 0.08, 0.12), (0.0, 0.08, apex - 0.06)],
           [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], "stone", smooth=False)
    p.lathe([(0.0, 0.0), (0.12, 0.0), (0.12, 0.04), (0.09, 0.05), (0.09, 0.07), (0.0, 0.07)], "stone",
            base=(0.0, 0.06, 0.34), axis="Y", seg=24)
    p.lathe([(0.0, 0.0), (0.085, 0.0), (0.085, 0.01), (0.0, 0.01)], "dark", base=(0.0, 0.125, 0.34), axis="Y", seg=20)
    # A finial at the apex.
    p.lathe([(0.0, 0.0), (0.07, 0.0), (0.07, 0.04), (0.05, 0.06), (0.09, 0.14), (0.1, 0.2), (0.07, 0.27), (0.03, 0.3),
             (0.04, 0.34), (0.0, 0.4)], "stone", base=(0.0, 0.06, apex), seg=16)


# -- front doors ----------------------------------------------------------------
# Origin at the bottom centre of the opening on the wall's outer face; the
# street is +Y, the wall runs into -Y. Built to the kit's width and height.

def _plank_leaf(p, x0, x1, z0, z1, y0, y1, mat="oak"):
    n = max(2, round((x1 - x0) / 0.14))
    for i in range(n):
        a = x0 + (x1 - x0) * i / n
        b = x0 + (x1 - x0) * (i + 1) / n
        p.box((a + 0.002, y0, z0), (b - 0.002, y1, z1), mat, 0.004)


def voordeur_oud(p):
    """Older front door: a plank door split in two (onder- and bovendeur,
    so the top can stand open for light and air while the bottom keeps
    out animals and children), iron strap hinges, a transom light with
    wooden bars over it. The common street door of houses built before
    the mid-17th century. Proportions estimated."""
    W, H = 1.0, 2.9
    X = W / 2
    fw = 0.08
    yf, yb = -0.04, -0.14
    for x in (-X, X - fw):
        p.box((x, yb, 0.0), (x + fw, yf, H), "oak", 0.006)
    p.box((-X, yb, H - fw), (X, yf, H), "oak", 0.006)
    p.box((-X, yb - 0.02, 2.2), (X, yf + 0.01, 2.28), "oak", 0.006)
    p.box((-X + fw, yb, 0.0), (X - fw, yf, 0.04), "stone", 0.004)
    # The two leaves.
    lx0, lx1 = -X + fw + 0.005, X - fw - 0.005
    _plank_leaf(p, lx0, lx1, 0.04, 1.12, -0.11, -0.06)
    _plank_leaf(p, lx0, lx1, 1.13, 2.195, -0.11, -0.06)
    for z in (0.25, 0.9, 1.35, 1.95):
        p.box((lx0 + 0.02, -0.06, z), (lx1 - 0.12, -0.05, z + 0.05), "iron", 0.004)
        p.lathe([(0.0, 0.0), (0.03, 0.0), (0.03, 0.06), (0.0, 0.06)], "iron", base=(lx0 + 0.02, -0.06, z + 0.025), axis="Y", seg=8)
    p.box((lx1 - 0.14, -0.06, 1.07), (lx1 - 0.08, -0.04, 1.12), "oak", 0.004)
    p.tube([(lx1 - 0.1, -0.05, 1.3), (lx1 - 0.1, -0.0, 1.3), (lx1 - 0.1, 0.0, 1.45), (lx1 - 0.1, -0.05, 1.45)], 0.008, "iron", seg=6)
    # Transom light with wooden bars.
    p.box((-X + fw, -0.1, 2.28), (X - fw, -0.095, H - fw), "dark", 0.0)
    for x in (-0.14, 0.14):
        p.box((x - 0.015, -0.11, 2.28), (x + 0.015, -0.07, H - fw), "oak", 0.003)
    p.box((-X + fw, -0.11, 2.53), (X - fw, -0.07, 2.56), "oak", 0.003)


def voordeur_klassiek(p):
    """Classical front door, Amsterdam c. 1640-1680: a panelled door with
    a fanlight over it, framed by sandstone pilasters and an entablature.
    After the doorcases of Vingboons-era canal houses. Proportions
    estimated."""
    W, H = 1.1, 3.0
    X = W / 2
    fw = 0.08
    yf, yb = -0.04, -0.14
    for x in (-X, X - fw):
        p.box((x, yb, 0.0), (x + fw, yf, H), "oak", 0.006)
    p.box((-X, yb, H - fw), (X, yf, H), "oak", 0.006)
    p.box((-X, yb - 0.02, 2.2), (X, yf + 0.01, 2.3), "oak", 0.006)
    p.box((-X + fw, yb, 0.0), (X - fw, yf + 0.04, 0.05), "stone", 0.004)
    # The leaf: rails, stiles, raised panels, a knocker.
    lx0, lx1 = -X + fw + 0.005, X - fw - 0.005
    p.box((lx0, -0.11, 0.05), (lx1, -0.06, 2.195), "green_paint", 0.006)
    for z0, z1 in ((0.2, 0.75), (0.9, 2.05)):
        for a, b in ((lx0 + 0.09, -0.01), (0.01, lx1 - 0.09)):
            p.box((a + 0.02, -0.06, z0), (b - 0.02, -0.045, z1), "green_paint", 0.012)
            p.box((a + 0.07, -0.045, z0 + 0.05), (b - 0.07, -0.04, z1 - 0.05), "green_paint", 0.004)
    p.tube([(0.0, -0.05, 1.55), (0.0, -0.02, 1.55)], 0.012, "brass", seg=8)
    p.tube(_spiral(0.0, 1.47, 0.07, 0.07, 1.0, 0.0, -0.025, 24), 0.01, "brass", seg=8)
    p.lathe([(0.0, 0.0), (0.02, 0.0), (0.03, 0.02), (0.0, 0.03)], "brass", base=(lx1 - 0.12, -0.06, 1.1), axis="Y", seg=10)
    # Fanlight: a dark pane behind radiating bars.
    p.box((-X + fw, -0.1, 2.3), (X - fw, -0.095, H - fw), "dark", 0.0)
    cx, cz = 0.0, 2.3
    for i in range(7):
        a = math.pi * (i + 0.5) / 7
        r = 0.6
        p.tube([(cx, -0.09, cz), (cx + r * math.cos(a), -0.09, min(cz + r * math.sin(a), H - fw))], 0.008, "iron", seg=5)
    p.tube(_spiral(cx, cz, 0.22, 0.22, 0.5, 0.0, -0.09, 16), 0.01, "iron", seg=6)
    # Sandstone doorcase: pilasters on plinths, capitals, entablature.
    for s in (-1, 1):
        x0, x1 = s * (X + 0.02), s * (X + 0.22)
        a, b = min(x0, x1), max(x0, x1)
        p.box((a - 0.02, 0.0, 0.0), (b + 0.02, 0.09, 0.4), "stone", 0.006)
        p.box((a, 0.0, 0.4), (b, 0.06, H), "stone", 0.006)
        p.box((a + 0.04, 0.06, 0.5), (b - 0.04, 0.065, H - 0.12), "stone", 0.003)
        p.box((a - 0.02, 0.0, H - 0.1), (b + 0.02, 0.09, H), "stone", 0.006)
    p.box((-X - 0.26, 0.0, H), (X + 0.26, 0.08, H + 0.32), "stone", 0.006)
    p.sweep([(-X - 0.26, 0.0), (-X - 0.26, 0.08), (X + 0.26, 0.08), (X + 0.26, 0.0)],
            [(0.0, H + 0.24), (0.02, H + 0.25), (0.05, H + 0.28), (0.08, H + 0.32), (0.08, H + 0.36), (0.0, H + 0.36)],
            "stone")
    p.box((-0.07, 0.0, H - 0.18), (0.07, 0.1, H + 0.02), "stone", 0.01)


PIECES = {
    "schouw_kap": schouw_kap,
    "schoorsteen_klassiek": schoorsteen_klassiek,
    "keukenschouw": keukenschouw,
    "bedstede": bedstede,
    "klauwstuk": klauwstuk,
    "fronton": fronton,
    "voordeur_oud": voordeur_oud,
    "voordeur_klassiek": voordeur_klassiek,
}
