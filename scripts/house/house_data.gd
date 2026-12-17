class_name HouseData
extends RefCounted
## A whole town house as data: storeys, the walls on a 25 cm grid, the
## openings in them, what each floor cell is finished with and used for,
## built-in fixtures, and the facade. Renovation edits this; HouseView draws
## it; rooms, light and passage are read from it.
##
## House space: x across the plot from the inner face of the left party
## wall (0) to the right one (width); z from the inner face of the street
## facade (0) to the inner face of the back facade (depth); y up from the
## ground floor. Party walls, facade and back wall lie outside that box.
##
## Outer walls are named as seen from inside looking out to the street:
## "left" is the party wall at x = 0, which from the street is on the
## viewer's right.
##
## Partitions run along grid lines. A grid point is a Vector2i (i, j) at
## (i * CELL, j * CELL); a cell (i, j) is the square to the +x/+z of it.

const CELL := 0.25
const PARTY_T := 0.3
const FRONT_T := 0.35
const BACK_T := 0.3
const FLOOR_T := 0.28
const WALL_T := {"brick": 0.22, "timber": 0.1}
## Outer walls by name: [axis the wall runs along, line coordinate].
const OUTER := ["front", "back", "left", "right"]
## How far above the attic floor the gable keeps its full width; attic
## openings stay below it.
const GABLE_BAND := 1.9

var width := 6.0
var depth := 11.0
## Bottom to top: {"name": String, "height": float (floor to floor)}. The
## last storey is the attic under the roof.
var storeys: Array[Dictionary] = []
## Partitions: {"s": storey, "a": Vector2i, "b": Vector2i, "kind": "brick"|"timber"},
## a and b on one grid line, a < b.
var walls: Array[Dictionary] = []
## Openings: {"s", "type", "wall": "front"|"back"|"left"|"right"|"p",
## "axis": "x"|"z" (the wall's direction), "line": float, "at": float (centre
## along the wall)}. Partitions are found by position, so moving one moves
## nothing else.
var openings: Array[Dictionary] = []
## Built-in pieces: {"s", "type", "cell": Vector2i (min corner), "rot": 0..3}.
var fixtures: Array[Dictionary] = []
## Per storey, per cell: {"floor": finish, "wall": finish, "use": room use}.
## Stored per cell so that moving a wall leaves the floor where it was.
var cells: Array[Dictionary] = []
var facade := {"gable": "trapgevel", "decor": "speklagen", "door_surround": "none"}
## What stands in the rooms, kept with the house so it's there next time and
## on the street: room key ("s:x,y,w,h" of its bounds) -> {"s", "pieces":
## RoomState.to_array()}.
var furniture := {}
var plan := {}
var roof_pitch := 55.0
## The building catalogue (types of openings, fixtures, finishes, gables).
var kit: Dictionary = {}


func nx() -> int:
	return roundi(width / CELL)


func nz() -> int:
	return roundi(depth / CELL)


func storey_count() -> int:
	return storeys.size()


func attic() -> int:
	return storeys.size() - 1


func base_y(s: int) -> float:
	var y := 0.0
	for k in s:
		y += float(storeys[k]["height"])
	return y


## Height of the eaves: the top of the last full storey, where the roof starts.
func eaves_y() -> float:
	return base_y(attic())


func ridge_y() -> float:
	return eaves_y() + width * 0.5 * tan(deg_to_rad(roof_pitch))


func height_of(s: int) -> float:
	if s == attic():
		return ridge_y() - eaves_y()
	return float(storeys[s]["height"])


# ---------------------------------------------------------------------------
# Walls


func outer_axis(wall: String) -> String:
	return "x" if wall in ["front", "back"] else "z"


func outer_line(wall: String) -> float:
	match wall:
		"front": return 0.0
		"back": return depth
		"left": return 0.0
	return width


## Inward normal (x, z) of an outer wall.
static func outer_normal(wall: String) -> Vector2:
	match wall:
		"front": return Vector2(0, 1)
		"back": return Vector2(0, -1)
		"left": return Vector2(1, 0)
	return Vector2(-1, 0)


