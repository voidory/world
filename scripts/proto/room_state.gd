class_name RoomState
extends RefCounted
## What stands in a room: the placed pieces, where, and what they rest on.
## Pure data with the placement rules, so it can be tested without a scene.
##
## A piece: {uid, id, pos: Vector3 (room space), rot: float (about y), host:
## uid of the piece it rests on or -1, wall: wall name for hung pieces}.
## Floor pieces have pos.y = 0; hung pieces have pos on the wall surface at
## the centre of the piece; pieces on a host have pos at the base of the piece.

signal changed

var spec: RoomSpec
var cat: Catalogue
var budget := 0.0
var pieces: Array[Dictionary] = []
var _next_uid := 1


func _init(room: RoomSpec, catalogue: Catalogue, purse := 0.0) -> void:
	spec = room
	cat = catalogue
	budget = purse


## The pieces as plain data (for saving with the house).
func to_array() -> Array:
	var out := []
	for p in pieces:
		var v: Vector3 = p["pos"]
		out.append({"uid": p["uid"], "id": p["id"], "pos": [v.x, v.y, v.z], "rot": p["rot"], "host": p["host"], "wall": p["wall"]})
	return out


## Puts back saved pieces as they stood, without the placement rules (they
## were met when placed), skipping any the catalogue no longer has.
func load_array(arr: Array) -> void:
	pieces.clear()
	for d: Dictionary in arr:
		if cat.get_item(d["id"]).is_empty():
			continue
		var a: Array = d["pos"]
		pieces.append({"uid": int(d["uid"]), "id": d["id"], "pos": Vector3(a[0], a[1], a[2]), "rot": float(d["rot"]),
			"host": int(d["host"]), "wall": String(d["wall"])})
		_next_uid = maxi(_next_uid, int(d["uid"]) + 1)
	changed.emit()


func spent() -> float:
	var s := 0.0
	for p in pieces:
		s += cat.get_item(p["id"])["price"]
	return s


func get_piece(uid: int) -> Dictionary:
	for p in pieces:
		if p["uid"] == uid:
			return p
	return {}


func item_of(p: Dictionary) -> Dictionary:
	return cat.get_item(p["id"])


