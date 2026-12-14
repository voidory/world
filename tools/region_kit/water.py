"""Bridges and sluices. Both are drawn stretched to their place
(RegionGround sets each site's scale), so they are built to a unit and
kept free of anything that would look wrong stretched: the shader draws
brick and stone in world space, so courses don't stretch with them.

- bridge_3, _5, _9: a brick bridge of so many arches, unit length along
  its road (Y here; scaled to the span), 5 m wide, the deck's top at 0:
  parapets with stone coping, segmental arches on piers with cutwaters.
  RegionProps picks the one whose arches come nearest 10 m.
- sluice: unit width across the channel (X; scaled to it), 6.4 m along the
  flow (scaled to the dike): brick walls lining the channel, a pair of
  mitre gates at each end with their balance beams, a plank walkway with
  a rail over the top. Its walkway's top at 0.
"""

import math


def _segment(half, spring, crown, n=10):
    """A segmental arch from (-half, spring) over (0, crown) to (half,
    spring): points along it, left to right."""
    rise = crown - spring
    r = (half * half + rise * rise) / (2 * rise)
    cz = crown - r
    a0 = math.asin(half / r)
    return [(r * math.sin(-a0 + 2 * a0 * k / n), cz + r * math.cos(-a0 + 2 * a0 * k / n)) for k in range(n + 1)]


HUMP = 1.4      # the deck's rise at mid-span: RegionProps's collision follows it


def deck_z(x):
    """The deck's top at x along the unit span: level at the ends, humped
    in the middle (a parabola), so the arches clear the water and boats
    pass. Only the length is stretched, so the hump is the same on any
    span."""
    return HUMP * (1.0 - (2.0 * x) ** 2)


def bridge(m, n=3):
    """n arches across the unit length (the region's bridges span 32 to
    88 m, so three, five or nine: arches of some 10 m)."""
    hw = 2.5
    deck = 0.4
    base = -2.6
    spring = -1.4
    w = 1.0 / n
    pier = w * 0.12
    half = (w - pier) / 2
    xs = [-0.5 + k / 24 for k in range(25)]
    start = len(m.parts)
    # The vault, built in XZ (the span along x) and turned to run along Y:
    # its outline along the bottom arch after arch, along the top the deck.
    body = [(-0.5, base)]
    rings = []
    for i in range(n):
        cx = -0.5 + w * (i + 0.5)
        crown = deck_z(cx) - deck - 0.35
        arc = [(cx + x, z) for x, z in _segment(half, spring, crown)]
        body += [(cx - half, base)] + arc + [(cx + half, base)]
        rings.append((arc, [(cx + x, z) for x, z in _segment(half + pier * 0.4, spring, crown + 0.2)]))
    body += [(0.5, base)] + [(x, deck_z(x) - deck) for x in reversed(xs)]
    m.prism(body, -hw, hw, "brick", 0.0)
    # The arch rings on both faces, darker and a little proud; cutwaters
    # on the piers, upstream and down.
    for y0, y1 in ((-hw - 0.06, -hw + 0.01), (hw - 0.01, hw + 0.06)):
        for arc, out in rings:
            for (ax, az), (bx, bz), (cx2, cz2), (dx, dz) in zip(arc, arc[1:], out[1:], out):
                m.prism([(ax, az), (bx, bz), (cx2, cz2), (dx, dz)], y0, y1, "brick_dark", 0.0)
    for i in range(1, n):
        x = -0.5 + w * i
        for sd in (-1, 1):
            m.prism([(x - pier / 2, base), (x + pier / 2, base), (x + pier / 2, spring + 0.2), (x - pier / 2, spring + 0.2)],
                    sd * hw, sd * (hw + 0.9), "stone", 0.0)

    def strip(lo, hi, y0, y1, surface):
        """A band following the deck's line, from lo to hi above it."""
        poly = [(x, deck_z(x) + lo) for x in xs] + [(x, deck_z(x) + hi) for x in reversed(xs)]
        m.prism(poly, y0, y1, surface, 0.0)

    # The deck: brick paving on a stone edge; parapets with stone coping.
    strip(-deck - 0.05, -deck + 0.12, -hw - 0.1, hw + 0.1, "stone")
    strip(-deck, 0.0, -hw + 0.3, hw - 0.3, "brick_dark")
    for sd in (-1, 1):
        y0, y1 = sorted((sd * hw, sd * (hw - 0.3)))
        strip(-deck, 0.85, y0, y1, "brick")
        y0, y1 = sorted((sd * (hw + 0.04), sd * (hw - 0.34)))
        strip(0.85, 1.0, y0, y1, "stone")
    m.turn(start, math.pi / 2)


