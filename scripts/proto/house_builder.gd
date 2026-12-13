class_name HouseBuilder
extends Node3D
## Builds a canal house's ground floor in the toy style: the voorhuis
## (front room) the player furnishes, the back room behind it, neighbouring
## plots, the street and the canal. Ported from the approved mockup
## (lookdev/mockup.gd) so the game and the mockup share one look.
##
## Room space: x from 0 to W along the street, z from 0 (inside face of the
## street wall) to D (back wall), y up from the floor.

const W := 5.6    # voorhuis width (x), party wall to party wall
const D := 7.0    # voorhuis depth (z), street wall to back wall
const H := 3.8    # ceiling height: voorhuizen were tall
const T := 0.35   # wall thickness
const BZ := D + T          # back room starts here
const BD := 4.0            # back room depth
const CUT_Y := 3.0         # build-mode section height
const LOW_CUT_Y := 0.95    # walls facing the camera are cut at the sills

var mats: LookMaterials
var room: Node3D
var props := {}
var night_lights: Array[Light3D] = []
var night_only: Array[Node3D] = []
var _bevel_cache := {}
var _lead_mats := {}
var _cut_added: Array[Node] = []
var _cut_hidden: Array[Node3D] = []
var _cut_key := ""
var _soot: ShaderMaterial


func _init(materials: LookMaterials) -> void:
	mats = materials
	name = "House"
	room = self


## Build everything. The voorhuis is left empty for the player.
func build() -> void:
	_build_shell()
	_fireplace()
	_back_room()
	for n in night_only:
		n.visible = false
	for l in night_lights:
		l.visible = false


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
	add_child(g)
	props[name] = g
	return g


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
	add_child(room)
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


# --- Build-mode section --------------------------------------------------------------

## Which house walls face a camera looking from `view` (a horizontal
## direction from the room towards the camera): those are cut at the sills,
## the rest at CUT_Y, like a doll's house with its near walls lowered.
static func facing_walls(view: Vector3) -> Array[String]:
	var v := Vector2(view.x, view.z).normalized()
	var out: Array[String] = []
	var normals := {"street": Vector2(0, -1), "back": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	for w in normals:
		if v.dot(normals[w]) > 0.45:
			out.append(w)
	return out


## The house wall a box belongs to, by where it lies; "" for anything else.
func _wall_of(box: AABB) -> String:
	var be := BZ + BD
	if box.size.z <= T + 0.21:
		if box.position.z >= -T - 0.2 and box.end.z <= 0.12 and box.size.x < 10.0:
			return "street"
		for z in [D, be]:
			if box.position.z >= z - 0.05 and box.end.z <= z + T + 0.05:
				return "back"
	if box.size.x <= T + 0.05:
		if box.position.x >= -T - 0.05 and box.end.x <= 0.05:
			return "left"
		if box.position.x >= W - 0.05 and box.end.x <= W + T + 0.05:
			return "right"
	return ""


## Cut the house open for building, seen from `view`. Cheap to call every
## frame: it only rebuilds when the set of lowered walls changes. Returns
## true when it changed (bounced light should then be re-baked).
func section(view: Vector3) -> bool:
	var low := facing_walls(view)
	var key := ",".join(low)
	if key == _cut_key:
		return false
	unsection()
	_cut_key = key
	var cap_mat := mats.section_cap()
	for node in find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = node
		if not m.is_visible_in_tree():
			continue
		var box := m.global_transform * m.get_aabb()
		var wall := _wall_of(box)
		var cut := LOW_CUT_Y if wall in low else CUT_Y
		var anc: Node = m
		while anc != null and anc != self:
			if anc.has_meta("facade") and "street" in low:
				cut = LOW_CUT_Y
			anc = anc.get_parent()
		if box.end.y <= cut + 0.001:
			continue
		m.visible = false
		_cut_hidden.append(m)
		if box.position.y >= cut:
			continue
		if m.has_meta("frustum"):
			var f: Array = m.get_meta("frustum")
			var k: float = (cut - float(f[4])) / (float(f[5]) - float(f[4]))
			var t0: Vector2 = f[0].lerp(f[2], k)
			var t1: Vector2 = f[1].lerp(f[3], k)
			_cut_added.append(_mi(MeshKit.frustum(f[0], f[1], t0, t1, f[4], cut), Vector3.ZERO, m.material_override))
			var fcap := _bx(Vector3(t0.x, cut - 0.004, t0.y), Vector3(t1.x, cut + 0.012, t1.y), "plaster")
			fcap.material_override = cap_mat
			_cut_added.append(fcap)
			continue
		if not (m.has_meta("box") and m.global_transform.basis.is_equal_approx(Basis.IDENTITY)):
			continue
		var lo := box.position
		var hi := Vector3(box.end.x, cut, box.end.z)
		var part := _bx(lo, hi, "plaster")
		part.material_override = m.material_override
		_cut_added.append(part)
		var cap := _bx(Vector3(lo.x, cut - 0.004, lo.z), Vector3(hi.x, cut + 0.012, hi.z), "plaster")
		cap.material_override = cap_mat
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cut_added.append(cap)
	return true


## Put the house back whole (for walking through it, or for photographs).
func unsection() -> void:
	for n in _cut_added:
		n.get_parent().remove_child(n)
		n.queue_free()
	for m in _cut_hidden:
		m.visible = true
	_cut_added.clear()
	_cut_hidden.clear()
	_cut_key = ""
