"""Farmhouses of the region.

The Holland long house (langhuis): the house at the front and the cowshed
behind under one long thatched roof, gabled at the front and hipped at the
back; a brick front with cross windows and a door, the byre's sides in
tarred boards on a brick footing, big doors at the back for carts and cattle.
After Rembrandt's drawing of a long-house farm (c. 1652, Rijksmuseum
RP-T-1930-61) and Hekker's farm types for Holland; proportions (a 50 degree
thatch, low eaves, the house a third of the length) are my reading, not
measured from a surviving farm.
"""

import math

PITCH = math.radians(50)


def langhuis(m):
    # Footprint from RegionModels.SIZES["langhuis"]: 9 wide, 28 long, eaves 3.
    _long_house(m, 9.0, 28.0, 2.9)


def riverfarm(m):
    """The river-levee farm: in 1660 still a long house (the T-shaped
    house of the river districts is mostly later, data/region_holland.json),
    older and darker: dark brick, weathered thatch, the byre in green boards,
    a cart shed beside it. SIZES["riverfarm"]: 8 x 24, eaves 3."""
    _long_house(m, 8.0, 24.0, 2.8, wall="brick_dark", byre="green", roof="thatch_old", house_len=8.0)
    # An open cart shed on posts beside the byre, a thatched lean-to.
    x0, x1 = 4.6, 8.4
    for x in (x0 + 0.3, x1 - 0.2):
        for y in (-9.0, -5.5, -2.0):
            m.box((x - 0.1, y - 0.1, 0.0), (x + 0.1, y + 0.1, 2.3 if x > 6 else 2.6), "wood", 0.02)
    roof = m.mesh([(x0, -9.6, 2.75), (x1 + 0.4, -9.6, 2.2), (x1 + 0.4, -1.4, 2.2), (x0, -1.4, 2.75)], [(0, 1, 2, 3)], "thatch_old")
    m.solidify(roof, 0.3, 1.0)
    m.bevel(roof, 0.1, 2)
    # A cart under it.
    m.box((5.5, -7.6, 0.7), (7.3, -4.4, 0.8), "wood", 0.02)
    m.beam((6.4, -4.4, 0.75), (6.4, -1.8, 0.5), 0.12, 0.12, "wood")
    for x in (5.35, 7.45):
        for y in (-7.0, -5.0):
            _wheel(m, (x, y, 0.6), 0.55)


def _wheel(m, c, r):
    """A cart wheel on an axle across X, centred at c."""
    from mathutils import Matrix
    ob = m.lathe([(0.0, -0.05), (r, -0.05), (r, 0.05), (0.0, 0.05)], "wood", (0, 0, 0), 12, False)
    ob.data.transform(Matrix.Translation(c) @ Matrix.Rotation(math.pi / 2, 4, "Y"))


def geest_farm(m):
    """The small farm on the old dunes: a small long house, its brick
    whitewashed, a low thatch, a kitchen garden in front behind a fence.
    SIZES["geest_farm"]: 7 x 16, eaves 2.8."""
    _long_house(m, 7.0, 16.0, 2.6, wall="limewash", byre="tar", roof="thatch", house_len=6.0, yard=False)
    hl = 8.0
    # Kitchen garden: beds of dark soil with rows of greens, a wattle fence.
    for x in (-2.6, 1.0):
        m.box((x, hl + 1.6, 0.0), (x + 2.0, hl + 5.2, 0.18), "soil", 0.05)
        for k in range(5):
            y = hl + 2.0 + k * 0.7
            for j in range(4):
                m.blob((x + 0.3 + j * 0.47, y, 0.3), (0.2, 0.2, 0.14), "leaf_light", 1, 0.3, k * 7 + j)
    for a, b in (((-3.2, hl + 1.2), (3.6, hl + 1.2)), ((-3.2, hl + 5.8), (3.6, hl + 5.8)),
                 ((-3.2, hl + 1.2), (-3.2, hl + 5.8)), ((3.6, hl + 1.2), (3.6, hl + 5.8))):
        if a[1] == b[1] == hl + 1.2:
            for xa, xb in ((a[0], -0.5), (0.5, b[0])):
                m.box((xa, a[1] - 0.04, 0.0), (xb, a[1] + 0.04, 0.7), "wood", 0.02)
            continue
        xa, xb = sorted((a[0], b[0]))
        ya, yb = sorted((a[1], b[1]))
        m.box((xa - 0.04, ya - 0.04, 0.0), (xb + 0.04, yb + 0.04, 0.7), "wood", 0.02)
    # A bench and the well with its sweep.
    m.box((-3.0, hl + 0.1, 0.42), (-1.9, hl + 0.45, 0.5), "wood", 0.02)
    m.lathe([(0.55, 0.0), (0.55, 0.7), (0.0, 0.7)], "stone", (-5.6, hl - 3.0, 0.0), 10, False)
    m.box((-5.7, hl - 1.7, 0.0), (-5.5, hl - 1.5, 3.0), "wood", 0.02)
    m.beam((-5.6, hl - 1.6, 2.9), (-5.6, hl - 4.4, 4.4), 0.12, 0.12, "wood")
    m.beam((-5.6, hl - 1.6, 2.9), (-5.6, hl + 0.2, 1.9), 0.12, 0.12, "wood")


