extends SceneTree
## Look-development scene: a 17th-century Dutch front room (voorhuis) and the
## canal street outside, built from boxes and procedural shaders, rendered in
## three styles to compare. Needs the Forward+ renderer:
##
##   godot --path . --rendering-method forward_plus -s lookdev/lookdev.gd -- <style> <out_dir> [shots]
##
## style: flat | pbr | toon | toy. shots: comma list of day,night,street,diorama
## (default all; diorama is the build-mode view: ceiling cut away, narrow lens,
## depth of field).
## style "export" writes the scene (meshes, materials, lights, cameras) to
## <out_dir>/scene.json for lookdev/unreal/build_lookdev_scene.py.

var mats := LookMaterials.new()
var style := "pbr"
var sun: DirectionalLight3D
var env: Environment
var cam: Camera3D
var night_lights: Array[Light3D] = []
var gi: VoxelGI
var room_fog: FogVolume


func _initialize() -> void:
	_run.call_deferred()


## Materials whose boxes get rounded edges in the toy style (walls, floors and
## slabs stay square so pieces butt together without grooves). Only pieces
## under 3 m: a bevelled slab under the floor shows through it.
const BEVELLED := ["wood", "cream", "green_paint", "ebony", "gilt", "brass", "wax", "stone", "carpet", "delft"]
var _bevel_cache := {}


func _box(pos: Vector3, size: Vector3, mat: String, parent: Node = null) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if style == "toy" and mat in BEVELLED and maxf(size.x, maxf(size.y, size.z)) < 3.0:
		var key := "%s" % size
		if not _bevel_cache.has(key):
			_bevel_cache[key] = LookMaterials.rounded_box(size, 0.035)
		m.mesh = _bevel_cache[key]
	else:
		var b := BoxMesh.new()
		b.size = size
		m.mesh = b
	m.position = pos
	m.material_override = mats.get_mat(mat)
	(parent if parent else root).add_child(m)
	return m


## A box given by its min and max corners.
func _span(a: Vector3, b: Vector3, mat: String) -> MeshInstance3D:
	return _box((a + b) * 0.5, (b - a).abs(), mat)