func wall_length(axis: String) -> float:
	return width if axis == "x" else depth


static func pt(v: Vector2i) -> Vector2:
	return Vector2(v) * CELL


## Partitions on storey s.
func walls_on(s: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in walls:
		if int(w["s"]) == s:
			out.append(w)
	return out


static func wall_axis(w: Dictionary) -> String:
	return "x" if (w["a"] as Vector2i).y == (w["b"] as Vector2i).y else "z"


## Add a partition between two grid points on one line. Overlapping or
## touching collinear runs of the same kind merge. Returns false if the
## points aren't on one line or lie outside the house.
func add_wall(s: int, a: Vector2i, b: Vector2i, kind := "timber") -> bool:
	if a == b or (a.x != b.x and a.y != b.y):
		return false
	if a.x > b.x or a.y > b.y:
		var t := a
		a = b
		b = t
	for p in [a, b]:
		if p.x < 0 or p.y < 0 or p.x > nx() or p.y > nz():
			return false
	# A partition on the outer lines would double an outer wall.
	if (a.x == b.x and (a.x == 0 or a.x == nx())) or (a.y == b.y and (a.y == 0 or a.y == nz())):
		return false
	var w := {"s": s, "a": a, "b": b, "kind": kind}
	var axis := wall_axis(w)
	var i := 0
	while i < walls.size():
		var o: Dictionary = walls[i]
		if int(o["s"]) == s and o["kind"] == kind and wall_axis(o) == axis and _same_line(o, w) and _touch(o, w):
			w["a"] = _vmin(o["a"], w["a"])
			w["b"] = _vmax(o["b"], w["b"])
			walls.remove_at(i)
			continue
		i += 1
	walls.append(w)
	return true


## Remove the part of any partition on storey s between grid points a and b
## (on one line), splitting walls where needed. Openings left without a wall
## go too. Returns the length removed in metres.
func remove_wall(s: int, a: Vector2i, b: Vector2i) -> float:
	if a.x > b.x or a.y > b.y:
		var t := a
		a = b
		b = t
	var cut := {"s": s, "a": a, "b": b}
	var axis := "x" if a.y == b.y else "z"
	var removed := 0.0
	var keep: Array[Dictionary] = []
	for w in walls:
		if int(w["s"]) != s or wall_axis(w) != axis or not _same_line(w, cut) or not _overlap(w, cut):
			keep.append(w)
			continue
		var k := 0 if axis == "x" else 1
		var w0: int = (w["a"] as Vector2i)[k]
		var w1: int = (w["b"] as Vector2i)[k]
		var c0: int = a[k]
		var c1: int = b[k]
		removed += (mini(w1, c1) - maxi(w0, c0)) * CELL
		if w0 < c0:
			var left := w.duplicate()
			left["b"] = _set_k(w["b"], k, c0)
			keep.append(left)
		if w1 > c1:
			var right := w.duplicate()
			right["a"] = _set_k(w["a"], k, c1)
			keep.append(right)
	walls = keep
	_drop_orphan_openings()
	return removed


static func _set_k(v: Vector2i, k: int, value: int) -> Vector2i:
	var r := v
	r[k] = value
	return r


static func _same_line(a: Dictionary, b: Dictionary) -> bool:
	if wall_axis(a) == "x":
		return (a["a"] as Vector2i).y == (b["a"] as Vector2i).y
	return (a["a"] as Vector2i).x == (b["a"] as Vector2i).x


static func _touch(a: Dictionary, b: Dictionary) -> bool:
	var k := 0 if wall_axis(a) == "x" else 1
	return (a["a"] as Vector2i)[k] <= (b["b"] as Vector2i)[k] and (b["a"] as Vector2i)[k] <= (a["b"] as Vector2i)[k]


static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	var k := 0 if wall_axis(a) == "x" else 1
	return (a["a"] as Vector2i)[k] < (b["b"] as Vector2i)[k] and (b["a"] as Vector2i)[k] < (a["b"] as Vector2i)[k]


static func _vmin(a: Vector2i, b: Vector2i) -> Vector2i:
	return Vector2i(mini(a.x, b.x), mini(a.y, b.y))


static func _vmax(a: Vector2i, b: Vector2i) -> Vector2i:
	return Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))