def _long_house(m, W, L, EAVE, wall="brick", byre="tar", roof="thatch", house_len=9.0, yard=True):
    """A long house W wide, L long, eaves at EAVE: the house of house_len
    at the front (+Y) in wall, the byre behind in byre boards, one roof."""
    hw, hl = W / 2, L / 2
    house = hl - house_len    # the house part runs from here to the front
    byre_len = L - house_len
    ridge = EAVE + hw * math.tan(PITCH)
    over = 0.55               # thatch overhang at the eaves
    thick = 0.42
    # Footing all round, then brick walls for the house, boards for the byre.
    m.box((-hw - 0.06, -hl - 0.06, 0.0), (hw + 0.06, hl + 0.06, 0.45), "brick_dark", 0.02)
    m.box((-hw, house, 0.45), (hw, hl, EAVE), wall, 0.02)
    m.box((-hw + 0.02, -hl + 0.02, 0.45), (hw - 0.02, house, EAVE), byre, 0.01)
    # Corner posts and a top plate on the byre, so the boards read as a frame.
    for x in (-hw, hw):
        for y in (-hl, -hl / 3, hl / 3 - 4.0):
            m.box((x - 0.12, y - 0.12, 0.45), (x + 0.12, y + 0.12, EAVE), "wood", 0.02)
        m.box((x - 0.14, -hl, EAVE - 0.2), (x + 0.14, house, EAVE), "wood", 0.02)

    # The roof: outer surface of the thatch, gabled front, hipped back,
    # given thickness and rounded edges like a thick coat of reed.
    ez = EAVE - 0.25
    ex = hw + over
    hip = ridge - ez          # the hip runs back as far as it is tall, at the same pitch
    y_front = hl - 0.18
    y_back = -hl - over
    ridge_back = y_back + hip / math.tan(PITCH)
    v = [(-ex, y_back, ez), (ex, y_back, ez), (ex, y_front, ez), (-ex, y_front, ez),
         (0.0, ridge_back, ridge + 0.1), (0.0, y_front, ridge + 0.1)]
    f = [(0, 3, 5, 4), (1, 4, 5, 2), (0, 4, 1)]
    roof_ob = m.mesh(v, f, roof)
    m.solidify(roof_ob, thick, 1.0)
    m.bevel(roof_ob, 0.16, 3)
    # Ridge of turf, laid along the top.
    m.beam((0.0, ridge_back + 0.2, ridge + 0.45), (0.0, y_front + 0.1, ridge + 0.45), 0.75, 0.32, "ridge")

    # The front gable in brick, standing a little proud of the thatch, with
    # stone coping down its slopes and a small cap at the top.
    g_eave = EAVE
    g_ridge = ridge + 0.7
    poly = [(-hw - 0.05, g_eave - 0.4), (hw + 0.05, g_eave - 0.4), (hw + 0.05, g_eave), (0.0, g_ridge), (-hw - 0.05, g_eave)]
    m.prism(poly, hl - 0.4, hl, wall, 0.02)
    for s in (-1, 1):
        m.beam((s * (hw + 0.1), hl - 0.2, g_eave + 0.05), (s * 0.15, hl - 0.2, g_ridge + 0.05), 0.5, 0.14, "stone")
    m.box((-0.35, hl - 0.45, g_ridge - 0.1), (0.35, hl + 0.05, g_ridge + 0.5), wall, 0.03)
    m.box((-0.42, hl - 0.5, g_ridge + 0.5), (0.42, hl + 0.1, g_ridge + 0.62), "stone", 0.02)
    # Iron wall anchors on the gable.
    for x, z in ((-hw * 0.58, EAVE + 1.3), (hw * 0.58, EAVE + 1.3), (-1.2, EAVE + 3.1), (1.2, EAVE + 3.1)):
        m.box((x - 0.04, hl, z - 0.3), (x + 0.04, hl + 0.05, z + 0.3), "iron", 0.0)
    # Front: the door in the middle under a fanlight, a cross window either side,
    # a loft hatch up in the gable.
    m.box((-0.6, hl, 0.45), (0.6, hl + 0.06, 2.35), "green", 0.01)
    m.box((-0.72, hl, 2.35), (0.72, hl + 0.1, 2.45), "frame", 0.01)
    m.box((-0.72, hl, 0.45), (-0.6, hl + 0.1, 2.45), "frame", 0.01)
    m.box((0.6, hl, 0.45), (0.72, hl + 0.1, 2.45), "frame", 0.01)
    m.box((-0.75, hl, 0.3), (0.75, hl + 0.35, 0.45), "stone", 0.02)
    for x in (-hw * 0.6, hw * 0.6):
        m.window(x, hl, 0.95, 1.25, 1.55)
    m.window(0.0, hl, 4.4, 0.8, 0.9, shutters=False, cross=False)
    # House sides: two windows each.
    for side in (-1, 1):
        for y in (house + house_len * 0.25, house + house_len * 0.67):
            m.side_window(side * hw, y, 1.0, 1.1, 1.4, side)
    # The byre: small stable windows along both sides, a dung door each side.
    for side in (-1, 1):
        for y in (-hl + byre_len * 0.16, -hl + byre_len * 0.35, -hl + byre_len * 0.7, house - 2.0):
            m.side_window(side * (hw - 0.02), y, 1.85, 0.6, 0.45, side)
        y = -hl + byre_len * 0.52
        x0 = side * (hw - 0.02)
        x1 = side * (hw + 0.04)
        m.box((min(x0, x1), y - 0.6, 0.45), (max(x0, x1), y + 0.6, 2.2), "green", 0.01)
    # The back: big double doors for the carts, under the hip.
    m.box((-1.7, -hl - 0.06, 0.45), (1.7, -hl + 0.02, 2.75), "green", 0.01)
    m.box((-0.05, -hl - 0.1, 0.45), (0.05, -hl, 2.75), "frame", 0.0)
    m.box((-1.85, -hl - 0.1, 2.7), (1.85, -hl, 2.85), "frame", 0.01)
    # Chimney through the ridge over the house.
    cy = house + house_len * 0.45
    m.box((-0.38, cy - 0.38, ridge - 2.0), (0.38, cy + 0.38, ridge + 1.6), "brick", 0.02)
    m.box((-0.46, cy - 0.46, ridge + 1.6), (0.46, cy + 0.46, ridge + 1.72), "stone", 0.02)


    if yard:
        _yard(m, hw, hl, house - 4.0)


