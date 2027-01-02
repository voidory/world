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
## Reed clumps along the water's edge (spots per chunk; 0 for none).
@export var reeds_per_chunk := 0
## Small flower clumps (daisies, buttercups) in the grass, per chunk.
@export var flowers_per_chunk := 0
## A material for tufts and reeds (the region's look shader); default plain.
@export var plant_material: Material
## Where the reeds change to their far version (m).
const REED_NEAR := 45.0

var _candidates := {}  # Vector2i -> {"grass": Array[Vector4], "trees": Array[Vector4]} (x, scale, z, roll)
var _chunk_nodes := {}  # Vector2i -> {"grass": MultiMeshInstance3D, "canopy": ..., "trunk": ..., "body": StaticBody3D}
var _trees := {}  # Vector2i -> Array[Vector3] of live tree bases (world)
var _placed := {}  # Vector2i -> {"grass": Array[Transform3D], "trees": Array[Transform3D]}
var _grass_mesh: Mesh
var _trunk_mesh: Mesh
var _canopy_mesh: Mesh
var _reed_mesh: Mesh
## Reeds seen from afar: a blade a triangle, no plumes, no shadow.
var _reed_far_mesh: Mesh
var _flower_mesh: Mesh


func _ready() -> void:
	_make_meshes()
	terrain.chunk_changed.connect(_on_chunk_changed)
	terrain.chunk_loaded.connect(_on_chunk_loaded)
	terrain.add_chunk_builder(self)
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


# A chunk built on a worker already has its plants (apply_chunk ran first).
func _on_chunk_loaded(coord: Vector2i) -> void:
	if not _chunk_nodes.has(coord):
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
		cand = _scatter(terrain, coord)
	apply_chunk(coord, _compute(terrain, coord, cand))


## The chunk's plants from q (the terrain, or a TerrainSnapshot of it on a
## worker thread): reads only q, the source and this node's settings.
func compute_chunk(q, coord: Vector2i) -> Dictionary:
	return _compute(q, coord, _scatter(q, coord))


func _compute(q, coord: Vector2i, cand: Dictionary) -> Dictionary:
	var grass: Array[Transform3D] = []
	for p: Vector4 in cand.grass:
		var t = _place(q, p, grass_min_normal_y, 0)
		if t != null:
			grass.append(t)
	var trees: Array[Transform3D] = []
	for p: Vector4 in cand.trees:
		var t = _place(q, p, tree_min_normal_y, 1)
		if t != null:
			trees.append(t)
	var reeds: Array[Transform3D] = []
	for p: Vector4 in cand.get("reeds", []):
		var t = _place_reed(q, p)
		if t != null:
			reeds.append(t)
	var flowers: Array[Transform3D] = []
	for p: Vector4 in cand.get("flowers", []):
		var t = _place(q, p, grass_min_normal_y, 0)
		if t != null:
			flowers.append(t)
	return {"cand": cand, "grass": grass, "trees": trees, "reeds": reeds, "flowers": flowers,
		"buf": {"grass": _buffer(grass), "trees": _buffer(trees), "reeds": _buffer(reeds), "flowers": _buffer(flowers)}}


## Puts computed plants in the scene (main thread).
func apply_chunk(coord: Vector2i, data: Dictionary) -> void:
	_candidates[coord] = data.cand
	var nodes: Dictionary = _chunk_nodes.get(coord, {})
	if nodes.is_empty():
		nodes = _make_chunk_nodes(coord)
		_chunk_nodes[coord] = nodes
	var trees: Array[Transform3D] = data.trees
	var bases: Array[Vector3] = []
	for t in trees:
		bases.append(t.origin)
	_trees[coord] = bases
	_placed[coord] = {"grass": data.grass, "trees": trees, "reeds": data.reeds, "flowers": data.flowers}
	var buf: Dictionary = data.buf
	_fill(nodes.grass, buf.grass)
	if nodes.has("reeds"):
		_fill(nodes.reeds, buf.reeds)
		_fill(nodes.reeds_far, buf.reeds)
	if nodes.has("flowers"):
		_fill(nodes.flowers, buf.flowers)
	_fill(nodes.trunk, buf.trees)
	_fill(nodes.canopy, buf.trees)
	_rebuild_trunk_collision(nodes.body, trees)


## A MultiMesh buffer (TRANSFORM_3D: three rows of basis and origin each).
static func _buffer(xforms: Array[Transform3D]) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(xforms.size() * 12)
	var k := 0
	for t in xforms:
		var b := t.basis
		var o := t.origin
		out[k] = b.x.x; out[k + 1] = b.y.x; out[k + 2] = b.z.x; out[k + 3] = o.x
		out[k + 4] = b.x.y; out[k + 5] = b.y.y; out[k + 6] = b.z.y; out[k + 7] = o.y
		out[k + 8] = b.x.z; out[k + 9] = b.y.z; out[k + 10] = b.z.z; out[k + 11] = o.z
		k += 12
	return out


