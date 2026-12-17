class_name HouseView
extends Node3D
## Draws a HouseData: walls with their openings, floors and beams, finishes,
## fixtures, the facade with its gable, the roof and a little street around.
##
## It is rebuilt whole whenever the house or the view changes: walls and
## floors are batched into one mesh per material, so a rebuild is cheap.
## The view says which storey is being worked on (storeys above are left
## out, its walls cut at cut height, outer walls facing the camera cut low)
## or that the whole house is seen from outside.
##
## Fixtures are Blender pieces (tools/props/fixtures.py) built to a fixed
## height; the chimney breast or panelling above them, up to the ceiling,
## is drawn here. Without a model a fixture falls back to boxes.

const LOW_CUT := 0.95
const BEAM_EVERY := 0.9
const SKIN := 0.012

var house: HouseData
var mats: LookMaterials
var storey := 0
var exterior := false
## Outer walls cut low because they face the camera.
var low_walls: Array = []
## The little street round the house (off where the house stands in the
## region, which has its own).
var street := true
## A street shell: only what shows from outside (outer walls, openings,
## gable, roof), written into a batch shared by a block of houses (sink:
## key -> SurfaceTool, see build_into) through xform, with no nodes of its
## own. For the houses along a street seen from it.
var shell := false
var xform := Transform3D.IDENTITY

## Per fixture model: the height it is built to, and what carries on above
## it to the ceiling [inset from each side, depth from the back, material].
const MODELS := {
	"schouw_kap": {"top": 2.4, "above": [0.25, 0.52, "plaster"]},
	"schoorsteen_klassiek": {"top": 2.6, "above": [0.14, 0.36, "plaster"]},
	"keukenschouw": {"top": 2.3, "above": [0.2, 0.5, "plaster"]},
	"bedstede": {"top": 2.3, "above": [0.0, 1.25, "oak"]},
}

## Front door models and the opening (width, height) they were built for.
const DOOR_MODELS := {"voordeur_oud": Vector2(1.0, 2.9), "voordeur_klassiek": Vector2(1.1, 3.0)}

## Shared across views so models load once.
static var props: PropLibrary

var _batch := {}
## The outer doors drawn from their models, each on a hinge node at its left
## jamb (rotation.y swings it inwards): {"hinge": Node3D, "wall", "s",
## "range": Vector2 (along the wall), "y": Vector2 (sill, head)}.
var doors: Array = []
var _top := 0


func _init(h: HouseData, materials: LookMaterials) -> void:
	house = h
	mats = materials
	if props == null or props.mats != materials:
		props = PropLibrary.new(materials)


## Where the current storey's walls are cut, above its floor.
func cut_height(s: int) -> float:
	return clampf(house.height_of(s) * 0.6, 1.8, 2.4)


## Builds the shell into a shared batch: material name or Material ->
## SurfaceTool. commit_batch() turns one into meshes.
func build_into(sink: Dictionary, at: Transform3D) -> void:
	shell = true
	exterior = true
	street = false
	xform = at
	_batch = sink
	doors.clear()
	_top = house.attic()
	for s in range(0, _top + 1):
		_storey(s)
	_roof()


## A shared batch as plain arrays (for a worker thread to hand back):
## [[key, arrays], ...].
static func batch_arrays(sink: Dictionary) -> Array:
	var out := []
	for key in sink:
		out.append([key, (sink[key] as SurfaceTool).commit_to_arrays()])
	return out


## A shared batch as mesh instances under parent, one per material.
static func commit_batch(sink: Dictionary, materials: LookMaterials, parent: Node3D) -> void:
	for key in sink:
		var st: SurfaceTool = sink[key]
		var m := MeshInstance3D.new()
		m.mesh = st.commit()
		var mat = key[0] if key is Array else key
		m.material_override = mat if mat is Material else materials.get_mat(mat)
		parent.add_child(m)


func build() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	_batch.clear()
	doors.clear()
	_top = house.attic() if exterior else storey
	for s in range(0, _top + 1):
		_storey(s)
	if exterior:
		_roof()
	if street:
		_street()
	_commit()


# ---------------------------------------------------------------------------
# Batching


## Clip height for geometry on storey s, optionally on an outer wall.
func _clip(s: int, wall := "") -> float:
	if exterior or s != _top:
		return INF
	var low := LOW_CUT if wall in low_walls else cut_height(s)
	return house.base_y(s) + low


## A box into the batch for its material. Cut at clip, it gets a dark
## section cap on top; cap names another material for the cut top (fixtures
## and neighbours show their own material instead of the cap).
func _box(a: Vector3, b: Vector3, mat: String, clip := INF, cap := "__cap") -> void:
	var lo := Vector3(minf(a.x, b.x), minf(a.y, b.y), minf(a.z, b.z))
	var hi := Vector3(maxf(a.x, b.x), maxf(a.y, b.y), maxf(a.z, b.z))
	if lo.y >= clip - 0.001 or (hi - lo).x < 0.0005 or (hi - lo).z < 0.0005 or (hi - lo).y < 0.0005:
		return
	if hi.y > clip:
		hi.y = clip
		_faces(Vector3(lo.x, clip, lo.z), Vector3(hi.x, clip + 0.004, hi.z), cap)
	_faces(lo, hi, mat)


func _faces(lo: Vector3, hi: Vector3, mat: String) -> void:
	var st := _tool(_shell_mat(mat) if shell else mat)
	var c := [Vector3(lo.x, lo.y, lo.z), Vector3(hi.x, lo.y, lo.z), Vector3(hi.x, lo.y, hi.z), Vector3(lo.x, lo.y, hi.z),
		Vector3(lo.x, hi.y, lo.z), Vector3(hi.x, hi.y, lo.z), Vector3(hi.x, hi.y, hi.z), Vector3(lo.x, hi.y, hi.z)]
	if shell:
		for i in 8:
			c[i] = xform * (c[i] as Vector3)
	var quads := [[0, 1, 2, 3, Vector3.DOWN], [4, 5, 6, 7, Vector3.UP], [0, 1, 5, 4, Vector3.BACK * -1],
		[3, 2, 6, 7, Vector3.BACK], [0, 3, 7, 4, Vector3.LEFT], [1, 2, 6, 5, Vector3.RIGHT]]
	for q in quads:
		var n: Vector3 = q[4]
		if shell:
			# Seen only from the street, from 30 m and more: no undersides,
			# nothing facing into the house from its front or back wall,
			# nothing facing the neighbours from a party wall.
			if n.y < -0.5 or (n.z > 0.5 and hi.z <= 0.001) or (n.z < -0.5 and lo.z >= house.depth - 0.001) \
					or (absf(n.x) > 0.5 and (hi.x <= 0.001 or lo.x >= house.width - 0.001) and lo.z >= -0.001 and hi.z <= house.depth + 0.001):
				continue
			n = xform.basis * n
		MeshKit.solid_tri(st, c[q[0]], c[q[1]], c[q[2]], n)
		MeshKit.solid_tri(st, c[q[0]], c[q[2]], c[q[3]], n)