## Thickness of the wall an opening sits in.
func wall_thickness(o: Dictionary) -> float:
	match o["wall"]:
		"front": return FRONT_T
		"back": return BACK_T
		"left", "right": return PARTY_T
	var w := partition_at(int(o["s"]), o["axis"], float(o["line"]), float(o["at"]))
	return WALL_T.get(w.get("kind", "timber"), 0.1)


## The partition on storey s running along axis at line that covers the
## point at, or {}.
func partition_at(s: int, axis: String, line: float, at: float) -> Dictionary:
	var k := 0 if axis == "x" else 1
	for w in walls_on(s):
		if wall_axis(w) != axis:
			continue
		var on_line: float = pt(w["a"])[1 - k]
		if absf(on_line - line) > 0.01:
			continue
		if at >= pt(w["a"])[k] - 0.001 and at <= pt(w["b"])[k] + 0.001:
			return w
	return {}


# ---------------------------------------------------------------------------
# Openings


func opening_type(o: Dictionary) -> Dictionary:
	return kit.get("openings", {}).get(o["type"], {})


func opening_width(o: Dictionary) -> float:
	return float(opening_type(o).get("width", 1.0))


## Bottom and top of an opening above its storey's floor.
func opening_span(o: Dictionary) -> Vector2:
	var t := opening_type(o)
	var h := height_of(int(o["s"]))
	if t.get("kind", "") == "window":
		var y0 := float(t.get("sill", 0.8))
		var y1 := h - float(t.get("head", 0.45))
		# Under the roof, openings stay below the gable's shoulders.
		if int(o["s"]) == attic():
			y1 = minf(y1, GABLE_BAND - 0.15)
		if t.has("max_height"):
			y1 = minf(y1, y0 + float(t["max_height"]))
		return Vector2(y0, y1)
	return Vector2(0.0, minf(float(t.get("height", 2.1)), h - 0.25))


## Along-wall extent [a, b] of an opening.
func opening_range(o: Dictionary) -> Vector2:
	var w := opening_width(o)
	return Vector2(float(o["at"]) - w * 0.5, float(o["at"]) + w * 0.5)


