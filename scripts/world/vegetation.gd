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
##
## With a biome map, each spot also rolls against its biome's density, so
## forests are dense, meadows open, beaches and rock bare. Plants follow
## terrain streaming: built when a chunk loads, freed when it unloads.

## Grass and tree density per WorldData.Biome, 0..1.
const DENSITY := {
	WorldData.Biome.SEA: [0.0, 0.0], WorldData.Biome.BEACH: [0.12, 0.0],
	WorldData.Biome.MEADOW: [1.0, 0.1], WorldData.Biome.FOREST: [0.5, 1.0],
	WorldData.Biome.HEATH: [0.55, 0.04], WorldData.Biome.WETLAND: [1.0, 0.25],
	WorldData.Biome.ROCK: [0.0, 0.0], WorldData.Biome.ALPINE: [0.25, 0.0],
	WorldData.Biome.LAKE: [0.0, 0.0],
	WorldData.Biome.RIVER: [0.0, 0.0],
}

@export var terrain: TerrainWorld
@export var scatter_seed := 9001
@export var grass_per_chunk := 160
## Tree spots per chunk without a biome map.
@export var trees_per_chunk := 7
## Tree spots per chunk with a biome map (a full-density forest).
@export var forest_trees_per_chunk := 30
## Ground edited by more than this (m) loses its plants.
@export var edit_tolerance := 0.05
@export var min_height := 1.5
@export var grass_min_normal_y := 0.8
@export var tree_min_normal_y := 0.9
@export var trunk_radius := 0.35
## Grass as tufts of thin blades instead of the island's little prisms.
@export var tufts := false

var _candidates := {}  # Vector2i -> {"grass": Array[Vector4], "trees": Array[Vector4]} (x, scale, z, roll)
var _chunk_nodes := {}  # Vector2i -> {"grass": MultiMeshInstance3D, "canopy": ..., "trunk": ..., "body": StaticBody3D}
var _trees := {}  # Vector2i -> Array[Vector3] of live tree bases (world)
var _placed := {}  # Vector2i -> {"grass": Array[Transform3D], "trees": Array[Transform3D]}
var _grass_mesh: Mesh
var _trunk_mesh: Mesh
var _canopy_mesh: Mesh


func _ready() -> void:
	_make_meshes()
	terrain.chunk_changed.connect(_on_chunk_changed)
	terrain.chunk_loaded.connect(update_chunk)
	terrain.chunk_unloaded.connect(_drop_chunk)
	if terrain.is_generated():
		update_all()
	else:
		terrain.generated.connect(update_all)


## Live tree bases in a chunk (navigation carves around them).
func trees_in(coord: Vector2i) -> Array:
	return _trees.get(coord, [])


## Every plant currently placed, kind "grass" or "trees". Read from here, not
## from the MultiMeshes: headless runs don't keep instance transforms.
func placed(kind: String) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for p in _placed.values():
		out.append_array(p[kind])
	return out


func count(kind: String) -> int:
	var n := 0
	for nodes in _chunk_nodes.values():
		var mmi: MultiMeshInstance3D = nodes[kind]
		n += mmi.multimesh.instance_count
	return n


func update_all() -> void:
	for coord in terrain.loaded_chunks():
		update_chunk(coord)


func _on_chunk_changed(coord: Vector2i) -> void:
	if terrain.is_loaded(coord):
		update_chunk(coord)


func _drop_chunk(coord: Vector2i) -> void:
	var nodes: Dictionary = _chunk_nodes.get(coord, {})
	if not nodes.is_empty():
		nodes.grass.get_parent().queue_free()
	_chunk_nodes.erase(coord)
	_candidates.erase(coord)
	_trees.erase(coord)
	_placed.erase(coord)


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
	for p: Vector4 in cand.grass:
		var t = _place(p, grass_min_normal_y, 0)
		if t != null:
			grass.append(t)
	var trees: Array[Transform3D] = []
	var bases: Array[Vector3] = []
	for p: Vector4 in cand.trees:
		var t = _place(p, tree_min_normal_y, 1)
		if t != null:
			trees.append(t)
			bases.append(t.origin)
	_trees[coord] = bases
	_placed[coord] = {"grass": grass, "trees": trees}

	_fill(nodes.grass, grass)
	_fill(nodes.trunk, trees)
	_fill(nodes.canopy, trees)
	_rebuild_trunk_collision(nodes.body, trees)


## Returns the plant's transform, or null if the spot isn't fit to grow on now.
func _place(p: Vector4, min_normal_y: float, kind: int):
	var x := p.x
	var z := p.z
	var biome := terrain.biome_at(x, z)
	var dens := terrain.source.density(biome, kind) if biome >= 0 else -1.0
	if dens >= 0.0 and p.w >= dens:
		return null
	if terrain.edit_depth_at(x, z) > edit_tolerance or terrain.is_locked(x, z):
		return null
	var h := terrain.get_height(x, z)
	if h < min_height or terrain.is_underwater(x, z):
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
	var grass: Array[Vector4] = []
	for i in grass_per_chunk:
		grass.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.7, 1.4), r.position.y + rng.randf() * r.size.y, rng.randf()))
	var trees: Array[Vector4] = []
	for i in (forest_trees_per_chunk if terrain.source.has_ground() else trees_per_chunk):
		trees.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.8, 1.3), r.position.y + rng.randf() * r.size.y, rng.randf()))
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
	_grass_mesh = _offset(grass, 0.25) if not tufts else _tuft_mesh()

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


## A tuft: five thin blades leaning out from the root, seen from both sides.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := TAU * k / 5.0 + 0.4 * k
		var lean := Vector3(cos(a), 0, sin(a)) * (0.12 + 0.05 * (k % 3))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.035
		var top := lean * 1.6 + Vector3(0, 0.42 + 0.08 * (k % 2), 0)
		st.set_color(Color(0.33, 0.52, 0.24).lerp(Color(0.46, 0.58, 0.28), (k % 3) / 2.0))
		st.set_normal(Vector3.UP)
		# Both windings, both lit from above, so neither side goes dark.
		for v in [-side, side, top, side, -side, top]:
			st.add_vertex(v)
	var m := st.commit()
	var mat := _mat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	m.surface_set_material(0, mat)
	return m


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