func _commit() -> void:
	for mat in _batch:
		var st: SurfaceTool = _batch[mat]
		var m := MeshInstance3D.new()
		m.name = "batch_" + mat
		m.mesh = st.commit()
		m.material_override = mats.section_cap() if mat == "__cap" else mats.get_mat(mat)
		add_child(m)
	_batch.clear()


func _node(mesh: Mesh, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	assert(not shell, "a shell makes no meshes: use _extruded or _bake_arrays")
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.rotation = rot
	m.material_override = mat
	add_child(m)
	return m


## The batch's SurfaceTool for a key (a material name, or in a shell the
## Material itself, so boxes and baked models share one draw).
func _tool(key) -> SurfaceTool:
	if not _batch.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_batch[key] = st
	return _batch[key]


var _shell_mats := {}


func _shell_mat(name: String) -> Material:
	if not _shell_mats.has(name):
		_shell_mats[name] = mats.get_mat(name)
	return _shell_mats[name]


## Triangle arrays (indexed or not) into the shared batch through
## xform * local. Makes no Mesh, so it runs on a worker thread.
func _bake_arrays(arrays: Array, local: Transform3D, mat: Material) -> void:
	var st := _tool(mat)
	var t := xform * local
	var nb := t.basis.inverse().transposed()
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n = arrays[Mesh.ARRAY_NORMAL]
	var uv = arrays[Mesh.ARRAY_TEX_UV]
	var idx = arrays[Mesh.ARRAY_INDEX]
	var count: int = idx.size() if idx != null else v.size()
	for k in count:
		var i: int = idx[k] if idx != null else k
		st.set_normal((nb * (n[i] as Vector3)).normalized() if n != null else Vector3.UP)
		st.set_uv(uv[i] if uv != null else Vector2.ZERO)
		st.add_vertex(t * v[i])


## The model parts a shell may use, as arrays: name -> [[local transform,
## arrays, material], ...]. Made on the main thread (warm_shell), read by
## workers.
static var _part_cache := {}
const SHELL_PARTS := ["klauwstuk", "fronton"]


## Readies the model parts for shells built on worker threads.
static func warm_shell(materials: LookMaterials) -> void:
	if props == null or props.mats != materials:
		props = PropLibrary.new(materials)
	# The materials a shell uses, made here (making a shader is no work for
	# a worker thread).
	for m in ["brick", "brick_buff", "stone", "plaster", "oak", "green_paint", "slate"]:
		materials.get_mat(m)
	materials.shell_glass(true)
	materials.shell_glass(false)
	for name in SHELL_PARTS:
		if _part_cache.has(name) or not props.has(name):
			continue
		var node := props.instance(name)
		var parts := []
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var t := Transform3D.IDENTITY
			var nd: Node = mi
			while nd != null and nd != node:
				t = (nd as Node3D).transform * t
				nd = nd.get_parent()
			var m := (mi as MeshInstance3D).mesh
			for si in m.get_surface_count():
				var mat := (mi as MeshInstance3D).get_active_material(si)
				if mat != null:
					parts.append([t, m.surface_get_arrays(si), mat])
		node.free()
		_part_cache[name] = parts


## A model part into the batch at its place (scale and all).
func _bake_part(name: String, local: Transform3D) -> void:
	for p: Array in _part_cache.get(name, []):
		_bake_arrays(p[1], local * (p[0] as Transform3D), p[2])


## A run of wall along an axis. Along-wall extent [a0, a1], across extent
## [c0, c1] (absolute), heights [y0, y1]; holes are Rect2(a, y, w, h) in
## along-wall and absolute height. bands: [[y0, y1, mat]] replace mat in
## those heights (sandstone bands, skirtings).
func _run(axis: String, a0: float, a1: float, c0: float, c1: float, y0: float, y1: float,
		holes: Array, mat: String, clip := INF, bands := []) -> void:
	var xs: Array[float] = [a0, a1]
	for h in holes:
		var r: Rect2 = h
		if r.end.x > a0 and r.position.x < a1:
			xs.append(clampf(r.position.x, a0, a1))
			xs.append(clampf(r.end.x, a0, a1))
	xs.sort()
	for i in xs.size() - 1:
		var a := xs[i]
		var b := xs[i + 1]
		if b - a < 0.001:
			continue
		var ys: Array[float] = [y0]
		for h in holes:
			var r: Rect2 = h
			if r.position.x <= a + 0.001 and r.end.x >= b - 0.001 and r.end.y > y0 and r.position.y < y1:
				ys.append(maxf(r.position.y, y0))
				ys.append(minf(r.end.y, y1))
		ys.append(y1)
		for k in range(0, ys.size() - 1, 2):
			_banded(axis, a, b, c0, c1, ys[k], ys[k + 1], mat, clip, bands)


func _banded(axis: String, a: float, b: float, c0: float, c1: float, y0: float, y1: float, mat: String, clip: float, bands: Array) -> void:
	if y1 - y0 < 0.001:
		return
	var cuts: Array[float] = [y0, y1]
	for band in bands:
		for y in [float(band[0]), float(band[1])]:
			if y > y0 and y < y1:
				cuts.append(y)
	cuts.sort()
	for k in cuts.size() - 1:
		var ya := cuts[k]
		var yb := cuts[k + 1]
		var m := mat
		for band in bands:
			if ya >= float(band[0]) - 0.0001 and yb <= float(band[1]) + 0.0001:
				m = band[2]
		if axis == "x":
			_box(Vector3(a, ya, c0), Vector3(b, yb, c1), m, clip)
		else:
			_box(Vector3(c0, ya, a), Vector3(c1, yb, b), m, clip)


# ---------------------------------------------------------------------------
# A storey


func _storey(s: int) -> void:
	var base := house.base_y(s)
	if shell:
		if s < house.attic():
			_outer_walls(s)
		else:
			_attic_walls(s)
		for o in house.openings_on(s):
			if o["wall"] in HouseData.OUTER:
				_opening(o)
		return
	_floor(s)
	if s < house.attic():
		_outer_walls(s)
	else:
		_attic_walls(s)
	_partitions(s)
	for o in house.openings_on(s):
		_opening(o)
	for f in house.fixtures:
		if int(f["s"]) == s:
			_fixture(f)
	_finishes(s)
	if s > 0:
		_beams(s)
	if s == 0:
		# The ground slab and a step down to the street.
		_box(Vector3(-HouseData.PARTY_T, base - 0.4, -HouseData.FRONT_T), Vector3(house.width + HouseData.PARTY_T, base - 0.02, house.depth + HouseData.BACK_T), "stone")


func _holes(s: int, wall_axis: String, line: float, wall_name := "") -> Array:
	var out := []
	var base := house.base_y(s)
	for o in house.openings_on(s):
		if o["axis"] != wall_axis or absf(float(o["line"]) - line) > 0.01:
			continue
		if wall_name != "" and o["wall"] != wall_name:
			continue
		var r := house.opening_range(o)
		var sp := house.opening_span(o)
		out.append(Rect2(r.x, base + sp.x, r.y - r.x, sp.y - sp.x))
	return out


## Sandstone bands at the heights of window heads and sills, for the facade.
func _facade_bands(s: int, y0: float, y1: float) -> Array:
	if house.facade.get("decor", "") != "speklagen":
		return []
	var out := []
	var y := y0 + 0.5
	while y < y1 - 0.2:
		out.append([y, y + 0.14, "stone"])
		y += 0.7
	return out


func _outer_walls(s: int) -> void:
	var base := house.base_y(s)
	var top := base + house.height_of(s)
	var w := house.width
	var d := house.depth
	var p := HouseData.PARTY_T
	var skin := 0.12
	# Street facade: brick skin outside, plaster inside.
	var fh := _holes(s, "x", 0.0, "front")
	var fb := _facade_bands(s, base, top)
	_run("x", -p, w + p, -HouseData.FRONT_T, -HouseData.FRONT_T + skin, base, top, fh, "brick", _clip(s, "front"), fb)
	if not shell:
		_run("x", -p, w + p, -HouseData.FRONT_T + skin, 0.0, base, top, fh, "plaster", _clip(s, "front"))
	var bh := _holes(s, "x", d, "back")
	_run("x", -p, w + p, d + HouseData.BACK_T - skin, d + HouseData.BACK_T, base, top, bh, "brick", _clip(s, "back"))
	if not shell:
		_run("x", -p, w + p, d, d + HouseData.BACK_T - skin, base, top, bh, "plaster", _clip(s, "back"))
	# Party walls: shared with the neighbours, no openings.
	_run("z", 0.0, d, -p, 0.0, base, top, [], "plaster", _clip(s, "left"))
	_run("z", 0.0, d, w, w + p, base, top, [], "plaster", _clip(s, "right"))
	if house.facade.get("decor", "") == "pilasters":
		_pilasters(s, base, top)


func _pilasters(s: int, base: float, top: float) -> void:
	var z0 := -HouseData.FRONT_T - 0.07
	var z1 := -HouseData.FRONT_T
	var xs := [-HouseData.PARTY_T + 0.05, house.width + HouseData.PARTY_T - 0.4]
	for x in xs:
		_box(Vector3(x, base, z0), Vector3(x + 0.35, top - 0.25, z1), "stone", _clip(s, "front"))
		_box(Vector3(x - 0.04, top - 0.25, z0 - 0.03), Vector3(x + 0.39, top - 0.12, z1), "stone", _clip(s, "front"))
	# A cornice along each storey.
	_box(Vector3(-HouseData.PARTY_T, top - 0.12, z0 - 0.05), Vector3(house.width + HouseData.PARTY_T, top, z1), "stone", _clip(s, "front"))


func _attic_walls(s: int) -> void:
	var base := house.base_y(s)
	var w := house.width
	var d := house.depth
	var p := HouseData.PARTY_T
	var band_top := base + HouseData.GABLE_BAND
	# The front gable: full width up to the shoulders, then its outline.
	var fh := _holes(s, "x", 0.0, "front")
	_run("x", -p, w + p, -HouseData.FRONT_T, -HouseData.FRONT_T + 0.12, base, band_top, fh, "brick", _clip(s, "front"), _facade_bands(s, base, band_top))
	if not shell:
		_run("x", -p, w + p, -HouseData.FRONT_T + 0.12, 0.0, base, band_top, fh, "plaster", _clip(s, "front"))
	if _clip(s, "front") > band_top:
		var poly := gable_outline(house.facade.get("gable", "trapgevel"))
		_extruded(poly, HouseData.FRONT_T, Vector3(w * 0.5, band_top, -HouseData.FRONT_T * 0.5), "brick")
		_gable_trim(band_top)
	# The back gable follows the roof: slices under the shoulder height,
	# a triangle above.
	var bh := _holes(s, "x", d, "back")
	var t := tan(deg_to_rad(house.roof_pitch))
	var step := 0.25 if shell else 0.05
	var y := base
	while y < band_top - 0.0001:
		var yb := minf(y + step, band_top)
		var inset := (yb - base) / t
		_run("x", -p + inset, w + p - inset, d, d + HouseData.BACK_T, y, yb, bh, "brick", _clip(s, "back"))
		y = yb
	if _clip(s, "back") > band_top:
		var inset2 := HouseData.GABLE_BAND / t
		var half := w * 0.5 + p - inset2
		var tri := PackedVector2Array([Vector2(-half, 0), Vector2(half, 0), Vector2(0, half * t)])
		_extruded(tri, HouseData.BACK_T, Vector3(w * 0.5, band_top, d + HouseData.BACK_T * 0.5), "brick")


## The gable's outline above its shoulders, centred on x = 0 with y = 0 at
## the shoulder line, for a gable type.
func gable_outline(kind: String) -> PackedVector2Array:
	var hw := house.width * 0.5 + HouseData.PARTY_T
	var ridge := house.ridge_y() - house.eaves_y() - HouseData.GABLE_BAND
	var top := ridge + 0.55
	var pts := PackedVector2Array()
	var right: Array[Vector2] = []
	match kind:
		"halsgevel":
			var nw := 1.15
			var claw := 1.35
			right.append(Vector2(hw, 0.0))
			right.append(Vector2(hw, 0.12))
			for i in range(1, 13):
				var t := float(i) / 12.0
				right.append(Vector2(nw + (hw - nw) * pow(1.0 - t, 1.8), 0.12 + (claw - 0.12) * t))
			right.append(Vector2(nw, top - 0.7))
			right.append(Vector2(nw + 0.14, top - 0.7))
			right.append(Vector2(nw + 0.14, top - 0.58))
			right.append(Vector2(0.0, top))
		"klokgevel":
			var nw2 := 1.05
			var bell := 1.6
			right.append(Vector2(hw, 0.0))
			for i in range(1, 17):
				var t2 := float(i) / 16.0
				right.append(Vector2(nw2 + (hw - nw2) * 0.5 * (1.0 + cos(PI * t2)), bell * t2))
			right.append(Vector2(nw2, top - 0.5))
			for i in range(1, 9):
				var a := PI * 0.5 * float(i) / 8.0
				right.append(Vector2(nw2 * cos(a), top - 0.5 + 0.5 * sin(a)))
		_:
			# Stepped: four steps a side to a small top.
			var n := 4
			var top_hw := 0.55
			var rise := (top - 0.45) / n
			var run := (hw - top_hw) / n
			right.append(Vector2(hw, 0.0))
			for k in n:
				var x := hw - k * run
				right.append(Vector2(x, (k + 1) * rise))
				right.append(Vector2(x - run, (k + 1) * rise))
			right.append(Vector2(top_hw, top))
			right.append(Vector2(0.0, top))
	for v in right:
		pts.append(v)
	for i in range(right.size() - 1, -1, -1):
		if right[i].x > 0.0001:
			pts.append(Vector2(-right[i].x, right[i].y))
	return pts


## An extruded outline (gable, roof slope) at pos: a node, or in a shell
## arrays into the batch.
func _extruded(poly: PackedVector2Array, depth: float, pos: Vector3, mat: String) -> void:
	if shell:
		_bake_arrays(MeshKit.extrude_arrays(poly, depth), Transform3D(Basis.IDENTITY, pos), _shell_mat(mat))
	else:
		_node(MeshKit.extrude(poly, depth), pos, mats.get_mat(mat))


## Stone copings and the hoist beam at the top of the gable.
func _gable_trim(band_top: float) -> void:
	var w := house.width
	var kind: String = house.facade.get("gable", "trapgevel")
	var top := house.ridge_y() + 0.55
	var z0 := -HouseData.FRONT_T - 0.04
	var z1 := 0.0
	_box(Vector3(-HouseData.PARTY_T - 0.02, band_top - 0.08, z0), Vector3(w + HouseData.PARTY_T + 0.02, band_top, z1), "stone")
	if kind == "trapgevel":
		var poly := gable_outline(kind)
		for v in poly:
			if v.y > 0.01 and absf(v.x) > 0.01:
				var x := w * 0.5 + v.x
				var xin := x - 0.1 if v.x > 0 else x
				_box(Vector3(xin, band_top + v.y - 0.06, z0), Vector3(xin + 0.1, band_top + v.y, z1), "stone")
	if kind == "halsgevel":
		_neck_ornaments(band_top, top)
	# The hoist beam sticks out from just under the top.
	_box(Vector3(w * 0.5 - 0.09, top - 1.25, -HouseData.FRONT_T - 0.9), Vector3(w * 0.5 + 0.09, top - 1.08, 0.0), "oak")


## Sandstone on a neck gable: claw pieces in the shoulders, the neck's
## edges, and a pediment on top (models from tools/props/fixtures.py, built
## for a 6 m house and scaled to this one).
func _neck_ornaments(band_top: float, top: float) -> void:
	const CLAW_SPAN := 2.15
	const CLAW_H := 1.23
	const NECK_HW := 1.15
	var hw := house.width * 0.5 + HouseData.PARTY_T
	var cx := house.width * 0.5
	var nw := NECK_HW
	var claw := 1.35
	var face := -HouseData.FRONT_T
	if props.has("klauwstuk"):
		for sgn: float in [-1.0, 1.0]:
			var ks := Vector3(sgn * (hw - nw) / CLAW_SPAN, (claw - 0.12) / CLAW_H, 1.0)
			var kp := Vector3(cx + sgn * nw, band_top + 0.12, face)
			if shell:
				_bake_part("klauwstuk", Transform3D(Basis.from_scale(ks), kp))
				continue
			var k := props.instance("klauwstuk")
			k.scale = ks
			k.position = kp
			add_child(k)
	for sgn: float in [-1.0, 1.0]:
		var x := cx + sgn * nw
		_box(Vector3(minf(x, x - sgn * 0.14), band_top + claw - 0.05, face - 0.04), Vector3(maxf(x, x - sgn * 0.14), top - 0.7, face), "stone")
	if props.has("fronton"):
		var fs := Vector3((nw + 0.14) / (NECK_HW + 0.14), 1.0, 1.0)
		var fp := Vector3(cx, top - 0.7, face)
		if shell:
			_bake_part("fronton", Transform3D(Basis.from_scale(fs), fp))
		else:
			var f := props.instance("fronton")
			f.scale = fs
			f.position = fp
			add_child(f)


func _roof() -> void:
	var w := house.width
	var t := tan(deg_to_rad(house.roof_pitch))
	var eaves := house.eaves_y()
	var len := house.depth + HouseData.BACK_T + 0.05
	var th := 0.16
	var over := HouseData.PARTY_T + 0.08
	for side in [-1.0, 1.0]:
		# Profile in (x across, y up) for one slope, from the party wall to the ridge.
		var x_out := w * 0.5 + over
		var poly := PackedVector2Array([
			Vector2(side * x_out, -over * t + 0.0), Vector2(0.0, w * 0.5 * t), Vector2(0.0, w * 0.5 * t + th / cos(deg_to_rad(house.roof_pitch))),
			Vector2(side * x_out, -over * t + th / cos(deg_to_rad(house.roof_pitch)))])
		_extruded(poly, len, Vector3(w * 0.5, eaves, len * 0.5 - 0.02), "slate")


func _street() -> void:
	var w := house.width
	var cl := INF if exterior else house.base_y(_top) + LOW_CUT
	_box(Vector3(-7, -0.45, -7), Vector3(w + 7, -0.4, -HouseData.FRONT_T), "cobbles")
	# Neighbours: plain blocks either side, cut with the view.
	for side in [-1, 1]:
		var x0 := -HouseData.PARTY_T - 5.2 if side < 0 else w + HouseData.PARTY_T
		var x1 := x0 + 5.2
		var h := house.eaves_y() + (0.8 if side < 0 else -0.6)
		_box(Vector3(x0, -0.4, -HouseData.FRONT_T + 0.02), Vector3(x1, h, house.depth + HouseData.BACK_T), "brick_buff", cl, "brick_buff")


# ---------------------------------------------------------------------------
# Floors, beams, partitions


## Greedy rectangles over the cells of a storey with the same key; cells
## whose key is null are left out.
func _rects(keyfn: Callable) -> Array:
	var used := {}
	var out := []
	for j in house.nz():
		for i in house.nx():
			var c := Vector2i(i, j)
			if used.has(c):
				continue
			var k = keyfn.call(c)
			if k == null:
				continue
			var w := 1
			while i + w < house.nx() and not used.has(Vector2i(i + w, j)) and keyfn.call(Vector2i(i + w, j)) == k:
				w += 1
			var h := 1
			var grow := true
			while grow and j + h < house.nz():
				for ii in range(i, i + w):
					var cc := Vector2i(ii, j + h)
					if used.has(cc) or keyfn.call(cc) != k:
						grow = false
						break
				if grow:
					h += 1
			for jj in range(j, j + h):
				for ii in range(i, i + w):
					used[Vector2i(ii, jj)] = true
			out.append([Rect2i(i, j, w, h), k])
	return out


func _floor(s: int) -> void:
	var base := house.base_y(s)
	var holes := house.floor_holes(s)
	var cell := HouseData.CELL
	var finishes: Dictionary = house.kit.get("finishes", {}).get("floor", {})
	var fn := func(c: Vector2i):
		if holes.has(c):
			return null
		var f: String = house.cell_info(s, c).get("floor", "grenen")
		return finishes.get(f, {}).get("mat", "planks")
	for r in _rects(fn):
		var rc: Rect2i = r[0]
		var a := Vector3(rc.position.x * cell, base - 0.02, rc.position.y * cell)
		var b := Vector3(rc.end.x * cell, base, rc.end.y * cell)
		_box(a, b, r[1])
		if s > 0:
			_box(Vector3(a.x, base - HouseData.FLOOR_T, a.z), Vector3(b.x, base - 0.02, b.z), "planks")


## Beams under floor s, spanning between the party walls, broken where a
## stair comes up through the floor.
func _beams(s: int) -> void:
	var y1 := house.base_y(s) - HouseData.FLOOR_T
	var y0 := y1 - 0.2
	var holes := house.floor_holes(s)
	var z := BEAM_EVERY * 0.5
	while z < house.depth - 0.1:
		var j := floori(z / HouseData.CELL)
		var x0 := 0.0
		for i in house.nx() + 1:
			var blocked := i == house.nx() or holes.has(Vector2i(i, j))
			if blocked:
				var x1 := i * HouseData.CELL
				if x1 - x0 > 0.2:
					_box(Vector3(x0, y0, z - 0.09), Vector3(x1, y1, z + 0.09), "oak", _clip(s - 1))
				x0 = (i + 1) * HouseData.CELL
		z += BEAM_EVERY


func _partitions(s: int) -> void:
	var base := house.base_y(s)
	var top := base + house.height_of(s) - (HouseData.FLOOR_T if s < house.attic() else 0.0)
	if s == house.attic():
		top = base + HouseData.GABLE_BAND + 0.2
	for w in house.walls_on(s):
		var axis := HouseData.wall_axis(w)
		var t: float = HouseData.WALL_T.get(w["kind"], 0.1)
		var a: Vector2 = HouseData.pt(w["a"])
		var b: Vector2 = HouseData.pt(w["b"])
		var line := a.y if axis == "x" else a.x
		var a0 := a.x if axis == "x" else a.y
		var a1 := b.x if axis == "x" else b.y
		var holes := _holes(s, axis, line, "p")
		_run(axis, a0, a1, line - t * 0.5, line + t * 0.5, base, top, holes, "plaster", _clip(s))


# ---------------------------------------------------------------------------
# Openings (box stand-ins until the Blender pieces)


func _opening(o: Dictionary) -> void:
	var s := int(o["s"])
	var t := house.opening_type(o)
	var base := house.base_y(s)
	var r := house.opening_range(o)
	var sp := house.opening_span(o)
	var y0 := base + sp.x
	var y1 := base + sp.y
	var line := float(o["line"])
	var axis: String = o["axis"]
	var wt := house.wall_thickness(o)
	# Across-wall extent of the wall: outer walls lie outside the house box.
	var c0 := line - wt * 0.5
	var c1 := line + wt * 0.5
	if o["wall"] == "front":
		c0 = -HouseData.FRONT_T
		c1 = 0.0
	elif o["wall"] == "back":
		c0 = house.depth
		c1 = house.depth + HouseData.BACK_T
	var clip := _clip(s, o["wall"] if o["wall"] != "p" else "")
	var kind: String = t.get("kind", "window")
	var fw := 0.07
	var frame := "oak"
	# Frame in the middle of the wall's thickness (outer: towards the outside).
	var f0 := c0 + 0.04 if o["wall"] in ["front", "back"] else c0
	var f1 := f0 + 0.1 if o["wall"] in ["front", "back"] else c1
	if o["wall"] == "back":
		f1 = c1 - 0.04
		f0 = f1 - 0.1
	var bx := func(a0: float, a1: float, ya: float, yb: float, b0: float, b1: float, m: String) -> void:
		if axis == "x":
			_box(Vector3(a0, ya, b0), Vector3(a1, yb, b1), m, clip)
		else:
			_box(Vector3(b0, ya, a0), Vector3(b1, yb, a1), m, clip)
	if o["type"] == "doorgang":
		return
	if not shell and o["type"] in DOOR_MODELS and o["wall"] in ["front", "back"] and props.has(o["type"]) and clip > y1 + 0.4:
		var size: Vector2 = DOOR_MODELS[o["type"]]
		var dn := props.instance(o["type"])
		dn.scale = Vector3((r.y - r.x) / size.x, (y1 - y0) / size.y, 1.0)
		var back: bool = o["wall"] == "back"
		# Hung on the jamb on the viewer's left, so it can swing in.
		var hinge := Node3D.new()
		hinge.name = "Door_%s_%d" % [o["wall"], doors.size()]
		hinge.position = Vector3(r.y if back else r.x, y0, c1 if back else c0)
		hinge.rotation.y = PI if back else 0.0
		add_child(hinge)
		dn.position = Vector3((r.y - r.x) * 0.5, 0.0, 0.0)
		hinge.add_child(dn)
		doors.append({"hinge": hinge, "wall": o["wall"], "s": s, "range": r, "y": Vector2(y0, y1)})
		return
	# Jambs and head.
	bx.call(r.x, r.x + fw, y0, y1, f0, f1, frame)
	bx.call(r.y - fw, r.y, y0, y1, f0, f1, frame)
	bx.call(r.x, r.y, y1 - fw, y1, f0, f1, frame)
	if kind == "window":
		bx.call(r.x - 0.03, r.y + 0.03, y0 - 0.06, y0, c0 - 0.03 if o["wall"] == "front" else c0, c1 + 0.03 if o["wall"] == "back" else c1, "stone")
		bx.call(r.x, r.y, y0, y0 + fw, f0, f1, frame)
		var mid := (r.x + r.y) * 0.5
		var transom := y0 + (y1 - y0) * 0.58
		if o["type"] == "hijsdeur":
			# Two boarded leaves.
			bx.call(r.x + fw, r.y - fw, y0 + fw, y1 - fw, f0 + 0.03, f0 + 0.07, "green_paint")
			bx.call(mid - 0.015, mid + 0.015, y0 + fw, y1 - fw, f0 + 0.02, f0 + 0.08, frame)
			return
		if o["type"] != "schuifraam":
			bx.call(mid - 0.04, mid + 0.04, y0, y1, f0, f1, frame)
		bx.call(r.x, r.y, transom - 0.04, transom + 0.04, f0, f1, frame)
		var gz := (f0 + f1) * 0.5
		var lights := [[r.x + fw, mid - 0.04, transom + 0.04, y1 - fw], [mid + 0.04, r.y - fw, transom + 0.04, y1 - fw],
			[r.x + fw, mid - 0.04, y0 + fw, transom - 0.04], [mid + 0.04, r.y - fw, y0 + fw, transom - 0.04]]
		if o["type"] == "schuifraam":
			lights = [[r.x + fw, r.y - fw, transom + 0.04, y1 - fw], [r.x + fw, r.y - fw, y0 + fw, transom - 0.04]]
		for i in lights.size():
			var l: Array = lights[i]
			var lower := float(l[3]) <= transom
			if o["type"] == "kruisvenster_lood" and lower:
				# Shutters on the lower lights.
				bx.call(l[0], l[1], l[2], l[3], gz - 0.02, gz + 0.02, "green_paint")
			else:
				_pane(axis, l[0], l[1], l[2], l[3], gz, o["type"] == "kruisvenster_lood", clip)
	else:
		# Doors: inside doors stand open against the wall, outer doors shut.
		var leaf_w := r.y - r.x - 2 * fw
		var top_leaf := y1 - fw
		if t.get("outer_only", false):
			if t.get("height", 2.1) > 2.6:
				top_leaf = y0 + 2.2
				bx.call(r.x, r.y, top_leaf, top_leaf + fw, f0, f1, frame)
				_pane(axis, r.x + fw, r.y - fw, top_leaf + fw, y1 - fw, (f0 + f1) * 0.5, false, clip)
			bx.call(r.x + fw, r.y - fw, y0, top_leaf, f0 + 0.02, f0 + 0.07, "green_paint" if o["type"] == "voordeur_klassiek" else "oak")
			if o["type"] == "voordeur_klassiek":
				# Pilasters and an entablature round the door.
				bx.call(r.x - 0.2, r.x - 0.02, y0, y1 + 0.1, c0 - 0.06, c0, "stone")
				bx.call(r.y + 0.02, r.y + 0.2, y0, y1 + 0.1, c0 - 0.06, c0, "stone")
				bx.call(r.x - 0.26, r.y + 0.26, y1 + 0.1, y1 + 0.32, c0 - 0.1, c0, "stone")
		else:
			# Open leaf, at right angles to the wall on the +side.
			var hinge := r.x + fw
			var leaf_c := c1
			if axis == "x":
				_box(Vector3(hinge, y0, leaf_c), Vector3(hinge + 0.04, top_leaf, leaf_c + leaf_w), "oak", clip)
			else:
				_box(Vector3(leaf_c, y0, hinge), Vector3(leaf_c + leaf_w, top_leaf, hinge + 0.04), "oak", clip)


func _pane(axis: String, a0: float, a1: float, ya: float, yb: float, c: float, leaded: bool, clip: float) -> void:
	if ya >= clip:
		return
	yb = minf(yb, clip)
	var mat := mats.shell_glass(leaded) if shell else (mats.leaded(3, 4, false) if leaded else mats.glass())
	var pos := Vector3((a0 + a1) * 0.5, (ya + yb) * 0.5, c) if axis == "x" else Vector3(c, (ya + yb) * 0.5, (a0 + a1) * 0.5)
	var rot := Vector3.ZERO if axis == "x" else Vector3(0, PI * 0.5, 0)
	if shell:
		# Two triangles facing out of the front (-z), and the same facing in.
		var hx := (a1 - a0) * 0.5
		var hy := (yb - ya) * 0.5
		var v := PackedVector3Array([Vector3(-hx, -hy, 0), Vector3(hx, -hy, 0), Vector3(hx, hy, 0), Vector3(-hx, -hy, 0), Vector3(hx, hy, 0), Vector3(-hx, hy, 0)])
		var nn := PackedVector3Array()
		var uv := PackedVector2Array()
		for p in v:
			nn.append(Vector3(0, 0, 1))
			uv.append(Vector2(p.x / (2.0 * hx) + 0.5, 0.5 - p.y / (2.0 * hy)))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TEX_UV] = uv
		_bake_arrays(arr, Transform3D(Basis.from_euler(rot), pos), mat)
		return
	var q := QuadMesh.new()
	q.size = Vector2(a1 - a0, yb - ya)
	_node(q, pos, mat, rot)