def _yard(m, hw, hl, wood_y=None):
    """What stands about a dairy farm's front: a bench by the door, the
    pump and its trough, the milk rack with its churns upside down to air,
    firewood stacked against the byre, a post-and-rail fence to the road.
    My reading of farmyard paintings in general; the milk rack (melkrek)
    is a Holland dairy farm's mark."""
    # Bench under the window left of the door.
    m.box((-3.3, hl + 0.05, 0.42), (-2.0, hl + 0.45, 0.5), "wood", 0.02)
    for x in (-3.2, -2.1):
        m.box((x - 0.04, hl + 0.1, 0.0), (x + 0.04, hl + 0.4, 0.42), "wood", 0.01)
    # Pump: a post with a spout and a handle, a stone trough under it.
    px, py = 4.2, hl + 2.6
    m.box((px - 0.14, py - 0.14, 0.0), (px + 0.14, py + 0.14, 1.5), "green_plain", 0.02)
    m.box((px - 0.18, py - 0.18, 1.5), (px + 0.18, py + 0.18, 1.6), "green_plain", 0.02)
    m.beam((px, py + 0.1, 1.05), (px, py + 0.5, 0.95), 0.07, 0.07, "iron")
    m.beam((px, py - 0.1, 1.3), (px, py - 0.75, 1.55), 0.05, 0.05, "iron")
    m.box((px - 0.4, py + 0.3, 0.0), (px + 0.4, py + 0.85, 0.45), "stone", 0.03)
    # Milk rack beside the house with four churns hung upside down.
    rx, ry = -hw - 2.2, hl - 3.0
    for y in (ry - 1.0, ry + 1.0):
        m.box((rx - 0.06, y - 0.06, 0.0), (rx + 0.06, y + 0.06, 1.5), "wood", 0.01)
    m.box((rx - 0.05, ry - 1.1, 1.2), (rx + 0.05, ry + 1.1, 1.28), "wood", 0.0)
    m.box((rx - 0.05, ry - 1.1, 0.5), (rx + 0.05, ry + 1.1, 0.58), "wood", 0.0)
    for k in range(4):
        y = ry - 0.75 + k * 0.5
        m.box((rx - 0.4, y - 0.17, 0.6), (rx - 0.06, y + 0.17, 1.2), "copper", 0.08, 2)
    # Firewood against the byre's side.
    for row in range(4):
        for k in range(10):
            y = (hl - 3.0 if wood_y is None else wood_y) + k * 0.3 + (0.15 if row % 2 else 0.0)
            z = 0.47 + row * 0.27
            m.box((hw + 0.05, y - 0.14, z), (hw + 0.75, y + 0.14, z + 0.27), "logs", 0.07, 1)
    # Post-and-rail fence along the road side, open at the path.
    fy = hl + 5.0
    for a, b in ((-7.5, -1.3), (1.3, 7.5)):
        n = 4
        for k in range(n):
            x = a + (b - a) * k / (n - 1)
            m.box((x - 0.07, fy - 0.07, 0.0), (x + 0.07, fy + 0.07, 1.15), "wood", 0.015)
        for z in (0.55, 0.95):
            m.box((a, fy - 0.03, z), (b, fy + 0.03, z + 0.09), "wood", 0.01)