func _quad(pos: Vector3, size: Vector2, rot_y: float, mat: Material, shadow := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	m.mesh = q
	m.position = pos
	m.rotation.y = rot_y
	m.material_override = mat
	if not shadow:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(m)
	return m


## A wall in the plane z = z0 (thickness t towards -z), from x0 to x1 and
## 0 to height, with rectangular openings [x0, x1, y0, y1].
func _wall_z(z0: float, t: float, x0: float, x1: float, y0: float, y1: float, holes: Array, mat: String) -> void:
	# Split into vertical strips at hole edges, then fill each strip around its holes.
	var xs: Array[float] = [x0, x1]
	for h in holes:
		xs.append(h[0])
		xs.append(h[1])
	xs.sort()
	for i in xs.size() - 1:
		var a := xs[i]
		var b := xs[i + 1]
		if b - a < 0.001:
			continue
		var ys: Array[float] = [y0]
		for h in holes:
			if h[0] <= a + 0.001 and h[1] >= b - 0.001:
				ys.append(h[2])
				ys.append(h[3])
		ys.append(y1)
		for k in range(0, ys.size(), 2):
			if ys[k + 1] - ys[k] > 0.001:
				_span(Vector3(a, ys[k], z0 - t), Vector3(b, ys[k + 1], z0), mat)


## Same in the plane x = x0 (thickness towards +x when t > 0).
func _wall_x(x0: float, t: float, z0: float, z1: float, y0: float, y1: float, holes: Array, mat: String) -> void:
	var zs: Array[float] = [z0, z1]
	for h in holes:
		zs.append(h[0])
		zs.append(h[1])
	zs.sort()
	for i in zs.size() - 1:
		var a := zs[i]
		var b := zs[i + 1]
		if b - a < 0.001:
			continue
		var ys: Array[float] = [y0]
		for h in holes:
			if h[0] <= a + 0.001 and h[1] >= b - 0.001:
				ys.append(h[2])
				ys.append(h[3])
		ys.append(y1)
		for k in range(0, ys.size(), 2):
			if ys[k + 1] - ys[k] > 0.001:
				_span(Vector3(minf(x0, x0 + t), ys[k], a), Vector3(maxf(x0, x0 + t), ys[k + 1], b), mat)


## A leaded casement window in an opening of the front wall (z = 0 face, wall
## running to z = -0.4): frame, mullion and transom, glass, sill, shutters.
func _window(x0: float, x1: float, y0: float, y1: float, shutters := true) -> void:
	var zf := -0.12
	var w := x1 - x0
	var h := y1 - y0
	var fr := 0.07
	_span(Vector3(x0, y0, zf - 0.08), Vector3(x0 + fr, y1, zf), "cream")
	_span(Vector3(x1 - fr, y0, zf - 0.08), Vector3(x1, y1, zf), "cream")
	_span(Vector3(x0, y0, zf - 0.08), Vector3(x1, y0 + fr, zf), "cream")
	_span(Vector3(x0, y1 - fr, zf - 0.08), Vector3(x1, y1, zf), "cream")
	var mx := (x0 + x1) * 0.5
	_span(Vector3(mx - 0.04, y0, zf - 0.08), Vector3(mx + 0.04, y1, zf), "cream")
	var ty := y0 + h * 0.62
	_span(Vector3(x0, ty - 0.04, zf - 0.08), Vector3(x1, ty + 0.04, zf), "cream")
	for half in 2:
		var gx0 := x0 + fr if half == 0 else mx + 0.04
		var gx1 := mx - 0.04 if half == 0 else x1 - fr
		_quad(Vector3((gx0 + gx1) * 0.5, (y0 + fr + y1 - fr) * 0.5, zf - 0.04), Vector2(gx1 - gx0, h - 2 * fr), 0.0, mats.glass(), false)
	# Inner sill (plaster reveal is the wall itself) and an outer stone sill.
	_span(Vector3(x0 - 0.05, y0 - 0.06, -0.02), Vector3(x1 + 0.05, y0, 0.12), "wood")
	_span(Vector3(x0 - 0.1, y0 - 0.12, -0.5), Vector3(x1 + 0.1, y0 - 0.02, -0.38), "stone")
	if shutters:
		# Open shutters on the street side, lower half.
		_span(Vector3(x0 - w * 0.5 - 0.02, y0, -0.47), Vector3(x0 - 0.02, ty, -0.43), "green_paint")
		_span(Vector3(x1 + 0.02, y0, -0.47), Vector3(x1 + w * 0.5 + 0.02, ty, -0.43), "green_paint")


func _chair(p: Vector3, face: float) -> void:
	var n := Node3D.new()
	n.position = p
	n.rotation.y = face
	root.add_child(n)
	for c in [Vector2(-0.2, -0.2), Vector2(0.2, -0.2), Vector2(-0.2, 0.2), Vector2(0.2, 0.2)]:
		_box(Vector3(c.x, 0.23, c.y), Vector3(0.05, 0.46, 0.05), "wood", n)
	_box(Vector3(0, 0.48, 0), Vector3(0.5, 0.05, 0.48), "carpet", n)  # leather seat
	_box(Vector3(0, 0.82, 0.22), Vector3(0.5, 0.62, 0.05), "wood", n)
	_box(Vector3(0, 0.95, 0.2), Vector3(0.42, 0.3, 0.03), "carpet", n)
	for c in [-0.2, 0.2]:
		_box(Vector3(c, 1.15, 0.22), Vector3(0.07, 0.08, 0.07), "brass", n)


func _build() -> void:
	var W := 6.0   # room width (x)
	var D := 8.0   # room depth (z)
	var H := 3.6   # ceiling height
	var T := 0.4   # wall thickness

	# --- Front room -----------------------------------------------------------
	# Foundation slab, stopping under the floor: a top coplanar with the floor
	# z-fights through it as striped triangles.
	_span(Vector3(-T, -0.3, -T), Vector3(W + T, -0.02, D + 6.0), "stone")
	_span(Vector3(0, -0.02, 0), Vector3(W, 0.0, D), "marble")                  # floor
	_span(Vector3(-T, H, -T), Vector3(W + T, H + 0.35, D + 6.0), "planks")     # ceiling slab
	for i in 11:
		var z := 0.35 + i * 0.72
		_span(Vector3(0, H - 0.26, z - 0.1), Vector3(W, H, z + 0.1), "wood")  # joists
	_span(Vector3(0, H - 0.4, D * 0.5 - 0.2), Vector3(W, H - 0.26, D * 0.5 + 0.2), "wood")  # main beam? runs along x
	var win := [[0.9, 2.5, 0.9, 3.1], [3.5, 5.1, 0.9, 3.1]]
	# Front wall: brick outside, a plaster skin inside.
	_wall_z(-0.06, T - 0.06, -T, W + T, 0.0, H + 0.35, win, "brick")
	_wall_z(0.0, 0.06, 0.0, W, 0.0, H, win, "plaster")
	# Side and back walls.
	_wall_x(-T, T, -T, D + 6.0, 0.0, H, [], "plaster")
	_wall_x(W, T, -T, D + 6.0, 0.0, H, [], "plaster")
	_wall_z(D + T, T, 0.0, W, 0.0, H, [[2.3, 3.5, 0.0, 2.4]], "plaster")
	_wall_z(D + 6.0 + T, T, 0.0, W, 0.0, H, [[2.2, 3.4, 1.0, 2.6]], "plaster")  # back room's far wall, small window
	_span(Vector3(0, -0.02, D + T), Vector3(W, 0.0, D + 6.0), "planks")
	# Delft tile skirting and a dark wood rail above it.
	_span(Vector3(0.0, 0.0, 0.0), Vector3(0.04, 0.42, D), "delft")
	_span(Vector3(W - 0.04, 0.0, 0.0), Vector3(W, 0.42, D), "delft")
	_span(Vector3(0.0, 0.0, D - 0.04), Vector3(2.3, 0.42, D), "delft")
	_span(Vector3(3.5, 0.0, D - 0.04), Vector3(W, 0.42, D), "delft")
	_span(Vector3(0.0, 0.42, 0.0), Vector3(0.06, 0.47, D), "wood")
	_span(Vector3(W - 0.06, 0.42, 0.0), Vector3(W, 0.47, D), "wood")
	# Door frame to the back room.
	_span(Vector3(2.2, 0.0, D - 0.06), Vector3(2.3, 2.5, D + 0.06), "wood")
	_span(Vector3(3.5, 0.0, D - 0.06), Vector3(3.6, 2.5, D + 0.06), "wood")
	_span(Vector3(2.2, 2.4, D - 0.06), Vector3(3.6, 2.5, D + 0.06), "wood")
	for w in win:
		_window(w[0], w[1], w[2], w[3])
	# The back room's window: glass only, facing a bright yard.
	_quad(Vector3(2.8, 1.8, D + 6.2), Vector2(1.2, 1.6), PI, mats.glass(), false)

	# --- Furniture ------------------------------------------------------------
	var tc := Vector3(3.0, 0.0, 4.0)
	_box(tc + Vector3(0, 0.74, 0), Vector3(1.7, 0.06, 1.0), "wood")
	for c in [Vector2(-0.75, -0.4), Vector2(0.75, -0.4), Vector2(-0.75, 0.4), Vector2(0.75, 0.4)]:
		_box(tc + Vector3(c.x, 0.37, c.y), Vector3(0.09, 0.74, 0.09), "wood")
	# A Turkish carpet on the table, hanging over the edges.
	var carpet := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.9, 1.2)
	carpet.mesh = pm
	carpet.position = tc + Vector3(0, 0.775, 0)
	carpet.material_override = mats.get_mat("carpet")
	root.add_child(carpet)
	var cm := mats.get_mat("carpet")
	_quad(tc + Vector3(0, 0.55, 0.6), Vector2(1.9, 0.45), 0.0, cm)
	_quad(tc + Vector3(0, 0.55, -0.6), Vector2(1.9, 0.45), PI, cm)
	_quad(tc + Vector3(0.95, 0.55, 0), Vector2(1.2, 0.45), PI * 0.5, cm)
	_quad(tc + Vector3(-0.95, 0.55, 0), Vector2(1.2, 0.45), -PI * 0.5, cm)
	_chair(tc + Vector3(0, 0, -0.95), PI)
	_chair(tc + Vector3(-1.2, 0, 0.3), PI * 0.5)
	# A brass dish and a jug on the table.
	var dish := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.16
	cyl.bottom_radius = 0.1
	cyl.height = 0.04
	dish.mesh = cyl
	dish.position = tc + Vector3(0.3, 0.8, 0.1)
	dish.material_override = mats.get_mat("brass")
	root.add_child(dish)
	var jug := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.1
	sp.height = 0.26
	jug.mesh = sp
	jug.position = tc + Vector3(-0.3, 0.9, -0.1)
	jug.material_override = mats.get_mat("delft")
	root.add_child(jug)
	# A cupboard (kast) on the left wall: carcass, panels, cornice, feet.
	var kz := 5.8
	_span(Vector3(0.0, 0.15, kz - 1.0), Vector3(0.7, 2.3, kz + 1.0), "wood")
	_span(Vector3(0.0, 2.3, kz - 1.12), Vector3(0.82, 2.48, kz + 1.12), "wood")
	for row in 2:
		for col in 2:
			var z0 := kz - 0.9 + col * 0.95
			var y0 := 0.35 + row * 1.0
			_span(Vector3(0.7, y0, z0), Vector3(0.74, y0 + 0.85, z0 + 0.85), "wood")
			_span(Vector3(0.74, y0 + 0.1, z0 + 0.1), Vector3(0.76, y0 + 0.75, z0 + 0.75), "ebony")
	for c in [kz - 0.9, kz + 0.9]:
		var foot := MeshInstance3D.new()
		var fs := SphereMesh.new()
		fs.radius = 0.12
		fs.height = 0.24
		foot.mesh = fs
		foot.position = Vector3(0.4, 0.1, c)
		foot.material_override = mats.get_mat("wood")
		root.add_child(foot)
	# Porcelain on top of the cupboard.
	for i in 3:
		var vase := MeshInstance3D.new()
		var vs := SphereMesh.new()
		vs.radius = 0.12
		vs.height = 0.34
		vase.mesh = vs
		vase.position = Vector3(0.4, 2.65, kz - 0.6 + i * 0.6)
		vase.material_override = mats.get_mat("delft")
		root.add_child(vase)
	# A landscape painting in an ebony frame on the right wall, and a mirror.
	_span(Vector3(W - 0.06, 1.5, 3.0), Vector3(W - 0.02, 2.6, 4.6), "ebony")
	_quad(Vector3(W - 0.065, 2.05, 3.8), Vector2(1.4, 0.92), -PI * 0.5, mats.get_mat("canvas"))
	_span(Vector3(W - 0.05, 1.3, 5.6), Vector3(W - 0.02, 2.1, 6.3), "gilt")
	# A brass chandelier with candles.
	var cc := Vector3(3.0, 2.6, 4.0)
	_box(Vector3(3.0, H - 0.4 - (H - 0.4 - cc.y) * 0.5, 4.0), Vector3(0.02, H - 0.4 - cc.y, 0.02), "brass")
	var ball := MeshInstance3D.new()
	var bs := SphereMesh.new()
	bs.radius = 0.12
	bs.height = 0.24
	ball.mesh = bs
	ball.position = cc
	ball.material_override = mats.get_mat("brass")
	root.add_child(ball)
	for i in 6:
		var a := TAU * i / 6.0
		var off := Vector3(cos(a), 0.0, sin(a)) * 0.42
		_box(cc + off * 0.5 + Vector3(0, -0.02, 0), Vector3(0.04, 0.03, 0.04) + off.abs() * 0.9, "brass")
		_box(cc + off + Vector3(0, 0.08, 0), Vector3(0.035, 0.14, 0.035), "wax")
		var fl := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.018
		fm.height = 0.06
		fl.mesh = fm
		fl.position = cc + off + Vector3(0, 0.18, 0)
		fl.material_override = mats.flame()
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fl)
	var cl := OmniLight3D.new()
	cl.position = cc + Vector3(0, 0.15, 0)
	cl.light_color = Color(1.0, 0.68, 0.38)
	cl.light_energy = 2.5
	cl.omni_range = 9.0
	cl.shadow_enabled = true
	cl.visible = false
	root.add_child(cl)
	night_lights.append(cl)
	# A candle on the table too.
	_box(tc + Vector3(0.5, 0.88, -0.2), Vector3(0.04, 0.16, 0.04), "wax")
	var tl := OmniLight3D.new()
	tl.position = tc + Vector3(0.5, 1.02, -0.2)
	tl.light_color = Color(1.0, 0.65, 0.35)
	tl.light_energy = 0.8
	tl.omni_range = 4.0
	tl.shadow_enabled = true
	tl.visible = false
	root.add_child(tl)
	night_lights.append(tl)

	# --- Facade above the ground floor and a stepped gable ----------------------
	var top := 10.0
	_span(Vector3(-T, H + 0.35, -T), Vector3(W + T, top, -0.06), "brick")
	for fl_y in [4.6, 7.4]:
		for wx in [[0.9, 2.5], [3.5, 5.1]]:
			_span(Vector3(wx[0], fl_y, -T - 0.02), Vector3(wx[1], fl_y + 1.9, -T + 0.02), "dark")
			_span(Vector3(wx[0] - 0.08, fl_y - 0.08, -T - 0.08), Vector3(wx[1] + 0.08, fl_y + 0.02, -T - 0.02), "stone")
			_quad(Vector3((wx[0] + wx[1]) * 0.5, fl_y + 0.95, -T - 0.04), Vector2(wx[1] - wx[0], 1.9), PI, mats.glass(), false)
			_span(Vector3(wx[0], fl_y + 1.9, -T - 0.06), Vector3(wx[1], fl_y + 2.0, -T - 0.02), "stone")
	var steps := [[-T, W + T], [0.5, W - 0.5], [1.3, W - 1.3], [2.1, W - 2.1]]
	for i in steps.size():
		var y := top + i * 0.9
		_span(Vector3(steps[i][0], y, -T), Vector3(steps[i][1], y + 0.9, -0.06), "brick")
		_span(Vector3(steps[i][0] - 0.05, y + 0.9, -T - 0.05), Vector3(steps[i][1] + 0.05, y + 1.0, 0.0), "stone")
	_span(Vector3(-T, H + 0.35, -0.06), Vector3(W + T, top + 3.6, D + 6.0), "dark")  # house body behind the facade
	# Neighbouring houses.
	var nb := [[-7.0, -T, 13.0, "brick_buff"], [W + T, 13.0, 11.5, "brick_buff"]]
	for h in nb:
		var x0: float = h[0]
		var x1: float = h[1]
		var ht: float = h[2]
		_span(Vector3(x0, -0.3, -T), Vector3(x1, ht, 14.0), h[3])
		for fy in [1.0, 4.2, 7.4, 10.4]:
			if fy + 1.9 > ht - 0.5:
				continue
			var wx0 := x0 + 1.2
			var wx1 := x1 - 1.2
			_span(Vector3(wx0, fy, -T - 0.02), Vector3(wx1, fy + 1.9, -T + 0.02), "dark")
			_quad(Vector3((wx0 + wx1) * 0.5, fy + 0.95, -T - 0.04), Vector2(wx1 - wx0, 1.9), PI, mats.glass(), false)
			_span(Vector3(wx0 - 0.08, fy - 0.1, -T - 0.08), Vector3(wx1 + 0.08, fy, -T - 0.02), "stone")
		_span(Vector3(x0 - 0.05, ht, -T - 0.08), Vector3(x1 + 0.05, ht + 0.15, 0.0), "stone")

	# --- Street, quay, canal, tree ---------------------------------------------
	_span(Vector3(-30, -0.4, -8.0), Vector3(30, -0.1, -T), "cobbles")
	# The lane and yards behind the row, so overhead views have ground.
	_span(Vector3(-30, -0.4, 14.0), Vector3(30, -0.1, 40.0), "cobbles")
	_span(Vector3(-30, -0.4, -T), Vector3(-7.0, -0.1, 14.0), "cobbles")
	_span(Vector3(13.0, -0.4, -T), Vector3(30, -0.1, 14.0), "cobbles")
	_span(Vector3(-30, -0.25, -8.4), Vector3(30, -0.05, -8.0), "stone")  # quay edge
	_span(Vector3(-30, -3.0, -8.4), Vector3(30, -0.25, -8.0), "brick")
	_span(Vector3(-30, -3.0, -40.0), Vector3(30, -2.9, -8.4), "dark")   # canal bed
	var wat := MeshInstance3D.new()
	var wp := PlaneMesh.new()
	wp.size = Vector2(60, 32)
	wat.mesh = wp
	wat.position = Vector3(0, -1.2, -24.2)
	wat.material_override = mats.water()
	root.add_child(wat)
	var tree := Vector3(8.5, -0.1, -6.6)
	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.16
	tm.bottom_radius = 0.24
	tm.height = 5.0
	trunk.mesh = tm
	trunk.position = tree + Vector3(0, 2.5, 0)
	trunk.material_override = mats.get_mat("bark")
	root.add_child(trunk)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 9:
		var blob := MeshInstance3D.new()
		var bm := SphereMesh.new()
		var r := rng.randf_range(1.2, 2.0)
		bm.radius = r
		bm.height = r * 1.7
		blob.mesh = bm
		blob.position = tree + Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(5.0, 7.5), rng.randf_range(-1.6, 1.6))
		blob.material_override = mats.get_mat("leaves")
		root.add_child(blob)


