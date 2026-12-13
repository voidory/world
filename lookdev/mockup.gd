extends SceneTree
## Interior design mockup: the voorhuis (front hall) of an Amsterdam
## merchant's house, c. 1663, furnished from period sources (see MOCKUP.md),
## in the "toy" art direction. Renders the shots that set the design tone:
##
##   godot --path . --rendering-method forward_plus -s lookdev/mockup.gd -- <out_dir> [shots]
##
## shots: comma list of hero, detail, evening, diorama, ui, icons (default all
## but icons). "ui" is the build mode: the diorama with the game's interface
## on top, made of Control nodes; it reads item icons that "icons" renders.

const W := 5.6    # voorhuis width (x), party wall to party wall
const D := 7.0    # voorhuis depth (z), street wall to back wall
const H := 3.8    # ceiling height: voorhuizen were tall
const T := 0.35   # wall thickness
const BZ := D + T          # back room starts here
const BD := 4.0            # back room depth
const CUT_Y := 3.0         # build-mode section height
const FACADE_CUT_Y := 0.95 # the street wall is cut at the sills

var mats := LookMaterials.new()
var sun: DirectionalLight3D
var env: Environment
var cam: Camera3D
var gi: VoxelGI
var fogs: Array[FogVolume] = []
var _lead_mats := {}
var day_lights: Array[Light3D] = []
var night_lights: Array[Light3D] = []
var night_only: Array[Node3D] = []
var props := {}          # name -> Node3D, for icons and the placement ghost
var room: Node3D         # walls, floors, ceiling
var _bevel_cache := {}
var _out := "."


func _initialize() -> void:
	_run.call_deferred()


# --- Small builders -------------------------------------------------------------

func _parent(p: Node3D) -> Node3D:
	return p if p else room


## A box between two corners; bevel > 0 rounds its edges (and lets wood wear
## on them). Marked as a box so the build-mode section can slice it.
func _bx(a: Vector3, b: Vector3, mat: String, parent: Node3D = null, bevel := 0.0) -> MeshInstance3D:
	var size := (b - a).abs()
	var m := MeshInstance3D.new()
	if bevel > 0.0:
		var key := "%s|%.3f" % [size, bevel]
		if not _bevel_cache.has(key):
			_bevel_cache[key] = LookMaterials.rounded_box(size, bevel)
		m.mesh = _bevel_cache[key]
	else:
		var bm := BoxMesh.new()
		bm.size = size
		m.mesh = bm
	m.position = (a + b) * 0.5
	m.material_override = mats.get_mat(mat)
	m.set_meta("box", true)
	_parent(parent).add_child(m)
	return m


func _mi(mesh: Mesh, pos: Vector3, mat: Material, parent: Node3D = null, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.rotation = rot
	m.scale = scl
	m.material_override = mat
	_parent(parent).add_child(m)
	return m


func _lathe(profile: Array, pos: Vector3, mat: String, parent: Node3D = null, seg := 20, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	return _mi(MeshKit.lathe(PackedVector2Array(profile), seg), pos, mats.get_mat(mat), parent, rot, scl)


func _group(name: String, pos := Vector3.ZERO, rot_y := 0.0) -> Node3D:
	var g := Node3D.new()
	g.name = name
	g.position = pos
	g.rotation.y = rot_y
	root.add_child(g)
	props[name] = g
	return g


## Brass nail heads along a line, as one MultiMesh.
func _nails(parent: Node3D, pts: PackedVector3Array) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.0075
	sm.height = 0.009
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	mm.instance_count = pts.size()
	for i in pts.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pts[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mats.get_mat("brass")
	parent.add_child(mmi)


func _line(a: Vector3, b: Vector3, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := maxi(1, int(a.distance_to(b) / step))
	for i in n + 1:
		out.append(a.lerp(b, float(i) / n))
	return out


## A wall in the plane z = z0 (thickness t towards +z), with rectangular
## openings [x0, x1, y0, y1].
func _wall_z(z0: float, t: float, x0: float, x1: float, y0: float, y1: float, holes: Array, mat: String) -> void:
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
				_bx(Vector3(a, ys[k], minf(z0, z0 + t)), Vector3(b, ys[k + 1], maxf(z0, z0 + t)), mat)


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
				_bx(Vector3(minf(x0, x0 + t), ys[k], a), Vector3(maxf(x0, x0 + t), ys[k + 1], b), mat)


# --- The house ---------------------------------------------------------------------

func _build_shell() -> void:
	room = Node3D.new()
	room.name = "room"
	root.add_child(room)
	var BE := BZ + BD
	# Ground, floors and the house's foundation (kept under the floor tops).
	_bx(Vector3(-T, -0.4, -T - 4.0), Vector3(W + T, -0.02, BE + T), "stone")
	_bx(Vector3(0, -0.02, 0), Vector3(W, 0.0, D), "marble")
	_bx(Vector3(0, -0.02, BZ), Vector3(W, 0.0, BE), "tiles_red")
	_bx(Vector3(-12, -0.45, -12), Vector3(18, -0.12, -T), "cobbles")   # the street
	_bx(Vector3(-12, -0.45, BE + T), Vector3(18, -0.12, BE + 10), "cobbles")
	# Walls. Front (street) wall: two cross windows and the front door.
	var win_a := [0.6, 2.0, 0.78, 3.42]
	var win_b := [2.45, 3.85, 0.78, 3.42]
	var door := [4.4, 5.3, 0.0, 2.35]
	var fan := [4.4, 5.3, 2.5, 3.2]
	_wall_z(-T, T, -T, W + T, 0.0, H, [win_a, win_b, door, fan], "plaster")
	_bx(Vector3(4.4, 2.35, -T), Vector3(5.3, 2.5, 0.0), "oak", null, 0.01)  # door head
	# Party walls, with the back room's bed-cupboard wall on the right.
	_wall_x(-T, T, -T, BE + T, 0.0, H, [], "plaster")
	_wall_x(W, T, -T, BE + T, 0.0, H, [], "plaster")
	# Back wall with the doorway to the back room.
	var dw := [3.7, 4.62, 0.0, 2.15]
	_wall_z(D, T, 0.0, W, 0.0, H, [dw], "plaster")
	# The back room's far wall, a window over the yard.
	var bwin := [1.9, 3.5, 0.95, 2.75]
	_wall_z(BE, T, -T, W + T, 0.0, H, [bwin], "plaster")
	# Ceiling: boards above everything.
	_bx(Vector3(-T, H, -T), Vector3(W + T, H + 0.3, BE + T), "planks")
	_ceiling(0.0, D, [1.75, 3.5, 5.25])
	_ceiling(BZ, BE, [BZ + 2.0])
	# Tile skirting (two rows of Delft tiles) round the voorhuis.
	var sk := 0.27
	_bx(Vector3(0, 0, 0), Vector3(0.015, sk, D), "delft")
	_bx(Vector3(W - 0.015, 0, 0), Vector3(W, sk, 2.45), "delft")
	_bx(Vector3(W - 0.015, 0, 4.55), Vector3(W, sk, D), "delft")
	_bx(Vector3(0, 0, D - 0.015), Vector3(3.7, sk, D), "delft")
	_bx(Vector3(4.62, 0, D - 0.015), Vector3(W, sk, D), "delft")
	_bx(Vector3(0, 0, 0), Vector3(0.6, sk, 0.015), "delft")
	_bx(Vector3(2.0, 0, 0), Vector3(2.45, sk, 0.015), "delft")
	_bx(Vector3(3.85, 0, 0), Vector3(4.4, sk, 0.015), "delft")
	_bx(Vector3(0, sk, 0), Vector3(0.025, sk + 0.03, D), "oak", null, 0.008)
	_bx(Vector3(W - 0.025, sk, 0), Vector3(W, sk + 0.03, 2.45), "oak", null, 0.008)
	_bx(Vector3(W - 0.025, sk, 4.55), Vector3(W, sk + 0.03, D), "oak", null, 0.008)
	_bx(Vector3(0, sk, D - 0.025), Vector3(3.7, sk + 0.03, D), "oak", null, 0.008)
	_bx(Vector3(4.62, sk, D - 0.025), Vector3(W, sk + 0.03, D), "oak", null, 0.008)
	# Back room: one row of plain tiles.
	_bx(Vector3(0, 0, BZ), Vector3(0.015, 0.14, BE), "delft")
	_bx(Vector3(0, 0, BE - 0.015), Vector3(W, 0.14, BE), "delft")
	# Windows, door, doorway.
	_cross_window(win_a[0], win_a[1], win_a[2], win_a[3], true, false)
	_cross_window(win_b[0], win_b[1], win_b[2], win_b[3], false, true)
	_curtain(win_a[0], win_a[1], win_a[3])
	_front_door(door[0], door[1], fan[2], fan[3])
	_doorway(dw[0], dw[1], dw[3])
	_context(BE)
	_back_window(bwin[0], bwin[1], bwin[2], bwin[3], BE)


## Neighbouring houses (shells: they are only seen in the build-mode cut)
## and the canal in front, for context.
func _context(be: float) -> void:
	for side in [[-6.2, -T], [W + T, W + 6.6]]:
		var x0: float = side[0]
		var x1: float = side[1]
		var t := 0.3
		_bx(Vector3(x0, -0.02, -T), Vector3(x1, 0.0, be + T), "planks")
		_bx(Vector3(x0, 0, -T), Vector3(x1, H, -T + t), "brick_buff")
		_bx(Vector3(x0, 0, be), Vector3(x1, H, be + t), "brick_buff")
		var outer := x0 if x0 < 0 else x1 - t
		_bx(Vector3(outer, 0, -T), Vector3(outer + t, H, be + t), "brick_buff")
		_bx(Vector3(x0, 0, D), Vector3(x1, H, D + 0.2), "plaster")
		_bx(Vector3(x0, H, -T), Vector3(x1, H + 0.3, be + T), "planks")
	# Quay and canal.
	_bx(Vector3(-12, -0.45, -6.4), Vector3(18, -0.12, -T), "cobbles")
	_bx(Vector3(-12, -0.3, -6.8), Vector3(18, -0.1, -6.4), "stone", null, 0.02)
	_bx(Vector3(-12, -2.8, -6.8), Vector3(18, -0.3, -6.4), "brick")
	_bx(Vector3(-12, -2.9, -20), Vector3(18, -2.8, -6.8), "dark")
	var wp := PlaneMesh.new()
	wp.size = Vector2(30, 13.2)
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.09, 0.13, 0.1)
	wm.roughness = 0.35
	_mi(wp, Vector3(3, -1.1, -13.4), wm)
	for k in 4:
		var bx := -2.0 + k * 3.2
		_bx(Vector3(bx - 0.08, -0.12, -6.2), Vector3(bx + 0.08, 0.45, -6.04), "stone", null, 0.03)  # bollards
	_far_side()
	_neighbour_props(-6.2, -T, be)
	_neighbour_props(W + T, W + 6.6, be, true)
	# Slippers left at the doorway and a broom against the wall, after
	# Samuel van Hoogstraten's "The Slippers".
	_mi(MeshKit.blob(Vector3(0.05, 0.03, 0.12), 0.6, 0.8, 14), Vector3(3.35, 0.03, D - 0.45), mats.get_mat("serge_red"), null, Vector3(0, 0.5, 0))
	_mi(MeshKit.blob(Vector3(0.05, 0.03, 0.12), 0.6, 0.8, 14), Vector3(3.15, 0.03, D - 0.6), mats.get_mat("serge_red"), null, Vector3(0, -0.3, 1.2))
	var bg := Node3D.new()
	bg.position = Vector3(4.82, 0.0, D - 0.12)
	bg.rotation.x = deg_to_rad(-9.0)
	room.add_child(bg)
	_bx(Vector3(-0.012, 0.25, -0.012), Vector3(0.012, 1.45, 0.012), "oak", bg)
	_mi(MeshKit.blob(Vector3(0.1, 0.16, 0.04), 0.8, 0.5, 14), Vector3(0, 0.15, 0), mats.get_mat("broom"), bg)


## The far side of the canal, seen through the windows: a quay, a row of
## lindens, and gabled house fronts in brick with white window frames and
## stone bands, in shade against the afternoon sun.
func _far_side() -> void:
	_bx(Vector3(-24, -2.8, -20.4), Vector3(30, -0.3, -20.0), "brick")
	_bx(Vector3(-24, -0.3, -20.8), Vector3(30, -0.1, -20.0), "stone")
	_bx(Vector3(-24, -0.45, -26), Vector3(30, -0.12, -20.4), "cobbles")
	var cols := [Color(0.42, 0.2, 0.14), Color(0.52, 0.3, 0.2), Color(0.36, 0.18, 0.13), Color(0.6, 0.45, 0.32), Color(0.45, 0.24, 0.16), Color(0.32, 0.17, 0.12), Color(0.55, 0.34, 0.24), Color(0.4, 0.22, 0.17)]
	var x := -20.0
	var k := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	while x < 27.0:
		var w := rng.randf_range(5.2, 7.6)
		var hgt := rng.randf_range(9.5, 13.5)
		var m := _facade_mat(cols[k % cols.size()], x, w, hgt)
		var front := _bx(Vector3(x, -0.12, -34), Vector3(x + w, hgt, -26), "plaster")
		front.material_override = m
		var kind := k % 3
		if kind == 0:
			# Step gable.
			for st in 4:
				var inset := w * (0.1 + 0.1 * st)
				var b := _bx(Vector3(x + inset, hgt + st * 1.0, -26.35), Vector3(x + w - inset, hgt + (st + 1) * 1.0, -26.0), "plaster")
				b.material_override = m
		else:
			# Spout or bell gable: a triangle, cornice-topped.
			var gh := w * (0.75 if kind == 1 else 0.6)
			var tri := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w * 0.5 + 0.4, gh), Vector2(w * 0.5 - 0.4, gh)])
			var gm := _mi(MeshKit.extrude(tri, 0.35), Vector3(x, hgt, -26.175), m)
			gm.set_meta("far", true)
			_bx(Vector3(x + w * 0.5 - 0.55, hgt + gh, -26.4), Vector3(x + w * 0.5 + 0.55, hgt + gh + 0.12, -25.95), "stone")
		_bx(Vector3(x - 0.02, hgt - 0.12, -26.1), Vector3(x + w + 0.02, hgt, -25.92), "stone")
		x += w
		k += 1
	# Lindens along the far quay.
	for tx in [-16.0, -9.5, -3.0, 3.5, 10.0, 16.5, 23.0]:
		var t: float = tx + rng.randf_range(-0.8, 0.8)
		var trunk := CylinderMesh.new()
		trunk.top_radius = 0.16
		trunk.bottom_radius = 0.24
		trunk.height = 4.6
		_mi(trunk, Vector3(t, 2.2, -21.6), mats.get_mat("bark"))
		for c in 4:
			var cp := Vector3(t + rng.randf_range(-1.4, 1.4), 5.6 + rng.randf_range(-0.6, 1.4), -21.6 + rng.randf_range(-1.0, 1.0))
			var r := rng.randf_range(1.6, 2.4)
			_mi(MeshKit.blob(Vector3(r, r * 0.85, r), 1.0, 1.0, 14), cp, mats.get_mat("leaves"))