def stolp(m):
    """The stolp of North Holland: hay, cows and family under one square
    pyramid of thatch round a central hay store (the vierkant), its walls
    low and tarred, the brick front of the house with a gable rising
    through the roof (the voorschot), the barn door at the side. After
    the type as Hekker describes it; spreading from the 1600s on the clay
    and in the drained lakes. Footprint from RegionModels.SIZES["stolp"]."""
    hw = hl = 9.0
    eave = 2.6
    pitch = math.atan(11.5 / 9.6)
    m.box((-hw - 0.06, -hl - 0.06, 0.0), (hw + 0.06, hl + 0.06, 0.5), "brick_dark", 0.02)
    m.box((-hw + 0.02, -hl + 0.02, 0.5), (hw - 0.02, hl - 0.4, eave), "tar", 0.01)
    m.box((-hw, hl - 0.4, 0.5), (hw, hl, eave), "brick", 0.02)
    for x in (-hw, -hw / 3, hw / 3, hw):
        for y in (-hl, -hl / 3, hl / 3):
            if abs(x) == hw or abs(y) == hl:
                m.box((x - 0.12, y - 0.12, 0.5), (x + 0.12, y + 0.12, eave), "wood", 0.02)
    for x in (-hw, hw):
        m.box((x - 0.14, -hl, eave - 0.2), (x + 0.14, hl - 0.4, eave), "wood", 0.02)
    m.box((-hw, -hl - 0.14, eave - 0.2), (hw, -hl + 0.14, eave), "wood", 0.02)

    # The pyramid of thatch, thick and rounded, a turf cap at the top.
    ez = eave - 0.25
    e = hw + 0.6
    top = ez + e * math.tan(pitch)
    v = [(-e, -e, ez), (e, -e, ez), (e, e, ez), (-e, e, ez), (0.0, 0.0, top)]
    roof = m.mesh(v, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], "thatch")
    m.solidify(roof, 0.42, 1.0)
    m.bevel(roof, 0.16, 3)
    m.blob((0.0, 0.0, top + 0.25), (0.9, 0.9, 0.6), "ridge", 1, 0.15, 2)

    # The front gable in brick through the thatch: a raised gable with
    # stone coping and a finial, windows in two rows, the hoisting door.
    g0, g1 = eave - 0.3, eave + 4.6
    gw = 3.6
    back = hl - (g1 - ez) / math.tan(pitch) - 0.8
    poly = [(-gw, g0), (gw, g0), (gw, eave + 0.4), (0.0, g1), (-gw, eave + 0.4)]
    m.prism(poly, back, hl, "brick", 0.02)
    for s in (-1, 1):
        m.beam((s * (gw + 0.12), hl - 0.25, eave + 0.45), (s * 0.12, hl - 0.25, g1 + 0.05), 0.55, 0.14, "stone")
    m.box((-0.3, hl - 0.4, g1 - 0.1), (0.3, hl + 0.05, g1 + 0.5), "brick", 0.03)
    m.lathe([(0.0, 0.0), (0.18, 0.1), (0.05, 0.35), (0.12, 0.55), (0.0, 0.8)], "stone", (0.0, hl - 0.18, g1 + 0.5), 6)
    for x in (-1.3, 1.3):
        m.window(x, hl, eave + 0.55, 0.9, 1.05, shutters=False)
    m.box((-0.4, hl, eave + 2.3), (0.4, hl + 0.06, eave + 3.3), "green", 0.01)
    m.beam((0.0, hl - 0.2, eave + 3.6), (0.0, hl + 0.9, eave + 3.6), 0.16, 0.18, "wood")
    for x, z in ((-2.4, eave + 0.9), (2.4, eave + 0.9)):
        m.box((x - 0.04, hl, z - 0.3), (x + 0.04, hl + 0.05, z + 0.3), "iron", 0.0)

    # The house front: door in the middle under its fanlight, two cross
    # windows either side; a bench and a stone step.
    m.box((-0.6, hl, 0.5), (0.6, hl + 0.06, 2.3), "green", 0.01)
    m.box((-0.72, hl, 2.3), (0.72, hl + 0.1, 2.42), "frame", 0.01)
    for x in (-0.72, 0.6):
        m.box((x, hl, 0.5), (x + 0.12, hl + 0.1, 2.42), "frame", 0.01)
    m.box((-0.8, hl, 0.32), (0.8, hl + 0.4, 0.5), "stone", 0.02)
    for x in (-6.4, -3.6, 3.6, 6.4):
        m.window(x, hl, 0.85, 1.15, 1.35)
    # The barn door on the east side (+X) near the back, under a lifted
    # piece of the eave; stable windows down the west; a door at the back.
    yd = -hl + 4.0
    m.box((hw - 0.02, yd - 1.8, 0.5), (hw + 0.06, yd + 1.8, eave + 0.2), "green", 0.01)
    m.box((hw + 0.04, yd - 0.05, 0.5), (hw + 0.1, yd + 0.05, eave + 0.2), "frame", 0.0)
    m.box((hw + 0.02, yd - 1.95, eave + 0.2), (hw + 0.12, yd + 1.95, eave + 0.35), "frame", 0.01)
    for y in (-hl + 2.0, -hl + 5.0, -hl + 8.0, -hl + 11.0):
        m.side_window(-(hw - 0.02), y, 1.75, 0.6, 0.45, -1)
    for y in (hl - 4.5, hl - 2.3):
        m.side_window(-hw, y, 0.95, 1.0, 1.25, -1)
    m.box((-0.6, -hl - 0.06, 0.5), (0.6, -hl + 0.02, 2.2), "green", 0.01)
    # The chimney through the roof over the house.
    cx, cy = 2.5, hl - 6.0
    rz = top - max(abs(cx), abs(cy)) * math.tan(pitch)
    m.box((cx - 0.38, cy - 0.38, rz - 1.0), (cx + 0.38, cy + 0.38, rz + 1.8), "brick", 0.02)
    m.box((cx - 0.46, cy - 0.46, rz + 1.8), (cx + 0.46, cy + 0.46, rz + 1.92), "stone", 0.02)

    _yard(m, hw, hl)