func _setup_lighting() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-30.0), deg_to_rad(168.0), 0.0)
	sun.light_energy = 2.2
	sun.light_color = Color(1.0, 0.93, 0.8)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	sun.shadow_blur = 1.5
	# Sharp, stable sun patches indoors: a big atlas and the best filter. With
	# the defaults, window-jamb shadows at a grazing angle stair-step into
	# stripes across the floor.
	RenderingServer.directional_shadow_atlas_set_size(8192, true)
	# Script-mode runs leave the root viewport without a positional shadow
	# atlas, so omni and spot lights would cast no shadows at all.
	get_root().positional_shadow_atlas_size = 4096
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	# Window shafts in the indoor fog band into stripes across the floor with
	# the default 64 depth slices; more slices and the blur filter fix it.
	RenderingServer.environment_set_volumetric_fog_volume_size(160, 192)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	sun.light_volumetric_fog_energy = 3.0
	root.add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.32, 0.5, 0.78)
	sky.sky_horizon_color = Color(0.75, 0.8, 0.85)
	sky.ground_horizon_color = Color(0.6, 0.6, 0.58)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	if style == "flat":
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	else:
		env.tonemap_mode = Environment.TONE_MAPPER_AGX
		env.tonemap_exposure = 1.1
		env.ssao_enabled = true
		env.ssao_radius = 0.8
		env.ssao_intensity = 1.5
		env.ssil_enabled = true
		env.ssr_enabled = true
		env.ssr_max_steps = 96
		env.ssr_fade_in = 0.3
		env.ssr_fade_out = 4.0
		env.ssr_depth_tolerance = 0.05
		env.glow_enabled = true
		env.glow_intensity = 0.6
		env.glow_bloom = 0.05
		env.volumetric_fog_enabled = true
		env.volumetric_fog_density = 0.004
		env.volumetric_fog_albedo = Color(1.0, 0.97, 0.92)
		env.volumetric_fog_gi_inject = 0.5
		env.volumetric_fog_length = 40.0
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.05 if style == "pbr" else 1.15
		if style == "toy":
			env.ssao_intensity = 2.2
			env.ssao_radius = 0.6
			env.glow_intensity = 0.8
			env.glow_bloom = 0.08
			env.glow_hdr_threshold = 1.6
		env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	if style != "flat":
		gi = VoxelGI.new()
		# Exactly the house (walls included), not the street: GI injected into
		# the global fog would otherwise light a box of air in front of it.
		gi.size = Vector3(6.8, 4.1, 14.85)
		gi.position = Vector3(3.0, 1.85, 6.975)
		gi.subdiv = VoxelGI.SUBDIV_128
		root.add_child(gi)
	if style != "flat":
		# Denser air indoors only, so window light shows as shafts without
		# hazing the street.
		room_fog = FogVolume.new()
		var fog := room_fog
		fog.size = Vector3(6.0, 3.6, 8.0)
		fog.position = Vector3(3.0, 1.8, 4.0)
		var fm := FogMaterial.new()
		fm.density = 0.06
		fm.albedo = Color(1.0, 0.96, 0.9)
		fog.material = fm
		root.add_child(fog)
	cam = Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	if style == "toon" or style == "toy":
		# The ink-line pass: a full-screen quad in front of the camera.
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(2, 2)
		q.mesh = qm
		q.material_override = mats.outline(style == "toy")
		q.extra_cull_margin = 16384.0
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cam.add_child(q)
		q.position = Vector3(0, 0, -1)


