"""Trees: the broadleaf of the levees and villages (elm, oak, ash, by
shape), the fir of the dunes and heath, the young lime of an avenue, a
standard fruit tree, the pollard willow of the ditches.

Each crown is built of lumpy clusters of leaves (the shader's leaf surface
breaks their outlines up and draws the leaf mass); trunks flare at the
foot and fork into limbs that reach into the clusters. Seeded, so the
same every build. Sizes follow the stand-ins in RegionModels.
"""

import math
import random


def _crown(m, rnd, centres, colours=("leaf", "leaf_dark", "leaf_light"), spray=1.0, density=15.0, shape=0, core=0.72):
    """Leaf clusters at (centre, radii), each with sprays of leaf over it
    (density times its radii's product); darker low down, lighter on top."""
    zs = [c[0][2] for c in centres]
    lo, hi = min(zs), max(zs)
    for i, (c, r) in enumerate(centres):
        t = (c[2] - lo) / max(hi - lo, 1e-3)
        col = colours[1] if t < 0.3 else (colours[2] if t > 0.75 else colours[0])
        m.blob(c, r, col, 2, 0.3, rnd.random() * 50, int(density * r[0] * r[1]), spray, shape, core)


def _ring(rnd, n, rad, z, r, jitter=0.35, phase=None):
    out = []
    ph = rnd.random() * math.tau if phase is None else phase
    for k in range(n):
        a = ph + math.tau * k / n + rnd.uniform(-0.3, 0.3)
        rr = rad * rnd.uniform(1 - jitter, 1)
        s = rnd.uniform(0.8, 1.1)
        out.append(((math.cos(a) * rr, math.sin(a) * rr, z + rnd.uniform(-0.6, 0.6)), (r * s, r * s, r * s * 0.85)))
    return out


def _limbs(m, rnd, base, n, length, rise, r0, r1, phase=0.0):
    ends = []
    for k in range(n):
        a = phase + math.tau * k / n + rnd.uniform(-0.35, 0.35)
        L = length * rnd.uniform(0.8, 1.1)
        e = (base[0] + math.cos(a) * L, base[1] + math.sin(a) * L, base[2] + rise * rnd.uniform(0.85, 1.1))
        m.limb(base, e, r0, r1, "bark", 5)
        ends.append(e)
    return ends


def tree(m):
    rnd = random.Random(7)
    m.lathe([(0.62, 0.0), (0.42, 0.35), (0.34, 1.2), (0.28, 4.4), (0.22, 5.0)], "bark", (0, 0, 0), 8,
            True, 0.0, lambda k, r: r * (1.0 + 0.08 * math.sin(k * 2.3)))
    ends = _limbs(m, rnd, (0.0, 0.0, 4.6), 4, 2.4, 2.8, 0.2, 0.09)
    m.limb((0.0, 0.0, 4.8), (0.3, 0.2, 9.5), 0.2, 0.08, "bark", 5)
    cl = [((0.0, 0.0, 8.2), (3.0, 3.0, 2.6)), ((0.4, 0.3, 10.6), (2.2, 2.2, 1.8))]
    cl += _ring(rnd, 5, 2.9, 7.0, 1.9)
    cl += _ring(rnd, 3, 1.8, 9.8, 1.7)
    cl += [((e[0] * 1.15, e[1] * 1.15, e[2] + 0.6), (1.5, 1.5, 1.3)) for e in ends[:2]]
    _crown(m, rnd, cl)


def fir(m):
    rnd = random.Random(11)
    m.limb((0.0, 0.0, 0.0), (0.0, 0.0, 10.5), 0.3, 0.06, "bark", 6)
    tiers = [(2.1, 2.7, 2.6), (3.9, 2.25, 2.4), (5.6, 1.8, 2.2), (7.2, 1.35, 2.0), (8.7, 0.9, 1.8)]
    for z, r, h in tiers:
        c = 0.72  # the dark core; the sprays reach out past it
        m.lathe([(0.0, h + 0.35), (r * c * 0.55, h * 0.55), (r * c, 0.25), (r * c * 0.82, 0.0), (0.0, 0.15)], "leaf_fir",
                (0.0, 0.0, z), 9, True, rnd.random(), lambda k, rr: rr * (0.78 + 0.3 * random.Random(k * 13 + int(rr * 10)).random()))
    m.lathe([(0.35, 0.0), (0.0, 1.3)], "leaf_fir", (0.0, 0.0, 10.4), 6, True)
    # Sprays of needles round each tier's rim and over its top.
    for z, r, h in tiers:
        n = max(4, int(r * 3.2))
        for c in _ring(rnd, n, r * 0.72, z + 0.35, 0.0, 0.25):
            m.blob(c[0], (r * 0.45, r * 0.45, h * 0.22), "leaf_fir", 1, 0.3, rnd.random() * 50, 14, 1.3, 2, 0.05)
        m.blob((0.0, 0.0, z + h * 0.55), (r * 0.4, r * 0.4, h * 0.3), "leaf_fir", 1, 0.3, rnd.random() * 50, 8, 1.0, 2, 0.05)


