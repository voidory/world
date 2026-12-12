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

	for z in n + 1:
		for x in n + 1:
			var i := z * (n + 1) + x
			var h := world.vertex_height(ox + x, oz + z)
			var nrm := world.vertex_normal(ox + x, oz + z)
			heights[i] = h
			verts[i] = Vector3(x, h, z) * TerrainWorld.CELL_SIZE
			normals[i] = nrm
			colors[i] = _color_for(h, nrm, world.vertex_delta(ox + x, oz + z), world.vertex_biome(ox + x, oz + z))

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


## Flat quads at lake level over every cell with a lake vertex. The quad edges
## run under the shore, where the terrain hides them.
func _build_water(n: int, ox: int, oz: int) -> void:
	var verts := PackedVector3Array()
	for z in n:
		for x in n:
			var level := WorldData.NO_WATER
			for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				level = maxf(level, world.vertex_water(ox + x + d.x, oz + z + d.y))
			if level == WorldData.NO_WATER:
				continue
			var a := Vector3(x, level, z) * Vector3(TerrainWorld.CELL_SIZE, 1, TerrainWorld.CELL_SIZE)
			var b := a + Vector3(TerrainWorld.CELL_SIZE, 0, 0)
			var c := a + Vector3(0, 0, TerrainWorld.CELL_SIZE)
			var e := a + Vector3(TerrainWorld.CELL_SIZE, 0, TerrainWorld.CELL_SIZE)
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


func _color_for(h: float, nrm: Vector3, delta: float, biome: int) -> Color:
	var c := GRASS.lerp(DRY_GRASS, clampf((h - 12.0) / 14.0, 0.0, 1.0))
	if biome == WorldData.Biome.LAKE:
		c = MUD
	elif biome >= 0:
		c = WorldData.BIOME_COLOURS[biome]
	elif h < 1.2:
		c = SAND
	# Steep ground shows rock; edited ground shows bare dirt.
	c = c.lerp(ROCK, smoothstep(0.75, 0.6, nrm.y))
	c = c.lerp(DIRT, clampf(absf(delta) / 0.25, 0.0, 1.0))
	return c