func _bake() -> float:
	if gi == null:
		return 0.0
	var t0 := Time.get_ticks_msec()
	gi.bake()
	return Time.get_ticks_msec() - t0


func _shot(path: String, frames: int) -> void:
	for i in frames:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)


func _palette() -> Dictionary:
	var out := {}
	for k: String in LookMaterials.FLAT:
		var c: Color = LookMaterials.FLAT[k]
		out[k] = [c.r, c.g, c.b]
	out["glass"] = [0.75, 0.82, 0.78]
	out["water"] = [0.04, 0.08, 0.07]
	out["flame"] = [1.0, 0.6, 0.2]
	return out


func _export(path: String) -> void:
	var items := []
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = node
		if m.get_parent() == cam:
			continue
		var t := m.global_transform
		var item := {
			"origin": [t.origin.x, t.origin.y, t.origin.z],
			"basis": [t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z, t.basis.z.x, t.basis.z.y, t.basis.z.z],
			"material": mats.names.get(m.material_override, "default"),
			"shadow": m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		}
		var mesh := m.mesh
		if mesh is BoxMesh:
			item.shape = "box"
			item.size = [mesh.size.x, mesh.size.y, mesh.size.z]
		elif mesh is QuadMesh:
			item.shape = "quad"
			item.size = [mesh.size.x, mesh.size.y]
		elif mesh is PlaneMesh:
			item.shape = "plane"
			item.size = [mesh.size.x, mesh.size.y]
		elif mesh is SphereMesh:
			item.shape = "sphere"
			item.size = [mesh.radius, mesh.height]
		elif mesh is CylinderMesh:
			item.shape = "cylinder"
			item.size = [maxf(mesh.top_radius, mesh.bottom_radius), mesh.height]
		else:
			continue
		items.append(item)
	var lights := []
	for l in night_lights:
		lights.append({"position": [l.position.x, l.position.y, l.position.z], "color": [l.light_color.r, l.light_color.g, l.light_color.b], "range": (l as OmniLight3D).omni_range})
	var sb := sun.global_transform.basis
	var data := {
		"note": "Godot coordinates: metres, Y up, right-handed. Generated by lookdev/lookdev.gd.",
		"meshes": items,
		"sun_direction": [-sb.z.x, -sb.z.y, -sb.z.z],
		"candles": lights,
		"cameras": {
			"day": {"position": [1.7, 1.55, 7.7], "target": [3.9, 1.3, 0.0]},
			"street": {"position": [-5.5, 1.4, -13.0], "target": [3.5, 5.0, 0.0]},
		},
		"room_fog": {"centre": [3.0, 1.8, 4.0], "size": [6.0, 3.6, 8.0]},
		"palette": _palette(),
	}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(data, "\t"))
	print("exported %d meshes to %s" % [items.size(), path])


