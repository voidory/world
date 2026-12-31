class_name RegionFar
extends Node3D
## The far view of the whole region: one grid over the map (and a coarser
## one past its edges, so the sea and the land run on to the horizon), lifted
## and coloured from the layout's 16 m cells. The near 1 m terrain shows
## through a hole that follows the player.

const WATER := Color(0.2, 0.42, 0.55)

@export var focus: Node3D
## Radius of the hole (m); a little inside the terrain's view distance.
@export var hole_radius := 280.0

var _materials: Array[ShaderMaterial] = []
## The map's tiles (m), and their grids' quads a side at each level of
## detail, from LOD_FROM[k] m away (to the tile's centre) to the next.
const TILE := 2000.0
const LOD_QUADS := [64, 16, 4]
const LOD_FROM := [0.0, 3000.0, 7500.0]


func build(ground: RegionGround) -> void:
	var L := ground.layout
	var heights := PackedFloat32Array()
	heights.resize(L.w * L.h)
	var colours := PackedByteArray()
	colours.resize(L.w * L.h * 3)
	for cy in L.h:
		for cx in L.w:
			var k := cy * L.w + cx
			var p := L.centre_of(cx, cy)
			var c := L.cover[k]
			var e := ground._land[k]
			var col: Color = RegionGround.COLOURS.get(c, TerrainSource.GRASS)
			if c == RegionLayout.Cover.TOWN:
				# Streets and roofs and gardens, seen from afar.
				col = col.lerp(RegionGround.COLOURS[RegionGround.GARDEN], 0.55)
			var level := ground._big[k]
			if c == RegionLayout.Cover.RIVER or c == RegionLayout.Cover.CANAL:
				if absf(p.y - L.breede_y(p.x)) < L.breede_half(p.x) + 20.0:
					level = ground.great_level(p.x)
				elif absf(p.x - L.lecht_x(p.y)) < 60.0:
					level = 0.4
				else:
					level = RegionGround.BOEZEM
			if level != WorldData.NO_WATER:
				e = level
				col = WATER.darkened(0.15) if c == RegionLayout.Cover.SEA else WATER
			else:
				col = ground.ground_colour(c, e, p.x, p.y)
			heights[k] = e
			colours[k * 3] = int(col.r8)
			colours[k * 3 + 1] = int(col.g8)
			colours[k * 3 + 2] = int(col.b8)
	var himg := Image.create_from_data(L.w, L.h, false, Image.FORMAT_RF, heights.to_byte_array())
	var cimg := Image.create_from_data(L.w, L.h, false, Image.FORMAT_RGB8, colours)
	var htex := ImageTexture.create_from_image(himg)
	var ctex := ImageTexture.create_from_image(cimg)
	var shader: Shader = load("res://assets/shaders/far_terrain.gdshader")
	# The map in tiles, each drawn at three levels of detail by distance
	# (one shared grid mesh per level: the shader lifts it from the height
	# texture by world position); then a ring of coarse tiles past its
	# edges. Tiles let the far view be culled and thinned: one 500 x 500
	# grid was 553k triangles drawn whole from every view.
	var mat := _material(shader, htex, ctex, L.size)
	var n := Vector2i(ceili(L.size.x / TILE), ceili(L.size.y / TILE))
	var meshes: Array[ArrayMesh] = []
	for q: int in LOD_QUADS:
		meshes.append(grid(TILE, q))
	for ty in n.y:
		for tx in n.x:
			var c := Vector3((tx + 0.5) * TILE, 0.0, (ty + 0.5) * TILE)
			for k in meshes.size():
				var mi := _tile(meshes[k], mat, c, TILE)
				mi.name = "Tile_%d_%d_%d" % [tx, ty, k]
				mi.visibility_range_begin = 0.0 if k == 0 else LOD_FROM[k]
				mi.visibility_range_end = LOD_FROM[k + 1] if k + 1 < LOD_FROM.size() else 0.0
				add_child(mi)
	# The ring past the map's edges: 24 tiles the size of the map round it.
	var ring := grid(L.size.x, 16)
	for ry in range(-2, 3):
		for rx in range(-2, 3):
			if rx == 0 and ry == 0:
				continue
			var c := Vector3((rx + 0.5) * L.size.x, 0.0, (ry + 0.5) * L.size.y)
			var mi := _tile(ring, mat, c, L.size.x)
			mi.name = "Ring_%d_%d" % [rx, ry]
			add_child(mi)
	_materials.append(mat)


func _material(shader: Shader, htex: Texture2D, ctex: Texture2D, size: Vector2) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	mat.set_shader_parameter("heightmap", htex)
	mat.set_shader_parameter("colormap", ctex)
	mat.set_shader_parameter("world_size", size)
	mat.set_shader_parameter("hole_radius", hole_radius)
	return mat


func _tile(mesh: ArrayMesh, mat: ShaderMaterial, centre: Vector3, size: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = centre
	# The grid is flat until the shader lifts it.
	mi.custom_aabb = AABB(Vector3(-size * 0.5, -60.0, -size * 0.5), Vector3(size, 220.0, size))
	return mi


## A flat square grid of `size` m, q quads a side, centred on the origin,
## with a skirt round its edge (UV2.x = 1, sunk by the shader) to hide the
## cracks where tiles of different detail meet.
static func grid(size: float, q: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uv2 := PackedVector2Array()
	var idx := PackedInt32Array()
	var step := size / q
	var h := size * 0.5
	for j in q + 1:
		for i in q + 1:
			verts.append(Vector3(-h + i * step, 0.0, -h + j * step))
			uv2.append(Vector2.ZERO)
	for j in q:
		for i in q:
			var a := j * (q + 1) + i
			idx.append_array([a, a + 1, a + q + 1, a + 1, a + q + 2, a + q + 1])
	# The skirt: each edge's vertices again, sunk, joined to the edge.
	var edges := [[], [], [], []]
	for i in q + 1:
		edges[0].append(i)                      # z = -h
		edges[1].append(q * (q + 1) + q - i)    # z = +h, reversed
		edges[2].append((q - i) * (q + 1))      # x = -h, reversed
		edges[3].append(i * (q + 1) + q)        # x = +h
	for e: Array in edges:
		var base := verts.size()
		for v: int in e:
			verts.append(verts[v])
			uv2.append(Vector2(1.0, 0.0))
		for i in q:
			var a: int = e[i]
			var b: int = e[i + 1]
			idx.append_array([a, base + i, b, b, base + i, base + i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_INDEX] = idx
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("far", t)


func _tick(_dt: float) -> void:
	if focus:
		for m in _materials:
			m.set_shader_parameter("focus", focus.global_position)
