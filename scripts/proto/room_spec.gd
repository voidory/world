class_name RoomSpec
extends RefCounted
## The geometry of one room as data: floor rectangle, height, and the
## openings in its walls. Placement and judging work from this, the house
## builder draws it.
##
## Room space: x from 0 to width along the street, z from 0 (street wall) to
## depth (back wall), y up from the floor.

var width := 5.6
var depth := 7.0
var height := 3.8
var wall_t := 0.35
## Openings: {wall: "street"|"back"|"left"|"right", kind: "window"|"door",
## a: start along the wall, b: end, y0, y1}. Along-wall coordinates are x for
## street/back walls and z for left/right walls.
var openings: Array[Dictionary] = []
## Fixed features standing in the room, as floor rectangles (x0, z0, x1, z1)
## with a name and the wall they stand against: the fireplace for now
## (fixtures become placeable later).
var fixtures: Array[Dictionary] = []
## Where room space sits in the world: its floor corner at the street-left.
var origin := Vector3.ZERO


## The 1663 voorhuis of the mockup: two tall cross windows and the street
## door on the street wall, a doorway to the back room, a hooded fireplace
## on the right party wall.
static func voorhuis() -> RoomSpec:
	var r := RoomSpec.new()
	r.openings = [
		{"wall": "street", "kind": "window", "a": 0.6, "b": 2.0, "y0": 0.78, "y1": 3.42},
		{"wall": "street", "kind": "window", "a": 2.45, "b": 3.85, "y0": 0.78, "y1": 3.42},
		{"wall": "street", "kind": "door", "a": 4.4, "b": 5.3, "y0": 0.0, "y1": 2.35},
		{"wall": "back", "kind": "door", "a": 3.7, "b": 4.62, "y0": 0.0, "y1": 2.15},
	]
	r.fixtures = [
		# Hearth slab 0.87 deep, 2.2 along the wall; the hood above it is a
		# hanging surface from 1.75 m up, 1.5 m wide at the top.
		{"name": "fireplace", "wall": "right", "rect": Rect2(4.73, 2.4, 0.87, 2.2),
			"hood": Vector2(2.75, 4.25), "hood_y": 1.75},
	]
	return r


## A rectangular room of a house (a HouseData room from rooms(s)), as a
## RoomSpec in its own room space, so the phase 1 tools can furnish it.
## Rooms that are not rectangles give null.
static func from_house(house: HouseData, rm: Dictionary) -> RoomSpec:
	if not rm.get("rect", false):
		return null
	var s := int(rm["s"])
	var b: Rect2i = rm["bounds"]
	var C := HouseData.CELL
	var x0 := b.position.x * C
	var z0 := b.position.y * C
	var x1 := b.end.x * C
	var z1 := b.end.y * C
	# Partitions stand on the grid lines; the room ends at their faces.
	var ins := {
		"left": _inset(house, s, "z", x0, z0, z1, x0 <= 0.001),
		"right": _inset(house, s, "z", x1, z0, z1, x1 >= house.width - 0.001),
		"street": _inset(house, s, "x", z0, x0, x1, z0 <= 0.001),
		"back": _inset(house, s, "x", z1, x0, x1, z1 >= house.depth - 0.001),
	}
	var r := RoomSpec.new()
	r.origin = Vector3(x0 + ins["left"], house.base_y(s), z0 + ins["street"])
	r.width = x1 - x0 - ins["left"] - ins["right"]
	r.depth = z1 - z0 - ins["street"] - ins["back"]
	r.height = house.height_of(s) - (HouseData.FLOOR_T if s < house.attic() else 0.0)
	r.wall_t = 0.1
	for o in house.openings_on(s):
		var axis: String = o["axis"]
		var line := float(o["line"])
		var wall := ""
		if axis == "x" and absf(line - z0) < 0.01:
			wall = "street"
		elif axis == "x" and absf(line - z1) < 0.01:
			wall = "back"
		elif axis == "z" and absf(line - x0) < 0.01:
			wall = "left"
		elif axis == "z" and absf(line - x1) < 0.01:
			wall = "right"
		if wall == "":
			continue
		var rg := house.opening_range(o)
		var off := r.origin.x if axis == "x" else r.origin.z
		var a := rg.x - off
		var bb := rg.y - off
		if bb <= 0.0 or a >= r.wall_length(wall):
			continue
		var sp := house.opening_span(o)
		var kind: String = house.opening_type(o).get("kind", "window")
		r.openings.append({"wall": wall, "kind": kind, "a": a, "b": bb, "y0": sp.x, "y1": sp.y, "type": o["type"]})
	# Fixtures in the room: the first fireplace by that name (the phase 1
	# rules hang things on its breast), everything else as an obstacle.
	var fire := false
	for f in house.fixtures:
		if int(f["s"]) != s:
			continue
		var fr := house.fixture_rect(f)
		if not b.intersects(fr):
			continue
		var rect := Rect2(fr.position.x * C - r.origin.x, fr.position.y * C - r.origin.z, fr.size.x * C, fr.size.y * C)
		var heat: bool = house.fixture_type(f).get("heat", false) and b.encloses(fr)
		if heat and not fire:
			fire = true
			var wall2: String = ["street", "right", "back", "left"][int(f.get("rot", 0)) % 4]
			var along := Vector2(rect.position.x, rect.end.x) if wall2 in ["street", "back"] else Vector2(rect.position.y, rect.end.y)
			r.fixtures.append({"name": "fireplace", "type": f["type"], "wall": wall2, "rect": rect,
				"hood": Vector2(along.x + 0.3, along.y - 0.3), "hood_y": 1.6 if f["type"] == "schoorsteen_klassiek" else 1.75})
		else:
			r.fixtures.append({"name": f["type"], "type": f["type"], "rect": rect})
	# The stairwell from the storey below.
	for c: Vector2i in house.floor_holes(s):
		if b.has_point(c):
			r.fixtures.append({"name": "stairwell", "rect": Rect2(c.x * C - r.origin.x, c.y * C - r.origin.z, C, C)})
	return r