# ---------------------------------------------------------------------------
# Fixtures (box stand-ins)


## Map a point in a fixture's own frame (u along its back wall, v out from
## the wall, y up) to house space.
func fixture_point(f: Dictionary, u: float, y: float, v: float) -> Vector3:
	var r := house.fixture_rect(f)
	var x0 := r.position.x * HouseData.CELL
	var z0 := r.position.y * HouseData.CELL
	var x1 := r.end.x * HouseData.CELL
	var z1 := r.end.y * HouseData.CELL
	var base := house.base_y(int(f["s"]))
	match int(f.get("rot", 0)) % 4:
		1: return Vector3(x1 - v, base + y, z0 + u)
		2: return Vector3(x1 - u, base + y, z1 - v)
		3: return Vector3(x0 + v, base + y, z1 - u)
	return Vector3(x0 + u, base + y, z0 + v)


func _fbox(f: Dictionary, u0: float, v0: float, y0: float, u1: float, v1: float, y1: float, mat: String) -> void:
	_box(fixture_point(f, u0, y0, v0), fixture_point(f, u1, y1, v1), mat, _clip(int(f["s"])), mat)


func _fixture(f: Dictionary) -> void:
	var t := house.fixture_type(f)
	var sz: Array = t.get("cells", [4, 4])
	var w := float(sz[0]) * HouseData.CELL
	var d := float(sz[1]) * HouseData.CELL
	var s := int(f["s"])
	var h := house.height_of(s) - HouseData.FLOOR_T
	if MODELS.has(f["type"]) and props.has(f["type"]):
		_fixture_model(f, w, d, h)
		return
	match f["type"]:
		"schouw_kap":
			_fbox(f, 0.0, 0.0, 0.0, w, d, 0.06, "stone")
			_fbox(f, 0.35, 0.0, 0.06, w - 0.35, 0.05, 1.6, "fireback")
			for u in [0.15, w - 0.35]:
				_fbox(f, u, d - 0.35, 0.06, u + 0.2, d - 0.15, 1.75, "stone")
			_fbox(f, 0.0, 0.0, 1.75, w, d - 0.1, 1.95, "oak")
			_fbox(f, 0.15, 0.0, 1.95, w - 0.15, d * 0.55, h, "plaster")
		"schoorsteen_klassiek":
			_fbox(f, 0.0, 0.0, 0.0, w, d, 0.05, "marble")
			_fbox(f, 0.4, 0.0, 0.05, w - 0.4, 0.05, 1.3, "fireback")
			for u in [0.2, w - 0.42]:
				_fbox(f, u, d - 0.3, 0.05, u + 0.22, d - 0.1, 1.35, "marble")
			_fbox(f, 0.1, 0.0, 1.35, w - 0.1, d - 0.05, 1.6, "oak")
			_fbox(f, 0.3, 0.0, 1.6, w - 0.3, 0.35, h, "oak")
			_fbox(f, 0.55, 0.35, 1.9, w - 0.55, 0.37, h - 0.4, "canvas")
		"keukenschouw":
			_fbox(f, 0.0, 0.0, 0.0, w, d, 0.25, "firebrick")
			_fbox(f, 0.0, 0.0, 0.25, w, 0.04, 1.5, "delft")
			_fbox(f, 0.0, 0.0, 1.7, w, d, 1.9, "oak")
			_fbox(f, 0.2, 0.0, 1.9, w - 0.2, d * 0.6, h, "plaster")
		"bedstede":
			_fbox(f, 0.0, 0.0, 0.0, w, d, h, "oak")
			_fbox(f, 0.25, d, 0.55, w - 0.25, d + 0.01, 1.9, "serge_green")
		"steektrap":
			# A steep straight stair: treads between two stringers, a rail on the open side.
			var rise := house.height_of(s)
			var n := 14
			var run := d - 0.25
			var clip := _clip(s)
			for k in n:
				var y := rise * float(k + 1) / n
				var v0 := run * float(k) / n
				_fbox(f, 0.06, v0, y - 0.04, w - 0.06, v0 + 0.28, y, "oak")
			for u in [0.0, w - 0.06]:
				_slant(f, u, u + 0.06, 0.0, 0.0, run + 0.25, rise, 0.22, "oak", clip)
			_slant(f, w - 0.05, w - 0.01, 0.0, 0.9, run + 0.1, rise + 0.9, 0.05, "oak", clip)
			for k in range(0, n, 3):
				var vv := run * float(k) / n + 0.14
				var yy := rise * float(k + 1) / n
				_fbox(f, w - 0.045, vv, yy, w - 0.015, vv + 0.03, yy + 0.88, "oak")
		"spiltrap":
			_spiral(f, w)
		_:
			_fbox(f, 0.0, 0.0, 0.0, w, d, 1.0, "oak")