## Returns the plant's transform, or null if the spot isn't fit to grow on now.
func _place(q, p: Vector4, min_normal_y: float, kind: int):
	var x := p.x
	var z := p.z
	var biome: int = q.biome_at(x, z)
	var dens: float = (q.source as TerrainSource).density(biome, kind) if biome >= 0 else -1.0
	if dens >= 0.0 and p.w >= dens:
		return null
	if q.edit_depth_at(x, z) > edit_tolerance or q.is_locked(x, z):
		return null
	var h: float = q.get_height(x, z)
	if h < min_height or q.is_underwater(x, z):
		return null
	var ix := roundi(x / TerrainWorld.CELL_SIZE)
	var iz := roundi(z / TerrainWorld.CELL_SIZE)
	if (q.vertex_normal(ix, iz) as Vector3).y < min_normal_y:
		return null
	var b := Basis(Vector3.UP, fmod(x * 12.9898 + z * 78.233, TAU)).scaled(Vector3.ONE * p.y)
	return Transform3D(b, Vector3(x, h - 0.05, z))


## A reed clump stands on dry ground within a step of open water, where
## grass would grow (so not in town or on the beach).
func _place_reed(q, p: Vector4):
	var x := p.x
	var z := p.z
	if q.is_underwater(x, z) or q.is_locked(x, z) or q.edit_depth_at(x, z) > edit_tolerance:
		return null
	var biome: int = q.biome_at(x, z)
	if biome >= 0 and (q.source as TerrainSource).density(biome, 0) < 0.3:
		return null
	var wet := false
	for d: Vector2 in [Vector2(1.6, 0), Vector2(-1.6, 0), Vector2(0, 1.6), Vector2(0, -1.6)]:
		wet = wet or q.is_underwater(x + d.x, z + d.y)
	if not wet:
		return null
	var h: float = q.get_height(x, z)
	var b := Basis(Vector3.UP, fmod(x * 12.9898 + z * 78.233, TAU)).scaled(Vector3(p.y, p.y * (0.8 + 0.4 * p.w), p.y))
	return Transform3D(b, Vector3(x, h - 0.1, z))


func _scatter(q, coord: Vector2i) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector3i(scatter_seed, coord.x, coord.y))
	var r: Rect2 = q.chunk_rect(coord)
	var grass: Array[Vector4] = []
	for i in grass_per_chunk:
		grass.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.7, 1.4), r.position.y + rng.randf() * r.size.y, rng.randf()))
	var trees: Array[Vector4] = []
	for i in (forest_trees_per_chunk if (q.source as TerrainSource).has_ground() else trees_per_chunk):
		trees.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.8, 1.3), r.position.y + rng.randf() * r.size.y, rng.randf()))
	var reeds: Array[Vector4] = []
	for i in reeds_per_chunk:
		reeds.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.8, 1.25), r.position.y + rng.randf() * r.size.y, rng.randf()))
	var flowers: Array[Vector4] = []
	for i in flowers_per_chunk:
		flowers.append(Vector4(r.position.x + rng.randf() * r.size.x, rng.randf_range(0.8, 1.3), r.position.y + rng.randf() * r.size.y, rng.randf()))
	return {"grass": grass, "trees": trees, "reeds": reeds, "flowers": flowers}


func _make_chunk_nodes(coord: Vector2i) -> Dictionary:
	var holder := Node3D.new()
	holder.name = "Veg_%d_%d" % [coord.x, coord.y]
	add_child(holder)
	var nodes := {
		"grass": _mmi(holder, _grass_mesh, false),
		"trunk": _mmi(holder, _trunk_mesh, true),
		"canopy": _mmi(holder, _canopy_mesh, true),
	}
	if tufts:
		var g: MultiMeshInstance3D = nodes.grass
		g.visibility_range_end = 45.0
		g.visibility_range_end_margin = 10.0
		g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	if reeds_per_chunk > 0:
		# Near, the full clumps, casting shadows; beyond REED_NEAR the same
		# clumps (one buffer for both) at a sixth of the triangles and
		# without shadows, which nobody sees at that range.
		nodes["reeds"] = _mmi(holder, _reed_mesh, true)
		(nodes.reeds as MultiMeshInstance3D).visibility_range_end = REED_NEAR
		(nodes.reeds as MultiMeshInstance3D).visibility_range_end_margin = 4.0
		nodes["reeds_far"] = _mmi(holder, _reed_far_mesh, false)
		(nodes.reeds_far as MultiMeshInstance3D).visibility_range_begin = REED_NEAR
		(nodes.reeds_far as MultiMeshInstance3D).visibility_range_begin_margin = 4.0
		(nodes.reeds_far as MultiMeshInstance3D).visibility_range_end = 220.0
	if flowers_per_chunk > 0:
		nodes["flowers"] = _mmi(holder, _flower_mesh, false)
		(nodes.flowers as MultiMeshInstance3D).visibility_range_end = 35.0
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