func _facade_mat(col: Color, x0: float, w: float, gable_y: float) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform vec3 col;
uniform float x0;
uniform float w;
uniform float gable_y;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float hh(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5); }
void fragment() {
	float lx = wp.x - x0;
	float y = wp.y;
	vec3 c = col * (0.9 + 0.12 * hh(floor(vec2(lx * 4.5, y * 13.0))));
	float fy = mod(y, 3.1);
	float ncol = max(2.0, floor(w / 1.7));
	float fx = fract(lx / w * ncol);
	float win = step(abs(fx - 0.5), 0.2) * step(0.55, fy) * step(fy, 2.55);
	if (y > gable_y) { win *= step(abs(lx / w - 0.5), 0.5 / ncol); }
	if (y < 3.1) { win = max(win * step(0.5 / ncol * 2.0, abs(lx / w - 0.5)), step(abs(lx / w - 0.5), 0.09) * step(fy, 2.4)); }
	float inner = step(abs(fx - 0.5), 0.17) * step(0.62, fy) * step(fy, 2.48);
	if (y < 3.1 && abs(lx / w - 0.5) < 0.09) { inner = step(abs(lx / w - 0.5), 0.075) * step(fy, 2.33); }
	float bars = inner * (step(abs(fx - 0.5), 0.008) + step(abs(fy - 1.75), 0.025));
	vec3 glass = mix(vec3(0.08, 0.09, 0.1), vec3(0.3, 0.33, 0.36), smoothstep(0.6, 2.5, fy) * hh(floor(vec2(lx * 1.3, y / 3.1))));
	c = mix(c, vec3(0.86, 0.85, 0.8), win);
	c = mix(c, glass, inner);
	c = mix(c, vec3(0.86, 0.85, 0.8), clamp(bars, 0.0, 1.0));
	c = mix(c, vec3(0.74, 0.71, 0.64), step(abs(fy - 2.75), 0.07) * (1.0 - win));
	ALBEDO = c;
	ROUGHNESS = 0.9;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("col", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("x0", x0)
	m.set_shader_parameter("w", w)
	m.set_shader_parameter("gable_y", gable_y)
	return m


## Furniture in the neighbouring houses, so the build-mode cut shows lived-in
## plots around the commission: a family room on one side, a merchant's
## ground-floor store on the other.
func _neighbour_props(x0: float, x1: float, be: float, store := false) -> void:
	var g := Node3D.new()
	room.add_child(g)
	var cx := (x0 + x1) * 0.5
	if not store:
		# Table and two benches, a box bed against the party wall, a cupboard,
		# a hearth with a hood on the outer wall, a cradle.
		_bx(Vector3(cx - 0.8, 0.7, 2.6), Vector3(cx + 0.8, 0.75, 3.5), "oak", g, 0.01)
		for lx in [cx - 0.7, cx + 0.62]:
			for lz in [2.7, 3.32]:
				_bx(Vector3(lx, 0, lz), Vector3(lx + 0.08, 0.7, lz + 0.08), "oak", g, 0.008)
		for bz in [2.2, 3.8]:
			_bx(Vector3(cx - 0.75, 0.4, bz), Vector3(cx + 0.75, 0.45, bz + 0.28), "oak", g, 0.008)
			for lx in [cx - 0.65, cx + 0.6]:
				_bx(Vector3(lx, 0, bz + 0.04), Vector3(lx + 0.05, 0.4, bz + 0.24), "oak", g, 0.006)
		_mi(MeshKit.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.11, 0.0), Vector2(0.12, 0.012), Vector2(0.11, 0.02), Vector2(0, 0.018)]), 18), Vector3(cx, 0.75, 3.05), mats.get_mat("pewter"), g)
		var bedx := x1 - 1.6 if x0 > 0 else x0 + 0.3
		# Box bed (bedstede): an oak cupboard built against the wall, read
		# in the section as panels round a made bed, not as a solid block.
		var bt := 0.035
		_bx(Vector3(bedx, 0, 5.2), Vector3(bedx + 1.3, 0.5, 6.9), "oak", g, 0.01)
		for bxx in [bedx, bedx + 1.3 - bt]:
			_bx(Vector3(bxx, 0.5, 5.2), Vector3(bxx + bt, 2.3, 6.9), "oak", g, 0.006)
		_bx(Vector3(bedx, 0.5, 5.2), Vector3(bedx + 1.3, 2.3, 5.2 + bt), "oak", g, 0.006)
		_bx(Vector3(bedx, 0.5, 6.9 - bt), Vector3(bedx + 1.3, 0.62, 6.9), "oak", g, 0.006)
		_bx(Vector3(bedx, 1.95, 6.9 - bt), Vector3(bedx + 1.3, 2.3, 6.9), "oak", g, 0.006)
		_bx(Vector3(bedx + bt, 0.5, 5.25), Vector3(bedx + 1.3 - bt, 0.66, 6.85), "linen", g, 0.03)
		_mi(MeshKit.blob(Vector3(0.5, 0.06, 0.14), 1.0, 1.0, 14), Vector3(bedx + 0.65, 0.72, 5.42), mats.get_mat("linen"), g)
		_bx(Vector3(bedx + bt, 0.66, 6.0), Vector3(bedx + 1.3 - bt, 0.7, 6.85), "wool_red", g, 0.02)
		_bx(Vector3(cx + 0.4, 0, 0.4), Vector3(cx + 1.8, 1.9, 0.95), "oak", g, 0.015)
		_bx(Vector3(cx + 0.45, 1.9, 0.35), Vector3(cx + 1.85, 2.0, 1.0), "walnut", g, 0.01)
		var hx := x0 + 0.02 if x0 < 0 else x1 - 0.72
		_bx(Vector3(hx, 0, 3.6), Vector3(hx + 0.7, 0.04, 5.0), "slate", g, 0.01)
		_bx(Vector3(hx, 1.45, 3.45), Vector3(hx + 0.75, 1.6, 5.15), "oak", g, 0.012)
		# Cradle: a hooded wicker-and-wood box on rockers.
		var cr := Vector3(cx - 1.2, 0.0, 5.6)
		for rz in [-0.36, 0.36]:
			_bx(cr + Vector3(-0.3, 0.0, rz - 0.02), cr + Vector3(0.3, 0.06, rz + 0.02), "walnut", g, 0.01)
		_bx(cr + Vector3(-0.26, 0.06, -0.42), cr + Vector3(0.26, 0.09, 0.42), "walnut", g, 0.006)
		for sx in [-0.26, 0.24]:
			_bx(cr + Vector3(sx, 0.09, -0.42), cr + Vector3(sx + 0.02, 0.36, 0.42), "walnut", g, 0.004)
		for sz in [-0.42, 0.4]:
			_bx(cr + Vector3(-0.26, 0.09, sz), cr + Vector3(0.26, 0.36 + (0.2 if sz < 0.0 else 0.0), sz + 0.02), "walnut", g, 0.004)
		_bx(cr + Vector3(-0.24, 0.09, -0.4), cr + Vector3(0.24, 0.2, 0.4), "wool_red", g, 0.02)
		_mi(MeshKit.blob(Vector3(0.2, 0.03, 0.08), 1.0, 1.0, 12), cr + Vector3(0, 0.22, -0.28), mats.get_mat("linen"), g)
	else:
		# A store: casks on their sides, sacks, crates, a counter and scales.
		var cask := [Vector2(0, -0.42), Vector2(0.24, -0.42), Vector2(0.29, -0.2), Vector2(0.3, 0.0), Vector2(0.29, 0.2), Vector2(0.24, 0.42), Vector2(0, 0.42)]
		for k in 5:
			var p := Vector3(cx - 1.6 + (k % 3) * 0.64, 0.3 + (k / 3) * 0.55, 5.6 - (k / 3) * 0.0)
			if k >= 3:
				p.x += 0.32
			_lathe(cask, p, "oak", g, 18, Vector3(PI * 0.5, 0, 0))
		for k in 6:
			var sp := Vector3(cx + 0.7 + (k % 3) * 0.48, 0.24, 1.5 + (k / 3) * 0.55)
			_mi(MeshKit.blob(Vector3(0.24, 0.3, 0.19), 0.45, 0.8, 16, 0.15), sp + Vector3(0, 0.05, 0), mats.get_mat("hessian"), g, Vector3(0, k * 0.7, 0.1 * (k % 2)))
		for k in 3:
			var c0 := Vector3(cx - 1.9, 0.0 + k * 0.42, 1.0)
			if k == 2:
				c0 += Vector3(0.15, 0, 0.1)
			_bx(c0, c0 + Vector3(0.7, 0.42, 0.55), "wood", g, 0.01)
		_bx(Vector3(cx - 0.3, 0, 3.2), Vector3(cx + 1.9, 0.95, 3.8), "oak", g, 0.015)
		_mi(MeshKit.tube(PackedVector3Array([Vector3(0, 0.95, 0), Vector3(0, 1.4, 0)]), 0.012), Vector3(cx + 0.9, 0, 3.5), mats.get_mat("brass"), g)
		_bx(Vector3(cx + 0.65, 1.39, 3.49), Vector3(cx + 1.15, 1.41, 3.51), "brass", g)


## Beamed ceiling: main beams (moerbalken) across the room on carved corbels
## (sleutelstukken) with wall posts, joists (kinderbinten) between them.
func _ceiling(z0: float, z1: float, beams: Array) -> void:
	var bh := 0.32
	var bw := 0.26
	for bz in beams:
		var z: float = bz
		_bx(Vector3(0, H - bh, z - bw * 0.5), Vector3(W, H, z + bw * 0.5), "wood", null, 0.02)
		for side in [0.0, W]:
			var post_top := H - bh
			var g := Node3D.new()
			g.position = Vector3(side, post_top, z)
			g.rotation.y = 0.0 if side == 0.0 else PI
			room.add_child(g)
			# Sleutelstuk: a modest curved bracket under the beam end, standing
			# on a short wall post (muurstijl). Profile in (out from the wall,
			# height): the post, a small roll, then an S-curve (ogee) that
			# reaches 0.22 m out to the beam's soffit.
			var poly := PackedVector2Array([Vector2(0, -0.62), Vector2(0.065, -0.62), Vector2(0.065, -0.36), Vector2(0.085, -0.345), Vector2(0.085, -0.33)])
			for k in 11:
				var t := float(k) / 10.0
				var out := 0.085 + 0.135 * (0.5 - 0.5 * cos(PI * t))
				poly.append(Vector2(out, -0.33 + 0.29 * t))
			poly.append(Vector2(0.235, -0.04))
			poly.append(Vector2(0.235, 0.0))
			poly.append(Vector2(0.0, 0.0))
			_mi(MeshKit.extrude(poly, 0.15), Vector3.ZERO, mats.get_mat("wood"), g)
			_lathe([Vector2(0, -0.06), Vector2(0.018, -0.05), Vector2(0.026, -0.028), Vector2(0.02, 0), Vector2(0, 0)], Vector3(0.033, -0.62, 0), "wood", g, 12)
	# Joists run front to back between the beams and the end walls.
	var edges: Array[float] = [z0]
	for bz in beams:
		edges.append(bz - bw * 0.5)
		edges.append(bz + bw * 0.5)
	edges.append(z1)
	for k in range(0, edges.size(), 2):
		var za := edges[k]
		var zb := edges[k + 1]
		var x := 0.25
		while x < W - 0.1:
			_bx(Vector3(x - 0.045, H - 0.12, za), Vector3(x + 0.045, H, zb), "wood", null, 0.008)
			x += 0.42


## A cross window (kruiskozijn): oak frame, mullion and transom, leaded upper
## lights, casements below with inside shutters (binnenluiken).
func _cross_window(x0: float, x1: float, y0: float, y1: float, roundel: bool, shutter_closed: bool) -> void:
	var fr := 0.08
	var zf := -0.16   # frame sits in the wall's depth
	var zi := zf + 0.09
	var ty := y0 + (y1 - y0) * 0.58
	var mx := (x0 + x1) * 0.5
	_bx(Vector3(x0, y0, zf), Vector3(x0 + fr, y1, zi), "oak", null, 0.012)
	_bx(Vector3(x1 - fr, y0, zf), Vector3(x1, y1, zi), "oak", null, 0.012)
	_bx(Vector3(x0, y1 - fr, zf), Vector3(x1, y1, zi), "oak", null, 0.012)
	_bx(Vector3(x0, y0, zf - 0.02), Vector3(x1, y0 + fr, zi), "oak", null, 0.012)
	_bx(Vector3(mx - 0.045, y0, zf), Vector3(mx + 0.045, y1, zi), "oak", null, 0.012)
	_bx(Vector3(x0, ty - 0.045, zf), Vector3(x1, ty + 0.045, zi + 0.01), "oak", null, 0.012)
	# Glass: upper lights fixed in lead; casements below.
	for half in 2:
		var gx0 := x0 + fr if half == 0 else mx + 0.045
		var gx1 := mx - 0.045 if half == 0 else x1 - fr
		var gw := gx1 - gx0
		var up_h := y1 - fr - (ty + 0.045)
		var q := QuadMesh.new()
		q.size = Vector2(gw, up_h)
		var m := _mi(q, Vector3((gx0 + gx1) * 0.5, ty + 0.045 + up_h * 0.5, zf + 0.04), mats.leaded(4, 7, roundel and half == 0))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lead_shadow(q, m.position, 4, 7)
		var lo_h := ty - 0.045 - (y0 + fr)
		var q2 := QuadMesh.new()
		q2.size = Vector2(gw, lo_h)
		var m2 := _mi(q2, Vector3((gx0 + gx1) * 0.5, y0 + fr + lo_h * 0.5, zf + 0.04), mats.leaded(4, 9, false))
		m2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_lead_shadow(q2, m2.position, 4, 9)
		# Casement frame.
		_bx(Vector3(gx0, y0 + fr, zf + 0.045), Vector3(gx1, y0 + fr + 0.035, zf + 0.075), "oak")
		_bx(Vector3(gx0, ty - 0.08, zf + 0.045), Vector3(gx1, ty - 0.045, zf + 0.075), "oak")
		# Inside shutters on the lower lights: open against the reveal, or shut.
		var sh_w := gw
		var sh_h := lo_h + 0.02
		var closed := shutter_closed and half == 1
		var sg := Node3D.new()
		room.add_child(sg)
		var hinge_x := gx0 if half == 0 else gx1
		sg.position = Vector3(hinge_x, y0 + fr - 0.01, zi + 0.005)
		sg.set_meta("facade", true)
		var sgn := 1.0 if half == 0 else -1.0
		sg.rotation.y = 0.0 if closed else sgn * deg_to_rad(-100.0)
		_shutter(sg, sh_w * sgn, sh_h)
	# Deep plastered reveal and a wooden inside sill (the window bank).
	_bx(Vector3(x0 - 0.04, y0 - 0.05, zi - 0.01), Vector3(x1 + 0.04, y0, 0.06), "oak", null, 0.012)
	# Outside stone sill.
	_bx(Vector3(x0 - 0.06, y0 - 0.1, -T - 0.06), Vector3(x1 + 0.06, y0 - 0.02, zf - 0.02), "stone", null, 0.01)
	# Iron hook for opening the shutters, a detail you see in Vermeer.
	_mi(MeshKit.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, -0.12, 0.0), Vector3(0, -0.15, 0.025)]), 0.004), Vector3(mx, ty - 0.1, zi + 0.01), mats.get_mat("iron"))


## A green serge curtain on an iron rod, drawn aside to the left of window A
## (single curtains drawn to one side are what de Hooch and Vermeer show).
func _curtain(x0: float, x1: float, y1: float) -> void:
	var ry := y1 + 0.16
	var rz := 0.16
	var rod := [Vector2(0, 0), Vector2(0.009, 0.0), Vector2(0.009, x1 - x0 + 0.4), Vector2(0, x1 - x0 + 0.4)]
	_lathe(rod, Vector3(x0 - 0.2, ry, rz), "iron", null, 8, Vector3(0, 0, -PI * 0.5))
	for x in [x0 - 0.12, x1 + 0.12]:
		_bx(Vector3(x - 0.008, ry - 0.01, 0.0), Vector3(x + 0.008, ry + 0.008, rz + 0.012), "iron")
	var g := Node3D.new()
	g.position = Vector3(x0 - 0.16, ry - 0.02, rz)
	g.set_meta("facade", true)
	room.add_child(g)
	var cw := 0.62
	var ch := ry - 0.04
	_mi(MeshKit.pleats(cw, ch, 0.03, 6.0, 0.03, 0.8, 48), Vector3.ZERO, mats.get_mat("serge_green"), g)
	# Rings on the rod.
	for k in 7:
		var rx := cw * pow(float(k) / 6.0, 1.8)
		_mi(MeshKit.blob(Vector3(0.016, 0.016, 0.006), 1.0, 1.0, 8), Vector3(rx, 0.025, 0.0), mats.get_mat("brass"), g)