## Build-mode view, like a dolls' house: every wall is sliced at the cut
## height (the facade lower, at the window sills, so the camera looks in from
## the canal), the slice shows as dark poche, and the camera looks down
## through a narrow lens with shallow depth of field.
const CUT_Y := 3.1
const FACADE_CUT_Y := 1.0


func _cut_height(box: AABB) -> float:
	var facade := box.position.z > -0.75 and box.end.z < 0.15 and box.size.x < 20.0
	return FACADE_CUT_Y if facade else CUT_Y


func _section(added: Array[Node], hidden: Array[Node3D]) -> void:
	var cap_mat := mats.section_cap()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = node
		if m.get_parent() == cam or not m.visible:
			continue
		var box := m.global_transform * m.get_aabb()
		var cut := _cut_height(box)
		if box.end.y <= cut + 0.001:
			continue
		m.visible = false
		hidden.append(m)
		# Only axis-aligned boxes are sliced; anything else above the cut goes.
		var boxy := (m.mesh is BoxMesh or m.mesh is ArrayMesh) and m.global_transform.basis.is_equal_approx(Basis.IDENTITY)
		if box.position.y >= cut or not boxy:
			continue
		var lo := box.position
		var hi := Vector3(box.end.x, cut, box.end.z)
		if box.size.x > 3.0 and box.size.z > 3.0 and box.size.y > 4.0:
			# A neighbour drawn as a solid block: section it as a shell with
			# a floor, so it reads as a house and not as a slab of poche.
			_shell(lo, hi, m.material_override, cap_mat, added)
			continue
		var part := _span(lo, hi, "plaster")
		part.material_override = m.material_override
		added.append(part)
		var cap := _span(Vector3(lo.x, cut - 0.004, lo.z), Vector3(hi.x, cut + 0.012, hi.z), "plaster")
		cap.material_override = cap_mat
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		added.append(cap)