## A fixture from its Blender model, and the breast above it to the ceiling.
func _fixture_model(f: Dictionary, w: float, d: float, h: float) -> void:
	var m: Dictionary = MODELS[f["type"]]
	var node := props.instance(f["type"])
	var top: float = m["top"]
	# A low storey squeezes the model rather than letting it through the ceiling.
	var sy := minf(1.0, h / top)
	node.scale = Vector3(1, sy, 1)
	node.position = fixture_point(f, w * 0.5, 0.0, d * 0.5)
	node.rotation.y = PI - float(int(f.get("rot", 0)) % 4) * PI * 0.5
	add_child(node)
	var a: Array = m["above"]
	if top * sy < h - 0.01:
		var inset: float = a[0]
		_fbox(f, inset, 0.0, top * sy, w - inset, minf(float(a[1]), d), h, a[2])


## A sloping member of a fixture (stringer, handrail): from (v0, y0) to
## (v1, y1) in the fixture's frame, across u0..u1, depth `thick` measured
## square to its slope. Cut short at the clip height.
func _slant(f: Dictionary, u0: float, u1: float, v0: float, y0: float, v1: float, y1: float, thick: float, mat: String, clip: float) -> void:
	var a := fixture_point(f, (u0 + u1) * 0.5, y0, v0)
	var b := fixture_point(f, (u0 + u1) * 0.5, y1, v1)
	if b.y > clip:
		if a.y >= clip:
			return
		b = a.lerp(b, (clip - a.y) / (b.y - a.y))
	var len := a.distance_to(b)
	var box := BoxMesh.new()
	box.size = Vector3(u1 - u0, thick, len)
	var m := MeshInstance3D.new()
	m.mesh = box
	m.material_override = mats.get_mat(mat)
	m.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT), (a + b) * 0.5)
	add_child(m)