## Transparent glass casts no shadow in Godot, so each leaded light gets a
## shadow-only twin, cut out with an alpha scissor, that prints the lead
## cames into the sun patches on the floor.
func _lead_shadow(q: QuadMesh, pos: Vector3, cols: int, rows: int) -> void:
	var key := "leadshadow_%d_%d" % [cols, rows]
	if not _lead_mats.has(key):
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode cull_disabled, unshaded;
void fragment() {
	vec2 f = fract(UV * vec2(%d.0, %d.0));
	float glass = step(0.05, f.x) * step(f.x, 0.95) * step(0.05, f.y) * step(f.y, 0.95);
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - glass;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
""" % [cols, rows]
		var sm := ShaderMaterial.new()
		sm.shader = sh
		_lead_mats[key] = sm
	var mi := _mi(q, pos + Vector3(0, 0, -0.005), _lead_mats[key])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


## An ebony ripple moulding framing a panel: four bevelled strips.
func _frame(g: Node3D, x0: float, x1: float, y0: float, y1: float, z: float, w: float, proud: float) -> void:
	_bx(Vector3(x0 - w, y0 - w, z), Vector3(x1 + w, y0, z + proud), "ebony", g, 0.006)
	_bx(Vector3(x0 - w, y1, z), Vector3(x1 + w, y1 + w, z + proud), "ebony", g, 0.006)
	_bx(Vector3(x0 - w, y0, z), Vector3(x0, y1, z + proud), "ebony", g, 0.006)
	_bx(Vector3(x1, y0, z), Vector3(x1 + w, y1, z + proud), "ebony", g, 0.006)


func _shutter(parent: Node3D, w: float, h: float) -> void:
	var x0 := minf(0.0, w)
	var x1 := maxf(0.0, w)
	_bx(Vector3(x0, 0, 0), Vector3(x1, h, 0.025), "oak", parent, 0.006)
	# Two raised panels.
	var ph := (h - 0.15) * 0.5
	for k in 2:
		var y := 0.05 + k * (ph + 0.05)
		_bx(Vector3(x0 + 0.05, y, 0.025), Vector3(x1 - 0.05, y + ph, 0.04), "oak", parent, 0.01)
	_mi(MeshKit.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0, 0, 0.02), Vector3(0, 0.03, 0.03)]), 0.004), Vector3((x0 + x1) * 0.5 + w * 0.3, h * 0.5, 0.04), mats.get_mat("iron"), parent)


## The front door: oak with raised panels, a leaded fanlight (bovenlicht).
func _front_door(x0: float, x1: float, fy0: float, fy1: float) -> void:
	var z := -0.12
	var g := Node3D.new()
	room.add_child(g)
	_bx(Vector3(x0, 0.0, z - 0.06), Vector3(x1, 2.35, z), "oak", null, 0.01)
	for row in 3:
		for col in 2:
			var px0 := x0 + 0.08 + col * ((x1 - x0 - 0.08) * 0.5)
			var py0 := 0.12 + row * 0.74
			_bx(Vector3(px0, py0, z), Vector3(px0 + (x1 - x0 - 0.24) * 0.5, py0 + 0.62, z + 0.02), "oak", null, 0.012)
	_mi(MeshKit.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.03, 0.01), Vector2(0.012, 0.02), Vector2(0.012, 0.06), Vector2(0, 0.065)]), 10), Vector3(x1 - 0.12, 1.1, z + 0.02), mats.get_mat("iron"), null, Vector3(PI * 0.5, 0, 0))
	_bx(Vector3(x0, fy0 - 0.04, z - 0.04), Vector3(x1, fy0 + 0.02, z + 0.04), "oak", null, 0.01)
	_bx(Vector3(x0 - 0.06, 0, z - 0.02), Vector3(x0, fy1 + 0.04, z + 0.06), "oak", null, 0.01)
	_bx(Vector3(x1, 0, z - 0.02), Vector3(x1 + 0.06, fy1 + 0.04, z + 0.06), "oak", null, 0.01)
	_bx(Vector3(x0 - 0.06, fy1, z - 0.02), Vector3(x1 + 0.06, fy1 + 0.06, z + 0.06), "oak", null, 0.01)
	var q := QuadMesh.new()
	q.size = Vector2(x1 - x0, fy1 - fy0 - 0.02)
	var m := _mi(q, Vector3((x0 + x1) * 0.5, (fy0 + fy1) * 0.5 + 0.01, z), mats.leaded(5, 4, false))
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# A stone threshold.
	_bx(Vector3(x0 - 0.05, 0.0, -T), Vector3(x1 + 0.05, 0.03, z - 0.06), "stone", null, 0.008)


## The doorway to the back room: an oak case (architrave), a stone sill and
## the door standing open against the back room's wall.
func _doorway(x0: float, x1: float, top: float) -> void:
	var cw := 0.09
	for zf in [D - 0.025, BZ]:
		var z0: float = zf
		var z1: float = zf + 0.025
		_bx(Vector3(x0 - cw, 0, z0), Vector3(x0, top + cw, z1), "oak", null, 0.01)
		_bx(Vector3(x1, 0, z0), Vector3(x1 + cw, top + cw, z1), "oak", null, 0.01)
		_bx(Vector3(x0 - cw, top, z0), Vector3(x1 + cw, top + cw, z1), "oak", null, 0.01)
	_bx(Vector3(x0, 0, D), Vector3(x0 + 0.03, top, BZ), "oak")
	_bx(Vector3(x1 - 0.03, 0, D), Vector3(x1, top, BZ), "oak")
	_bx(Vector3(x0, top - 0.03, D), Vector3(x1, top, BZ), "oak")
	_bx(Vector3(x0, 0.0, D), Vector3(x1, 0.025, BZ), "stone", null, 0.006)
	# Door leaf, open 100 degrees into the back room, hinged on the left.
	var g := Node3D.new()
	g.position = Vector3(x0 + 0.03, 0.0, BZ)
	g.rotation.y = deg_to_rad(-100.0)
	room.add_child(g)
	var w := x1 - x0 - 0.06
	_bx(Vector3(0, 0.01, 0), Vector3(w, top - 0.04, 0.045), "oak", g, 0.008)
	for k in 2:
		_bx(Vector3(0.08, 0.15 + k * 1.0, -0.012), Vector3(w - 0.08, 0.95 + k * 1.0, 0.0), "oak", g, 0.01)
		_bx(Vector3(0.08, 0.15 + k * 1.0, 0.045), Vector3(w - 0.08, 0.95 + k * 1.0, 0.057), "oak", g, 0.01)


func _back_window(x0: float, x1: float, y0: float, y1: float, z_wall: float) -> void:
	var zf := z_wall + 0.12
	var fr := 0.07
	var mx := (x0 + x1) * 0.5
	_bx(Vector3(x0, y0, zf), Vector3(x0 + fr, y1, zf + 0.08), "oak", null, 0.01)
	_bx(Vector3(x1 - fr, y0, zf), Vector3(x1, y1, zf + 0.08), "oak", null, 0.01)
	_bx(Vector3(x0, y1 - fr, zf), Vector3(x1, y1, zf + 0.08), "oak", null, 0.01)
	_bx(Vector3(x0, y0, zf), Vector3(x1, y0 + fr, zf + 0.08), "oak", null, 0.01)
	_bx(Vector3(mx - 0.04, y0, zf), Vector3(mx + 0.04, y1, zf + 0.08), "oak", null, 0.01)
	for half in 2:
		var gx0 := x0 + fr if half == 0 else mx + 0.04
		var gx1 := mx - 0.04 if half == 0 else x1 - fr
		var q := QuadMesh.new()
		q.size = Vector2(gx1 - gx0, y1 - y0 - 2 * fr)
		var m := _mi(q, Vector3((gx0 + gx1) * 0.5, (y0 + y1) * 0.5, zf + 0.04), mats.leaded(4, 8, false), null, Vector3(0, PI, 0))
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bx(Vector3(x0 - 0.04, y0 - 0.05, z_wall - 0.04), Vector3(x1 + 0.04, y0, zf), "oak", null, 0.01)


# --- Furniture and props ----------------------------------------------------------------

## The fireplace (schouw) on the right wall: tiled cheeks and back, an iron
## fireback, Tuscan columns carrying the mantel, a pleated mantel cloth
## (schoorsteenkleed), a plastered hood with a chimney-piece painting.
func _fireplace() -> void:
	var g := _group("fireplace")
	var zc := 3.5
	var z0 := zc - 1.05
	var z1 := zc + 1.05
	var xw := W            # wall face
	var depth := 0.62
	var mh := 1.5          # underside of the mantel
	# Hearth slab and cheeks.
	_bx(Vector3(xw - depth - 0.25, 0.0, z0 - 0.05), Vector3(xw, 0.03, z1 + 0.05), "slate", g, 0.01)
	for z in [z0 + 0.08, z1 - 0.08]:
		var zz: float = z
		_bx(Vector3(xw - depth + 0.08, 0.03, zz - 0.06), Vector3(xw, mh, zz + 0.06), "plaster", g)
		var tz0 := zz + 0.06 if zz < zc else zz - 0.072
		_bx(Vector3(xw - depth + 0.08, 0.03, tz0), Vector3(xw, mh - 0.05, tz0 + 0.012), "delft_fig", g)
	# The back of the opening: small bricks, sooted black towards the top,
	# with a cast-iron fireback (arched, in relief) standing against it.
	_bx(Vector3(xw - 0.02, 0.03, z0 + 0.14), Vector3(xw, mh - 0.05, z1 - 0.14), "firebrick", g)
	var fbp := PackedVector2Array([Vector2(-0.52, 0.0), Vector2(0.52, 0.0), Vector2(0.52, 0.6)])
	for k in 13:
		var t := PI * k / 12.0
		fbp.append(Vector2(0.52 * cos(t), 0.6 + 0.24 * sin(t)))
	fbp.append(Vector2(-0.52, 0.6))
	_mi(MeshKit.extrude(fbp, 0.025), Vector3(xw - 0.035, 0.03, zc), mats.get_mat("fireback"), g, Vector3(0, -PI * 0.5, 0))
	# Soot creeping up the tiled cheeks and the underside of the mantel.
	for z in [z0 + 0.14, z1 - 0.14]:
		var zz: float = z
		var sq := QuadMesh.new()
		sq.size = Vector2(depth - 0.1, 0.5)
		var sm := _mi(sq, Vector3(xw - depth * 0.5 + 0.03, mh - 0.3, zz + (0.015 if zz < zc else -0.015)), _soot_mat(), g, Vector3(0, 0.0 if zz < zc else PI, 0))
		sm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Columns.
	var col := [Vector2(0, 0.05), Vector2(0.085, 0.05), Vector2(0.085, 0.08), Vector2(0.072, 0.1), Vector2(0.068, 0.13),
		Vector2(0.066, 0.5), Vector2(0.062, 1.0), Vector2(0.056, 1.3), Vector2(0.056, 1.32), Vector2(0.074, 1.35),
		Vector2(0.074, 1.37), Vector2(0.064, 1.38), Vector2(0, 1.38)]
	for z in [z0 + 0.12, z1 - 0.12]:
		var zz: float = z
		_bx(Vector3(xw - depth - 0.1, 0.03, zz - 0.1), Vector3(xw - depth + 0.1, 0.09, zz + 0.1), "stone", g, 0.012)
		_lathe(col, Vector3(xw - depth, 0.04, zz), "stone", g, 20)
		_bx(Vector3(xw - depth - 0.095, 1.42, zz - 0.095), Vector3(xw - depth + 0.095, mh, zz + 0.095), "stone", g, 0.01)
	# Mantel beam and shelf.
	_bx(Vector3(xw - depth - 0.12, mh, z0 - 0.05), Vector3(xw, mh + 0.16, z1 + 0.05), "oak", g, 0.015)
	_bx(Vector3(xw - depth - 0.2, mh + 0.16, z0 - 0.12), Vector3(xw, mh + 0.21, z1 + 0.12), "oak", g, 0.015)
	_bx(Vector3(xw - depth - 0.16, mh + 0.21, z0 - 0.08), Vector3(xw, mh + 0.24, z1 + 0.08), "oak", g, 0.01)
	# Mantel cloth: pleated, scalloped hem, fringe, along the front and returns.
	var cloth_w := (z1 + 0.12) - (z0 - 0.12)
	_mi(MeshKit.pleats(cloth_w, 0.3, 0.012, 22.0, 0.05), Vector3(xw - depth - 0.215, mh + 0.205, z1 + 0.12), mats.get_mat("serge_red"), g, Vector3(0, PI * 0.5, 0))
	for side in [z0 - 0.125, z1 + 0.125]:
		var sz: float = side
		var rot := 0.0 if sz < zc else PI
		var px := xw - depth - 0.2 if sz < zc else xw
		_mi(MeshKit.pleats(depth + 0.2, 0.3, 0.01, 6.0, 0.05), Vector3(px, mh + 0.205, sz), mats.get_mat("serge_red"), g, Vector3(0, rot, 0))
	# Hood up to the ceiling.
	var hood := MeshKit.frustum(Vector2(xw - depth + 0.04, z0 + 0.02), Vector2(xw, z1 - 0.02), Vector2(xw - 0.32, z0 + 0.3), Vector2(xw, z1 - 0.3), mh + 0.24, H)
	var hm := _mi(hood, Vector3.ZERO, mats.get_mat("plaster"), g)
	hm.set_meta("frustum", [Vector2(xw - depth + 0.04, z0 + 0.02), Vector2(xw, z1 - 0.02), Vector2(xw - 0.32, z0 + 0.3), Vector2(xw, z1 - 0.3), mh + 0.24, H])
	_bx(Vector3(xw - 0.36, H - 0.14, z0 + 0.24), Vector3(xw, H - 0.0, z1 - 0.24), "oak", g, 0.01)
	# Chimney-piece: a seascape, hung on the sloping hood.
	var hood_slope := atan2(depth - 0.04 - 0.32, H - mh - 0.24)
	var py := 2.6
	var front_x := xw - depth + 0.04 + (py - mh - 0.24) / (H - mh - 0.24) * (depth - 0.36)
	var pg := Node3D.new()
	pg.position = Vector3(front_x - 0.03, py, zc)
	pg.rotation = Vector3(0, -PI * 0.5, 0)
	g.add_child(pg)
	pg.rotate_object_local(Vector3.RIGHT, -hood_slope)
	_painting(pg, Vector2(1.05, 0.72), "canvas_sea", 0.08)
	# Andirons, logs; embers and flames only in the evening.
	var dog := [Vector2(0, 0), Vector2(0.035, 0), Vector2(0.035, 0.02), Vector2(0.018, 0.04), Vector2(0.016, 0.2),
		Vector2(0.028, 0.24), Vector2(0.032, 0.29), Vector2(0.018, 0.33), Vector2(0.014, 0.36), Vector2(0, 0.37)]
	for z in [zc - 0.32, zc + 0.32]:
		var zz: float = z
		var fx := xw - depth + 0.1
		_bx(Vector3(fx, 0.1, zz - 0.011), Vector3(xw - 0.08, 0.122, zz + 0.011), "iron", g)
		_bx(Vector3(xw - 0.1, 0.03, zz - 0.011), Vector3(xw - 0.08, 0.12, zz + 0.011), "iron", g)
		_lathe(dog, Vector3(fx, 0.03, zz), "iron", g, 12, Vector3.ZERO, Vector3(0.85, 0.82, 0.85))
		_mi(MeshKit.blob(Vector3(0.032, 0.032, 0.032)), Vector3(fx, 0.03 + 0.37 * 0.82 + 0.028, zz), mats.get_mat("brass"), g)
	var logm := CylinderMesh.new()
	logm.top_radius = 0.055
	logm.bottom_radius = 0.06
	logm.height = 0.85
	# Two charred logs on the andirons, a split one fallen into the ash.
	for k in 2:
		_mi(logm, Vector3(xw - 0.24 - k * 0.15, 0.178 + k * 0.012, zc + k * 0.05), mats.get_mat("bark"), g, Vector3(PI * 0.5, 0.0, 0.07 * k))
	var small := CylinderMesh.new()
	small.top_radius = 0.032
	small.bottom_radius = 0.04
	small.height = 0.5
	_mi(small, Vector3(xw - 0.3, 0.07, zc - 0.05), mats.get_mat("bark"), g, Vector3(PI * 0.5, 0.0, 0.0), Vector3.ONE)
	g.get_child(g.get_child_count() - 1).rotation = Vector3(PI * 0.5, 0.35, 0.0)
	# Ash bed, with a few coals still glowing under it by day.
	_mi(MeshKit.blob(Vector3(0.3, 0.025, 0.46), 1.0, 1.0, 20), Vector3(xw - 0.3, 0.03, zc), mats.get_mat("ash"), g)
	for k in 5:
		var cp := Vector3(xw - 0.22 - fposmod(k * 0.37, 0.2), 0.045, zc - 0.2 + k * 0.1)
		_mi(MeshKit.blob(Vector3(0.025, 0.014, 0.02), 0.7, 1.0, 10), cp, mats.get_mat("ember"), g, Vector3(0, k * 1.3, 0))
	var embers := _mi(MeshKit.blob(Vector3(0.24, 0.05, 0.38), 0.7, 1.0, 18), Vector3(xw - 0.3, 0.05, zc), mats.get_mat("ember"), g)
	night_only.append(embers)
	# Flames in two layers: broad orange tongues behind, small bright ones
	# in front licking the logs; every billboard has its own shape.
	var frng := RandomNumberGenerator.new()
	frng.seed = 7
	for k in 11:
		var inner := k >= 7
		var fq := QuadMesh.new()
		var hgt := frng.randf_range(0.22, 0.46) if not inner else frng.randf_range(0.12, 0.22)
		fq.size = Vector2(hgt * frng.randf_range(0.55, 0.85), hgt)
		var fz := zc + frng.randf_range(-0.3, 0.3)
		var fxp := xw - 0.3 - frng.randf_range(0.0, 0.12) - (0.06 if inner else 0.0)
		var f := _mi(fq, Vector3(fxp, 0.17 + hgt * 0.5, fz), _fire_mat(k, inner), g)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		night_only.append(f)
	var fl := OmniLight3D.new()
	fl.position = Vector3(xw - 0.55, 0.45, zc)
	fl.light_color = Color(1.0, 0.55, 0.25)
	fl.light_energy = 1.7
	fl.omni_range = 6.0
	fl.shadow_enabled = true
	g.add_child(fl)
	night_lights.append(fl)
	# Fire irons and a pair of bellows leaning on the cheek.
	_mi(MeshKit.tube(PackedVector3Array([Vector3(0, 0, 0), Vector3(0.0, 0.9, 0.02)]), 0.008), Vector3(xw - depth - 0.05, 0.03, z1 + 0.06), mats.get_mat("iron"), g)
	_mi(MeshKit.blob(Vector3(0.025, 0.04, 0.025)), Vector3(xw - depth - 0.05, 0.95, z1 + 0.08), mats.get_mat("brass"), g)


## Painting in an ebony frame with a stepped (rippled) moulding. Built in the
## parent's XY plane facing +Z.
func _painting(parent: Node3D, size: Vector2, canvas: String, fw: float) -> void:
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	var q := QuadMesh.new()
	q.size = size
	_mi(q, Vector3(0, 0, 0.012), mats.get_mat(canvas), parent)
	_bx(Vector3(-hw, -hh, -0.005), Vector3(hw, hh, 0.006), "dark", parent)
	for lvl in 3:
		var o := fw * (1.0 - lvl * 0.3)
		var d := 0.02 + lvl * 0.012
		var w2 := fw * 0.38
		var mat := "ebony" if lvl != 1 else "gilt"
		if lvl == 1:
			w2 = 0.008
		var inset := lvl * fw * 0.3
		_bx(Vector3(-hw - fw + inset, -hh - fw + inset, 0), Vector3(hw + fw - inset, -hh - fw + inset + w2, d), mat, parent, 0.004)
		_bx(Vector3(-hw - fw + inset, hh + fw - inset - w2, 0), Vector3(hw + fw - inset, hh + fw - inset, d), mat, parent, 0.004)
		_bx(Vector3(-hw - fw + inset, -hh - fw + inset, 0), Vector3(-hw - fw + inset + w2, hh + fw - inset, d), mat, parent, 0.004)
		_bx(Vector3(hw + fw - inset - w2, -hh - fw + inset, 0), Vector3(hw + fw - inset, hh + fw - inset, d), mat, parent, 0.004)
	# Hanging cord to a nail, as paintings hung forward from the wall.


## Hang a painting on a wall: wall "x0" (left, facing +x), "xW" (right), "zD"
## (back, facing -z). centre is (along-wall, height).
func _hang(name: String, wall: String, c: Vector2, size: Vector2, canvas: String, fw := 0.08) -> Node3D:
	var g := _group(name)
	var tilt := deg_to_rad(4.0)  # hung forward on a cord
	if wall == "x0":
		g.position = Vector3(0.04, c.y, c.x)
		g.rotation = Vector3(0, PI * 0.5, 0)
	elif wall == "xW":
		g.position = Vector3(W - 0.04, c.y, c.x)
		g.rotation = Vector3(0, -PI * 0.5, 0)
	else:
		g.position = Vector3(c.x, c.y, D - 0.04)
		g.rotation = Vector3(0, PI, 0)
	g.rotate_object_local(Vector3.RIGHT, tilt)
	_painting(g, size, canvas, fw)
	return g


## A kussenkast: the Holland cupboard with bulging "cushion" panels, on bun
## feet, under a heavy cornice, with a five-piece porcelain garniture on top.
func _kast() -> void:
	var g := _group("kast", Vector3(0.03, 0.0, 5.15), PI * 0.5)
	# Local: x along the wall (width), z out into the room, y up. Back at z = 0.
	var w := 2.1
	var dp := 0.72
	var hw := w * 0.5
	for c in [Vector2(-hw + 0.1, 0.1), Vector2(hw - 0.1, 0.1), Vector2(-hw + 0.1, dp - 0.1), Vector2(hw - 0.1, dp - 0.1)]:
		_mi(MeshKit.blob(Vector3(0.08, 0.065, 0.08), 0.8, 1.0, 16), Vector3(c.x, 0.065, c.y), mats.get_mat("walnut"), g)
	_bx(Vector3(-hw - 0.04, 0.12, 0.0), Vector3(hw + 0.04, 0.3, dp + 0.04), "oak", g, 0.015)
	_bx(Vector3(-hw - 0.06, 0.28, 0.0), Vector3(hw + 0.06, 0.33, dp + 0.06), "oak", g, 0.015)
	# Drawer zone: two drawers, each a low walnut cushion in an ebony
	# ripple moulding, with a brass drop pull.
	_bx(Vector3(-hw, 0.33, 0.0), Vector3(hw, 0.62, dp), "oak", g, 0.01)
	for s in [-1.0, 1.0]:
		var cx: float = s * hw * 0.5
		_bx(Vector3(cx - hw * 0.5 + 0.05, 0.36, dp), Vector3(cx + hw * 0.5 - 0.05, 0.59, dp + 0.012), "oak", g, 0.006)
		_frame(g, cx - 0.36, cx + 0.36, 0.405, 0.545, dp + 0.012, 0.022, 0.016)
		_mi(MeshKit.blob(Vector3(0.355, 0.068, 0.026), 0.35, 0.3, 28), Vector3(cx, 0.475, dp + 0.012), mats.get_mat("walnut"), g)
		_mi(MeshKit.tube(PackedVector3Array([Vector3(-0.025, 0, 0), Vector3(-0.02, -0.025, 0.004), Vector3(0, -0.035, 0.006), Vector3(0.02, -0.025, 0.004), Vector3(0.025, 0, 0)]), 0.003), Vector3(cx, 0.48, dp + 0.045), mats.get_mat("brass"), g)
		_mi(MeshKit.blob(Vector3(0.012, 0.012, 0.006)), Vector3(cx, 0.483, dp + 0.04), mats.get_mat("brass"), g)
	_bx(Vector3(-hw - 0.03, 0.62, 0.0), Vector3(hw + 0.03, 0.67, dp + 0.03), "oak", g, 0.012)
	# Door zone: the cushions ("kussens") that give the cupboard its name:
	# a big bulging walnut panel on each door, framed in ebony, and tall
	# narrow cushions on the three stiles.
	_bx(Vector3(-hw, 0.67, 0.0), Vector3(hw, 1.86, dp), "oak", g, 0.01)
	var door_w := (w - 0.36) * 0.5
	for s in [-1.0, 1.0]:
		var cx: float = s * (0.06 + door_w * 0.5)
		_bx(Vector3(cx - door_w * 0.5, 0.71, dp), Vector3(cx + door_w * 0.5, 1.82, dp + 0.02), "oak", g, 0.012)
		var cw := door_w * 0.5 - 0.1
		_frame(g, cx - cw - 0.012, cx + cw + 0.012, 1.265 - 0.452, 1.265 + 0.452, dp + 0.02, 0.03, 0.022)
		_mi(MeshKit.blob(Vector3(cw, 0.44, 0.055), 0.32, 0.3, 32), Vector3(cx, 1.265, dp + 0.02), mats.get_mat("walnut"), g)
		# Keyhole escutcheon on the meeting stile side.
		_mi(MeshKit.blob(Vector3(0.016, 0.028, 0.004), 1.0, 1.0, 10), Vector3(cx - s * (door_w * 0.5 - 0.035), 1.24, dp + 0.022), mats.get_mat("brass"), g)
	for cx in [-hw + 0.06, 0.0, hw - 0.06]:
		var x: float = cx
		_frame(g, x - 0.03, x + 0.03, 0.83, 1.7, dp, 0.016, 0.014)
		_mi(MeshKit.blob(Vector3(0.028, 0.43, 0.024), 0.3, 0.3, 16), Vector3(x, 1.265, dp), mats.get_mat("walnut"), g)
	# Cornice: architrave, a frieze with a long cushion, then a deep cove and
	# a projecting top: the heavy crown these cupboards are known for.
	_bx(Vector3(-hw - 0.03, 1.86, 0.0), Vector3(hw + 0.03, 1.93, dp + 0.03), "oak", g, 0.012)
	_bx(Vector3(-hw - 0.01, 1.93, 0.0), Vector3(hw + 0.01, 2.1, dp + 0.01), "oak", g, 0.008)
	_frame(g, -hw + 0.14, hw - 0.14, 1.965, 2.065, dp + 0.01, 0.018, 0.014)
	_mi(MeshKit.blob(Vector3(hw - 0.14, 0.05, 0.03), 0.3, 0.25, 32), Vector3(0, 2.015, dp + 0.01), mats.get_mat("walnut"), g)
	_bx(Vector3(-hw - 0.05, 2.1, 0.0), Vector3(hw + 0.05, 2.14, dp + 0.05), "oak", g, 0.012)
	var cove := PackedVector2Array([Vector2(0, 0)])
	for k in 9:
		var t := PI * 0.5 * k / 8.0
		cove.append(Vector2(0.13 * (1.0 - cos(t)), 0.11 * sin(t)))
	cove.append(Vector2(0, 0.11))
	_mi(MeshKit.extrude(cove, w + 0.1 + 0.26), Vector3(0, 2.14, dp + 0.05), mats.get_mat("oak"), g, Vector3(0, -PI * 0.5, 0))
	for s in [-1.0, 1.0]:
		_mi(MeshKit.extrude(cove, dp + 0.05), Vector3(s * (hw + 0.05), 2.14, (dp + 0.05) * 0.5), mats.get_mat("oak"), g, Vector3(0, 0.0 if s > 0 else PI, 0))
	_bx(Vector3(-hw - 0.2, 2.25, 0.0), Vector3(hw + 0.2, 2.31, dp + 0.2), "walnut", g, 0.015)
	_bx(Vector3(-hw - 0.17, 2.31, 0.0), Vector3(hw + 0.17, 2.33, dp + 0.17), "oak", g, 0.008)
	# Garniture: three covered jars and two beakers (Chinese porcelain).
	var jar := [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.062, 0.01), Vector2(0.055, 0.02), Vector2(0.075, 0.06),
		Vector2(0.11, 0.16), Vector2(0.12, 0.22), Vector2(0.105, 0.3), Vector2(0.07, 0.34), Vector2(0.055, 0.35),
		Vector2(0.06, 0.36), Vector2(0.077, 0.365), Vector2(0.07, 0.38), Vector2(0.03, 0.39), Vector2(0.02, 0.4),
		Vector2(0.03, 0.415), Vector2(0, 0.425)]
	var beaker := [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.065, 0.01), Vector2(0.055, 0.03), Vector2(0.07, 0.08),
		Vector2(0.06, 0.13), Vector2(0.045, 0.16), Vector2(0.05, 0.19), Vector2(0.07, 0.26), Vector2(0.09, 0.32),
		Vector2(0.083, 0.32), Vector2(0.065, 0.27), Vector2(0.045, 0.2), Vector2(0, 0.2)]
	var xs := [-0.82, -0.42, 0.0, 0.42, 0.82]
	for i in 5:
		var prof: Array = jar if i % 2 == 0 else beaker
		var sc := 1.0 if i == 2 else (0.88 if i % 2 == 0 else 0.95)
		_lathe(prof, Vector3(xs[i], 2.33, dp * 0.5), "porcelain", g, 24, Vector3(0, i * 0.7, 0), Vector3(sc, sc, sc))


## A table with bulbous turned legs, covered by a Turkish carpet that falls in
## folds; a still life on it.
func _table() -> void:
	var g := _group("table", Vector3(2.35, 0.0, 3.05))
	var tw := 1.5
	var td := 0.92
	var th := 0.76
	var leg := [Vector2(0, 0.0), Vector2(0.034, 0.0), Vector2(0.034, 0.01), Vector2(0.045, 0.03), Vector2(0.07, 0.08),
		Vector2(0.088, 0.15), Vector2(0.092, 0.2), Vector2(0.085, 0.26), Vector2(0.06, 0.31), Vector2(0.04, 0.33),
		Vector2(0.05, 0.35), Vector2(0.034, 0.37), Vector2(0.034, 0.44), Vector2(0, 0.44)]
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
		var p := Vector3(c.x * (tw * 0.5 - 0.1), 0.0, c.y * (td * 0.5 - 0.1))
		_bx(p + Vector3(-0.035, 0, -0.035), p + Vector3(0.035, 0.13, 0.035), "oak", g, 0.008)
		_lathe(leg, p + Vector3(0, 0.13, 0), "oak", g, 20)
		_bx(p + Vector3(-0.035, 0.57, -0.035), p + Vector3(0.035, th - 0.04, 0.035), "oak", g, 0.006)
	# Stretchers near the floor (worn by feet).
	_bx(Vector3(-tw * 0.5 + 0.1, 0.04, -td * 0.5 + 0.08), Vector3(tw * 0.5 - 0.1, 0.1, -td * 0.5 + 0.12), "oak", g, 0.01)
	_bx(Vector3(-tw * 0.5 + 0.1, 0.04, td * 0.5 - 0.12), Vector3(tw * 0.5 - 0.1, 0.1, td * 0.5 - 0.08), "oak", g, 0.01)
	_bx(Vector3(-tw * 0.5 + 0.08, 0.04, -td * 0.5 + 0.1), Vector3(-tw * 0.5 + 0.12, 0.1, td * 0.5 - 0.1), "oak", g, 0.01)
	_bx(Vector3(tw * 0.5 - 0.12, 0.04, -td * 0.5 + 0.1), Vector3(tw * 0.5 - 0.08, 0.1, td * 0.5 - 0.1), "oak", g, 0.01)
	_bx(Vector3(-tw * 0.5 + 0.06, th - 0.15, -td * 0.5 + 0.06), Vector3(tw * 0.5 - 0.06, th - 0.04, td * 0.5 - 0.06), "oak", g, 0.01)
	_bx(Vector3(-tw * 0.5, th - 0.04, -td * 0.5), Vector3(tw * 0.5, th, td * 0.5), "oak", g, 0.012)
	# The carpet: lies on the top, hangs in folds, touches the floor.
	var dpts := MeshKit.drape_points(Vector2(tw * 0.5, td * 0.5), th + 0.004, Vector2(tw * 0.5 + 0.62, td * 0.5 + 0.56), 160, 8.0, 3)
	var dm := _mi(MeshKit._grid_mesh(dpts, true), Vector3.ZERO, mats.get_mat("carpet"), g)
	# Knotted warp fringe on the two short ends.
	_mi(MeshKit.fringe(dpts, 0.065, 1), Vector3.ZERO, mats.get_mat("linen"), g)
	# A linen napkin with a pewter plate, a lemon peeled in a spiral, a
	# knife; a roemer of white wine; a pewter jug; a letter; a candlestick.
	var top := th + 0.006
	# Cloth and paper are thin sheets with a crease, not slabs.
	_mi(MeshKit.pleats(0.38, 0.3, 0.003, 1.5, 0.0, 0.0, 24), Vector3(-0.4, top + 0.003, 0.34), mats.get_mat("linen"), g, Vector3(PI * 0.5, -0.12, 0))
	_mi(MeshKit.pleats(0.26, 0.1, 0.004, 1.0, 0.0, 0.0, 16), Vector3(-0.36, top + 0.008, 0.37), mats.get_mat("linen"), g, Vector3(PI * 0.5, -0.2, 0))
	var plate := [Vector2(0, 0), Vector2(0.085, 0), Vector2(0.095, 0.008), Vector2(0.125, 0.014), Vector2(0.135, 0.018),
		Vector2(0.13, 0.02), Vector2(0.1, 0.013), Vector2(0.085, 0.009), Vector2(0, 0.009)]
	_lathe(plate, Vector3(-0.2, top + 0.006, 0.2), "pewter", g, 28)
	_contact(g, Vector3(-0.2, top, 0.2), 0.15)
	var lemon_pos := Vector3(-0.22, top + 0.05, 0.19)
	_mi(MeshKit.blob(Vector3(0.045, 0.035, 0.035), 1.0, 1.0, 20, 0.35), lemon_pos, mats.get_mat("lemon"), g, Vector3(0, 0.6, 0.15))
	_mi(MeshKit.blob(Vector3(0.03, 0.034, 0.034), 1.0, 1.0, 16), lemon_pos + Vector3(0.025, -0.002, 0.018), mats.get_mat("pith"), g, Vector3(0, 0.6, 0.15))
	# The peel: a spiral ribbon unwinding from the lemon, over the plate's rim
	# and down onto the carpet, as in so many Dutch still lifes.
	var pts := PackedVector3Array()
	var sides := PackedVector3Array()
	for k in 40:
		var t := float(k) / 39.0
		var ang := t * TAU * 2.2
		var rad := 0.036 + t * 0.03
		var c := lemon_pos + Vector3(0.03 + t * 0.12, 0.0, 0.02 + t * 0.07)
		var p := c + Vector3(cos(ang) * rad, 0.0, sin(ang) * rad)
		var floor_y := top + 0.008 if t > 0.55 else top + 0.025
		p.y = maxf(lemon_pos.y - t * 0.12, floor_y) + 0.004 * sin(ang * 2.0)
		pts.append(p)
		var radial := Vector3(cos(ang), 0, sin(ang))
		sides.append(Vector3(0, 0.008, 0).lerp(radial * 0.008, clampf((t - 0.4) * 3.0, 0.0, 0.85)))
	_mi(MeshKit.ribbon(pts, sides), Vector3.ZERO, mats.get_mat("lemon"), g)
	_bx(Vector3(-0.09, top + 0.02, 0.24), Vector3(0.09, top + 0.024, 0.255), "pewter", g, 0.001)  # knife blade
	_bx(Vector3(0.09, top + 0.018, 0.238), Vector3(0.17, top + 0.03, 0.257), "ebony", g, 0.004)    # handle
	# Roemer.
	var roemer := [Vector2(0, 0), Vector2(0.036, 0), Vector2(0.038, 0.006), Vector2(0.03, 0.012), Vector2(0.022, 0.02),
		Vector2(0.021, 0.075), Vector2(0.024, 0.085), Vector2(0.038, 0.105), Vector2(0.046, 0.135), Vector2(0.045, 0.165),
		Vector2(0.042, 0.165), Vector2(0.042, 0.135), Vector2(0.033, 0.105), Vector2(0.02, 0.088), Vector2(0, 0.088)]
	var rp := Vector3(0.0, top, 0.14)
	_mi(MeshKit.lathe(PackedVector2Array(roemer), 24), rp, mats.roemer(), g)
	_contact(g, rp, 0.05)
	var wine := CylinderMesh.new()
	wine.top_radius = 0.039
	wine.bottom_radius = 0.03
	wine.height = 0.03
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.72, 0.62, 0.22)
	wm.roughness = 0.05
	_mi(wine, rp + Vector3(0, 0.125, 0), wm, g)
	for row in 2:
		for k in 6:
			var a := TAU * k / 6.0 + row * 0.5
			_mi(MeshKit.blob(Vector3(0.008, 0.008, 0.008), 1.0, 1.0, 8), rp + Vector3(cos(a) * 0.022, 0.035 + row * 0.022, sin(a) * 0.022), mats.roemer(), g)
	# Pewter jug with a lid and a handle.
	var jug := [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.062, 0.01), Vector2(0.055, 0.02), Vector2(0.07, 0.06),
		Vector2(0.076, 0.1), Vector2(0.068, 0.15), Vector2(0.05, 0.19), Vector2(0.044, 0.21), Vector2(0.05, 0.235),
		Vector2(0.052, 0.24), Vector2(0.04, 0.255), Vector2(0.015, 0.262), Vector2(0, 0.265)]
	var jp := Vector3(0.38, top, -0.12)
	_lathe(jug, jp, "pewter", g, 24)
	_contact(g, jp, 0.08)
	_mi(MeshKit.tube(PackedVector3Array([Vector3(0.05, 0.225, 0), Vector3(0.1, 0.215, 0), Vector3(0.115, 0.17, 0), Vector3(0.1, 0.1, 0), Vector3(0.07, 0.065, 0)]), 0.009), jp, mats.get_mat("pewter"), g)
	_mi(MeshKit.blob(Vector3(0.012, 0.014, 0.012)), jp + Vector3(0.055, 0.268, 0), mats.get_mat("pewter"), g)
	# Delft dish with a bread roll; a letter with a red seal.
	var dish := [Vector2(0, 0), Vector2(0.07, 0), Vector2(0.08, 0.01), Vector2(0.15, 0.025), Vector2(0.155, 0.03), Vector2(0.148, 0.03),
		Vector2(0.08, 0.015), Vector2(0, 0.014)]
	_lathe(dish, Vector3(0.36, top, 0.2), "porcelain", g, 28)
	_contact(g, Vector3(0.36, top, 0.2), 0.17)
	# A round loaf, scored three times before baking (the cuts are in the
	# "bread" shader, in the loaf's own space), and a piece torn off it
	# lying on the cloth, crumb towards the viewer.
	var loaf := Vector3(0.36, top + 0.05, 0.2)
	_mi(MeshKit.blob(Vector3(0.068, 0.042, 0.055), 0.75, 0.9, 28), loaf, mats.get_mat("bread"), g, Vector3(0, 0.4, 0))
	var piece := Vector3(0.17, top + 0.018, 0.1)
	_mi(MeshKit.blob(Vector3(0.034, 0.02, 0.026), 0.8, 0.9, 16), piece, mats.get_mat("bread"), g, Vector3(0.15, 2.2, 0.1))
	_mi(MeshKit.blob(Vector3(0.006, 0.016, 0.022), 1.0, 1.0, 12), piece + Vector3(-0.024, 0.002, -0.012), mats.get_mat("crumb"), g, Vector3(0.15, 2.2 - PI * 0.5 + 0.4, 0.0))
	for k in 5:
		var cp := piece + Vector3(-0.05 - 0.012 * k, -0.014, -0.02 + 0.011 * k * (1 - 2 * (k % 2)))
		_mi(MeshKit.blob(Vector3(0.003, 0.002, 0.0025), 1.0, 1.0, 6), cp, mats.get_mat("crumb"), g)
	_mi(MeshKit.pleats(0.15, 0.1, 0.002, 0.5, 0.0, 0.0, 12), Vector3(-0.02, top + 0.003, -0.2), mats.get_mat("paper"), g, Vector3(PI * 0.5, 0.35, 0))
	_mi(MeshKit.blob(Vector3(0.009, 0.003, 0.009), 1.0, 1.0, 10), Vector3(0.055, top + 0.005, -0.25), mats.get_mat("serge_red"), g)
	# Candlestick.
	var stick := [Vector2(0, 0), Vector2(0.065, 0), Vector2(0.066, 0.012), Vector2(0.05, 0.02), Vector2(0.02, 0.03),
		Vector2(0.018, 0.08), Vector2(0.045, 0.1), Vector2(0.05, 0.105), Vector2(0.045, 0.11), Vector2(0.016, 0.12),
		Vector2(0.016, 0.19), Vector2(0.028, 0.2), Vector2(0.028, 0.215), Vector2(0.016, 0.215), Vector2(0, 0.21)]
	var sp := Vector3(0.55, top, -0.3)
	_lathe(stick, sp, "brass", g, 20)
	_contact(g, sp, 0.09)
	var candle := CylinderMesh.new()
	candle.top_radius = 0.011
	candle.bottom_radius = 0.012
	candle.height = 0.17
	_mi(candle, sp + Vector3(0, 0.3, 0), mats.get_mat("wax"), g)
	_bx(sp + Vector3(-0.0015, 0.385, -0.0015), sp + Vector3(0.0015, 0.398, 0.0015), "dark", g)
	_mi(MeshKit.blob(Vector3(0.006, 0.02, 0.004)), sp + Vector3(0.011, 0.36, 0.0), mats.get_mat("wax"), g)
	_flame(g, sp + Vector3(0, 0.4, 0), 0.9, 4.5)


## Hearth flames: additive billboards with a tongue shape cut from noise,
## yellow at the root, orange to red at the tips.
func _fire_mat(seed: int, inner := false) -> Material:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float seed = 0.0;
uniform float inner = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 13.1) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
float fb(vec2 p) { return 0.55 * n(p) + 0.3 * n(p * 2.1 + 1.7) + 0.15 * n(p * 4.3 + 3.1); }
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float y = 1.0 - UV.y;
	// Warp sideways more the higher the flame goes: tongues lean and twist.
	float x = (UV.x - 0.5) * 2.0 + (fb(vec2(UV.x * 2.0, y * 2.5 - seed)) - 0.5) * 1.4 * y;
	float body = 1.0 - smoothstep(0.35, 1.0, abs(x) / max(1.0 - y * 0.85, 0.05));
	// Tongues: the noise eats the flame from the top, splitting it into tips.
	float tear = fb(vec2(x * 2.2 + seed, y * 3.0 - seed * 0.7));
	float shape = body * smoothstep(y * 0.95 - 0.05, y * 0.95 + 0.2, tear + 0.35 * (1.0 - y));
	shape *= smoothstep(0.0, 0.08, y);
	float core = (1.0 - smoothstep(0.0, 0.5, abs(x))) * (1.0 - smoothstep(0.1, 0.55, y));
	vec3 col = mix(vec3(0.75, 0.12, 0.02), vec3(1.0, 0.5, 0.1), smoothstep(0.1, 0.6, shape));
	col = mix(col, vec3(1.0, 0.86, 0.5), core * (0.6 + 0.4 * inner));
	ALBEDO = col * (1.0 + 0.2 * inner);
	ALPHA = clamp(shape * 1.6, 0.0, 1.0) * (0.85 + 0.15 * inner);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sm.set_shader_parameter("seed", float(seed) * 1.37)
	sm.set_shader_parameter("inner", 1.0 if inner else 0.0)
	return sm


## A soft contact shadow under a small object standing on cloth: screen-space
## AO is too coarse at this scale, and without it plates look pasted on.
var _contact_mat: ShaderMaterial
func _contact(parent: Node3D, pos: Vector3, radius: float) -> void:
	if _contact_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode blend_mul, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = vec3(mix(0.45, 1.0, smoothstep(0.35, 1.0, r)));
}
"""
		_contact_mat = ShaderMaterial.new()
		_contact_mat.shader = sh
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	var m := _mi(pm, pos + Vector3(0, -0.0005, 0), _contact_mat, parent)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A maid in the toy style: a turned wooden doll's body, dressed as de Hooch
## dresses his servants: red wool skirt, black jak, white apron, collar and
## cap. She carries a pewter jug. About 1.62 m tall.
func _figure(pos: Vector3, rot_y: float) -> Node3D:
	var g := _group("maid", pos, rot_y)
	var skirt := [Vector2(0, 0.0), Vector2(0.29, 0.0), Vector2(0.3, 0.02), Vector2(0.285, 0.2), Vector2(0.25, 0.5), Vector2(0.2, 0.8), Vector2(0.165, 0.94), Vector2(0.15, 0.97), Vector2(0, 0.97)]
	_lathe(skirt, Vector3.ZERO, "wool_red", g, 28)
	# Skirt folds: shallow vertical ridges.
	for k in 10:
		var a := TAU * k / 10.0 + 0.2
		var ridge := MeshKit.tube(PackedVector3Array([Vector3(cos(a) * 0.288, 0.04, sin(a) * 0.288), Vector3(cos(a) * 0.245, 0.5, sin(a) * 0.245), Vector3(cos(a) * 0.17, 0.92, sin(a) * 0.17)]), 0.018)
		_mi(ridge, Vector3.ZERO, mats.get_mat("wool_red"), g)
	var apron := [Vector2(0.322, 0.07), Vector2(0.285, 0.48), Vector2(0.232, 0.8), Vector2(0.185, 0.95)]
	_lathe(apron, Vector3.ZERO, "linen", g, 14, Vector3(0, 0.95 - PI * 0.5, 0))
	g.get_child(g.get_child_count() - 1).mesh = MeshKit.lathe(PackedVector2Array(apron), 14, 1.9)
	var bodice := [Vector2(0, 0.93), Vector2(0.14, 0.93), Vector2(0.135, 1.02), Vector2(0.15, 1.15), Vector2(0.155, 1.25), Vector2(0.14, 1.33), Vector2(0.09, 1.38), Vector2(0.05, 1.41), Vector2(0, 1.41)]
	_lathe(bodice, Vector3.ZERO, "wool_black", g, 24, Vector3.ZERO, Vector3(1.0, 1.0, 0.78))
	var collar := [Vector2(0.045, 1.43), Vector2(0.11, 1.38), Vector2(0.17, 1.31), Vector2(0.185, 1.27), Vector2(0.0, 1.27)]
	_lathe(collar, Vector3.ZERO, "linen", g, 24, Vector3.ZERO, Vector3(1.0, 1.0, 0.8))
	_lathe([Vector2(0, 1.4), Vector2(0.04, 1.4), Vector2(0.04, 1.47), Vector2(0, 1.47)], Vector3.ZERO, "skin", g, 12)
	_mi(MeshKit.blob(Vector3(0.072, 0.095, 0.082), 1.0, 1.0, 20), Vector3(0, 1.535, 0.008), mats.get_mat("skin"), g)
	_mi(MeshKit.blob(Vector3(0.082, 0.078, 0.088), 1.0, 1.0, 20), Vector3(0, 1.565, -0.014), mats.get_mat("linen"), g)
	_mi(MeshKit.blob(Vector3(0.012, 0.014, 0.01)), Vector3(0, 1.525, 0.088), mats.get_mat("skin"), g)
	# Arms: sleeves bent at the elbow, hands together at the waist holding
	# the jug in front of her.
	for sx in [-1.0, 1.0]:
		var arm := PackedVector3Array([Vector3(sx * 0.16, 1.33, 0.0), Vector3(sx * 0.2, 1.18, 0.02), Vector3(sx * 0.19, 1.04, 0.08), Vector3(sx * 0.1, 0.98, 0.2)])
		_mi(MeshKit.tube(arm, 0.042), Vector3.ZERO, mats.get_mat("wool_black"), g)
		_mi(MeshKit.blob(Vector3(0.045, 0.02, 0.045)), Vector3(sx * 0.1, 0.98, 0.2), mats.get_mat("linen"), g)
		_mi(MeshKit.blob(Vector3(0.03, 0.022, 0.04)), Vector3(sx * 0.07, 0.975, 0.24), mats.get_mat("skin"), g)
	var jug := [Vector2(0, 0), Vector2(0.05, 0), Vector2(0.06, 0.05), Vector2(0.065, 0.09), Vector2(0.055, 0.14), Vector2(0.04, 0.17), Vector2(0.045, 0.19), Vector2(0, 0.19)]
	_lathe(jug, Vector3(0, 0.88, 0.27), "pewter", g, 18)
	return g


## Soot staining on the tiled cheeks, darker towards the mantel.
var _soot: ShaderMaterial
func _soot_mat() -> ShaderMaterial:
	if _soot == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode blend_mul, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
void fragment() {
	float y = 1.0 - UV.y;
	float edge = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.6, UV.x);
	float d = smoothstep(0.0, 1.0, y) * edge;
	ALBEDO = vec3(1.0 - 0.75 * d);
}
"""
		_soot = ShaderMaterial.new()
		_soot.shader = sh
	return _soot


func _flame(parent: Node3D, p: Vector3, energy: float, rng: float) -> void:
	var f := _mi(MeshKit.blob(Vector3(0.008, 0.022, 0.008)), p, mats.flame(), parent)
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	night_only.append(f)
	var l := OmniLight3D.new()
	l.position = p + Vector3(0, 0.02, 0)
	l.light_color = Color(1.0, 0.66, 0.36)
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = energy > 0.5
	parent.add_child(l)
	night_lights.append(l)


## Spanish chair: leather seat and back nailed with brass, lion-head finials
## (here simplified to turned knobs), a turned front stretcher.
func _chair(name: String, pos: Vector3, rot_y: float, cushion := false) -> Node3D:
	var g := _group(name, pos, rot_y)
	var sw := 0.48
	var sd := 0.44
	var sh := 0.47
	var bh := 1.08
	var lw := 0.042
	# Front at -z, back at +z.
	for c in [Vector2(-1, -1), Vector2(1, -1)]:
		var x: float = c.x * (sw * 0.5 - lw * 0.5)
		_bx(Vector3(x - lw * 0.5, 0, -sd * 0.5), Vector3(x + lw * 0.5, sh, -sd * 0.5 + lw), "walnut", g, 0.006)
		_lathe([Vector2(0, 0), Vector2(0.028, 0), Vector2(0.03, 0.02), Vector2(0.018, 0.04), Vector2(0.028, 0.065), Vector2(0, 0.08)], Vector3(x, sh, -sd * 0.5 + lw * 0.5), "walnut", g, 12)
	for c in [-1.0, 1.0]:
		var x: float = c * (sw * 0.5 - lw * 0.5)
		_bx(Vector3(x - lw * 0.5, 0, sd * 0.5 - lw), Vector3(x + lw * 0.5, bh, sd * 0.5), "walnut", g, 0.006)
		_lathe([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.034, 0.02), Vector2(0.022, 0.045), Vector2(0.035, 0.075), Vector2(0.03, 0.1), Vector2(0, 0.11)], Vector3(x, bh, sd * 0.5 - lw * 0.5), "brass", g, 14)
	# Seat rails and the leather seat with nails.
	_bx(Vector3(-sw * 0.5, sh - 0.07, -sd * 0.5), Vector3(sw * 0.5, sh - 0.02, sd * 0.5), "walnut", g, 0.006)
	var seat := _bx(Vector3(-sw * 0.5 - 0.004, sh - 0.025, -sd * 0.5 - 0.004), Vector3(sw * 0.5 + 0.004, sh + 0.012, sd * 0.5 - lw), "leather", g, 0.01)
	_nails(g, _line(Vector3(-sw * 0.5 + 0.02, sh - 0.012, -sd * 0.5 - 0.008), Vector3(sw * 0.5 - 0.02, sh - 0.012, -sd * 0.5 - 0.008), 0.03))
	# Leather back between the posts, nailed top and bottom, with a fringe rail.
	_bx(Vector3(-sw * 0.5 + lw, 0.68, sd * 0.5 - lw * 0.75), Vector3(sw * 0.5 - lw, 1.0, sd * 0.5 - lw * 0.25), "leather", g, 0.006)
	_nails(g, _line(Vector3(-sw * 0.5 + lw + 0.02, 0.985, sd * 0.5 - lw * 0.8), Vector3(sw * 0.5 - lw - 0.02, 0.985, sd * 0.5 - lw * 0.8), 0.03))
	_nails(g, _line(Vector3(-sw * 0.5 + lw + 0.02, 0.695, sd * 0.5 - lw * 0.8), Vector3(sw * 0.5 - lw - 0.02, 0.695, sd * 0.5 - lw * 0.8), 0.03))
	# Stretchers: a turned one in front, square ones at the sides and back.
	var st := [Vector2(0, 0), Vector2(0.016, 0), Vector2(0.016, 0.06), Vector2(0.026, 0.1), Vector2(0.018, 0.14), Vector2(0.026, 0.2),
		Vector2(0.018, 0.26), Vector2(0.026, 0.3), Vector2(0.016, 0.34), Vector2(0.016, sw - 2 * lw), Vector2(0, sw - 2 * lw)]
	_lathe(st, Vector3(-sw * 0.5 + lw, 0.16, -sd * 0.5 + lw * 0.5), "walnut", g, 12, Vector3(0, 0, -PI * 0.5))
	for c in [-1.0, 1.0]:
		var x: float = c * (sw * 0.5 - lw * 0.5)
		_bx(Vector3(x - 0.015, 0.07, -sd * 0.5 + lw), Vector3(x + 0.015, 0.11, sd * 0.5 - lw), "walnut", g, 0.004)
	_bx(Vector3(-sw * 0.5 + lw, 0.24, sd * 0.5 - lw * 0.75), Vector3(sw * 0.5 - lw, 0.28, sd * 0.5 - lw * 0.25), "walnut", g, 0.004)
	if cushion:
		_mi(MeshKit.blob(Vector3(0.22, 0.04, 0.2), 0.3, 0.25, 24), Vector3(0, sh + 0.05, -0.02), mats.get_mat("velvet"), g)
		for k in 4:
			var a := k * PI * 0.5 + PI * 0.25
			_mi(MeshKit.blob(Vector3(0.012, 0.02, 0.012)), Vector3(cos(a) * 0.26, sh + 0.05, -0.02 + sin(a) * 0.24), mats.get_mat("gilt"), g)
	return g


## A foot warmer (stoof): an oak box pierced with holes, open at one side,
## holding an earthenware fire pot.
func _stoof(pos: Vector3, rot_y: float) -> void:
	var g := _group("stoof", pos, rot_y)
	var s := 0.27
	var h := 0.2
	for k in 4:
		var c := Vector2(1 if k % 2 == 0 else -1, 1 if k < 2 else -1) * (s * 0.5 - 0.02)
		_bx(Vector3(c.x - 0.02, 0, c.y - 0.02), Vector3(c.x + 0.02, h, c.y + 0.02), "oak", g, 0.005)
	_bx(Vector3(-s * 0.5, h - 0.02, -s * 0.5), Vector3(s * 0.5, h, s * 0.5), "stoof", g, 0.005)
	_bx(Vector3(-s * 0.5 + 0.01, 0.01, s * 0.5 - 0.015), Vector3(s * 0.5 - 0.01, h - 0.02, s * 0.5 - 0.005), "stoof", g)
	_bx(Vector3(-s * 0.5 + 0.005, 0.01, -s * 0.5 + 0.01), Vector3(-s * 0.5 + 0.015, h - 0.02, s * 0.5 - 0.01), "stoof", g)
	_bx(Vector3(s * 0.5 - 0.015, 0.01, -s * 0.5 + 0.01), Vector3(s * 0.5 - 0.005, h - 0.02, s * 0.5 - 0.01), "stoof", g)
	_bx(Vector3(-s * 0.5, 0.0, -s * 0.5), Vector3(s * 0.5, 0.012, s * 0.5), "oak", g, 0.004)
	var pot := [Vector2(0, 0), Vector2(0.05, 0), Vector2(0.068, 0.04), Vector2(0.072, 0.08), Vector2(0.062, 0.105),
		Vector2(0.066, 0.115), Vector2(0.058, 0.115), Vector2(0.052, 0.1), Vector2(0, 0.1)]
	_lathe(pot, Vector3(0, 0.012, 0.0), "earthen", g, 18)
	var coal := _mi(MeshKit.blob(Vector3(0.05, 0.012, 0.05), 0.8, 1.0, 12), Vector3(0, 0.11, 0), mats.get_mat("ember"), g)
	night_only.append(coal)


## A virginal (Antwerp type) on a turned stand, lid propped open with a
## landscape painted inside, and a mirror above it, as in Vermeer's Music
## Lesson.
func _virginal() -> void:
	var g := _group("virginal", Vector3(0.03, 0.0, 1.95), PI * 0.5)
	# Local x along the wall, z out into the room.
	var cw := 1.66
	var cd := 0.5
	var y0 := 0.74
	var ch := 0.25
	var hw := cw * 0.5
	var leg := [Vector2(0, 0), Vector2(0.03, 0), Vector2(0.03, 0.06), Vector2(0.045, 0.12), Vector2(0.03, 0.2),
		Vector2(0.045, 0.3), Vector2(0.03, 0.4), Vector2(0.045, 0.5), Vector2(0.03, 0.6), Vector2(0.03, y0 - 0.08), Vector2(0, y0 - 0.08)]
	for c in [Vector2(-hw + 0.1, 0.08), Vector2(hw - 0.1, 0.08), Vector2(-hw + 0.1, cd - 0.08), Vector2(hw - 0.1, cd - 0.08)]:
		_lathe(leg, Vector3(c.x, 0.0, c.y), "walnut", g, 14)
	_bx(Vector3(-hw + 0.05, y0 - 0.08, 0.03), Vector3(hw - 0.05, y0, cd - 0.03), "walnut", g, 0.01)
	_bx(Vector3(-hw + 0.08, 0.1, 0.06), Vector3(hw - 0.08, 0.14, 0.1), "walnut", g, 0.006)
	# Case: painted outside (faux marble in the originals), papered inside.
	_bx(Vector3(-hw, y0, 0.0), Vector3(hw, y0 + 0.02, cd), "green_paint", g, 0.005)
	_bx(Vector3(-hw, y0, 0.0), Vector3(hw, y0 + ch, 0.02), "green_paint", g, 0.006)
	_bx(Vector3(-hw, y0, cd - 0.02), Vector3(-0.2, y0 + ch, cd), "green_paint", g, 0.006)
	_bx(Vector3(0.62, y0, cd - 0.02), Vector3(hw, y0 + ch, cd), "green_paint", g, 0.006)
	_bx(Vector3(-hw, y0, 0.0), Vector3(-hw + 0.02, y0 + ch, cd), "green_paint", g, 0.006)
	_bx(Vector3(hw - 0.02, y0, 0.0), Vector3(hw, y0 + ch, cd), "green_paint", g, 0.006)
	_bx(Vector3(-hw + 0.02, y0 + ch - 0.06, 0.02), Vector3(hw - 0.02, y0 + ch - 0.05, cd - 0.02), "paper", g)  # soundboard
	_bx(Vector3(-0.2, y0 + 0.02, cd - 0.16), Vector3(0.62, y0 + ch - 0.1, cd), "dark", g)
	var keys := QuadMesh.new()
	keys.size = Vector2(0.8, 0.14)
	_mi(keys, Vector3(0.21, y0 + ch - 0.1 + 0.002, cd - 0.07), mats.get_mat("keys"), g, Vector3(-PI * 0.5, 0, 0))
	_bx(Vector3(-0.2, y0 + ch - 0.06, cd - 0.2), Vector3(0.62, y0 + ch - 0.035, cd - 0.15), "ebony", g, 0.004)  # jack rail
	# The lid, propped open against the wall, painted inside.
	var lid := Node3D.new()
	lid.position = Vector3(0, y0 + ch, 0.0)
	lid.rotation.x = deg_to_rad(-98.0)
	g.add_child(lid)
	_bx(Vector3(-hw, 0, 0.0), Vector3(hw, 0.015, cd), "green_paint", lid, 0.004)
	var lq := QuadMesh.new()
	lq.size = Vector2(cw - 0.08, cd - 0.08)
	_mi(lq, Vector3(0, -0.002, cd * 0.5), mats.get_mat("canvas"), lid, Vector3(PI * 0.5, 0, 0))
	# Mirror above, tilted down; a sheet of music on the rack.
	var mg := Node3D.new()
	mg.position = Vector3(0.1, 1.95, 0.04)
	g.add_child(mg)
	mg.rotate_object_local(Vector3.RIGHT, deg_to_rad(6.0))
	var mq := QuadMesh.new()
	mq.size = Vector2(0.5, 0.62)
	_mi(mq, Vector3(0, 0, 0.012), mats.get_mat("mirror"), mg)
	_painting_frame_only(mg, Vector2(0.5, 0.62), 0.07)
	_bx(Vector3(0.05, y0 + ch - 0.04, cd - 0.24), Vector3(0.38, y0 + ch + 0.2, cd - 0.235), "paper", g).rotation.x = deg_to_rad(-12.0)
	# A bass viol? No: a lute lies on the chair beside it (see _lute).


func _painting_frame_only(parent: Node3D, size: Vector2, fw: float) -> void:
	var hw := size.x * 0.5
	var hh := size.y * 0.5
	for lvl in 2:
		var inset := lvl * fw * 0.4
		var w2 := fw * 0.6 if lvl == 0 else 0.008
		var mat := "ebony" if lvl == 0 else "gilt"
		var d := 0.024 + lvl * 0.01
		_bx(Vector3(-hw - fw + inset, -hh - fw + inset, 0), Vector3(hw + fw - inset, -hh - fw + inset + w2, d), mat, parent, 0.004)
		_bx(Vector3(-hw - fw + inset, hh + fw - inset - w2, 0), Vector3(hw + fw - inset, hh + fw - inset, d), mat, parent, 0.004)
		_bx(Vector3(-hw - fw + inset, -hh - fw + inset, 0), Vector3(-hw - fw + inset + w2, hh + fw - inset, d), mat, parent, 0.004)
		_bx(Vector3(hw + fw - inset - w2, -hh - fw + inset, 0), Vector3(hw + fw - inset, hh + fw - inset, d), mat, parent, 0.004)


## A lute: a ribbed bowl (half a pear of revolution), a soundboard with a
## carved rose, a neck with frets, the pegbox bent back.
func _lute(parent: Node3D, pos: Vector3, rot: Vector3) -> void:
	var g := Node3D.new()
	g.position = pos
	g.rotation = rot
	parent.add_child(g)
	# Bowl: lathe around the lute's long axis (local +y), squashed in depth.
	var prof := PackedVector2Array()
	for k in 14:
		var t := float(k) / 13.0
		var y := -0.24 + t * 0.48
		var r := sqrt(maxf(1.0 - pow((t - 0.42) / 0.58, 2.0), 0.0)) * 0.165
		prof.append(Vector2(r, y))
	# Half a lathe (z >= 0) is the bowl; the soundboard closes it at z = 0.
	_mi(MeshKit.lathe(prof, 18, PI), Vector3.ZERO, mats.get_mat("walnut"), g, Vector3.ZERO, Vector3(1.0, 1.0, 0.62))
	_mi(MeshKit.blob(Vector3(0.163, 0.235, 0.003), 1.0, 1.0, 24), Vector3(0, -0.005, 0.0), mats.get_mat("oak"), g)
	_mi(MeshKit.blob(Vector3(0.038, 0.038, 0.002), 1.0, 1.0, 16), Vector3(0, 0.07, -0.003), mats.get_mat("dark"), g)
	_bx(Vector3(-0.028, 0.22, -0.012), Vector3(0.028, 0.52, 0.02), "ebony", g, 0.006)
	var pb := Node3D.new()
	pb.position = Vector3(0, 0.52, 0.0)
	pb.rotation.x = deg_to_rad(75.0)
	g.add_child(pb)
	_bx(Vector3(-0.025, 0.0, -0.012), Vector3(0.025, 0.17, 0.014), "walnut", pb, 0.005)
	_bx(Vector3(-0.05, -0.17, -0.012), Vector3(0.05, -0.15, -0.003), "ebony", g, 0.003)  # bridge


## Brass chandelier: a ball below, a baluster stem, six S-arms with drip pans
## and candles, hung from a joist on a rod.
func _chandelier(pos: Vector3) -> void:
	var g := _group("chandelier", pos)
	_mi(MeshKit.blob(Vector3(0.1, 0.1, 0.1), 1.0, 1.0, 24), Vector3(0, 0, 0), mats.get_mat("brass"), g)
	_lathe([Vector2(0, -0.2), Vector2(0.012, -0.19), Vector2(0.02, -0.15), Vector2(0.03, -0.12), Vector2(0.02, -0.1), Vector2(0, -0.09)], Vector3.ZERO, "brass", g, 14)
	var stem := [Vector2(0, 0.08), Vector2(0.02, 0.08), Vector2(0.02, 0.12), Vector2(0.04, 0.14), Vector2(0.045, 0.16),
		Vector2(0.02, 0.19), Vector2(0.014, 0.3), Vector2(0.034, 0.33), Vector2(0.04, 0.36), Vector2(0.015, 0.4),
		Vector2(0.012, 0.58), Vector2(0.03, 0.6), Vector2(0, 0.63)]
	_lathe(stem, Vector3.ZERO, "brass", g, 16)
	_bx(Vector3(-0.006, 0.62, -0.006), Vector3(0.006, H - pos.y, 0.006), "iron", g)  # rod to the joist
	for k in 6:
		var a := TAU * k / 6.0
		var dir := Vector3(cos(a), 0, sin(a))
		var pts := PackedVector3Array()
		for i in 13:
			var t := float(i) / 12.0
			var r := 0.04 + t * 0.4
			var y := 0.03 - sin(t * PI) * 0.09 + t * 0.18 + sin(t * TAU) * 0.03
			pts.append(dir * r + Vector3(0, y, 0))
		_mi(MeshKit.tube(pts, 0.009, 8), Vector3.ZERO, mats.get_mat("brass"), g)
		var tip := dir * 0.44 + Vector3(0, 0.21, 0)
		_lathe([Vector2(0, 0), Vector2(0.05, 0.01), Vector2(0.055, 0.02), Vector2(0.02, 0.02), Vector2(0.016, 0.06), Vector2(0, 0.06)], tip, "brass", g, 14)
		var cm := CylinderMesh.new()
		cm.top_radius = 0.011
		cm.bottom_radius = 0.012
		cm.height = 0.15
		_mi(cm, tip + Vector3(0, 0.135, 0), mats.get_mat("wax"), g)
		var f := _mi(MeshKit.blob(Vector3(0.008, 0.022, 0.008)), tip + Vector3(0, 0.23, 0), mats.flame(), g)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		night_only.append(f)
	var l := OmniLight3D.new()
	l.position = Vector3(0, 0.45, 0)
	l.light_color = Color(1.0, 0.68, 0.38)
	l.light_energy = 2.0
	l.omni_range = 7.0
	l.shadow_enabled = true
	g.add_child(l)
	night_lights.append(l)


## A wall map on rods (like the Visscher and Berckenrode maps in Vermeer),
## a little wavy where the paper has cockled.
func _map() -> void:
	var g := _group("map", Vector3(1.75, 2.12, D - 0.03))
	var mw := 1.55
	var mh := 1.12
	var grid := MeshKit.pleats(mw, mh, 0.006, 5.0, 0.0, 0.0, 24)
	_mi(grid, Vector3(-mw * 0.5, mh * 0.5, 0.0), mats.get_mat("map"), g)
	for y in [mh * 0.5 + 0.015, -mh * 0.5 - 0.015]:
		var yy: float = y
		var rod := [Vector2(0, 0), Vector2(0.016, 0.0), Vector2(0.016, mw + 0.06), Vector2(0, mw + 0.06)]
		_lathe(rod, Vector3(-mw * 0.5 - 0.03, yy, 0.01), "ebony", g, 10, Vector3(0, 0, -PI * 0.5))
		for s in [-1.0, 1.0]:
			_mi(MeshKit.blob(Vector3(0.026, 0.026, 0.026)), Vector3(s * (mw * 0.5 + 0.045), yy, 0.01), mats.get_mat("gilt"), g)
	# Cord to the nail.
	_mi(MeshKit.tube(PackedVector3Array([Vector3(-0.6, mh * 0.5 + 0.02, 0.01), Vector3(0, mh * 0.5 + 0.32, -0.01), Vector3(0.6, mh * 0.5 + 0.02, 0.01)]), 0.003), Vector3.ZERO, mats.get_mat("dark"), g)


## A birdcage by the window with a goldfinch (Fabritius, 1654).
func _birdcage(pos: Vector3) -> void:
	var g := _group("birdcage", pos)
	var r := 0.14
	var h := 0.3
	_lathe([Vector2(0, 0), Vector2(r + 0.02, 0), Vector2(r + 0.02, 0.03), Vector2(0, 0.03)], Vector3.ZERO, "oak", g, 20)
	for k in 16:
		var a := TAU * k / 16.0
		var pts := PackedVector3Array()
		for i in 9:
			var t := float(i) / 8.0
			if t < 0.6:
				pts.append(Vector3(cos(a) * r, 0.03 + t / 0.6 * h, sin(a) * r))
			else:
				var u := (t - 0.6) / 0.4
				var rr := r * cos(u * PI * 0.5)
				pts.append(Vector3(cos(a) * rr, 0.03 + h + sin(u * PI * 0.5) * 0.12, sin(a) * rr))
		_mi(MeshKit.tube(pts, 0.0025, 5), Vector3.ZERO, mats.get_mat("brass"), g)
	for y in [0.12, 0.25]:
		var yy: float = y
		_lathe([Vector2(r - 0.004, yy), Vector2(r + 0.004, yy), Vector2(r + 0.004, yy + 0.008), Vector2(r - 0.004, yy + 0.008)], Vector3.ZERO, "brass", g, 24)
	_bx(Vector3(-r, 0.13, -0.004), Vector3(r, 0.137, 0.004), "oak", g)
	_mi(MeshKit.blob(Vector3(0.035, 0.026, 0.022), 1.0, 1.0, 14), Vector3(0.0, 0.17, 0), mats.get_mat("walnut"), g, Vector3(0, 0, 0.3))
	_mi(MeshKit.blob(Vector3(0.015, 0.016, 0.016), 1.0, 1.0, 12), Vector3(0.035, 0.195, 0), mats.get_mat("serge_red"), g)
	_mi(MeshKit.blob(Vector3(0.02, 0.006, 0.024), 1.0, 1.0, 10), Vector3(-0.005, 0.175, 0), mats.get_mat("lemon"), g)
	_bx(Vector3(-0.004, h + 0.15, -0.004), Vector3(0.004, H - pos.y, 0.004), "iron", g)


## The back room, seen through the doorway: red tiles, the bed-cupboard
## (bedstee) in the side wall with a door open, a plate rack, a bucket and a
## broom, a rush-seated chair, sun through the yard window.
func _back_room() -> void:
	var g := _group("backroom")
	var x := W
	var z0 := BZ + 0.6
	var z1 := BZ + 3.2
	var bh := 2.45
	var dp := 0.9
	# Bedstee front: panelling with two doors.
	_bx(Vector3(x - dp, 0.0, z0), Vector3(x - dp + 0.04, 0.45, z1), "ochre_paint", g, 0.006)
	_bx(Vector3(x - dp, 1.75, z0), Vector3(x - dp + 0.04, bh, z1), "ochre_paint", g, 0.006)
	for z in [z0, (z0 + z1) * 0.5 - 0.05, z1 - 0.1]:
		var zz: float = z
		_bx(Vector3(x - dp, 0.45, zz), Vector3(x - dp + 0.04, 1.75, zz + 0.1), "ochre_paint", g, 0.006)
	_bx(Vector3(x - dp - 0.03, bh, z0 - 0.04), Vector3(x, bh + 0.1, z1 + 0.04), "oak", g, 0.012)
	_bx(Vector3(x - dp - 0.05, bh + 0.1, z0 - 0.07), Vector3(x, bh + 0.16, z1 + 0.07), "oak", g, 0.012)
	_bx(Vector3(x - dp, 0, z0 - 0.04), Vector3(x, bh, z0), "ochre_paint", g)
	_bx(Vector3(x - dp, 0, z1), Vector3(x, bh, z1 + 0.04), "ochre_paint", g)
	# Inside: a dark box, a bolster and a red coverlet.
	_bx(Vector3(x - dp + 0.04, 0.45, z0), Vector3(x, 0.5, z1), "oak", g)
	_bx(Vector3(x - 0.02, 0.5, z0), Vector3(x, 1.75, z1), "dark", g)
	_mi(MeshKit.blob(Vector3(0.36, 0.09, 0.62), 0.4, 0.5, 20), Vector3(x - 0.45, 0.6, (z0 + z1) * 0.5 + 0.4), mats.get_mat("linen"), g)
	_mi(MeshKit.blob(Vector3(0.4, 0.07, 0.62), 0.4, 0.4, 20), Vector3(x - 0.45, 0.58, (z0 + z1) * 0.5 - 0.5), mats.get_mat("serge_red"), g)
	var dw := ((z1 - z0) - 0.3) * 0.5
	for k in 2:
		var dz := z0 + 0.1 + k * (dw + 0.1)
		var dg := Node3D.new()
		dg.position = Vector3(x - dp, 0.45, dz if k == 0 else dz + dw)
		dg.rotation.y = deg_to_rad(70.0) if k == 0 else 0.0
		g.add_child(dg)
		var zl := 0.0 if k == 0 else -dw
		_bx(Vector3(-0.03, 0.0, zl), Vector3(0.0, 1.3, zl + dw), "ochre_paint", dg, 0.006)
		_bx(Vector3(-0.045, 0.12, zl + 0.08), Vector3(-0.03, 0.6, zl + dw - 0.08), "ochre_paint", dg, 0.006)
		_bx(Vector3(-0.045, 0.7, zl + 0.08), Vector3(-0.03, 1.18, zl + dw - 0.08), "ochre_paint", dg, 0.006)
	# A step (stoep) to climb into the bed.
	_bx(Vector3(x - dp - 0.4, 0.0, z0 + 0.6), Vector3(x - dp - 0.02, 0.22, z0 + 1.4), "oak", g, 0.012)
	# Plate rack on the far wall with Delft dishes.
	var be := BZ + BD
	_bx(Vector3(0.3, 1.9, be - 0.18), Vector3(1.75, 1.93, be), "oak", g, 0.006)
	_bx(Vector3(0.3, 1.93, be - 0.17), Vector3(1.75, 1.97, be - 0.15), "oak", g, 0.004)
	for k in 4:
		var px := 0.5 + k * 0.36
		var dish := [Vector2(0, 0), Vector2(0.06, 0), Vector2(0.07, 0.008), Vector2(0.15, 0.022), Vector2(0.155, 0.028),
			Vector2(0.148, 0.028), Vector2(0.07, 0.014), Vector2(0, 0.013)]
		_lathe(dish, Vector3(px, 2.08, be - 0.05), "porcelain", g, 24, Vector3(deg_to_rad(-78.0), 0, 0))
	# Bucket, broom, a rush-seated chair.
	var bucket := [Vector2(0, 0), Vector2(0.13, 0), Vector2(0.15, 0.28), Vector2(0.142, 0.28), Vector2(0.124, 0.02), Vector2(0, 0.02)]
	_lathe(bucket, Vector3(1.0, 0.0, be - 0.55), "oak", g, 20)
	for y in [0.05, 0.22]:
		var yy: float = y
		var rr := 0.13 + yy / 0.28 * 0.02 + 0.004
		_lathe([Vector2(rr, yy), Vector2(rr + 0.004, yy), Vector2(rr + 0.006, yy + 0.02), Vector2(rr + 0.002, yy + 0.02)], Vector3(1.0, 0.0, be - 0.55), "iron", g, 20)
	var bg := Node3D.new()
	bg.position = Vector3(0.18, 0.0, be - 0.2)
	bg.rotation.x = deg_to_rad(10.0)
	g.add_child(bg)
	_bx(Vector3(-0.012, 0.25, -0.012), Vector3(0.012, 1.45, 0.012), "oak", bg)
	_mi(MeshKit.blob(Vector3(0.1, 0.16, 0.04), 0.8, 0.5, 14), Vector3(0, 0.15, 0), mats.get_mat("broom"), bg)
	var cg := Node3D.new()
	cg.position = Vector3(3.9, 0.0, be - 0.9)
	cg.rotation.y = 0.5
	g.add_child(cg)
	for c in [Vector2(-0.2, -0.18), Vector2(0.2, -0.18), Vector2(-0.2, 0.18), Vector2(0.2, 0.18)]:
		_bx(Vector3(c.x - 0.02, 0, c.y - 0.02), Vector3(c.x + 0.02, 0.44 if c.y < 0 else 0.98, c.y + 0.02), "oak", cg, 0.006)
	_bx(Vector3(-0.22, 0.42, -0.2), Vector3(0.22, 0.45, 0.2), "broom", cg, 0.008)
	for y in [0.62, 0.8, 0.95]:
		var yy: float = y
		_bx(Vector3(-0.2, yy, 0.165), Vector3(0.2, yy + 0.05, 0.195), "oak", cg, 0.006)


# --- Lighting, camera, shots ------------------------------------------------------------

func _setup_lighting() -> void:
	RenderingServer.directional_shadow_atlas_set_size(8192, true)
	# Script-mode runs do not apply the project's positional shadow atlas to
	# the root viewport; without it spot and omni lights cast no shadows.
	get_root().positional_shadow_atlas_size = 8192
	get_root().positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.environment_set_volumetric_fog_volume_size(160, 192)
	RenderingServer.environment_set_volumetric_fog_filter_active(true)
	# The street faces south-west: in the afternoon the sun falls through the
	# leaded street windows in long patches across the floor and the table,
	# the lead cames printed in shadow (see _cross_window). The back room,
	# behind, gets steady sky light from its own window.
	sun = DirectionalLight3D.new()
	sun.look_at_from_position(Vector3.ZERO, Vector3(0.3, -0.52, 0.8), Vector3.UP)
	sun.light_energy = 3.6
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_max_distance = 40.0
	sun.light_volumetric_fog_energy = 2.5
	sun.light_angular_distance = 0.4
	root.add_child(sun)
	day_lights.append(sun)
	# Sky light through the street windows: broad, soft, slightly cool fill.
	for wx in [1.3, 3.15, 4.85]:
		var x: float = wx
		var sl := SpotLight3D.new()
		sl.look_at_from_position(Vector3(x, 3.3, -1.6), Vector3(x + 0.2, 0.3, 3.0), Vector3.UP)
		sl.spot_angle = 55.0
		sl.spot_angle_attenuation = 0.8
		sl.spot_range = 10.0
		sl.light_energy = 0.85 if x < 4.0 else 0.35
		sl.light_color = Color(0.92, 0.95, 1.0)
		sl.light_size = 0.4
		sl.shadow_enabled = true
		sl.light_volumetric_fog_energy = 0.3
		root.add_child(sl)
		day_lights.append(sl)
	var bl := SpotLight3D.new()
	bl.look_at_from_position(Vector3(2.7, 3.0, BZ + BD + 2.2), Vector3(2.9, 0.2, BZ + 0.6), Vector3.UP)
	bl.spot_angle = 50.0
	bl.spot_range = 10.0
	bl.light_energy = 11.0
	bl.light_color = Color(0.96, 0.97, 1.0)
	bl.light_size = 0.4
	bl.shadow_enabled = true
	root.add_child(bl)
	day_lights.append(bl)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.36, 0.52, 0.78)
	sky.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sky.ground_horizon_color = Color(0.62, 0.6, 0.56)
	sky.ground_bottom_color = Color(0.3, 0.28, 0.25)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.08
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color(0.96, 0.86, 0.72)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.64
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 2.0
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.3
	env.ssr_fade_out = 4.0
	env.ssr_depth_tolerance = 0.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.4
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.002
	env.volumetric_fog_albedo = Color(1.0, 0.97, 0.92)
	env.volumetric_fog_gi_inject = 0.5
	env.volumetric_fog_length = 30.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	# Distance haze over the canal: the far houses sit back in the air.
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.72, 0.74)
	env.fog_density = 0.007
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	gi = VoxelGI.new()
	gi.size = Vector3(W + 2 * T + 0.2, H + 0.6, BZ + BD + 2 * T + 0.2)
	gi.position = Vector3(W * 0.5, H * 0.5, (BZ + BD) * 0.5)
	gi.subdiv = VoxelGI.SUBDIV_128
	root.add_child(gi)
	for f in [[Vector3(W * 0.5, H * 0.5, D * 0.5), Vector3(W, H, D), 0.006], [Vector3(W * 0.5, H * 0.5, BZ + BD * 0.5), Vector3(W, H, BD), 0.025]]:
		var fv := FogVolume.new()
		fv.position = f[0]
		fv.size = f[1]
		var fm := FogMaterial.new()
		fm.density = f[2]
		fm.albedo = Color(1.0, 0.96, 0.9)
		fv.material = fm
		root.add_child(fv)
		fogs.append(fv)
	cam = Camera3D.new()
	cam.fov = 55.0
	root.add_child(cam)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	q.material_override = mats.outline(true)
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(q)
	q.position = Vector3(0, 0, -1)
	_set_time("day")


func _set_time(t: String) -> void:
	var night := t == "evening"
	for l in day_lights:
		l.visible = not night
	for l in night_lights:
		l.visible = night
	for n in night_only:
		n.visible = night
	var sky: ProceduralSkyMaterial = env.sky.sky_material
	if night:
		sky.sky_top_color = Color(0.03, 0.05, 0.12)
		sky.sky_horizon_color = Color(0.12, 0.12, 0.2)
		sky.ground_horizon_color = Color(0.04, 0.04, 0.05)
		sky.sky_energy_multiplier = 0.5
		env.ambient_light_energy = 0.1
		env.tonemap_exposure = 0.82
		env.fog_light_color = Color(0.03, 0.035, 0.06)
	else:
		sky.sky_top_color = Color(0.36, 0.52, 0.78)
		sky.sky_horizon_color = Color(0.78, 0.82, 0.86)
		sky.ground_horizon_color = Color(0.62, 0.6, 0.56)
		sky.sky_energy_multiplier = 1.0
		env.ambient_light_energy = 0.08
		env.tonemap_exposure = 0.64
		env.fog_light_color = Color(0.7, 0.72, 0.74)


func _bake() -> float:
	var t0 := Time.get_ticks_msec()
	gi.bake()
	if gi.data:
		gi.data.energy = 0.8
	return Time.get_ticks_msec() - t0


func _shot(path: String, frames := 30) -> void:
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(path)
	print("saved ", path)


func _look(from: Vector3, at: Vector3, fov: float, dof := Vector4.ZERO) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)
	cam.fov = fov
	if dof == Vector4.ZERO:
		cam.attributes = null
		return
	var a := CameraAttributesPractical.new()
	a.dof_blur_near_enabled = dof.x > 0.0
	a.dof_blur_near_distance = dof.x
	a.dof_blur_near_transition = dof.y
	a.dof_blur_far_enabled = true
	a.dof_blur_far_distance = dof.z
	a.dof_blur_far_transition = dof.w
	a.dof_blur_amount = 0.1
	cam.attributes = a


# --- Build mode: section cut, ghost, interface -----------------------------------------

func _cut_height(box: AABB) -> float:
	var facade := box.position.z > -T - 0.2 and box.end.z < 0.12 and box.size.x < 10.0
	return FACADE_CUT_Y if facade else CUT_Y


func _section(added: Array[Node], hidden: Array[Node3D]) -> void:
	var cap_mat := mats.section_cap()
	for node in root.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = node
		if m.get_parent() == cam or not m.is_visible_in_tree():
			continue
		var box := m.global_transform * m.get_aabb()
		var cut := _cut_height(box)
		var anc: Node = m
		while anc != null and anc != root:
			if anc.has_meta("facade"):
				cut = FACADE_CUT_Y
			anc = anc.get_parent()
		if box.end.y <= cut + 0.001:
			continue
		m.visible = false
		hidden.append(m)
		if box.position.y >= cut:
			continue
		if m.has_meta("frustum"):
			var f: Array = m.get_meta("frustum")
			var k: float = (cut - float(f[4])) / (float(f[5]) - float(f[4]))
			var t0: Vector2 = f[0].lerp(f[2], k)
			var t1: Vector2 = f[1].lerp(f[3], k)
			var part := _mi(MeshKit.frustum(f[0], f[1], t0, t1, f[4], cut), Vector3.ZERO, m.material_override, null)
			added.append(part)
			var cap := _bx(Vector3(t0.x, cut - 0.004, t0.y), Vector3(t1.x, cut + 0.012, t1.y), "plaster")
			cap.material_override = cap_mat
			added.append(cap)
			continue
		var boxy := m.has_meta("box") and m.global_transform.basis.is_equal_approx(Basis.IDENTITY)
		if not boxy:
			continue
		var lo := box.position
		var hi := Vector3(box.end.x, cut, box.end.z)
		var part := _bx(lo, hi, "plaster")
		part.material_override = m.material_override
		added.append(part)
		var cap := _bx(Vector3(lo.x, cut - 0.004, lo.z), Vector3(hi.x, cut + 0.012, hi.z), "plaster")
		cap.material_override = cap_mat
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		added.append(cap)


## A translucent "ghost" of a chair being placed, with a footprint.
func _ghost(pos: Vector3, rot_y: float) -> Node3D:
	var g := _chair("ghost_chair", pos, rot_y)
	var gm := StandardMaterial3D.new()
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.albedo_color = Color(0.78, 0.88, 1.0, 0.62)
	for n in g.find_children("*", "GeometryInstance3D", true, false):
		var gi3: GeometryInstance3D = n
		gi3.material_override = gm
		gi3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var fp := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.62, 0.58)
	fp.mesh = pm
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment() {
	vec2 d = min(UV, 1.0 - UV);
	float e = min(d.x, d.y);
	float dash = step(0.5, fract((UV.x + UV.y) * 14.0));
	float border = step(e, 0.03) * dash;
	ALBEDO = mix(vec3(0.35, 0.55, 0.95), vec3(0.08, 0.16, 0.45), border);
	ALPHA = border * 0.95 + 0.38;
}
"""
	var smat := ShaderMaterial.new()
	smat.shader = sh
	fp.material_override = smat
	fp.position = Vector3(0, 0.012, 0)
	g.add_child(fp)
	return g


