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
