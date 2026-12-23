class_name RegionHouses
extends Node3D
## The houses that stand at an address (RegionSites.ADDRESSES), drawn from
## their data (HouseData, through the same HouseView as build mode) instead
## of a kit model, so the work done on them shows on their street: the
## gable, windows and door chosen in build mode stand on the quay after.
## Past KIT_RANGE the kit's stand-in takes over, as for the other houses.
##
## A house's frame puts HouseView's origin (the front's left corner, the
## house running back along +z) on the site: the front where the kit
## house's front was, facing the street.

## How near the front door (m) E opens the house.
const DOOR_REACH := 3.0
## How near (m) the front door swings open for you, and how far it swings.
const DOOR_OPEN_AT := 2.6
const DOOR_SWING := -1.75
## How near the foot or head of a stair (m) E takes it.
const STAIR_REACH := 1.3
## Indoors the camera comes in close, and the walker narrows a little, so
## the 1 m doors and the stair corners let you by.
const ARM_INSIDE := 2.4
const RADIUS_INSIDE := 0.3

var sites: RegionSites
var props: RegionProps
var career: Career
## Shared with build mode, so the models load once.
var mats := LookMaterials.new()
var cat := Catalogue.load_file("res://data/catalogue_1660.json")
## The walker, for the doors and the camera indoors (unset in tests).
var player: Player
var _views := {}  # address -> {"house": HouseView, "far": MeshInstance3D, "shut": CollisionShape3D}
var _frames := {}
var _arm_out := -1.0
var _radius_out := -1.0


func setup(p_sites: RegionSites, p_props: RegionProps, p_career: Career, terrain: TerrainWorld = null) -> void:
	sites = p_sites
	props = p_props
	career = p_career
	mats.style = "region"
	for id: String in sites.addresses:
		rebuild(id)
		# No digging under a house, and no grass coming up through its floor.
		if terrain != null:
			terrain.lock_rect(footprint(id))


## The ground a house stands on, as an x/z rect round its (slightly turned)
## walls.
func footprint(id: String) -> Rect2:
	var fr := frame(id)
	var s := sites.address(id)
	var size: Vector3 = (s["scale"] as Vector3) * Vector3(6.0, 1.0, 9.0)
	var r := Rect2(Vector2(fr.origin.x, fr.origin.z), Vector2.ZERO)
	for c: Vector3 in [Vector3(0, 0, -HouseData.FRONT_T), Vector3(size.x, 0, -HouseData.FRONT_T), Vector3(0, 0, size.z + HouseData.BACK_T), Vector3(size.x, 0, size.z + HouseData.BACK_T)]:
		var w := fr * c
		r = r.expand(Vector2(w.x, w.z))
	return r


## The house-local frame of an address in the world. The ground floor lies
## just over the highest ground under the house, so no grass comes up
## through its boards.
func frame(id: String) -> Transform3D:
	if _frames.has(id):
		return _frames[id]
	var s := sites.address(id)
	var d: Vector2 = s["dir"]
	var size: Vector3 = (s["scale"] as Vector3) * Vector3(6.0, 1.0, 9.0)
	var b := Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP)
	var p: Vector2 = s["pos"]
	var fr := Transform3D(b, Vector3(p.x, 0.0, p.y)) * Transform3D(Basis.IDENTITY, Vector3(-size.x * 0.5, 0.0, -size.z * 0.5))
	var y := props.site_transform(s).origin.y
	for i in 7:
		for j in 12:
			var q := fr * Vector3(size.x * i / 6.0, 0.0, size.z * j / 11.0)
			y = maxf(y, props.ground.sample(q.x, q.z).x)
	fr.origin.y = y + 0.05
	_frames[id] = fr
	return fr


## Where the front door is: on the street, before it. Cached: building the
## house from its data is far too slow to do each frame (the HUD asks).
func door(id: String) -> Vector3:
	if not _doors.has(id):
		_doors[id] = _door(id)
	return _doors[id]


var _doors := {}
## address -> stairs(id), drawn once per build of the house.
var _stairs := {}