func openings_on(s: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for o in openings:
		if int(o["s"]) == s:
			out.append(o)
	return out


## Why an opening can't go where it is, or "" if it can.
func opening_problem(o: Dictionary) -> String:
	var t := opening_type(o)
	if t.is_empty():
		return "Unknown kind of opening."
	var s := int(o["s"])
	var r := opening_range(o)
	var axis: String = o["axis"]
	if o["wall"] in ["left", "right"]:
		if t.get("kind", "") == "window":
			return "A party wall is shared with the neighbours: no windows in it."
		return "A party wall is shared with the neighbours: no door through it."
	if o["wall"] in OUTER:
		if r.x < 0.3 or r.y > wall_length(axis) - 0.3:
			return "Too close to the corner: the facade needs its piers."
		if s == attic() and t.get("kind", "") == "door" and o["wall"] == "front":
			return "No door in the gable; a hoist door is a window here."
	else:
		var w := partition_at(s, axis, float(o["line"]), float(o["at"]))
		if w.is_empty():
			return "There's no wall here."
		var k := 0 if axis == "x" else 1
		if r.x < pt(w["a"])[k] + 0.05 or r.y > pt(w["b"])[k] - 0.05:
			return "The opening runs past the end of the wall."
		# Don't cut through a junction with a crossing wall.
		for c in walls_on(s):
			if wall_axis(c) == axis:
				continue
			var cl: float = pt(c["a"])[k]
			var c0: float = pt(c["a"])[1 - k]
			var c1: float = pt(c["b"])[1 - k]
			var line := float(o["line"])
			if cl > r.x - 0.05 and cl < r.y + 0.05 and line >= c0 - 0.01 and line <= c1 + 0.01:
				return "A crossing wall meets this one there."
	var span := opening_span(o)
	if span.y - span.x < 0.5:
		return "The storey is too low for it."
	for other in openings_on(s):
		if is_same(other, o) or other["axis"] != axis or absf(float(other["line"]) - float(o["line"])) > 0.01:
			continue
		var q := opening_range(other)
		if r.x < q.y + 0.15 and q.x < r.y + 0.15:
			return "Too close to another opening."
	return ""


## What the period would say against an opening that is allowed, or "".
func opening_advice(o: Dictionary) -> String:
	var t := opening_type(o)
	var en: String = t.get("en", "This")
	if t.get("attic_only", false) and int(o["s"]) != attic():
		return "%s belongs in the gable, at attic level, where goods are hoisted in." % en
	if o["wall"] in OUTER and not t.get("outer", true):
		return "%s is for inside walls: in an outside wall it lets in the weather." % en
	if o["wall"] == "p" and t.get("outer_only", false):
		return "%s is made for the street or the yard; inside it is heavy and dark." % en
	return ""


## What the period would say against a fixture that is allowed, or "".
func fixture_advice(f: Dictionary) -> String:
	if fixture_type(f).is_empty():
		return ""
	var b := fixture_back(f)
	var line := int(b[1]) * CELL
	for o in openings_on(int(f["s"])):
		if o["axis"] != b[0] or absf(float(o["line"]) - line) > 0.01:
			continue
		var q := opening_range(o)
		if q.x < int(b[3]) * CELL and int(b[2]) * CELL < q.y:
			return "It blocks the %s behind it." % opening_type(o).get("en", "opening").to_lower()
	return ""


## Advice against everything in the house: [{kind, index, text}].
func all_advice() -> Array:
	var out := []
	for i in openings.size():
		var a := opening_advice(openings[i])
		if a != "":
			out.append({"kind": "opening", "index": i, "text": a})
	for i in fixtures.size():
		var a := fixture_advice(fixtures[i])
		if a != "":
			out.append({"kind": "fixture", "index": i, "text": a})
	return out


func _drop_orphan_openings() -> void:
	var keep: Array[Dictionary] = []
	for o in openings:
		if o["wall"] != "p" or not partition_at(int(o["s"]), o["axis"], float(o["line"]), float(o["at"])).is_empty():
			keep.append(o)
	openings = keep


# ---------------------------------------------------------------------------
# Fixtures


func fixture_type(f: Dictionary) -> Dictionary:
	return kit.get("fixtures", {}).get(f["type"], {})


## Footprint of a fixture in cells, as a Rect2i (rotation applied).
func fixture_rect(f: Dictionary) -> Rect2i:
	var sz: Array = fixture_type(f).get("cells", [4, 4])
	var size := Vector2i(int(sz[0]), int(sz[1]))
	if int(f.get("rot", 0)) % 2 == 1:
		size = Vector2i(size.y, size.x)
	return Rect2i(f["cell"], size)


## The back edge of a fixture: [axis of the wall line, line index, first and
## last along index (exclusive)] in grid units.
func fixture_back(f: Dictionary) -> Array:
	var r := fixture_rect(f)
	match int(f.get("rot", 0)) % 4:
		1: return ["z", r.end.x, r.position.y, r.end.y]
		2: return ["x", r.end.y, r.position.x, r.end.x]
		3: return ["z", r.position.x, r.position.y, r.end.y]
	return ["x", r.position.y, r.position.x, r.end.x]


## What the wall behind a fixture is made of along its whole back: "brick"
## (outer walls and brick partitions), "timber", or "" if there's a gap.
func wall_behind(f: Dictionary) -> String:
	var b := fixture_back(f)
	var axis: String = b[0]
	var line: int = b[1]
	var outer := (axis == "x" and (line == 0 or line == nz())) or (axis == "z" and (line == 0 or line == nx()))
	if outer:
		return "brick"
	var kind := "brick"
	for k in range(int(b[2]), int(b[3])):
		var here := ""
		for w in walls_on(int(f["s"])):
			if wall_axis(w) != axis:
				continue
			var a: Vector2i = w["a"]
			var e: Vector2i = w["b"]
			if axis == "x" and a.y == line and k >= a.x and k < e.x:
				here = w["kind"]
			elif axis == "z" and a.x == line and k >= a.y and k < e.y:
				here = w["kind"]
		if here == "":
			return ""
		if here == "timber":
			kind = "timber"
	return kind


## Why a fixture can't stand where it is, or "".
func fixture_problem(f: Dictionary, ignore := -1) -> String:
	var t := fixture_type(f)
	if t.is_empty():
		return "Unknown fixture."
	var s := int(f["s"])
	var r := fixture_rect(f)
	if r.position.x < 0 or r.position.y < 0 or r.end.x > nx() or r.end.y > nz():
		return "It doesn't fit inside the house."
	if t.get("stair", false) and s >= attic():
		return "There's no floor above the attic to climb to."
	var holes := floor_holes(s)
	for i in range(r.position.x, r.end.x):
		for j in range(r.position.y, r.end.y):
			if holes.has(Vector2i(i, j)):
				return "A stair comes up through the floor here."
	for k in fixtures.size():
		var o: Dictionary = fixtures[k]
		if k == ignore or is_same(o, f) or int(o["s"]) != s:
			continue
		if fixture_rect(o).intersects(r):
			return "It runs into the %s." % fixture_type(o).get("en", "fixture").to_lower()
	var blocked := blocked_edges(s)
	for i in range(r.position.x, r.end.x):
		for j in range(r.position.y, r.end.y):
			if i > r.position.x and blocked.has(Vector3i(i, j, 0)):
				return "A wall runs through it."
			if j > r.position.y and blocked.has(Vector3i(i, j, 1)):
				return "A wall runs through it."
	var needs: String = t.get("needs", "")
	if needs != "":
		var behind := wall_behind(f)
		if behind == "":
			return "It must stand with its back to a wall."
		if needs == "brick" and behind != "brick":
			return "A fire needs a brick wall behind it, not timber."
	if t.get("stair", false):
		# The stair arrives in a room above, not inside a wall or a fixture.
		var up := s + 1
		var above := blocked_edges(up)
		for i in range(r.position.x, r.end.x):
			for j in range(r.position.y, r.end.y):
				if (i > r.position.x and above.has(Vector3i(i, j, 0))) or (j > r.position.y and above.has(Vector3i(i, j, 1))):
					return "A wall upstairs stands where the stair comes up."
		for o in fixtures:
			if int(o["s"]) == up and fixture_rect(o).intersects(r):
				return "The %s upstairs stands where the stair comes up." % fixture_type(o).get("en", "fixture").to_lower()
	return ""


## Cells on storey s with no floor because a stair rises through them.
func floor_holes(s: int) -> Dictionary:
	var out := {}
	if s == 0:
		return out
	for f in fixtures:
		if int(f["s"]) == s - 1 and fixture_type(f).get("stair", false):
			var r := fixture_rect(f)
			for i in range(r.position.x, r.end.x):
				for j in range(r.position.y, r.end.y):
					out[Vector2i(i, j)] = true
	return out


# ---------------------------------------------------------------------------
# Cells and rooms


func cell_info(s: int, c: Vector2i) -> Dictionary:
	return cells[s].get(c, {})


func set_cell(s: int, c: Vector2i, key: String, value: String) -> void:
	var d: Dictionary = cells[s].get(c, {})
	d[key] = value
	cells[s][c] = d


## Edges blocked by partitions on storey s. Keys: Vector3i(i, j, 0) for the
## edge on grid line x = i between cells (i-1, j) and (i, j); Vector3i(i, j, 1)
## for the edge on grid line z = j between (i, j-1) and (i, j).
func blocked_edges(s: int) -> Dictionary:
	var out := {}
	for w in walls_on(s):
		var a: Vector2i = w["a"]
		var b: Vector2i = w["b"]
		if wall_axis(w) == "z":
			for j in range(a.y, b.y):
				out[Vector3i(a.x, j, 0)] = true
		else:
			for i in range(a.x, b.x):
				out[Vector3i(i, a.y, 1)] = true
	return out


## Rooms on storey s: regions of cells closed off by walls. Each is
## {"cells": Array[Vector2i], "area", "bounds": Rect2i (cells), "rect": bool
## (fills its bounds), "use", "floor", "wall"}. Uses and finishes are the
## most common among the room's cells.
## A room's key, as furniture is kept under: "s:x,y,w,h" of its bounds.
static func room_key(rm: Dictionary) -> String:
	var b: Rect2i = rm["bounds"]
	return "%d:%d,%d,%d,%d" % [int(rm["s"]), b.position.x, b.position.y, b.size.x, b.size.y]


func rooms(s: int) -> Array[Dictionary]:
	var blocked := blocked_edges(s)
	var seen := {}
	var out: Array[Dictionary] = []
	for j in nz():
		for i in nx():
			var start := Vector2i(i, j)
			if seen.has(start):
				continue
			var region: Array[Vector2i] = []
			var stack: Array[Vector2i] = [start]
			seen[start] = true
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				region.append(c)
				for step in [[Vector2i(1, 0), Vector3i(c.x + 1, c.y, 0)], [Vector2i(-1, 0), Vector3i(c.x, c.y, 0)],
						[Vector2i(0, 1), Vector3i(c.x, c.y + 1, 1)], [Vector2i(0, -1), Vector3i(c.x, c.y, 1)]]:
					var n: Vector2i = c + step[0]
					if n.x < 0 or n.y < 0 or n.x >= nx() or n.y >= nz() or seen.has(n) or blocked.has(step[1]):
						continue
					seen[n] = true
					stack.append(n)
			out.append(_room_record(s, region))
	return out


func _room_record(s: int, region: Array[Vector2i]) -> Dictionary:
	var lo := region[0]
	var hi := region[0]
	var votes := {"use": {}, "floor": {}, "wall": {}}
	for c in region:
		lo = _vmin(lo, c)
		hi = _vmax(hi, c)
		var info := cell_info(s, c)
		for k in votes:
			var v: String = info.get(k, "")
			votes[k][v] = int(votes[k].get(v, 0)) + 1
	var bounds := Rect2i(lo, hi - lo + Vector2i.ONE)
	var rec := {"s": s, "cells": region, "area": region.size() * CELL * CELL, "bounds": bounds,
		"rect": region.size() == bounds.size.x * bounds.size.y}
	for k in votes:
		var best := ""
		var n := -1
		for v in votes[k]:
			if int(votes[k][v]) > n:
				best = v
				n = int(votes[k][v])
		rec[k] = best
	return rec


## The room on storey s containing cell c (from a rooms() list).
static func room_of(rooms_list: Array[Dictionary], c: Vector2i) -> int:
	for i in rooms_list.size():
		if c in rooms_list[i]["cells"]:
			return i
	return -1


## The cells on either side of an opening: [inside or first, other side] (the
## outer side of an outer wall is Vector2i(-1, -1)).
func opening_cells(o: Dictionary) -> Array[Vector2i]:
	var at := float(o["at"])
	var line := float(o["line"])
	var outside := Vector2i(-1, -1)
	if o["axis"] == "x":
		var i := clampi(floori(at / CELL), 0, nx() - 1)
		var j := roundi(line / CELL)
		match o["wall"]:
			"front": return [Vector2i(i, 0), outside]
			"back": return [Vector2i(i, nz() - 1), outside]
		return [Vector2i(i, j - 1), Vector2i(i, j)]
	var jj := clampi(floori(at / CELL), 0, nz() - 1)
	var ii := roundi(line / CELL)
	match o["wall"]:
		"left": return [Vector2i(0, jj), outside]
		"right": return [Vector2i(nx() - 1, jj), outside]
	return [Vector2i(ii - 1, jj), Vector2i(ii, jj)]


# ---------------------------------------------------------------------------
# Saving


## The usual plan for a house like this one. A house file may carry its own
## (a narrow craftsman's house was not laid out like a merchant's); otherwise
## the kit's period plan.
func period_plan() -> Dictionary:
	return plan if not plan.is_empty() else kit.get("period_plan", {})


func to_dict() -> Dictionary:
	var ws := []
	for w in walls:
		ws.append({"s": w["s"], "a": [w["a"].x, w["a"].y], "b": [w["b"].x, w["b"].y], "kind": w["kind"]})
	var fs := []
	for f in fixtures:
		fs.append({"s": f["s"], "type": f["type"], "cell": [f["cell"].x, f["cell"].y], "rot": f.get("rot", 0)})
	var cs := []
	for s in cells.size():
		var layer := {}
		for c in cells[s]:
			layer["%d,%d" % [c.x, c.y]] = cells[s][c]
		cs.append(layer)
	return {"width": width, "depth": depth, "storeys": storeys, "walls": ws, "openings": openings,
		"fixtures": fs, "cells": cs, "facade": facade, "roof_pitch": roof_pitch, "plan": plan, "furniture": furniture.duplicate(true)}


static func from_dict(d: Dictionary, kit_data: Dictionary) -> HouseData:
	var h := HouseData.new()
	h.kit = kit_data
	h.apply_dict(d)
	return h


## Replace this house's contents with a saved one (keeps the object, so
## views holding it stay valid: undo uses this).
func apply_dict(d: Dictionary) -> void:
	var h := self
	h.storeys.clear()
	h.walls.clear()
	h.openings.clear()
	h.fixtures.clear()
	h.cells.clear()
	h.width = float(d.get("width", 6.0))
	h.depth = float(d.get("depth", 11.0))
	h.roof_pitch = float(d.get("roof_pitch", 55.0))
	h.furniture = (d.get("furniture", {}) as Dictionary).duplicate(true)
	for st in d["storeys"]:
		h.storeys.append({"name": st["name"], "height": float(st["height"])})
	for w in d.get("walls", []):
		h.walls.append({"s": int(w["s"]), "a": Vector2i(int(w["a"][0]), int(w["a"][1])),
			"b": Vector2i(int(w["b"][0]), int(w["b"][1])), "kind": w.get("kind", "timber")})
	for o in d.get("openings", []):
		h.openings.append({"s": int(o["s"]), "type": o["type"], "wall": o["wall"], "axis": o["axis"],
			"line": float(o["line"]), "at": float(o["at"])})
	for f in d.get("fixtures", []):
		h.fixtures.append({"s": int(f["s"]), "type": f["type"], "cell": Vector2i(int(f["cell"][0]), int(f["cell"][1])),
			"rot": int(f.get("rot", 0))})
	h.facade = d.get("facade", h.facade).duplicate()
	h.plan = d.get("plan", {}).duplicate(true)
	var cs: Array = d.get("cells", [])
	for s in h.storeys.size():
		var layer := {}
		if s < cs.size():
			for key in cs[s]:
				var parts: PackedStringArray = String(key).split(",")
				layer[Vector2i(int(parts[0]), int(parts[1]))] = (cs[s][key] as Dictionary).duplicate()
		h.cells.append(layer)
	# Region paints ("fill") fill every cell of a rectangle in one entry.
	for p in d.get("paint", []):
		var r: Array = p["rect"]
		for i in range(int(r[0]), int(r[2])):
			for j in range(int(r[1]), int(r[3])):
				for k in ["floor", "wall", "use"]:
					if p.has(k):
						h.set_cell(int(p["s"]), Vector2i(i, j), k, p[k])


static func load_file(path: String, kit_data: Dictionary) -> HouseData:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_dict(d, kit_data)