def avenue_tree(m):
    rnd = random.Random(3)
    m.lathe([(0.34, 0.0), (0.22, 0.3), (0.19, 3.6), (0.15, 4.2)], "bark_pale", (0, 0, 0), 7)
    _limbs(m, rnd, (0.0, 0.0, 3.8), 3, 1.1, 2.6, 0.12, 0.05)
    m.limb((0.0, 0.0, 4.0), (0.0, 0.1, 8.0), 0.13, 0.05, "bark_pale", 5)
    cl = [((0.0, 0.0, 6.0), (2.0, 2.0, 2.4)), ((0.0, 0.0, 8.2), (1.5, 1.5, 1.4))]
    cl += _ring(rnd, 4, 1.2, 5.2, 1.3, 0.2)
    cl += _ring(rnd, 3, 0.9, 7.3, 1.2, 0.2)
    _crown(m, rnd, cl, ("leaf_light", "leaf", "leaf_light"))


def fruit_tree(m):
    rnd = random.Random(5)
    m.lathe([(0.2, 0.0), (0.14, 0.25), (0.12, 1.8)], "bark", (0, 0, 0), 6, True, 0.0,
            lambda k, r: r * (1.0 + 0.12 * math.sin(k * 1.9)))
    ends = _limbs(m, rnd, (0.0, 0.0, 1.7), 4, 1.3, 1.2, 0.09, 0.04)
    cl = [((0.0, 0.0, 3.1), (1.5, 1.5, 1.1))]
    cl += [((e[0], e[1], e[2] + 0.2), (1.0, 1.0, 0.8)) for e in ends]
    cl += _ring(rnd, 2, 0.6, 3.8, 0.9, 0.2)
    _crown(m, rnd, cl, ("leaf", "leaf_dark", "leaf_light"))
    for k in range(9):
        a = rnd.random() * math.tau
        e = ends[k % len(ends)]
        p = (e[0] * 1.25 + 0.5 * math.cos(a), e[1] * 1.25 + 0.5 * math.sin(a), e[2] - 0.35 + rnd.uniform(-0.3, 0.3))
        m.blob(p, (0.09, 0.09, 0.09), "fruit_red", 0, 0.0, k)


def willow(m):
    """A pollard: a stout, gnarled trunk cut back to a knuckle at about
    2.3 m, and a head of straight young shoots in thin leaf."""
    rnd = random.Random(9)
    m.lathe([(0.4, 0.0), (0.3, 0.3), (0.27, 1.2), (0.32, 1.9), (0.45, 2.25), (0.36, 2.5), (0.0, 2.52)], "bark", (0, 0, 0), 8,
            True, 0.0, lambda k, r: r * (1.0 + 0.16 * math.sin(k * 2.7) + 0.08 * math.cos(k * 5.1)))
    tips = []
    for k in range(14):
        a = math.tau * k / 14 + rnd.uniform(-0.2, 0.2)
        lean = rnd.uniform(0.25, 0.75)
        L = rnd.uniform(1.6, 2.6)
        b = (math.cos(a) * 0.3, math.sin(a) * 0.3, 2.5)
        e = (b[0] + math.cos(a) * L * lean, b[1] + math.sin(a) * L * lean, 2.5 + L)
        m.limb(b, e, 0.05, 0.015, "bark_pale", 3)
        tips.append(e)
    cl = [((0.0, 0.0, 3.3), (0.8, 0.8, 0.6))]
    for e in tips:
        cl.append(((e[0] * 0.9, e[1] * 0.9, e[2] - 0.5), (0.5, 0.5, 0.75)))
    _crown(m, rnd, cl, ("leaf_willow", "leaf_willow", "leaf_willow"), 0.7, 45.0, 1, 0.02)


MODELS = {"tree": tree, "fir": fir, "avenue_tree": avenue_tree, "fruit_tree": fruit_tree, "willow": willow}