func _door(id: String) -> Vector3:
	var house: HouseData = _views[id]["house"].house if _views.has(id) else (career.house_at(id) if career != null else null)
	var x := house.width * 0.5 if house != null else 3.0
	if house != null:
		for o: Dictionary in house.openings:
			if int(o["s"]) == 0 and o["wall"] == "front" and house.opening_type(o).get("kind", "") == "door":
				x = float(o["at"])
				break
	return frame(id) * Vector3(x, 0.0, -1.2)


## The address whose front door p is at, or "".
func door_near(p: Vector3) -> String:
	if inside(p) != "":
		return ""
	for id: String in sites.addresses:
		var d := door(id)
		if Vector2(d.x, d.z).distance_to(Vector2(p.x, p.z)) < DOOR_REACH:
			return id
	return ""


## Draws the house at an address as it stands now (after a job, as left).
func rebuild(id: String) -> void:
	_doors.erase(id)
	_stairs.erase(id)
	if _views.has(id):
		for n: Node in _views[id].values():
			n.queue_free()
		_views.erase(id)
	var house := career.house_at(id) if career != null else null
	if house == null:
		return
	var hv := HouseView.new(house, mats)
	hv.name = "House_" + id
	hv.exterior = true
	hv.street = false
	hv.transform = frame(id)
	add_child(hv)
	hv.build()
	_furnish(hv)
	for g in hv.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = RegionProps.KIT_RANGE
	var shut := _collision(hv)
	var far := MeshInstance3D.new()
	far.name = "Far_" + id
	far.mesh = RegionModels.stand_in("house")
	far.material_override = RegionModels.material()
	far.transform = props.site_transform(sites.address(id))
	far.visibility_range_begin = RegionProps.KIT_RANGE
	add_child(far)
	_views[id] = {"house": hv, "far": far, "shut": shut}


## Hides an address's street house while build mode stands in its place.
func set_shown(id: String, on: bool) -> void:
	if _views.has(id):
		(_views[id]["house"] as Node3D).visible = on


func view(id: String) -> HouseView:
	return _views[id]["house"] if _views.has(id) else null


## The furniture kept with the house, in its rooms, as build mode left it.
func _furnish(hv: HouseView) -> void:
	var house := hv.house
	for key: String in house.furniture:
		var f: Dictionary = house.furniture[key]
		for rm in house.rooms(int(f["s"])):
			if not rm["rect"] or HouseData.room_key(rm) != key:
				continue
			var spec := RoomSpec.from_house(house, rm)
			if spec == null:
				break
			var rs := RoomState.new(spec, cat)
			var fv := FurnitureView.new(rs, mats, HouseView.props)
			fv.name = "Furniture_" + key.replace(":", "_").replace(",", "_")
			fv.position = spec.origin
			hv.add_child(fv)
			rs.load_array(f["pieces"])
			break


## The house solid as drawn: every wall, floor, window, stair and roof, so
## you walk in at the door and about the rooms. The door leaves are left out
## (they swing); a slab in the front door stands for it while it's shut,
## and is returned.
func _collision(hv: HouseView) -> CollisionShape3D:
	var body := StaticBody3D.new()
	body.name = "Body"
	hv.add_child(body)
	var leaves: Array = []
	for d: Dictionary in hv.doors:
		leaves.append(d["hinge"])
	var inv := hv.global_transform.affine_inverse()
	for m in hv.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null or _under(mi, leaves):
			continue
		var faces := mi.mesh.get_faces()
		if faces.is_empty():
			continue
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.transform = inv * mi.global_transform
		body.add_child(cs)
	var shut: CollisionShape3D = null
	for d: Dictionary in hv.doors:
		if d["wall"] != "front":
			continue
		var r: Vector2 = d["range"]
		var y: Vector2 = d["y"]
		var box := BoxShape3D.new()
		box.size = Vector3(r.y - r.x, y.y - y.x, HouseData.FRONT_T)
		shut = CollisionShape3D.new()
		shut.name = "Shut"
		shut.shape = box
		shut.position = Vector3((r.x + r.y) * 0.5, (y.x + y.y) * 0.5, -HouseData.FRONT_T * 0.5)
		body.add_child(shut)
	return shut


static func _under(n: Node, parents: Array) -> bool:
	var p := n.get_parent()
	while p != null:
		if p in parents:
			return true
		p = p.get_parent()
	return false