func children_of(uid: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in pieces:
		if p["host"] == uid:
			out.append(p)
	return out


## Place a piece; returns its uid, or -1 with the reason in last_error.
var last_error := ""


func add(id: String, pos: Vector3, rot := 0.0, host := -1, wall := "") -> int:
	last_error = can_place(id, pos, rot, host, wall)
	if last_error != "":
		return -1
	var p := {"uid": _next_uid, "id": id, "pos": pos, "rot": rot, "host": host, "wall": wall}
	_next_uid += 1
	pieces.append(p)
	changed.emit()
	return p["uid"]


## Remove a piece and everything resting on it. Returns the refund.
func remove(uid: int) -> float:
	var refund := 0.0
	for c in children_of(uid):
		refund += remove(c["uid"])
	for i in pieces.size():
		if pieces[i]["uid"] == uid:
			refund += item_of(pieces[i])["price"]
			pieces.remove_at(i)
			break
	changed.emit()
	return refund


## Move a piece (and what rests on it, keeping their offsets).
func move(uid: int, pos: Vector3, rot: float, host := -1, wall := "") -> bool:
	var p := get_piece(uid)
	if p.is_empty():
		return false
	last_error = can_place(p["id"], pos, rot, host, wall, uid)
	if last_error != "":
		return false
	var old_pos: Vector3 = p["pos"]
	var old_rot: float = p["rot"]
	p["pos"] = pos
	p["rot"] = rot
	p["host"] = host
	p["wall"] = wall
	for c in children_of(uid):
		var local: Vector3 = (c["pos"] - old_pos).rotated(Vector3.UP, -old_rot)
		c["pos"] = pos + local.rotated(Vector3.UP, rot)
		c["rot"] = c["rot"] - old_rot + rot
	changed.emit()
	return true


# -- placement rules -------------------------------------------------------

## Empty string if the piece may go there, otherwise a reason in plain words
## (shown to the player; some reasons teach the period). Only what can't be
## done is refused here; what the period simply didn't do is `advice`.
func can_place(id: String, pos: Vector3, rot: float, host := -1, wall := "", ignore := -1) -> String:
	var it := cat.get_item(id)
	if it.is_empty():
		return "Unknown piece."
	var moving := ignore >= 0
	if not moving and spent() + it["price"] > budget + 0.001:
		return "That would go over the client's budget."
	match it["placement"]:
		"floor":
			return _check_floor(it, pos, rot, ignore)
		"wall":
			return _check_wall(it, pos, wall, ignore)
		"ceiling":
			return _check_ceiling(it, pos, ignore)
		"top":
			if host < 0:
				return _check_loose(it, pos, rot)
			return _check_top(it, pos, host, ignore)
		"table_cover":
			if host < 0:
				return _check_loose(it, pos, rot)
			var h := get_piece(host)
			if h.is_empty() or item_of(h)["kind"] != "table":
				return "A table carpet goes on a table, or on the floor."
			for c in children_of(host):
				if item_of(c)["kind"] == "carpet" and c["uid"] != ignore:
					return "This table already has its carpet."
			return ""
		"seat":
			if host < 0:
				return _check_loose(it, pos, rot)
			var h := get_piece(host)
			if h.is_empty() or not item_of(h)["kind"] in ["chair", "bench"]:
				return "A cushion goes on a seat, or on the floor."
			var n := 0
			for c in children_of(host):
				if item_of(c)["kind"] == "cushion" and c["uid"] != ignore:
					n += 1
			if n >= int(item_of(h).get("seats", 1)):
				return "That seat already has its cushion."
			return ""
	return "Can't be placed."


## What the period would say against a placement that is allowed: "" if
## nothing. Shown as a cue while placing, and remarked on by the client.
func advice(id: String, pos: Vector3, rot: float, host := -1, wall := "", ignore := -1) -> String:
	var it := cat.get_item(id)
	if it.is_empty():
		return ""
	match it["placement"]:
		"floor":
			var fp := footprint(id, pos, rot)
			for o in spec.openings:
				if o["kind"] == "door" and Geometry2D.intersect_polygons(fp, _door_zone(o)).size() > 0:
					return "It stands in the way of the door."
			if it["size_v"].y > 1.3:
				for w in spec.windows():
					if Geometry2D.intersect_polygons(fp, _window_zone(w)).size() > 0:
						return "It stands in front of a window and darkens the room."
		"ceiling":
			if not spec.floor_rect().grow(-0.6).has_point(Vector2(pos.x, pos.z)):
				return "A crown usually hung clear of the walls, over the table or the middle of the room."
			for p in pieces:
				if p["uid"] != ignore and item_of(p)["placement"] == "ceiling":
					if Vector2(p["pos"].x - pos.x, p["pos"].z - pos.z).length() < 1.2:
						return "Two crowns so close together crowd the room."
		"table_cover":
			if host < 0:
				return "Turkish carpets lay on tables in Dutch homes, not on floors: too precious to walk on."
			if item_of(get_piece(host))["size_v"].x < it["size_v"].x * 0.75:
				return "This table is small for the carpet: it trails on the floor."
		"seat":
			if host < 0:
				return "A cushion belongs on a chair or a bench; on the floor it looks forgotten."
		"top":
			if host < 0:
				return "Usually set on a table, a cupboard or a chest, not on the floor."
	return ""


## Advice against each placed piece: [{uid, id, text}], for the client's remarks.
func all_advice() -> Array:
	var out := []
	for p in pieces:
		var a := advice(p["id"], p["pos"], p["rot"], p["host"], p["wall"], p["uid"])
		if a != "":
			out.append({"uid": p["uid"], "id": p["id"], "text": a})
	return out


## A piece that normally rests on another, put on the floor instead: it only
## has to be inside the room and clear of the fixtures.
func _check_loose(it: Dictionary, pos: Vector3, rot: float) -> String:
	var fp := footprint(it["id"], pos, rot)
	var room := spec.floor_rect().grow(0.001)
	for c in fp:
		if not room.has_point(c):
			return "It doesn't fit there: it would go into the wall."
	for f in spec.fixtures:
		if Geometry2D.intersect_polygons(fp, _rect_poly(f["rect"])).size() > 0:
			return "The %s is in the way." % f["name"]
	return ""


## The floor footprint of a piece as four corners (x, z).
func footprint(id: String, pos: Vector3, rot: float, grow := 0.0) -> PackedVector2Array:
	var s: Vector3 = cat.get_item(id)["size_v"]
	var hx := s.x * 0.5 + grow
	var hz := s.z * 0.5 + grow
	var out := PackedVector2Array()
	for c in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
		out.append(Vector2(pos.x, pos.z) + c.rotated(-rot))
	return out


func _check_floor(it: Dictionary, pos: Vector3, rot: float, ignore: int) -> String:
	var fp := footprint(it["id"], pos, rot)
	var room := spec.floor_rect().grow(0.001)
	for c in fp:
		if not room.has_point(c):
			return "It doesn't fit there: it would go into the wall."
	for f in spec.fixtures:
		if Geometry2D.intersect_polygons(fp, _rect_poly(f["rect"])).size() > 0:
			return "The %s is in the way." % f["name"]
	for p in pieces:
		if p["uid"] == ignore or item_of(p)["placement"] != "floor":
			continue
		if Geometry2D.intersect_polygons(fp, footprint(p["id"], p["pos"], p["rot"])).size() > 0:
			return "There's already the %s there." % item_of(p)["en"].to_lower()
	return ""


func _check_wall(it: Dictionary, pos: Vector3, wall: String, ignore: int) -> String:
	if wall == "":
		return "Pictures hang on a wall."
	var s: Vector3 = it["size_v"]
	var along := _along(wall, pos)
	var lo := along - s.x * 0.5
	var hi := along + s.x * 0.5
	if wall == "hood":
		var hood := hood_span()
		if lo < hood.x or hi > hood.y or pos.y - s.y * 0.5 < hood_bottom() or pos.y + s.y * 0.5 > spec.height - 0.05:
			return "It doesn't fit on the chimney breast."
	else:
		if lo < 0.05 or hi > spec.wall_length(wall) - 0.05:
			return "It runs into the corner."
		if pos.y - s.y * 0.5 < 0.3 or pos.y + s.y * 0.5 > spec.height - 0.05:
			return "It doesn't fit at that height."
		for k in 5:
			var a := lerpf(lo, hi, k / 4.0)
			for y in [pos.y - s.y * 0.5, pos.y, pos.y + s.y * 0.5]:
				if spec.in_opening(wall, a, y):
					return "There's a window or door there."
		if wall == spec.fixture("fireplace").get("wall", ""):
			var hood := hood_span()
			if hi > hood.x - 0.02 and lo < hood.y + 0.02:
				return "The chimney breast is in front of that wall."
	for p in pieces:
		if p["uid"] == ignore or p["wall"] != wall:
			continue
		var ps: Vector3 = item_of(p)["size_v"]
		var pa := _along(wall, p["pos"])
		if absf(pa - along) < (ps.x + s.x) * 0.5 + 0.03 and absf(p["pos"].y - pos.y) < (ps.y + s.y) * 0.5 + 0.03:
			return "It would overlap the %s." % item_of(p)["en"].to_lower()
	return ""


func _check_ceiling(it: Dictionary, pos: Vector3, ignore: int) -> String:
	if not spec.floor_rect().grow(-0.4).has_point(Vector2(pos.x, pos.z)):
		return "It would hit the wall."
	for p in pieces:
		if p["uid"] != ignore and item_of(p)["placement"] == "ceiling":
			if Vector2(p["pos"].x - pos.x, p["pos"].z - pos.z).length() < 0.8:
				return "It would tangle with the other crown."
	return ""


func _check_top(it: Dictionary, pos: Vector3, host: int, ignore: int) -> String:
	var h := get_piece(host)
	if h.is_empty() or not item_of(h).has("surface"):
		return "Set it on a table, a cupboard or a chest."
	var top := footprint(h["id"], h["pos"], h["rot"], -0.03)
	if not Geometry2D.is_point_in_polygon(Vector2(pos.x, pos.z), top):
		return "It would fall off the edge."
	var r: float = maxf(it["size_v"].x, it["size_v"].z) * 0.5
	for c in children_of(host):
		if c["uid"] == ignore or item_of(c)["placement"] != "top":
			continue
		var cr: float = maxf(item_of(c)["size_v"].x, item_of(c)["size_v"].z) * 0.5
		if Vector2(c["pos"].x - pos.x, c["pos"].z - pos.z).length() < (r + cr) * 0.8:
			return "Something is already standing there."
	return ""


## Height of a host's top surface (on a table with a carpet, a little more).
func surface_height(host: int) -> float:
	var h := get_piece(host)
	var y: float = item_of(h).get("surface", 0.0)
	for c in children_of(host):
		if item_of(c)["kind"] == "carpet":
			y += 0.015
	return y


func _along(wall: String, pos: Vector3) -> float:
	return pos.x if wall in ["street", "back"] else pos.z


## The chimney breast (hood) of the fireplace, as a hanging surface: its
## span along its wall and its lower edge.
func hood_span() -> Vector2:
	return spec.fixture("fireplace").get("hood", Vector2.ZERO)


func hood_bottom() -> float:
	return spec.fixture("fireplace").get("hood_y", 1.75)


static func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


## The floor strip in front of a window.
func _window_zone(o: Dictionary) -> PackedVector2Array:
	var a: float = o["a"]
	var b: float = o["b"]
	match o["wall"]:
		"street":
			return _rect_poly(Rect2(a, 0.0, b - a, 0.5))
		"back":
			return _rect_poly(Rect2(a, spec.depth - 0.5, b - a, 0.5))
		"left":
			return _rect_poly(Rect2(0.0, a, 0.5, b - a))
		_:
			return _rect_poly(Rect2(spec.width - 0.5, a, 0.5, b - a))


## The floor in front of a door that must stay clear for it to open.
func _door_zone(o: Dictionary) -> PackedVector2Array:
	var a: float = o["a"]
	var b: float = o["b"]
	match o["wall"]:
		"street":
			return _rect_poly(Rect2(a, 0.0, b - a, 0.9))
		"back":
			return _rect_poly(Rect2(a, spec.depth - 0.9, b - a, 0.9))
		"left":
			return _rect_poly(Rect2(0.0, a, 0.9, b - a))
		_:
			return _rect_poly(Rect2(spec.width - 0.9, a, 0.9, b - a))
