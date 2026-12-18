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
	# The map itself, then a ring past its edges (coarser, a little lower).
	for spec in [[L.size, 500, 0.0, false], [L.size * 5.0, 160, 0.0, true]]:
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("heightmap", htex)
		mat.set_shader_parameter("colormap", ctex)
		mat.set_shader_parameter("world_size", L.size)
		mat.set_shader_parameter("hole_radius", hole_radius)
		mat.set_shader_parameter("drop", spec[2])
		mat.set_shader_parameter("outer", spec[3])
		var plane := PlaneMesh.new()
		plane.size = spec[0]
		plane.subdivide_width = spec[1]
		plane.subdivide_depth = spec[1]
		plane.custom_aabb = AABB(Vector3(-spec[0].x, -50, -spec[0].y) * Vector3(0.5, 1, 0.5), Vector3(spec[0].x, 200, spec[0].y))
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(L.size.x * 0.5, 0.0, L.size.y * 0.5)
		add_child(mi)
		_materials.append(mat)


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("far", t)


func _tick(_dt: float) -> void:
	if focus:
		for m in _materials:
			m.set_shader_parameter("focus", focus.global_position)