func _font(size: int, bold := false, italic := false) -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Caladea", "Bitstream Charter", "Charter", "Georgia", "Liberation Serif", "FreeSerif", "serif"])
	f.font_weight = 700 if bold else 400
	f.font_italic = italic
	var fb := SystemFont.new()
	fb.font_names = PackedStringArray(["DejaVu Sans", "FreeSerif", "sans-serif"])
	f.fallbacks = [fb]
	return f


const INK := Color(0.2, 0.14, 0.1)
const PARCHMENT := Color(0.95, 0.91, 0.82, 0.95)
const OXBLOOD := Color(0.5, 0.15, 0.1)
const DELFT := Color(0.16, 0.26, 0.55)


func _card(pos: Vector2, size: Vector2, parent: Control) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT
	sb.border_color = Color(0.42, 0.32, 0.22, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.15, 0.1, 0.05, 0.25)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.position = pos
	p.custom_minimum_size = size
	p.size = size
	parent.add_child(p)
	return p


func _label(text: String, size: int, color: Color, parent: Control, bold := false, italic := false, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font(size, bold, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(l)
	return l


func _rule(parent: Control) -> void:
	var r := ColorRect.new()
	r.color = Color(0.42, 0.32, 0.22, 0.5)
	r.custom_minimum_size = Vector2(0, 1)
	parent.add_child(r)


## The build-mode interface over the diorama.
func _build_ui(icon_dir: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.size = Vector2(root.size)
	layer.add_child(ui)
	var vw := float(root.size.x)
	var vh := float(root.size.y)
	# Top bar: place, year, modes.
	var top := _card(Vector2(18, 14), Vector2(0, 0), ui)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 18)
	top.add_child(tb)
	_label("VOORHUIS", 15, INK, tb, true)
	_label("Herengracht, Amsterdam  ·  1663", 15, Color(INK, 0.75), tb, false, true)
	var modes := ["Furnish", "Walls", "Floors", "Light"]
	for i in modes.size():
		var l := _label(modes[i], 15, OXBLOOD if i == 0 else Color(INK, 0.55), tb, i == 0)
		if i == 0:
			l.text = "◆ " + modes[i]
	# Client brief.
	var brief := _card(Vector2(18, 70), Vector2(300, 0), ui)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	brief.add_child(bv)
	_label("COMMISSION", 12, OXBLOOD, bv, true)
	_label("Weduwe Aeltje Corsten", 20, INK, bv, true)
	_label("A merchant's widow, keeping her late husband's house", 13, Color(INK, 0.75), bv, false, true, true).custom_minimum_size = Vector2(268, 0)
	_rule(bv)
	var quote := _label("“The voorhuis is where callers wait, and where the house is judged. Make it respectable, not showy: nothing that smells of new money.”", 14, INK, bv, false, true, true)
	quote.custom_minimum_size = Vector2(268, 0)
	_rule(bv)
	var reqs := [["◆", "A cupboard worthy of the house", true], ["◆", "A Turkish carpet on the table", true],
		["◇", "Paintings in black frames  (3 of 4)", false], ["◇", "Seats for four callers  (3 of 4)", false],
		["◆", "A warm hearth, a clean floor", true]]
	for r in reqs:
		var row := HBoxContainer.new()
		bv.add_child(row)
		_label(r[0], 13, DELFT if r[2] else Color(INK, 0.5), row)
		var l := _label(r[1], 14, INK if r[2] else Color(INK, 0.7), row)
	_rule(bv)
	var budget := HBoxContainer.new()
	bv.add_child(budget)
	_label("Spent", 13, Color(INK, 0.7), budget, false, true)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	budget.add_child(sp)
	_label("ƒ 1,240 of ƒ 1,600", 14, INK, budget, true)
	# Style note: teaches one true thing about the period.
	var note := _card(Vector2(vw - 330, 70), Vector2(312, 0), ui)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	note.add_child(nv)
	_label("STYLE NOTE", 12, DELFT, nv, true)
	_label("Carpets on tables", 19, INK, nv, true)
	var nt := _label("Dutch households of the 1600s laid their costly Turkish carpets over tables, not floors. Vermeer and de Hooch paint them again and again, thrown over a table by the window. Floors were scrubbed tile, stone or boards.", 14, INK, nv, false, false, true)
	nt.custom_minimum_size = Vector2(280, 0)
	_rule(nv)
	_label("Placing: Spaanse stoel  ·  R rotate  ·  Q/E nudge", 12, Color(INK, 0.7), nv, false, true)
	# Catalogue strip.
	var strip := _card(Vector2(18, vh - 162), Vector2(vw - 36, 0), ui)
	var sv := VBoxContainer.new()
	strip.add_child(sv)
	var head := HBoxContainer.new()
	sv.add_child(head)
	_label("CATALOGUE", 12, OXBLOOD, head, true)
	_label("   Seating  ·  Tables  ·  Cupboards  ·  Pictures  ·  Light  ·  Small things", 12, Color(INK, 0.6), head)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	sv.add_child(row)
	var items := [["chair", "Spaanse stoel", "Walnut, leather · c. 1640–80", "ƒ 18"],
		["kast", "Kussenkast", "Oak, walnut, ebony · c. 1660–1700", "ƒ 140"],
		["table", "Table, bulb legs", "Oak · c. 1600–60", "ƒ 35"],
		["virginal", "Virginal", "Antwerp · 1640s", "ƒ 210"],
		["chandelier", "Brass crown", "Six lights · c. 1650", "ƒ 60"],
		["stoof", "Foot warmer", "Oak, earthenware", "ƒ 2"],
		["map", "Wall map", "Holland, on rods", "ƒ 12"]]
	for i in items.size():
		var it: Array = items[i]
		var cell := PanelContainer.new()
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(1.0, 0.98, 0.93, 0.9) if i != 0 else Color(0.9, 0.93, 0.98, 0.95)
		cs.border_color = DELFT if i == 0 else Color(0.42, 0.32, 0.22, 0.35)
		cs.set_border_width_all(2 if i == 0 else 1)
		cs.set_corner_radius_all(4)
		cs.content_margin_left = 6
		cs.content_margin_right = 6
		cs.content_margin_top = 4
		cs.content_margin_bottom = 4
		cell.add_theme_stylebox_override("panel", cs)
		cell.custom_minimum_size = Vector2((vw - 36 - 32 - 60) / items.size(), 0)
		row.add_child(cell)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		cell.add_child(h)
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(64, 64)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var ip := "%s/icon_%s.png" % [icon_dir, it[0]]
		if FileAccess.file_exists(ip):
			tr.texture = ImageTexture.create_from_image(Image.load_from_file(ip))
		h.add_child(tr)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		_label(it[1], 14, INK, tv, true)
		_label(it[2], 11, Color(INK, 0.7), tv, false, true)
		_label(it[3], 13, OXBLOOD, tv)
	# Room readout, bottom right above the strip.
	var rd := _card(Vector2(vw - 250, vh - 262), Vector2(232, 0), ui)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rd.add_child(rv)
	for m in [["Propriety", 0.78, DELFT], ["Comfort", 0.55, OXBLOOD], ["Light", 0.66, Color(0.7, 0.55, 0.2)]]:
		var hb := HBoxContainer.new()
		rv.add_child(hb)
		var l := _label(m[0], 13, INK, hb)
		l.custom_minimum_size = Vector2(78, 0)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.value = m[1] * 100.0
		bar.custom_minimum_size = Vector2(130, 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bgs := StyleBoxFlat.new()
		bgs.bg_color = Color(0.42, 0.32, 0.22, 0.18)
		bgs.set_corner_radius_all(4)
		var fgs := StyleBoxFlat.new()
		fgs.bg_color = m[2]
		fgs.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bgs)
		bar.add_theme_stylebox_override("fill", fgs)
		hb.add_child(bar)
	return layer


## Render each catalogue item alone on a plain background, for the strip.
func _icons(dir: String) -> void:
	var hide: Array[Node3D] = [room]
	for k in props:
		hide.append(props[k])
	for n in hide:
		n.visible = false
	for f in fogs:
		f.visible = false
	gi.visible = false
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.97, 0.94, 0.86)
	env.volumetric_fog_enabled = false
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.88, 0.85)
	env.ambient_light_energy = 0.7
	var key := DirectionalLight3D.new()
	key.look_at_from_position(Vector3.ZERO, Vector3(0.5, -0.7, -0.6), Vector3.UP)
	key.light_energy = 1.6
	key.shadow_enabled = false
	root.add_child(key)
	for l in day_lights:
		l.visible = false
	var shots := {"chair": "chair_a", "kast": "kast", "table": "table", "virginal": "virginal", "chandelier": "chandelier", "stoof": "stoof", "map": "map"}
	for icon in shots:
		var node: Node3D = props[shots[icon]]
		node.visible = true
		var box := AABB()
		var first := true
		for n in node.find_children("*", "GeometryInstance3D", true, false):
			var gi3: GeometryInstance3D = n
			var b := gi3.global_transform * gi3.get_aabb()
			if b.size.y > 1.2 and icon == "chandelier":
				continue
			box = b if first else box.merge(b)
			first = false
		var c := box.get_center()
		var r := box.size.length() * 0.5
		var view := Vector3(-0.55, 0.42, 0.72).normalized()
		if icon == "kast" or icon == "virginal":
			view = Vector3(0.75, 0.38, -0.55).normalized()
		elif icon == "map":
			view = Vector3(0.2, 0.05, -1.0).normalized()
		_look(c + view * r * 3.1, c, 32.0)
		for i in 8:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var side := img.get_height()
		var crop := img.get_region(Rect2i((img.get_width() - side) / 2, 0, side, side))
		crop.resize(160, 160, Image.INTERPOLATE_LANCZOS)
		crop.save_png("%s/icon_%s.png" % [dir, icon])
		print("icon ", icon)
		node.visible = false
	key.queue_free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_out = args[0] if args.size() > 0 else "."
	var shots: PackedStringArray = (args[1] if args.size() > 1 else "hero,detail,evening,diorama,ui").split(",")
	mats.style = "toy"
	_build_shell()
	_fireplace()
	_kast()
	_table()
	_chair("chair_a", Vector3(1.45, 0.0, 2.3), PI + 0.75, false)
	_chair("chair_b", Vector3(3.35, 0.0, 3.25), PI * 0.5 + 0.1, true)
	_chair("chair_c", Vector3(1.75, 0.0, 6.62), 0.0)
	_chair("chair_d", Vector3(4.7, 0.0, 1.75), -PI * 0.5 - 0.35)
	_lute(props["chair_c"], Vector3(0.02, 0.52, -0.04), Vector3(deg_to_rad(88.0), 0.0, 0.5))
	_stoof(Vector3(1.55, 0.0, 1.65), 0.3)
	_virginal()
	_chandelier(Vector3(2.35, 2.15, 3.05))
	_map()
	_birdcage(Vector3(3.15, 2.35, 0.55))
	_back_room()
	_figure(Vector3(3.95, 0.0, BZ + 1.15), deg_to_rad(200.0))
	_hang("portrait", "xW", Vector2(1.2, 1.75), Vector2(0.56, 0.7), "canvas_portrait", 0.08)
	_hang("still_life", "x0", Vector2(3.45, 1.6), Vector2(0.42, 0.52), "canvas_still", 0.07)
	_hang("landscape", "xW", Vector2(6.0, 1.8), Vector2(0.8, 0.6), "canvas", 0.08)
	_hang("portrait2", "zD", Vector2(5.1, 1.7), Vector2(0.4, 0.5), "canvas_portrait", 0.06)
	_setup_lighting()
	print("mockup: %d meshes" % root.find_children("*", "MeshInstance3D", true, false).size())
	await process_frame
	print("VoxelGI bake: %.0f ms" % _bake())
	var dbg := OS.get_environment("MOCK_DEBUG")
	if dbg != "":
		for l in day_lights:
			l.visible = (dbg == "sun" and l is DirectionalLight3D) or (dbg == "spots" and l is SpotLight3D)
		if dbg == "spots":
			gi.visible = false
			env.ambient_light_energy = 0.0
			env.ssil_enabled = false
		if dbg == "nogi":
			for l in day_lights:
				l.visible = true
			gi.visible = false
		await process_frame
		_bake()
	if "hero" in shots:
		# De Hooch's view: from the street windows past the table, through the
		# doorway into the sunlit back room.
		# From just inside the street door, lowered to a seated eye height
		# so the ceiling takes less of the frame. Layers: a chair drawn up
		# to the hearth as a dark repoussoir in the left foreground, the
		# window light across the table and carpet in the middle ground,
		# and the doorway with the maid in the lit back room as the goal.
		_look(Vector3(3.7, 1.18, 0.6), Vector3(3.95, 1.22, 8.15), 50.0)
		await _shot("%s/mockup_hero.png" % _out)
	if "detail" in shots:
		_look(Vector3(1.78, 1.1, 2.28), Vector3(2.3, 0.8, 3.15), 34.0, Vector4(0.0, 0.0, 1.35, 0.8))
		await _shot("%s/mockup_detail.png" % _out)
	if "side" in shots:
		# Vermeer's arrangement: windows on the left, light raking across
		# the table to the fireplace wall.
		_look(Vector3(0.95, 1.4, 3.75), Vector3(5.0, 1.0, 2.2), 58.0)
		await _shot("%s/mockup_side.png" % _out)
	if "evening" in shots:
		_set_time("evening")
		await process_frame
		_bake()
		_look(Vector3(1.2, 1.45, 6.55), Vector3(4.6, 1.0, 2.5), 58.0)
		await _shot("%s/mockup_evening.png" % _out, 40)
		_set_time("day")
		await process_frame
		_bake()
	if "icons" in shots:
		await _icons(_out)
		quit()
		return
	if "diorama" in shots or "ui" in shots:
		var added: Array[Node] = []
		var hidden: Array[Node3D] = []
		_section(added, hidden)
		for f in fogs:
			f.visible = false
		# Seen from above with the roof off, the rooms take the whole sky:
		# no window spots, lower exposure, keep the sun for shape.
		for l in day_lights:
			if l is SpotLight3D:
				l.visible = false
		env.tonemap_exposure = 0.72
		env.volumetric_fog_enabled = false
		env.fog_enabled = false
		env.glow_enabled = false
		sun.light_energy = 1.9
		env.glow_hdr_threshold = 2.0
		await process_frame
		_bake()
		var dio_from := Vector3(-3.8, 12.5, -10.5)
		var dio_at := Vector3(2.9, 0.4, 4.2)
		if "diorama" in shots:
			_look(dio_from, dio_at, 26.0, Vector4(12.0, 4.0, 21.0, 8.0))
			await _shot("%s/mockup_diorama.png" % _out)
		if "ui" in shots:
			_ghost(Vector3(1.25, 0.0, 4.15), PI * 0.5)
			_look(dio_from + Vector3(0.6, 0.4, 0.0), dio_at + Vector3(0.6, -0.8, 0.0), 29.0, Vector4(12.0, 4.0, 21.0, 8.0))
			_build_ui(_out)
			await _shot("%s/mockup_ui.png" % _out)
	quit()
