class_name RegionProps
extends Node3D
## Puts the region's sites (RegionSites) into the world: the near ones
## streamed in cells round the player as multimeshes with box collision,
## the landmarks (mills, churches, gates, towers) always there, so they
## stand on the skyline from kilometres off. Mill sails turn.

const CELL := 128.0

@export var focus: Node3D
@export var near_radius := 480.0
@export var cells_per_frame := 2

var ground: RegionGround
var terrain: TerrainWorld
var _cells := {}  # Vector2i -> Array[int] (site indices)
var _loaded := {}  # Vector2i -> Node3D
var _sails: Array[Node3D] = []
var _landmarks: Node3D
var _check := 0.0


func setup(p_ground: RegionGround, p_terrain: TerrainWorld) -> void:
	ground = p_ground
	terrain = p_terrain
	var list := ground.sites.list
	_landmarks = Node3D.new()
	_landmarks.name = "Landmarks"
	add_child(_landmarks)
	var body := StaticBody3D.new()
	_landmarks.add_child(body)
	for i in list.size():
		var s: Dictionary = list[i]
		if s["landmark"]:
			var xf := site_transform(s, true)
			var mi := MeshInstance3D.new()
			mi.mesh = RegionModels.mesh(_mesh_kind(s))
			mi.material_override = RegionModels.material()
			mi.transform = xf
			_landmarks.add_child(mi)
			_add_collision(body, s, xf)
			if s["kind"] == "mill":
				var sails := MeshInstance3D.new()
				sails.mesh = RegionModels.mesh("sails")
				sails.material_override = RegionModels.material()
				sails.position = RegionModels.sail_hub()
				sails.rotation.z = randf() * TAU
				mi.add_child(sails)
				_sails.append(sails)
		else:
			var c := cell_of(s["pos"])
			if not _cells.has(c):
				_cells[c] = []
			_cells[c].append(i)


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _mesh_kind(s: Dictionary) -> String:
	return "mill_body" if s["kind"] == "mill" else String(s["kind"])


## Where a site's model goes: on its pad (the pad's top, worked out the
## way RegionGround raises it), front turned to face dir.
func site_transform(s: Dictionary, sample := false) -> Transform3D:
	var p: Vector2 = s["pos"]
	var pad: Vector3 = s["pad"]
	var y := ground.land_at(p.x, p.y) + pad.z
	if sample and terrain != null:
		# Landmarks may stand on dikes or quays: take the ground as built.
		y = maxf(y, terrain.get_height(p.x, p.y))
	var d: Vector2 = s["dir"]
	var bas := Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP).scaled(s["scale"])
	return Transform3D(bas, Vector3(p.x, y - 0.05, p.y))


func _add_collision(body: StaticBody3D, s: Dictionary, xf: Transform3D) -> void:
	var size: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3.ZERO)
	if s["kind"] == "mill":
		size = Vector3(8.0, 14.0, 8.0)
	if size == Vector3.ZERO:
		return
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(size.x, size.y + 1.0, size.z)
	cs.shape = box
	cs.transform = xf * Transform3D(Basis.IDENTITY, Vector3(0, (size.y + 1.0) * 0.5, 0))
	body.add_child(cs)


func _process(dt: float) -> void:
	for s in _sails:
		s.rotation.z -= dt * 0.9
	if focus == null or ground == null:
		return
	_check -= dt
	if _check > 0.0 and _pending.is_empty():
		return
	if _check <= 0.0:
		_check = 0.3
		_plan(focus.global_position)
	var n := 0
	while not _pending.is_empty() and n < cells_per_frame:
		_load_cell(_pending.pop_back())
		n += 1


var _pending: Array[Vector2i] = []


func _plan(p: Vector3) -> void:
	var at := Vector2(p.x, p.z)
	var r := int(ceil(near_radius / CELL))
	var c0 := cell_of(at)
	var want := {}
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dz)
			if not _cells.has(c):
				continue
			var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CELL
			if mid.distance_to(at) < near_radius + CELL * 0.7:
				want[c] = mid.distance_squared_to(at)
	for c in _loaded.keys():
		var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CELL
		if mid.distance_to(at) > near_radius + CELL * 1.5:
			_loaded[c].queue_free()
			_loaded.erase(c)
	_pending.clear()
	for c in want:
		if not _loaded.has(c):
			_pending.append(c)
	# Nearest last, so pop_back takes it first.
	_pending.sort_custom(func(a, b): return want[a] > want[b])


## Loads every cell within radius now (for the start and for tests).
func load_now(at: Vector3) -> void:
	_plan(at)
	while not _pending.is_empty():
		_load_cell(_pending.pop_back())


func _load_cell(c: Vector2i) -> void:
	if _loaded.has(c) or not _cells.has(c):
		return
	var node := Node3D.new()
	node.name = "Cell_%d_%d" % [c.x, c.y]
	add_child(node)
	_loaded[c] = node
	var by_kind := {}
	var body := StaticBody3D.new()
	node.add_child(body)
	for i: int in _cells[c]:
		var s: Dictionary = ground.sites.list[i]
		var xf := site_transform(s)
		var k := _mesh_kind(s)
		if not by_kind.has(k):
			by_kind[k] = []
		by_kind[k].append(xf)
		_add_collision(body, s, xf)
	for k: String in by_kind:
		var xfs: Array = by_kind[k]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = RegionModels.mesh(k)
		mm.instance_count = xfs.size()
		for j in xfs.size():
			mm.set_instance_transform(j, xfs[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = RegionModels.material()
		node.add_child(mmi)


func loaded_cells() -> int:
	return _loaded.size()


func sail_count() -> int:
	return _sails.size()