def sluice(m):
    top = 0.0
    floor = -3.2
    # Brick walls lining the channel, stone coping, the floor.
    for sd in (-1, 1):
        xa, xb = sorted((sd * 0.5, sd * 0.56))
        m.box((xa, -3.2, floor), (xb, 3.2, top + 0.15), "brick", 0.0)
        xa, xb = sorted((sd * 0.49, sd * 0.57))
        m.box((xa, -3.25, top + 0.15), (xb, 3.25, top + 0.3), "stone", 0.0)
        # Recesses for the gate leaves, posts at the hinges.
        for y in (-2.6, 2.6):
            m.box((sd * 0.5 - 0.012, y - 0.15, floor), (sd * 0.5 + 0.012, y + 0.15, top + 0.32), "wood", 0.0)
    m.box((-0.5, -3.2, floor - 0.2), (0.5, 3.2, floor), "stone_dark", 0.0)
    # The gate leaves, the drawbridge's deck and its portal are their own
    # models (sluice_leaf, sluice_deck, sluice_portal), which the game
    # places and swings open for a barge (RegionProps.sluice_parts).


def sluice_leaf(m):
    """One leaf of a mitre gate, hinged at x = 0, 1 long in x (the game
    stretches it to the leaf's length): boards, a top rail, braces, and the
    balance beam out behind the hinge."""
    floor = -3.1
    m.box((0.0, -0.12, floor), (1.0, 0.12, -0.05), "wood", 0.0)
    m.box((0.0, -0.14, -0.05), (1.0, 0.14, 0.12), "wood", 0.0)
    for k in range(3):
        z = floor + 0.6 + k * 0.9
        m.box((0.0, -0.15, z), (1.0, -0.12, z + 0.16), "wood", 0.0)
    m.box((0.0, -0.13, floor), (0.04, 0.13, 0.15), "wood", 0.0)
    m.beam((0.0, 0.0, 0.35), (-0.85, 0.0, 0.6), 0.24, 0.24, "wood")


def sluice_deck(m):
    """The drawbridge's deck, hinged along y at x = 0, 1 long in x and 1
    wide in y (the game stretches it to the lock's width and 5 m):
    planks on joists and a rail each side."""
    m.box((0.0, -0.5, -0.18), (1.0, 0.5, 0.0), "wood", 0.0)
    for y in (-0.4, 0.0, 0.4):
        m.box((0.0, y - 0.025, -0.4), (1.0, y + 0.025, -0.18), "wood", 0.0)
    for sd in (-1, 1):
        y = sd * 0.47
        for k in range(6):
            x = 0.05 + k * 0.18
            m.box((x - 0.008, y - 0.012, 0.0), (x + 0.008, y + 0.012, 1.0), "wood", 0.0)
        m.box((0.0, y - 0.015, 0.95), (1.0, y + 0.015, 1.04), "wood", 0.0)


def sluice_portal(m):
    """The drawbridge's portal on the hinge side, true to size (the deck
    5 m wide): two posts just behind the hinge (x = 0), a head beam, and
    the pivots of the balance arms. The lock runs along y."""
    for y in (-2.75, 2.75):
        m.box((-0.42, y - 0.12, 0.3), (-0.18, y + 0.12, 4.6), "wood", 0.0)
    m.box((-0.44, -2.95, 4.45), (-0.16, 2.95, 4.75), "wood", 0.0)
    for y in (-1.9, 1.9):
        m.box((-0.46, y - 0.1, 4.75), (-0.14, y + 0.1, 5.05), "wood", 0.0)


MODELS = {"bridge_3": lambda m: bridge(m, 3), "bridge_5": lambda m: bridge(m, 5), "bridge_9": lambda m: bridge(m, 9),
          "sluice": sluice, "sluice_leaf": sluice_leaf, "sluice_deck": sluice_deck, "sluice_portal": sluice_portal}
