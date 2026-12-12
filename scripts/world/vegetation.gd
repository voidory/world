class_name Vegetation
extends Node3D
## Grass and trees, scattered per chunk from a fixed seed.
##
## Plants are derived data, never saved: each chunk has a fixed list of
## candidate spots, and a spot shows a plant only while the ground there is
## untouched, not under a building, above the waterline and not too steep.
## Dig a trench and its plants go; load a save and they come back the same.
## (Restoring the ground to exactly its original height regrows them, which is
## a feature for now.)

@export var terrain: TerrainWorld
@export var scatter_seed := 9001
@export var grass_per_chunk := 160
@export var trees_per_chunk := 7
## Ground edited by more than this (m) loses its plants.
@export var edit_tolerance := 0.05
@export var min_height := 1.5
@export var grass_min_normal_y := 0.8
@export var tree_min_normal_y := 0.9
@export var trunk_radius := 0.35

var _candidates := {}  # Vector2i -> {"grass": Array[Vector3], "trees": Array[Vector3]} (x, scale, z)
var _chunk_nodes := {}  # Vector2i -> {"grass": MultiMeshInstance3D, "canopy": ..., "trunk": ..., "body": StaticBody3D}
var _trees := {}  # Vector2i -> Array[Vector3] of live tree bases (world)
var _grass_mesh: Mesh
var _trunk_mesh: Mesh
var _canopy_mesh: Mesh


func _ready() -> void:
	_make_meshes()
	terrain.chunk_changed.connect(update_chunk)
	if terrain.is_generated():
		update_all()
	else:
		terrain.generated.connect(update_all)


## Live tree bases in a chunk (navigation carves around them).
func trees_in(coord: Vector2i) -> Array:
	return _trees.get(coord, [])


func count(kind: String) -> int:
	var n := 0
	for nodes in _chunk_nodes.values():
		var mmi: MultiMeshInstance3D = nodes[kind]
		n += mmi.multimesh.instance_count
	return n


func update_all() -> void:
	for coord in terrain.all_chunks():
		update_chunk(coord)


func update_chunk(coord: Vector2i) -> void:
	var cand: Dictionary = _candidates.get(coord, {})
	if cand.is_empty():
		cand = _scatter(coord)
		_candidates[coord] = cand
	var nodes: Dictionary = _chunk_nodes.get(coord, {})
	if nodes.is_empty():
		nodes = _make_chunk_nodes(coord)
		_chunk_nodes[coord] = nodes

	var grass: Array[Transform3D] = []
	for p: Vector3 in cand.grass:
		var t = _place(p, grass_min_normal_y)
		if t != null:
			grass.append(t)
	var trees: Array[Transform3D] = []
	var bases: Array[Vector3] = []
	for p: Vector3 in cand.trees:
		var t = _place(p, tree_min_normal_y)
		if t != null:
			trees.append(t)
			bases.append(t.origin)
	_trees[coord] = bases

	_fill(nodes.grass, grass)
	_fill(nodes.trunk, trees)
	_fill(nodes.canopy, trees)
	_rebuild_trunk_collision(nodes.body, trees)


## Returns the plant's transform, or null if the spot isn't fit to grow on now.
func _place(p: Vector3, min_normal_y: float):
	var x := p.x
	var z := p.z
	if terrain.edit_depth_at(x, z) > edit_tolerance or terrain.is_locked(x, z):
		return null
	var h := terrain.get_height(x, z)
	if h < min_height:
		return null
	var ix := roundi(x / TerrainWorld.CELL_SIZE)
	var iz := roundi(z / TerrainWorld.CELL_SIZE)
	if terrain.vertex_normal(ix, iz).y < min_normal_y:
		return null
	var b := Basis(Vector3.UP, fmod(x * 12.9898 + z * 78.233, TAU)).scaled(Vector3.ONE * p.y)
	return Transform3D(b, Vector3(x, h - 0.05, z))


func _scatter(coord: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(scatter_seed, coord.x, coord.y))
	var r := terrain.chunk_rect(coord)
	var grass: Array[Vector3] = []
	for i in grass_per_chunk:
		grass.append(Vector3(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.7, 1.4), r.position.y + rng.randf() * r.size.y))
	var trees: Array[Vector3] = []
	for i in trees_per_chunk:
		trees.append(Vector3(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.8, 1.3), r.position.y + rng.randf() * r.size.y))
	return {"grass": grass, "trees": trees}


func _make_chunk_nodes(coord: Vector2i) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "Veg_%d_%d" % [coord.x, coord.y]
	add_child(holder)
	var nodes := {
		"grass": _mmi(holder, _grass_mesh, false),
		"trunk": _mmi(holder, _trunk_mesh, true),
		"canopy": _mmi(holder, _canopy_mesh, true),
	}
	var body := StaticBody3D.new()
	body.add_to_group("vegetation")
	holder.add_child(body)
	nodes["body"] = body
	return nodes


func _mmi(parent: Node, mesh: Mesh, shadows: bool) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


func _fill(mmi: MultiMeshInstance3D, xforms: Array[Transform3D]) -> void:
	var mm := mmi.multimesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])


## One trunk-sized cylinder per tree so the player can't walk through them.
func _rebuild_trunk_collision(body: StaticBody3D, trees: Array[Transform3D]) -> void:
	for c in body.get_children():
		c.free()
	for t in trees:
		var col := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = trunk_radius * t.basis.get_scale().x
		shape.height = 3.0
		col.shape = shape
		col.position = t.origin + Vector3.UP * 1.5
		body.add_child(col)


func _make_meshes() -> void:
	var grass := PrismMesh.new()
	grass.size = Vector3(0.35, 0.5, 0.35)
	grass.material = _mat(Color(0.36, 0.6, 0.27))
	_grass_mesh = _offset(grass, 0.25)

	var trunk := CylinderMesh.new()
	trunk.top_radius = trunk_radius * 0.7
	trunk.bottom_radius = trunk_radius
	trunk.height = 2.2
	trunk.radial_segments = 6
	trunk.material = _mat(Color(0.4, 0.28, 0.18))
	_trunk_mesh = _offset(trunk, 1.1)

	var canopy := CylinderMesh.new()
	canopy.top_radius = 0.0
	canopy.bottom_radius = 1.8
	canopy.height = 4.5
	canopy.radial_segments = 7
	canopy.material = _mat(Color(0.2, 0.42, 0.24))
	_canopy_mesh = _offset(canopy, 1.6 + 2.25)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


## Bakes a vertical offset into a primitive so its base sits at the origin.
func _offset(prim: PrimitiveMesh, dy: float) -> ArrayMesh:
	var arrays := prim.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		verts[i].y += dy
	arrays[Mesh.ARRAY_VERTEX] = verts
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	out.surface_set_material(0, prim.material)
	return out