func _fill(mmi: MultiMeshInstance3D, buf: PackedFloat32Array) -> void:
	var mm := mmi.multimesh
	mm.instance_count = buf.size() / 12
	if not buf.is_empty():
		mm.buffer = buf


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
	_reed_mesh = _reed_clump()
	_reed_far_mesh = _reed_clump(true)
	_flower_mesh = _flower_clump()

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


## A tuft: nine thin blades leaning out from the root, ground-coloured at
## the root and lighter at the tips, so tufts read as the grass's texture
## rather than as spikes on it. Seen from both sides.
func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 9:
		var a := TAU * k / 9.0 + 0.7 * k
		var lean := Vector3(cos(a), 0, sin(a)) * (0.06 + 0.04 * (k % 3))
		var side := Vector3(-sin(a), 0, cos(a)) * 0.03
		var top := lean * 1.5 + Vector3(0, 0.22 + 0.07 * (k % 3), 0)
		var root := Color(0.4, 0.6, 0.29)
		var tip := Color(0.52, 0.68, 0.33).lerp(Color(0.62, 0.66, 0.38), (k % 4) / 3.0)
		st.set_normal(Vector3.UP)
		# One sheet: the plant material draws both sides, lit from above.
		for v in [-side, side, top]:
			st.set_color(tip if v == top else root)
			st.add_vertex(v)
	var m := st.commit()
	m.surface_set_material(0, _plant_mat())
	return m


## A reed clump: a ring of tall blades, green below and straw-coloured at
## the tips, and a few brown plumes. About 1.6 m tall.
func _reed_clump(far := false) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for k in 16:
		var a := rng.randf() * TAU
		var r0 := rng.randf() * 0.35
		var base := Vector3(cos(a) * r0, 0, sin(a) * r0)
		var lean := Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.1, 0.35)
		var hgt := rng.randf_range(1.1, 1.8)
		var w := Vector3(-sin(a), 0, cos(a)) * 0.04
		var top := base + lean + Vector3(0, hgt, 0)
		var mid := base + lean * 0.4 + Vector3(0, hgt * 0.5, 0)
		var low := Color(0.3, 0.42, 0.22)
		var hi := Color(0.62, 0.6, 0.36)
		st.set_normal(Vector3.UP)
		var tris := [[base - w, base + w, top]] if far else [[base - w, base + w, mid], [base + w, mid + w * 0.6, mid], [mid - w * 0.6, mid + w * 0.6, top]]
		for tri in tris:
			for v: Vector3 in tri:
				st.set_color(low.lerp(hi, clampf((v.y - base.y) / hgt, 0.0, 1.0)))
				st.add_vertex(v)
		if k % 4 == 0 and not far:
			var plume := Color(0.36, 0.28, 0.22)
			var p0 := top - Vector3(0, 0.05, 0)
			var p1 := top + lean.normalized() * 0.05 + Vector3(0, 0.22, 0)
			var pw := w * 0.4
			for v: Vector3 in [p0 - pw, p0 + pw, p1]:
				st.set_color(plume)
				st.add_vertex(v)
	var m := st.commit()
	m.surface_set_material(0, _plant_mat())
	return m


## A few flower heads on short stems: white daisies and yellow buttercups,
## each head a small cross of two quads facing up and out.
func _flower_clump() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for k in 11:
		var a := rng.randf() * TAU
		var r0 := rng.randf() * 0.22
		var top := Vector3(cos(a) * r0, rng.randf_range(0.08, 0.18), sin(a) * r0)
		var yellow := k % 4 == 0
		var col := Color(0.93, 0.92, 0.86) if not yellow else Color(0.93, 0.78, 0.2)
		var ln := 0.026 if not yellow else 0.018
		var wd := 0.007
		st.set_normal(Vector3.UP)
		var stem := Vector3(0.005, 0, 0)
		for v in [top - Vector3(0, top.y, 0) - stem, top - Vector3(0, top.y, 0) + stem, top]:
			st.set_color(Color(0.35, 0.5, 0.25))
			st.add_vertex(v)
		# Petals: two thin crossed strips, a small star from above.
		var r := rng.randf() * PI
		for arm in [Vector3(cos(r), 0, sin(r)), Vector3(-sin(r), 0, cos(r))]:
			var side := Vector3(-arm.z, 0, arm.x) * wd
			var q := [top - arm * ln - side, top + arm * ln - side, top + arm * ln + side, top - arm * ln + side]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(col)
				st.add_vertex(q[idx])
		var eye := Color(0.9, 0.7, 0.15) if not yellow else col
		for v in [top + Vector3(-0.006, 0.002, -0.006), top + Vector3(0.006, 0.002, -0.006), top + Vector3(0.0, 0.002, 0.008)]:
			st.set_color(eye)
			st.add_vertex(v)
	var m := st.commit()
	m.surface_set_material(0, _plant_mat())
	return m


func _plant_mat() -> Material:
	if plant_material != null:
		return plant_material
	var mat := _mat(Color.WHITE)
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	return mat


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