## How far a room edge's face stands in from its grid line.
static func _inset(house: HouseData, s: int, axis: String, line: float, a0: float, a1: float, outer: bool) -> float:
	if outer:
		return 0.0
	var k := 0 if axis == "x" else 1
	for w in house.walls_on(s):
		if HouseData.wall_axis(w) != axis:
			continue
		var pa := HouseData.pt(w["a"])
		var pb := HouseData.pt(w["b"])
		if absf(pa[1 - k] - line) > 0.01:
			continue
		if minf(pa[k], pb[k]) < a1 and maxf(pa[k], pb[k]) > a0:
			return float(HouseData.WALL_T.get(w["kind"], 0.1)) * 0.5
	return 0.0


func floor_rect() -> Rect2:
	return Rect2(0, 0, width, depth)


func windows() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o in openings:
		if o["kind"] == "window":
			out.append(o)
	return out


func door(wall: String) -> Dictionary:
	for o in openings:
		if o["kind"] == "door" and o["wall"] == wall:
			return o
	return {}


func fixture(name: String) -> Dictionary:
	for f in fixtures:
		if f["name"] == name:
			return f
	return {}


## Distance from a floor point to the nearest wall, and that wall's name.
func nearest_wall(p: Vector2) -> Array:
	var d := {"street": p.y, "back": depth - p.y, "left": p.x, "right": width - p.x}
	var best := "street"
	for w in d:
		if d[w] < d[best]:
			best = w
	return [d[best], best]


## Inward normal of a wall in room space (x, z).
static func wall_normal(wall: String) -> Vector2:
	return {"street": Vector2(0, 1), "back": Vector2(0, -1), "left": Vector2(1, 0), "right": Vector2(-1, 0)}[wall]


## Rotation (about y) that turns a piece's front (-Z) away from a wall.
static func facing_from_wall(wall: String) -> float:
	var n := wall_normal(wall)
	# Front is -Z at rotation 0; rotate so front points along n.
	return atan2(-n.x, -n.y)


## True if a point along a wall at height y falls in an opening.
func in_opening(wall: String, along: float, y: float, margin := 0.05) -> bool:
	for o in openings:
		if o["wall"] == wall and along > o["a"] - margin and along < o["b"] + margin and y > o["y0"] - margin and y < o["y1"] + margin:
			return true
	return false


func wall_length(wall: String) -> float:
	return width if wall in ["street", "back"] else depth
