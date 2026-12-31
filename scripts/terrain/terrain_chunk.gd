class_name TerrainChunk
extends Node3D
## One square of terrain: a mesh plus heightmap collision, rebuilt from the
## world's global vertex grid whenever an edit touches it, and a flat water
## surface over any lake cells.

const GRASS := Color(0.33, 0.52, 0.24)
const DRY_GRASS := Color(0.55, 0.55, 0.3)
const DIRT := Color(0.42, 0.3, 0.2)
const ROCK := Color(0.47, 0.46, 0.44)
const SAND := Color(0.76, 0.7, 0.5)
const MUD := Color(0.3, 0.27, 0.2)

var world: TerrainWorld
var coord: Vector2i

var _mesh_instance: MeshInstance3D
var _water: MeshInstance3D
var _body: StaticBody3D
var _shape: HeightMapShape3D


func setup(p_world: TerrainWorld, p_coord: Vector2i) -> void:
	_setup_nodes(p_world, p_coord)
	rebuild()


func _setup_nodes(p_world: TerrainWorld, p_coord: Vector2i) -> void:
	world = p_world
	coord = p_coord
	var n := world.chunk_cells
	position = Vector3(coord.x * n, 0.0, coord.y * n) * TerrainWorld.CELL_SIZE

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.material_override = world.material
	if not world.ground_shadows:
		_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh_instance)

	_body = StaticBody3D.new()
	_body.add_to_group("terrain")
	add_child(_body)
	var col := CollisionShape3D.new()
	_shape = HeightMapShape3D.new()
	_shape.map_width = n + 1
	_shape.map_depth = n + 1
	col.shape = _shape
	# HeightMapShape3D is centred on its node.
	col.position = Vector3(n * 0.5, 0.0, n * 0.5) * TerrainWorld.CELL_SIZE
	_body.add_child(col)


## Rebuilds the mesh, collision and water from the world as it is now.
func rebuild() -> void:
	apply(compute(world, coord))


## Sets up a chunk from data compute() made (on a worker, from a snapshot).
func setup_from(p_world: TerrainWorld, p_coord: Vector2i, data: Dictionary) -> void:
	_setup_nodes(p_world, p_coord)
	apply(data)


## The chunk's mesh, collision heights and water, from q: the TerrainWorld,
## or a TerrainSnapshot of it on a worker thread (the same queries). Touches
## nothing but q and the source.
static func compute(q, c: Vector2i) -> Dictionary:
	var n: int = q.n if q is TerrainSnapshot else q.chunk_cells
	var ox := c.x * n
	var oz := c.y * n
	var count := (n + 1) * (n + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var heights := PackedFloat32Array()
	var water_open := []
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	heights.resize(count)

	# One block with a one-vertex margin, for the normals.
	var bw := n + 3
	var block: PackedFloat32Array = q.height_block(ox - 1, oz - 1, bw, bw)
	var src: TerrainSource = q.source
	var steep := src.steep_colour()
	for z in n + 1:
		for x in n + 1:
			var i := z * (n + 1) + x
			var b := (z + 1) * bw + x + 1
			var h := block[b]
			var nrm := Vector3(block[b - 1] - block[b + 1], 2.0 * TerrainWorld.CELL_SIZE, block[b - bw] - block[b + bw]).normalized()
			heights[i] = h
			verts[i] = Vector3(x, h, z) * TerrainWorld.CELL_SIZE
			normals[i] = nrm
			var col := src.ground_colour(q.vertex_biome(ox + x, oz + z), h, (ox + x) * TerrainWorld.CELL_SIZE, (oz + z) * TerrainWorld.CELL_SIZE)
			# Steep ground shows the steep colour; edited ground shows bare dirt.
			col = col.lerp(steep, smoothstep(0.75, 0.6, nrm.y))
			colors[i] = col.lerp(DIRT, clampf(absf(q.vertex_delta(ox + x, oz + z)) / 0.25, 0.0, 1.0))

	var indices := PackedInt32Array()
	indices.resize(n * n * 6)
	var k := 0
	for z in n:
		for x in n:
			var a := z * (n + 1) + x
			var b := a + 1
			var cc := a + n + 1
			var d := cc + 1
			# Clockwise seen from above = front face in Godot.
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = cc
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = cc
			k += 6
	return {"verts": verts, "normals": normals, "colors": colors, "indices": indices,
		"heights": heights, "water": _water_verts(q, n, ox, oz, block, bw, water_open), "water_open": water_open}


## Puts computed data on the chunk's nodes (main thread).
func apply(data: Dictionary) -> void:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = data.verts
	arrays[Mesh.ARRAY_NORMAL] = data.normals
	arrays[Mesh.ARRAY_COLOR] = data.colors
	arrays[Mesh.ARRAY_INDEX] = data.indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_instance.mesh = mesh
	_shape.map_data = data.heights
	_apply_water(data.water, data.water_open)


## Water quads over every cell with a vertex under water. Each corner sits at
## its own water level (lakes are flat, rivers slope); a dry corner with no
## level is tucked under the ground, so the waterline follows the shore
## contour instead of the grid.
## open (filled here, one per vertex): black where the water stays open in
## a frost (the sea and the Binnenzee), white where it can freeze.
static func _water_verts(q, n: int, ox: int, oz: int, block: PackedFloat32Array, bw: int, open: Array) -> PackedVector3Array:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	# Each vertex's water level once (block holds the heights, with a margin).
	var lv := PackedFloat32Array()
	lv.resize((n + 1) * (n + 1))
	var any := false
	for z in n + 1:
		for x in n + 1:
			var w: float = q.vertex_water(ox + x, oz + z)
			lv[z * (n + 1) + x] = w
			any = any or w != WorldData.NO_WATER
	if not any:
		return verts
	var corners: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	var y := [0.0, 0.0, 0.0, 0.0]
	var s := TerrainWorld.CELL_SIZE
	for z in n:
		for x in n:
			var top := WorldData.NO_WATER
			var wet := false
			for k in 4:
				var vx := x + corners[k].x
				var vz := z + corners[k].y
				var level := lv[vz * (n + 1) + vx]
				y[k] = level
				top = maxf(top, level)
				wet = wet or level > block[(vz + 1) * bw + vx + 1]
			if not wet:
				continue
			for k in 4:
				if y[k] == WorldData.NO_WATER:
					y[k] = minf(top, block[(z + corners[k].y + 1) * bw + x + corners[k].x + 1] - 0.25)
			var a := Vector3(x * s, y[0], z * s)
			var b := Vector3((x + 1) * s, y[1], z * s)
			var c := Vector3(x * s, y[2], (z + 1) * s)
			var e := Vector3((x + 1) * s, y[3], (z + 1) * s)
			verts.append_array([a, b, c, b, e, c])
			var g: int = q.vertex_biome(ox + x, oz + z)
			var col := Color.BLACK if g == RegionLayout.Cover.SEA or g == RegionLayout.Cover.INLAND_SEA else Color.WHITE
			cols.append_array([col, col, col, col, col, col])
	open.append(cols)
	return verts


func _apply_water(verts: PackedVector3Array, open: Array) -> void:
	if verts.is_empty():
		if _water:
			_water.queue_free()
			_water = null
		return
	if _water == null:
		_water = MeshInstance3D.new()
		_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_water.material_override = world.water_material
		add_child(_water)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	if not open.is_empty() and (open[0] as PackedColorArray).size() == verts.size():
		arrays[Mesh.ARRAY_COLOR] = open[0]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_water.mesh = mesh