## Whether you may walk in: the house you're working on, or one you've
## done. A stranger's front door stays shut; you knock.
func may_enter(id: String) -> bool:
	if career == null:
		return false
	return career.job.get("address", "") == id or career.houses.has(id)


## The address whose house p stands in (within its walls), or "".
func inside(p: Vector3, margin := 0.0) -> String:
	for id: String in _views:
		var hv: HouseView = _views[id]["house"]
		var l := frame(id).affine_inverse() * p
		if l.x > -margin and l.x < hv.house.width + margin and l.z > -margin and l.z < hv.house.depth + margin and l.y > -1.0:
			return id
	return ""


## Which storey of the house at id p is on.
func storey_at(id: String, p: Vector3) -> int:
	var house := view(id).house
	var y := (frame(id).affine_inverse() * p).y
	var s := 0
	for k in house.storey_count():
		if y >= house.base_y(k) - 0.3:
			s = k
	return s


## The stairs of the house at id: {"s": the storey it climbs from, "type",
## "foot", "head": world points to stand at below and above, "path": the
## line your feet follow from foot to head, over every tread}.
func stairs(id: String) -> Array:
	if _stairs.has(id) and view(id) == _stairs[id][0]:
		return _stairs[id][1]
	var out: Array = []
	var hv := view(id)
	if hv == null:
		return out
	var house := hv.house
	var fr := frame(id)
	for f: Dictionary in house.fixtures:
		if not house.fixture_type(f).get("stair", false):
			continue
		var s := int(f["s"])
		if s + 1 >= house.storey_count():
			continue
		var r := house.fixture_rect(f)
		var treads := _treads(hv, f)
		var foot := Vector3.INF
		var head := Vector3.INF
		if f["type"] == "steektrap":
			# Climbed along v: in at v = 0, out past the far end above.
			var sz: Array = house.fixture_type(f).get("cells", [4, 4])
			var w := float(sz[0]) * HouseData.CELL
			var d := float(sz[1]) * HouseData.CELL
			var a := hv.fixture_point(f, w * 0.5, 0.0, -0.5)
			var b := hv.fixture_point(f, w * 0.5, 0.0, d + 0.5)
			if _free(house, s, Vector2(a.x, a.z), f):
				foot = a
			if _free(house, s + 1, Vector2(b.x, b.z), f):
				head = Vector3(b.x, house.base_y(s + 1), b.z)
		if foot == Vector3.INF:
			foot = _beside(house, s, r, f, treads[0])
		if head == Vector3.INF:
			head = _beside(house, s + 1, r, f, treads[-1])
		if foot == Vector3.INF or head == Vector3.INF:
			continue
		var path := PackedVector3Array([fr * foot])
		for t: Vector3 in treads:
			path.append(fr * t)
		path.append(fr * head)
		out.append({"s": s, "type": f["type"], "foot": fr * foot, "head": fr * head, "path": path})
	_stairs[id] = [hv, out]
	return out


## Where your feet go on each tread of a stair, bottom to top, in the
## house's frame (as HouseView draws them).
func _treads(hv: HouseView, f: Dictionary) -> Array:
	var house := hv.house
	var s := int(f["s"])
	var rise := house.height_of(s)
	var sz: Array = house.fixture_type(f).get("cells", [4, 4])
	var w := float(sz[0]) * HouseData.CELL
	var d := float(sz[1]) * HouseData.CELL
	var out: Array = []
	if f["type"] == "spiltrap":
		var n := 16
		var centre := hv.fixture_point(f, w * 0.5, 0.0, w * 0.5)
		for k in n:
			var a := TAU * 0.85 * float(k) / n
			out.append(centre + Vector3(cos(a), 0, sin(a)) * w * 0.3 + Vector3(0, rise * float(k + 1) / n, 0))
	else:
		var n := 14
		var run := d - 0.25
		for k in n:
			out.append(hv.fixture_point(f, w * 0.5, rise * float(k + 1) / n, run * float(k) / n + 0.14))
	return out


