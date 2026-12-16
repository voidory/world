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

	rebuild()


func rebuild() -> void:
	var n := world.chunk_cells
	var ox := coord.x * n
	var oz := coord.y * n
	var count := (n + 1) * (n + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var heights := PackedFloat32Array()
	verts.resize(count)
	normals.resize(count)
	colors.resize(count)
	heights.resize(count)

	# One block with a one-vertex margin, for the normals.
	var bw := n + 3
	var block := world.height_block(ox - 1, oz - 1, bw, bw)
	var src := world.source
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
			var c := src.ground_colour(world.vertex_biome(ox + x, oz + z), h, (ox + x) * TerrainWorld.CELL_SIZE, (oz + z) * TerrainWorld.CELL_SIZE)
			# Steep ground shows the steep colour; edited ground shows bare dirt.
			c = c.lerp(steep, smoothstep(0.75, 0.6, nrm.y))
			colors[i] = c.lerp(DIRT, clampf(absf(world.vertex_delta(ox + x, oz + z)) / 0.25, 0.0, 1.0))

	var indices := PackedInt32Array()
	indices.resize(n * n * 6)
	var k := 0
	for z in n:
		for x in n:
			var a := z * (n + 1) + x
			var b := a + 1
			var c := a + n + 1
			var d := c + 1
			# Clockwise seen from above = front face in Godot.
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mesh_instance.mesh = mesh

	_shape.map_data = heights
	_build_water(n, ox, oz)


## Water quads over every cell with a vertex under water. Each corner sits at
## its own water level (lakes are flat, rivers slope); a dry corner with no
## level is tucked under the ground, so the waterline follows the shore
## contour instead of the grid.
func _build_water(n: int, ox: int, oz: int) -> void:
	var verts := PackedVector3Array()
	var corners: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]
	var y := [0.0, 0.0, 0.0, 0.0]
	for z in n:
		for x in n:
			var top := WorldData.NO_WATER
			var wet := false
			for k in 4:
				var ix := ox + x + corners[k].x
				var iz := oz + z + corners[k].y
				var level := world.vertex_water(ix, iz)
				y[k] = level
				top = maxf(top, level)
				wet = wet or level > world.vertex_height(ix, iz)
			if not wet:
				continue
			for k in 4:
				if y[k] == WorldData.NO_WATER:
					y[k] = minf(top, world.vertex_height(ox + x + corners[k].x, oz + z + corners[k].y) - 0.25)
			var s := TerrainWorld.CELL_SIZE
			var a := Vector3(x * s, y[0], z * s)
			var b := Vector3((x + 1) * s, y[1], z * s)
			var c := Vector3(x * s, y[2], (z + 1) * s)
			var e := Vector3((x + 1) * s, y[3], (z + 1) * s)
			verts.append_array([a, b, c, b, e, c])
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
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_water.mesh = mesh