def hallehuis(m):
    """The aisled hall house of the sandy east: one great roof of thatch
    coming down low over side walls of timber frame and brick, half-hipped
    at both ends; the big doors (the niendeur) in the front gable, which
    faces the green, the gable boarded above them, crossed boards at its
    peak; the hearth and the family's end at the back, with windows.
    SIZES["hallehuis"]: 12 x 26, eaves 2.2."""
    hw, hl, eave = 6.0, 13.0, 2.2
    m.box((-hw - 0.06, -hl - 0.06, 0.0), (hw + 0.06, hl + 0.06, 0.4), "brick_dark", 0.02)
    m.box((-hw, -hl, 0.4), (hw, hl, eave), "brick", 0.02)
    # The frame: posts, a sill and a plate along the side walls.
    for side in (-1, 1):
        x = side * hw
        xa, xb = sorted((x, x + side * 0.08))
        for k in range(11):
            y = -hl + k * 2.6
            m.box((xa, y - 0.11, 0.4), (xb, y + 0.11, eave), "wood", 0.01)
        for z0, z1 in ((0.4, 0.6), (eave - 0.2, eave)):
            m.box((xa, -hl, z0), (xb, hl, z1), "wood", 0.01)
    # The roof: half-hipped both ends.
    ez = eave - 0.3
    ex, ey = hw + 0.8, hl + 0.5
    ridge = ez + 8.3
    zg = ez + 5.0                       # where the gables stop and the hips start
    xg = ex * (ridge - zg) / (ridge - ez)
    yr = ey - (ridge - zg) * 1.1
    v = [(ex, -ey, ez), (ex, ey, ez), (xg, ey, zg), (0.0, yr, ridge), (0.0, -yr, ridge), (xg, -ey, zg),
         (-ex, -ey, ez), (-ex, ey, ez), (-xg, ey, zg), (-xg, -ey, zg)]
    f = [(0, 1, 2, 3, 4, 5), (7, 6, 9, 4, 3, 8), (2, 8, 3), (9, 5, 4)]
    roof = m.mesh(v, f, "thatch_old")
    m.solidify(roof, 0.45, 1.0)
    m.bevel(roof, 0.16, 3)
    m.beam((0.0, -yr - 0.3, ridge + 0.35), (0.0, yr + 0.3, ridge + 0.35), 0.7, 0.3, "ridge")
    # The gables: the roof is cut back over the doors at the front; the
    # gable walls up to the hips, boarded above the wall plate.
    gx = hw * (ridge - zg) / (ridge - ez)
    for y0, y1, wall in ((hl - 0.25, hl, "wood"), (-hl, -hl + 0.25, "wood")):
        m.prism([(-hw, eave - 0.1), (hw, eave - 0.1), (gx, zg + 0.2), (-gx, zg + 0.2)], y0, y1, wall, 0.02)
    for x in (-hw * 0.66, -hw * 0.33, hw * 0.33, hw * 0.66):
        m.box((x - 0.06, hl, eave), (x + 0.06, hl + 0.06, zg - 1.0 + (1.0 - abs(x) / hw) * 1.2), "tar", 0.0)
    # Crossed boards at the front's peak, ending in horses' heads.
    for sd in (-1, 1):
        m.beam((sd * gx, ey - 0.3, zg - 0.2), (-sd * 0.5, ey - 0.3, zg + 1.6), 0.3, 0.06, "wood", up=(0, 1, 0))
    m.box((-0.5, ey - 0.33, zg + 0.1), (0.5, ey - 0.27, zg + 0.9), "frame", 0.01)
    # The niendeur: two big leaves with diagonal braces, a frame round them.
    dw, dh = 1.9, 3.4
    m.box((-dw - 0.2, hl, 0.4), (dw + 0.2, hl + 0.12, dh + 0.6), "wood", 0.02)
    for sd in (-1, 1):
        xa, xb = sorted((0.03 * sd, sd * dw))
        m.box((xa, hl + 0.1, 0.4), (xb, hl + 0.17, 0.4 + dh), "green", 0.01)
        m.beam((sd * 0.15, hl + 0.2, 0.6), (sd * (dw - 0.15), hl + 0.2, dh), 0.14, 0.05, "frame", up=(0, 1, 0))
        m.box((min(sd * 0.1, sd * (dw - 0.1)), hl + 0.18, 1.9), (max(sd * 0.1, sd * (dw - 0.1)), hl + 0.22, 2.05), "frame", 0.0)
    m.box((-dw - 0.3, hl, dh + 0.4), (dw + 0.3, hl + 0.25, dh + 0.7), "wood", 0.02)
    # The back: the family's end, windows in the gable wall and the sides.
    for x in (-3.4, -1.2, 1.2, 3.4):
        m.window(x, -hl, 0.75, 0.9, 1.15, face=-1, shutters=False)
    m.box((-0.45, -hl - 0.06, 0.4), (0.45, -hl, 2.1), "green", 0.01)
    for side in (-1, 1):
        for y in (-hl + 2.0, -hl + 5.0):
            m.side_window(side * hw, y, 0.8, 0.8, 1.0, side)
        # Stable doors halfway along each side.
        x0, x1 = sorted((side * hw, side * (hw + 0.07)))
        m.box((x0, 1.5, 0.4), (x1, 2.6, 2.05), "green", 0.01)
    # The hearth's smoke came out under the ridge; a chimney here, for
    # the 1660s and to read from afar.
    m.box((-0.4, -hl + 4.0, ridge - 2.2), (0.4, -hl + 4.8, ridge + 1.0), "brick", 0.02)
    # The yard: a well with its sweep, a hay barrack's square of poles,
    # a dung heap by the byre.
    m.lathe([(0.55, 0.0), (0.55, 0.7), (0.0, 0.7)], "stone", (-9.0, hl - 1.0, 0.0), 10, False)
    m.box((-9.1, hl + 0.3, 0.0), (-8.9, hl + 0.5, 3.0), "wood", 0.02)
    m.beam((-9.0, hl + 0.4, 2.9), (-9.0, hl - 2.4, 4.3), 0.12, 0.12, "wood")
    m.beam((-9.0, hl + 0.4, 2.9), (-9.0, hl + 2.0, 1.9), 0.12, 0.12, "wood")
    bx, by = 9.5, -4.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            m.box((bx + sx * 1.6 - 0.09, by + sy * 1.6 - 0.09, 0.0), (bx + sx * 1.6 + 0.09, by + sy * 1.6 + 0.09, 6.5), "wood", 0.02)
    m.box((bx - 1.55, by - 1.55, 0.0), (bx + 1.55, by + 1.55, 2.6), "thatch", 0.3, 2)
    m.lathe([(2.4, 0.0), (0.0, 1.6)], "thatch_old", (bx, by, 4.2), 4, False, math.pi / 4)
    m.lathe([(1.6, 0.0), (1.3, 0.4), (0.6, 0.75), (0.0, 0.85)], "soil", (8.6, 6.0, 0.0), 10, True, 0.0, lambda k, r: r * (1.0 + 0.15 * math.sin(k * 2.1)))


MODELS = {"langhuis": langhuis, "hallehuis": hallehuis, "stolp": stolp, "riverfarm": riverfarm, "geest_farm": geest_farm}