## A free spot on storey s just beside a fixture's footprint, the nearest
## to `near` (on the plan), or INF.
func _beside(house: HouseData, s: int, r: Rect2i, f: Dictionary, near := Vector3.INF) -> Vector3:
	var c := HouseData.CELL
	var lo := Vector2(r.position) * c
	var hi := Vector2(r.end) * c
	var mid := (lo + hi) * 0.5
	var off := 0.5
	var best := Vector3.INF
	var bd := INF
	for p: Vector2 in [Vector2(hi.x + off, mid.y), Vector2(mid.x, lo.y - off), Vector2(mid.x, hi.y + off), Vector2(lo.x - off, mid.y)]:
		if not _free(house, s, p, f):
			continue
		var dd := 0.0 if near == Vector3.INF else p.distance_to(Vector2(near.x, near.z))
		if dd < bd:
			bd = dd
			best = Vector3(p.x, house.base_y(s), p.y)
		if near == Vector3.INF:
			break
	return best


## The stairs' paths in the house p is in or at (Player walks them).
func stair_paths(p: Vector3) -> Array:
	var id := inside(p, 0.6)
	if id == "":
		return []
	return stairs(id).map(func(st): return st["path"])


## Whether a walker can stand at p on storey s: inside the outer walls, off
## the partitions, the other fixtures and any hole in the floor.
func _free(house: HouseData, s: int, p: Vector2, skip: Dictionary) -> bool:
	var m := 0.4
	if p.x < m or p.y < m or p.x > house.width - m or p.y > house.depth - m:
		return false
	for w in house.walls_on(s):
		var a := HouseData.pt(w["a"])
		var b := HouseData.pt(w["b"])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if q.distance_to(p) < m:
			return false
	var c := HouseData.CELL
	for f: Dictionary in house.fixtures:
		if int(f["s"]) != s or f == skip:
			continue
		var r := house.fixture_rect(f)
		if Rect2(Vector2(r.position) * c, Vector2(r.size) * c).grow(0.3).has_point(p):
			return false
	var cell := Vector2i(floori(p.x / c), floori(p.y / c))
	return not house.floor_holes(s).has(cell)


## The stair at hand: {"id", "to": where it takes you, "up": bool}, or {}.
func stair_near(p: Vector3) -> Dictionary:
	var id := inside(p)
	if id == "":
		return {}
	for st: Dictionary in stairs(id):
		for end: String in ["foot", "head"]:
			var q: Vector3 = st[end]
			if absf(q.y - p.y) < 1.0 and Vector2(q.x, q.z).distance_to(Vector2(p.x, p.z)) < STAIR_REACH:
				return {"id": id, "to": st["head"] if end == "foot" else st["foot"], "up": end == "foot"}
	return {}


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("houses", t)


func _tick(delta: float) -> void:
	if player == null or not player.is_inside_tree():
		return
	var p := player.global_position
	for id: String in _views:
		var hv: HouseView = _views[id]["house"]
		var shut: CollisionShape3D = _views[id]["shut"]
		var open := false
		if may_enter(id):
			for d: Dictionary in hv.doors:
				if d["wall"] != "front":
					continue
				var r: Vector2 = d["range"]
				var at: Vector3 = hv.global_transform * Vector3((r.x + r.y) * 0.5, 0.0, 0.0)
				open = open or Vector2(at.x, at.z).distance_to(Vector2(p.x, p.z)) < DOOR_OPEN_AT and absf(at.y - p.y) < 2.0
		if shut != null:
			shut.disabled = open
		for d: Dictionary in hv.doors:
			if d["wall"] != "front":
				continue
			var hinge: Node3D = d["hinge"]
			hinge.rotation.y = move_toward(hinge.rotation.y, DOOR_SWING if open else 0.0, delta * 2.5)
	_fit_walker(inside(p, 0.8) != "")


## Close camera and a narrower walker indoors; as before outside.
func _fit_walker(indoors: bool) -> void:
	var shape := player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var cap := shape.shape as CapsuleShape3D if shape != null else null
	if _arm_out < 0.0:
		_arm_out = player.spring_arm.spring_length
		_radius_out = cap.radius if cap != null else 0.4
	player.spring_arm.spring_length = move_toward(player.spring_arm.spring_length, ARM_INSIDE if indoors else _arm_out, 0.15)
	if cap != null:
		cap.radius = RADIUS_INSIDE if indoors else _radius_out