func _spiral(f: Dictionary, w: float) -> void:
	var s := int(f["s"])
	var rise := house.height_of(s)
	var centre := fixture_point(f, w * 0.5, 0.0, w * 0.5)
	var clip := _clip(s)
	var n := 16
	_box(centre + Vector3(-0.07, 0, -0.07), centre + Vector3(0.07, rise, 0.07), "oak", clip)
	for k in n:
		var y := rise * float(k + 1) / n
		if y - 0.05 >= clip:
			break
		var a := TAU * 0.85 * float(k) / n
		var tread := BoxMesh.new()
		tread.size = Vector3(w * 0.48, 0.05, 0.3)
		var dir := Vector3(cos(a), 0, sin(a))
		_node(tread, centre + dir * w * 0.25 + Vector3(0, y - 0.025, 0), mats.get_mat("oak"), Vector3(0, -a, 0))


# ---------------------------------------------------------------------------
# Wall finishes


## Finish skins and skirtings on the room side of every wall, by room.
func _finishes(s: int) -> void:
	var base := house.base_y(s)
	var top := base + house.height_of(s) - (HouseData.FLOOR_T if s < house.attic() else 0.0)
	if s == house.attic():
		top = base + HouseData.GABLE_BAND
	var kinds: Dictionary = house.kit.get("finishes", {}).get("wall", {})
	var half := {}
	for w in house.walls_on(s):
		var t: float = HouseData.WALL_T.get(w["kind"], 0.1) * 0.5
		var a: Vector2i = w["a"]
		var b: Vector2i = w["b"]
		if HouseData.wall_axis(w) == "z":
			for j in range(a.y, b.y):
				half[Vector3i(a.x, j, 0)] = t
		else:
			for i in range(a.x, b.x):
				half[Vector3i(i, a.y, 1)] = t
	# Runs keyed by (axis, line index, side, finish) -> along indices.
	var runs := {}
	for c in house.cells[s]:
		var fin: String = house.cells[s][c].get("wall", "witkalk")
		var k: Dictionary = kinds.get(fin, {})
		if k.get("mat", "plaster") == "plaster" and not k.has("skirting"):
			continue
		var edges := [[Vector3i(c.x, c.y, 1), "x", c.y, 1, c.x], [Vector3i(c.x, c.y + 1, 1), "x", c.y + 1, -1, c.x],
			[Vector3i(c.x, c.y, 0), "z", c.x, 1, c.y], [Vector3i(c.x + 1, c.y, 0), "z", c.x + 1, -1, c.y]]
		for e in edges:
			var key3: Vector3i = e[0]
			var outer: bool = (e[1] == "x" and (e[2] == 0 or e[2] == house.nz())) or (e[1] == "z" and (e[2] == 0 or e[2] == house.nx()))
			if not outer and not half.has(key3):
				continue
			var rk := "%s|%d|%d|%s" % [e[1], e[2], e[3], fin]
			if not runs.has(rk):
				runs[rk] = []
			runs[rk].append(e[4])
	for rk in runs:
		var parts: PackedStringArray = String(rk).split("|")
		var axis := parts[0]
		var li := int(parts[1])
		var side := int(parts[2])
		var fin := parts[3]
		var k: Dictionary = kinds.get(fin, {})
		var idx: Array = runs[rk]
		idx.sort()
		var line := li * HouseData.CELL
		var outer := (axis == "x" and (li == 0 or li == house.nz())) or (axis == "z" and (li == 0 or li == house.nx()))
		var off := 0.0
		if not outer:
			var e0 := Vector3i(idx[0], li, 1) if axis == "x" else Vector3i(li, idx[0], 0)
			off = half.get(e0, 0.05)
		var face := line + side * off
		var c0 := face if side > 0 else face - SKIN
		var c1 := face + SKIN if side > 0 else face
		var wall_name := ""
		if outer:
			wall_name = ("front" if li == 0 else "back") if axis == "x" else ("left" if li == 0 else "right")
		var holes := _holes(s, axis, line)
		var clip := _clip(s, wall_name)
		var start := 0
		for i in range(1, idx.size() + 1):
			if i < idx.size() and int(idx[i]) == int(idx[i - 1]) + 1:
				continue
			var a0 := int(idx[start]) * HouseData.CELL
			var a1 := (int(idx[i - 1]) + 1) * HouseData.CELL
			var mat: String = k.get("mat", "plaster")
			var hi := top
			if fin == "lambrisering":
				hi = base + minf(1.6, top - base)
			if mat != "plaster":
				_run(axis, a0, a1, c0, c1, base, hi, holes, mat, clip)
			if k.has("skirting"):
				var s0 := c0 if side > 0 else c0 - 0.004
				var s1 := c1 + 0.004 if side > 0 else c1
				_run(axis, a0, a1, s0, s1, base, base + 0.26, holes, k["skirting"], clip)
			start = i