func _shell(lo: Vector3, hi: Vector3, wall: Material, cap_mat: Material, added: Array[Node]) -> void:
	var t := 0.3
	var walls := [
		[lo, Vector3(hi.x, hi.y, lo.z + t)], [Vector3(lo.x, lo.y, hi.z - t), hi],
		[lo, Vector3(lo.x + t, hi.y, hi.z)], [Vector3(hi.x - t, lo.y, lo.z), hi],
	]
	for w in walls:
		var a: Vector3 = w[0]
		var b: Vector3 = w[1]
		var part := _span(a, b, "plaster")
		part.material_override = wall
		added.append(part)
		var cap := _span(Vector3(a.x, b.y - 0.004, a.z), Vector3(b.x, b.y + 0.012, b.z), "plaster")
		cap.material_override = cap_mat
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		added.append(cap)
	added.append(_span(Vector3(lo.x + t, -0.02, lo.z + t), Vector3(hi.x - t, 0.0, hi.z - t), "planks"))
	added.append(_span(Vector3(lo.x + t, 0.0, lo.z + t), Vector3(hi.x - t, hi.y, lo.z + t + 0.02), "plaster"))


func _diorama(path: String, frames: int) -> void:
	var added: Array[Node] = []
	var hidden: Array[Node3D] = []
	_section(added, hidden)
	if room_fog:
		room_fog.visible = false
	await process_frame
	_bake()
	var fov := cam.fov
	cam.fov = 24.0
	cam.position = Vector3(-4.0, 14.0, -15.5)
	cam.look_at(Vector3(3.2, 0.3, 4.2))
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 27.0
	attrs.dof_blur_far_transition = 9.0
	attrs.dof_blur_near_enabled = true
	attrs.dof_blur_near_distance = 15.0
	attrs.dof_blur_near_transition = 5.0
	attrs.dof_blur_amount = 0.1
	cam.attributes = attrs
	await _shot(path, frames)
	cam.attributes = null
	cam.fov = fov
	for n in added:
		n.queue_free()
	for m in hidden:
		m.visible = true
	if room_fog:
		room_fog.visible = true
	await process_frame
	_bake()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	style = args[0] if args.size() > 0 else "pbr"
	var out: String = args[1] if args.size() > 1 else "user://"
	var shots: PackedStringArray = (args[2] if args.size() > 2 else "day,street,diorama,night").split(",")
	mats.style = "pbr" if style == "export" else style
	_build()
	_setup_lighting()
	if style == "export":
		_export(out + "/scene.json")
		quit()
		return
	print("style %s, renderer %s on %s" % [style, RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name()])
	await process_frame
	print("VoxelGI bake: %.0f ms" % _bake())
	var frames := 30
	if "day" in shots:
		sun.directional_shadow_max_distance = 25.0
		cam.position = Vector3(1.7, 1.55, 7.7)
		cam.look_at(Vector3(3.9, 1.3, 0.0))
		await _shot("%s/look_%s_day.png" % [out, style], frames)
	if "street" in shots:
		sun.directional_shadow_max_distance = 60.0
		# Froxel fog is low resolution and bleeds through the facade, so the
		# indoor fog is switched off for views from outside (a real game would
		# fade it by whether the camera is inside).
		if room_fog:
			room_fog.visible = false
		cam.position = Vector3(-5.5, 1.4, -13.0)
		cam.look_at(Vector3(3.5, 5.0, 0.0))
		await _shot("%s/look_%s_street.png" % [out, style], frames)
	if "diorama" in shots:
		sun.directional_shadow_max_distance = 60.0
		await _diorama("%s/look_%s_diorama.png" % [out, style], frames)
	if "night" in shots:
		if room_fog:
			room_fog.visible = true
		sun.visible = false
		for l in night_lights:
			l.visible = true
		var sky: ProceduralSkyMaterial = env.sky.sky_material
		sky.sky_top_color = Color(0.02, 0.03, 0.07)
		sky.sky_horizon_color = Color(0.05, 0.06, 0.1)
		sky.ground_horizon_color = Color(0.02, 0.02, 0.03)
		sky.sky_energy_multiplier = 0.3
		cam.position = Vector3(1.7, 1.55, 7.7)
		cam.look_at(Vector3(3.9, 1.3, 0.0))
		await _shot("%s/look_%s_night.png" % [out, style], frames)
	quit()
