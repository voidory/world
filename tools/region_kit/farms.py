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

# Footprint from RegionModels.SIZES["langhuis"]: 9 wide, 28 long, eaves 3.
W, L, EAVE = 9.0, 28.0, 2.9
PITCH = math.radians(50)


def langhuis(m):
    hw, hl = W / 2, L / 2
    house = hl - 9.0          # the house part runs from here to the front
    ridge = EAVE + hw * math.tan(PITCH)
    over = 0.55               # thatch overhang at the eaves
    thick = 0.42
    # Footing all round, then brick walls for the house, boards for the byre.
    m.box((-hw - 0.06, -hl - 0.06, 0.0), (hw + 0.06, hl + 0.06, 0.45), "brick_dark", 0.02)
    m.box((-hw, house, 0.45), (hw, hl, EAVE), "brick", 0.02)
    m.box((-hw + 0.02, -hl + 0.02, 0.45), (hw - 0.02, house, EAVE), "tar", 0.01)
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
    roof = m.mesh(v, f, "thatch")
    m.solidify(roof, thick, 1.0)
    m.bevel(roof, 0.16, 3)
    # Ridge of turf, laid along the top.
    m.beam((0.0, ridge_back + 0.2, ridge + 0.45), (0.0, y_front + 0.1, ridge + 0.45), 0.75, 0.32, "ridge")

    # The front gable in brick, standing a little proud of the thatch, with
    # stone coping down its slopes and a small cap at the top.
    g_eave = EAVE
    g_ridge = ridge + 0.7
    poly = [(-hw - 0.05, g_eave - 0.4), (hw + 0.05, g_eave - 0.4), (hw + 0.05, g_eave), (0.0, g_ridge), (-hw - 0.05, g_eave)]
    m.prism(poly, hl - 0.4, hl, "brick", 0.02)
    for s in (-1, 1):
        m.beam((s * (hw + 0.1), hl - 0.2, g_eave + 0.05), (s * 0.15, hl - 0.2, g_ridge + 0.05), 0.5, 0.14, "stone")
    m.box((-0.35, hl - 0.45, g_ridge - 0.1), (0.35, hl + 0.05, g_ridge + 0.5), "brick", 0.03)
    m.box((-0.42, hl - 0.5, g_ridge + 0.5), (0.42, hl + 0.1, g_ridge + 0.62), "stone", 0.02)
    # Iron wall anchors on the gable.
    for x, z in ((-2.6, 4.2), (2.6, 4.2), (-1.2, 6.0), (1.2, 6.0)):
        m.box((x - 0.04, hl, z - 0.3), (x + 0.04, hl + 0.05, z + 0.3), "iron", 0.0)
    # Front: the door in the middle under a fanlight, a cross window either side,
    # a loft hatch up in the gable.
    m.box((-0.6, hl, 0.45), (0.6, hl + 0.06, 2.35), "green", 0.01)
    m.box((-0.72, hl, 2.35), (0.72, hl + 0.1, 2.45), "frame", 0.01)
    m.box((-0.72, hl, 0.45), (-0.6, hl + 0.1, 2.45), "frame", 0.01)
    m.box((0.6, hl, 0.45), (0.72, hl + 0.1, 2.45), "frame", 0.01)
    m.box((-0.75, hl, 0.3), (0.75, hl + 0.35, 0.45), "stone", 0.02)
    for x in (-2.7, 2.7):
        m.window(x, hl, 0.95, 1.25, 1.55)
    m.window(0.0, hl, 4.4, 0.8, 0.9, shutters=False, cross=False)
    # House sides: two windows each.
    for side in (-1, 1):
        for y in (house + 2.2, house + 6.0):
            m.side_window(side * hw, y, 1.0, 1.1, 1.4, side)
    # The byre: small stable windows along both sides, a dung door each side.
    for side in (-1, 1):
        for y in (-hl + 3.0, -hl + 6.5, -hl + 13.0, house - 2.0):
            m.side_window(side * (hw - 0.02), y, 1.85, 0.6, 0.45, side)
        y = -hl + 9.8
        x0 = side * (hw - 0.02)
        x1 = side * (hw + 0.04)
        m.box((min(x0, x1), y - 0.6, 0.45), (max(x0, x1), y + 0.6, 2.2), "green", 0.01)
    # The back: big double doors for the carts, under the hip.
    m.box((-1.7, -hl - 0.06, 0.45), (1.7, -hl + 0.02, 2.75), "green", 0.01)
    m.box((-0.05, -hl - 0.1, 0.45), (0.05, -hl, 2.75), "frame", 0.0)
    m.box((-1.85, -hl - 0.1, 2.7), (1.85, -hl, 2.85), "frame", 0.01)
    # Chimney through the ridge over the house.
    cy = house + 4.0
    m.box((-0.38, cy - 0.38, ridge - 2.0), (0.38, cy + 0.38, ridge + 1.6), "brick", 0.02)
    m.box((-0.46, cy - 0.46, ridge + 1.6), (0.46, cy + 0.46, ridge + 1.72), "stone", 0.02)


    _yard(m, hw, hl)


def _yard(m, hw, hl):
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
            y = -hl + 15.0 + k * 0.3 + (0.15 if row % 2 else 0.0)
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


MODELS = {"langhuis": langhuis}
