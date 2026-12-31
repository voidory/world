class_name RegionProps
extends Node3D
## Puts the region's sites (RegionSites) and its trees into the world, at
## levels of detail by distance:
##
## - Every building, bridge and willow is drawn always, in 512 m blocks,
##   each kind out to its own distance (houses and farms 6 km, willows
##   2 km, bridges 2.5 km); mills, churches, gates and towers to the
##   horizon. Mill sails turn.
## - Lone trees (levee, old ridges, heath, villages, the south) are made
##   from the ground cover and drawn out to 2.5 km.
## - Woods: within the near cells, trees one by one; beyond, one canopy
##   mass per 32 m, hidden cell by cell as the trees come in.
## - Collision (walls, decks) only in the near cells round the player.

const CELL := 128.0
const BLOCK := 512.0
## Within this distance of a block, kit buildings are drawn; past it, their
## stand-ins.
const KIT_RANGE := 300.0
## The bridges' deck rises this much at mid-span (tools/region_kit/water.py).
const BRIDGE_HUMP := 1.4
## Trees are many: their kit models are drawn nearer, the stand-ins beyond.
## Kit models that keep their own shadows (see _kit_group).
const TREE_KITS := ["tree", "avenue_tree", "fruit_tree", "fir", "willow"]
const KIT_RANGE_OF := {"tree": 200.0, "fir": 200.0, "willow": 200.0}

## How far each kind is drawn (0: always).
const RANGE := {"willow": 1000.0, "tree": 2000.0, "lone_tree": 1500.0, "lone_fir": 1500.0,
	"house": 3500.0, "cottage": 3000.0, "bridge": 1200.0, "sluice": 1500.0,
	"garden_wall": 500.0, "quay_wall": 700.0, "fruit_tree": 600.0, "avenue_tree": 1000.0,
	"warehouse": 3500.0, "hofje": 2000.0, "palisade": 1000.0}
## A sluice's gates and drawbridge take this long to open or shut; its
## chamber's water rises or falls this fast (m/s).
const LOCK_TIME := 3.0
const LOCK_FILL := 0.25
## The drawbridge's angle when up, and its width (the road's).
const DECK_UP := deg_to_rad(78.0)
const DECK_W := 5.0
## Lone trees per 16 m cell of each cover, and the share that are firs.
const LONE := {
	RegionLayout.Cover.LEVEE: [0.22, 0.0], RegionLayout.Cover.GEEST: [0.14, 0.15],
	RegionLayout.Cover.DUNE_VALLEY: [0.12, 0.2], RegionLayout.Cover.HEATH: [0.025, 0.3],
	RegionLayout.Cover.VILLAGE: [0.3, 0.0], RegionLayout.Cover.BASIN: [0.07, 0.0],
	RegionLayout.Cover.FLOODPLAIN: [0.035, 0.0], RegionLayout.Cover.CLAY: [0.025, 0.0],
	RegionLayout.Cover.DUNE: [0.01, 0.5], RegionLayout.Cover.ES: [0.01, 0.0],
}
## Trees per 16 m cell of wood, near.
const WOOD_TREES := 2

@export var focus: Node3D
@export var near_radius := 480.0
@export var cells_per_frame := 2

var ground: RegionGround
var terrain: TerrainWorld
var _cells := {}  # Vector2i -> Array[int] (site indices with collision)
var _wood_cells := {}  # Vector2i -> true, cells with wood in them
## Wood masses, one multimesh per 512 m block (a draw each; per 128 m cell
## they were over a thousand draws from the town); a cell's masses are
## hidden by zeroing their transforms where its trees are loaded.
## Cell -> {"mm": MultiMesh, "idx": [instance], "xf": [Transform3D]}.
var _canopy := {}
var _canopy_hidden := {}  # Vector2i -> true
## Trees near: [the kit trees, their stand-in casting the shadow instead].
## Full shadows (the dappled shade under the leaves) on high quality; the
## stand-in's blob, at a thirtieth of the shadow triangles, below that.
var _tree_shadows: Array = []
var tree_shadows_full := true
var _loaded := {}  # Vector2i -> Node3D
var _sails: Array[Node3D] = []
var _gardens := {}  # site index -> the country house's garden
## Sluices: {pos, dir, rigid, sc, gate (the chamber's half length),
## levels [the -dir side's, the +dir side's], holds (they differ),
## now/want: {a, b (the gate pairs on the -dir and +dir sides, 0 shut to
## 1 open), deck (0 down, 1 up), level (the chamber's water)},
## parts: [4 leaves, deck], body, water (the chamber's, when it holds)}.
## The barges work them (RegionTravel).
var locks: Array[Dictionary] = []
var _landmarks: Node3D
var _check := 0.0
## Counts, for tests and the smoke run.
var counts := {}


func setup(p_ground: RegionGround, p_terrain: TerrainWorld) -> void:
	ground = p_ground
	terrain = p_terrain
	var list := ground.sites.list
	_landmarks = Node3D.new()
	_landmarks.name = "Landmarks"
	add_child(_landmarks)
	var body := StaticBody3D.new()
	_landmarks.add_child(body)
	var groups := {}  # [block, kind] -> transforms
	for i in list.size():
		var s: Dictionary = list[i]
		var kind: String = s["kind"]
		var tall: bool = kind in ["mill", "church", "tower", "gate", "townhall", "waag"]
		var xf := site_transform(s, tall or kind == "bridge" or kind == "sluice")
		# A house at an address is drawn from its data (RegionHouses); an old
		# core's canal house too, near (RegionStreet): only its far stand-in here.
		if s.get("quay", false) and not s.has("address"):
			_group(groups, s["pos"], _mesh_kind(s), "street_far", xf)
		elif not s.has("address"):
			_group(groups, s["pos"], _mesh_kind(s), kind, xf)
		counts[kind] = counts.get(kind, 0) + 1
		if tall:
			_add_collision(body, s, xf)
		elif not kind in ["willow", "tree", "fruit_tree", "avenue_tree", "quay_wall", "ship", "palisade"] and not s.has("address"):
			# (A house at an address has its own collision, rooms and all.)
			var c := cell_of(s["pos"])
			if not _cells.has(c) and not _wood_cells.has(c):
				_cells[c] = []
			_cells[c].append(i)
		if kind == "buitenplaats":
			var gd := MeshInstance3D.new()
			gd.name = "Garden%d" % i
			gd.mesh = RegionModels.mesh("buitenplaats_garden")
			gd.material_override = RegionModels.material()
			gd.transform = xf
			gd.visibility_range_end = 2500.0
			_landmarks.add_child(gd)
			_gardens[i] = gd
		if kind == "sluice":
			_add_lock(s, xf)
		if kind == "mill":
			var sails := MeshInstance3D.new()
			sails.mesh = RegionModels.mesh("sails")
			sails.material_override = RegionModels.material()
			sails.transform = xf * Transform3D(Basis.IDENTITY, RegionModels.sail_hub())
			sails.rotate_object_local(Vector3.BACK, randf() * TAU)
			_landmarks.add_child(sails)
			_sails.append(sails)
	_cover_trees(groups)
	for key: Array in groups:
		var kind: String = key[2]
		if kind == "street_far":
			var sf := _multimesh(key[1], groups[key], true)
			sf.visibility_range_begin = KIT_RANGE
			sf.visibility_range_end = RANGE.get("house", 0.0)
			_landmarks.add_child(sf)
			continue
		# A building from the Blender kit is drawn near; past KIT_RANGE its
		# simple stand-in takes over.
		if RegionModels.has_kit(key[1]):
			_kit_group(key, groups[key])
			continue
		var mmi := _multimesh(key[1], groups[key])
		mmi.visibility_range_end = RANGE.get(kind, 0.0)
		if kind == "canopy":
			mmi.name = "canopy_%d_%d" % [key[0].x, key[0].y]
			var xfs: Array = groups[key]
			for j in xfs.size():
				var c := cell_of(Vector2(xfs[j].origin.x, xfs[j].origin.z))
				if not _canopy.has(c):
					_canopy[c] = {"mm": mmi.multimesh, "idx": [], "xf": []}
				_canopy[c]["idx"].append(j)
				_canopy[c]["xf"].append(xfs[j])
		_landmarks.add_child(mmi)


## A block's kit models of one kind. The block's stand-ins are drawn past
## the kit range (from the block's middle, as one); nearer, they give way
## to the kit models in 128 m cells (HLOD through visibility_parent), so the
## view and each shadow cascade cull cell by cell instead of drawing the
## whole 512 m block. Buildings cast their shadows from the stand-in (about
## a twentieth of the triangles; the shapes match closely); trees keep
## their own, for the dappled shade.
func _kit_group(key: Array, xfs: Array) -> void:
	var kind: String = key[2]
	var b: Vector2i = key[0]
	var far := _multimesh(key[1], xfs, true)
	far.name = "%s_%s_far_%d_%d" % [key[1], kind, b.x, b.y]
	far.visibility_range_begin = KIT_RANGE_OF.get(key[1], KIT_RANGE)
	far.visibility_range_end = RANGE.get(kind, 0.0)
	_landmarks.add_child(far)
	var parent := NodePath("../" + far.name)
	var tree: bool = key[1] in TREE_KITS
	var cells := {}
	for xf: Transform3D in xfs:
		var c := cell_of(Vector2(xf.origin.x, xf.origin.z))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(xf)
	for c: Vector2i in cells:
		var near := _multimesh(key[1], cells[c])
		near.name = "%s_%s_%d_%d" % [key[1], kind, c.x, c.y]
		near.set_meta("kit", key[1])
		near.visibility_parent = parent
		_landmarks.add_child(near)
		if tree:
			_tree_proxy(near, cells[c], parent)
			continue
		near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var shade := _multimesh(key[1], cells[c], true)
		shade.name = near.name + "_shadow"
		shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		shade.visibility_parent = parent
		_landmarks.add_child(shade)
		near.set_meta("shadow", shade)


## The stand-in that casts a tree group's shadow on lower quality.
func _tree_proxy(near: MultiMeshInstance3D, xfs: Array, parent: NodePath, into: Node = null) -> void:
	var shade := _multimesh(near.get_meta("kit", "tree"), xfs, true)
	shade.name = near.name + "_shadow"
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	if not parent.is_empty():
		shade.visibility_parent = parent
	shade.visibility_range_end = near.visibility_range_end
	(into if into != null else _landmarks).add_child(shade)
	near.set_meta("shadow", shade)
	_tree_shadows.append([near, shade])
	_set_tree_shadow(near, shade)


func _set_tree_shadow(near: GeometryInstance3D, shade: GeometryInstance3D) -> void:
	near.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if tree_shadows_full else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shade.visible = not tree_shadows_full


## Trees cast their own shadows (true) or their stand-ins' (false).
func set_tree_shadows(full: bool) -> void:
	tree_shadows_full = full
	var keep := []
	for pr: Array in _tree_shadows:
		if is_instance_valid(pr[0]) and is_instance_valid(pr[1]):
			_set_tree_shadow(pr[0], pr[1])
			keep.append(pr)
	_tree_shadows = keep


## Adds a transform to its block's group.
func _group(groups: Dictionary, p: Vector2, mesh: String, kind: String, xf: Transform3D) -> void:
	var b := Vector2i(floori(p.x / BLOCK), floori(p.y / BLOCK))
	var key := [b, mesh, kind]
	if not groups.has(key):
		groups[key] = []
	groups[key].append(xf)


## One pass over the cover: lone trees by cover, and canopy over woods
## (a mass per 32 m block mostly wooded). Deterministic by cell.
func _cover_trees(groups: Dictionary) -> void:
	var L := ground.layout
	var wood := RegionLayout.Cover.WOOD
	var blocks := {}  # Vector2i (32 m) -> wood cells in it
	var lone := 0
	for cy in L.h:
		for cx in L.w:
			var cov: int = L.cover[L.idx(cx, cy)]
			if cov == wood:
				var bk := Vector2i(cx / 2, cy / 2)
				blocks[bk] = blocks.get(bk, 0) + 1
				_wood_cells[cell_of(L.centre_of(cx, cy))] = true
				continue
			if not LONE.has(cov):
				continue
			var spec: Array = LONE[cov]
			var hsh := _hash(cx, cy)
			if hsh >= float(spec[0]):
				continue
			var p := L.centre_of(cx, cy) + Vector2(_hash(cx + 7, cy) - 0.5, _hash(cx, cy + 7) - 0.5) * 12.0
			if not ground.clear_at(p.x, p.y, 1.5):
				continue
			var fir := _hash(cx + 3, cy + 5) < float(spec[1])
			_group(groups, p, "fir" if fir else "tree", "lone_fir" if fir else "lone_tree", _tree_xf(p, cx, cy))
			lone += 1
	var masses := 0
	for bk: Vector2i in blocks:
		if blocks[bk] < 3:
			continue
		var p2 := Vector2(bk) * 2.0 * L.cell + Vector2(L.cell, L.cell)
		var k := 0.85 + 0.3 * _hash(bk.x, bk.y + 11)
		var xf := Transform3D(Basis(Vector3.UP, _hash(bk.x + 2, bk.y) * TAU).scaled(Vector3(k, 0.8 + 0.4 * _hash(bk.x, bk.y + 3), k)),
			Vector3(p2.x, ground.land_at(p2.x, p2.y), p2.y))
		_group(groups, p2, "canopy", "canopy", xf)
		masses += 1
	counts["lone_tree"] = lone
	counts["canopy"] = masses


func _tree_xf(p: Vector2, cx: int, cy: int) -> Transform3D:
	var k := 0.75 + 0.5 * _hash(cx + 13, cy + 1)
	return Transform3D(Basis(Vector3.UP, _hash(cx, cy + 19) * TAU).scaled(Vector3(k, k * (0.9 + 0.25 * _hash(cx + 5, cy)), k)),
		Vector3(p.x, ground.land_at(p.x, p.y) - 0.1, p.y))


## A fixed pseudo-random number in [0, 1) for a cell.
static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 100003) / 100003.0


func _multimesh(kind: String, xfs: Array, stand_in := false) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = RegionModels.stand_in(kind) if stand_in else RegionModels.mesh(kind)
	mm.instance_count = xfs.size()
	for j in xfs.size():
		mm.set_instance_transform(j, xfs[j])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = kind
	mmi.multimesh = mm
	mmi.material_override = RegionModels.material()
	return mmi


static func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))


func _mesh_kind(s: Dictionary) -> String:
	if s["kind"] == "house":
		# Three fronts: stepped and neck gables in town, a wooden house too
		# in the villages. Picked by place, so always the same.
		var p: Vector2 = s["pos"]
		var hh := _hash(int(p.x), int(p.y))
		if s.has("town"):
			return "house_a" if hh < 0.55 else "house_b"
		return "house_a" if hh < 0.4 else ("house_b" if hh < 0.65 else "house_c")
	if s["kind"] == "gate":
		return "town_gate"
	if s["kind"] == "warehouse":
		return "pakhuis"
	if s["kind"] == "ship":
		return "fluit"
	if s["kind"] == "bridge":
		# Arches of some 10 m: three, five or nine across the span.
		var span: float = (s["scale"] as Vector3).z
		return "bridge_3" if span < 45.0 else ("bridge_5" if span < 70.0 else "bridge_9")
	return "mill_body" if s["kind"] == "mill" else String(s["kind"])


## Where a site's model goes: on its pad (the pad's top, worked out the
## way RegionGround raises it), front turned to face dir.
func site_transform(s: Dictionary, sample := false) -> Transform3D:
	var p: Vector2 = s["pos"]
	var pad: Vector3 = s["pad"]
	var y: float = s["y"] if s.has("y") else ground.land_at(p.x, p.y) + pad.z
	if sample and terrain != null:
		# Landmarks may stand on dikes or quays: take the ground as built.
		y = maxf(y, terrain.get_height(p.x, p.y))
	var d: Vector2 = s["dir"]
	var bas := Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP).scaled_local(s["scale"])
	return Transform3D(bas, Vector3(p.x, y - 0.05, p.y))


func _add_collision(body: StaticBody3D, s: Dictionary, xf: Transform3D) -> void:
	var size: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3.ZERO)
	if s["kind"] == "mill":
		size = Vector3(8.0, 14.0, 8.0)
	if s["kind"] == "gate":
		# The two halves either side of the passage.
		for x: float in [-4.0, 4.0]:
			_box(body, Vector3(4.0, 10.0, 8.0), Transform3D(xf.basis.orthonormalized(), xf.origin) * Transform3D(Basis.IDENTITY, Vector3(x, 5.0, 0)))
		return
	var sc: Vector3 = s["scale"]
	var rigid := Transform3D(xf.basis.orthonormalized(), xf.origin)
	if s["kind"] == "hofje":
		# Its four ranges round the open court (tools/region_kit/harbour.py),
		# the gate passage open (the front to -Z).
		for bx: Array in [[Vector3(-6.8, 3.5, -10.25), Vector3(10.4, 7.0, 7.5)], [Vector3(6.8, 3.5, -10.25), Vector3(10.4, 7.0, 7.5)],
				[Vector3(-9.25, 2.5, 3.75), Vector3(5.5, 5.0, 20.5)], [Vector3(9.25, 2.5, 3.75), Vector3(5.5, 5.0, 20.5)],
				[Vector3(0, 2.5, 11.25), Vector3(13.0, 5.0, 5.5)]]:
			_box(body, bx[1], rigid * Transform3D(Basis.IDENTITY, bx[0]))
		return
	if s["kind"] == "bridge":
		# The deck to walk on, humped as the model's (tools/region_kit/
		# water.py: HUMP * (1 - (2t)^2) along the unit span), in pieces.
		var n := 8
		for k in n:
			var t0 := -0.5 + float(k) / n
			var t1 := t0 + 1.0 / n
			var z0 := t0 * sc.z
			var z1 := t1 * sc.z
			var h0 := BRIDGE_HUMP * (1.0 - 4.0 * t0 * t0)
			var h1 := BRIDGE_HUMP * (1.0 - 4.0 * t1 * t1)
			var seg := Vector2(z1 - z0, h1 - h0)
			var bas := Basis(Vector3.RIGHT, -atan2(seg.y, seg.x))
			var mid := Vector3(0, (h0 + h1) * 0.5, (z0 + z1) * 0.5) - bas.y * 0.25
			_box(body, Vector3(5.0 * sc.x, 0.5, seg.length() + 0.1), rigid * Transform3D(bas, mid))
		return
	if s["kind"] == "sluice":
		return  # the drawbridge carries its own (_add_lock)
	if size == Vector3.ZERO:
		return
	_box(body, Vector3(size.x, size.y + 1.0, size.z) * sc, rigid * Transform3D(Basis.IDENTITY, Vector3(0, (size.y + 1.0) * sc.y * 0.5, 0)))


## A sluice's moving parts, in its frame (the rigid transform of its
## site; sc its scale: x the lock's width, z the model's 6.4 m along it):
## the four gate leaves (the pair on the -dir side, then the +dir side),
## mitred shut (0) or back against the walls (1), then the drawbridge
## deck, hinged on the -x wall, down (0) or up (1).
## (tools/region_kit/water.py: leaves hinged at x = +-0.5, y = +-2.6,
## meeting 0.12 upstream; the deck DECK_W wide.)
static func sluice_parts(sc: Vector3, a: float, b := -1.0, deck := -1.0) -> Array[Transform3D]:
	b = a if b < 0.0 else b
	deck = a if deck < 0.0 else deck
	var out: Array[Transform3D] = []
	var w := sc.x
	for gy: float in [-2.6, 2.6]:
		var point := 1.0 if gy > 0.0 else -1.0
		var open := a if gy < 0.0 else b
		for sd: float in [-1.0, 1.0]:
			# Blender (x, y, z) is Godot (x, z, -y).
			var hinge := Vector3(sd * 0.5 * w, 0.0, -gy * sc.z)
			var tip := Vector3(0.0, 0.0, -(gy + point * 0.12) * sc.z)
			var shut := tip - hinge
			var span := shut.length()
			var a0 := atan2(-shut.z, shut.x)
			var a1 := atan2(point, 0.0)  # along the wall, upstream: Godot -z * point
			var ang := lerp_angle(a0, a1, open)
			var x := Vector3(cos(ang), 0.0, -sin(ang))
			out.append(Transform3D(Basis(x * span, Vector3.UP, x.cross(Vector3.UP)), hinge))
	var up := DECK_UP * deck
	var dx := Vector3(cos(up), sin(up), 0.0)
	var dy := Vector3(-sin(up), cos(up), 0.0)
	out.append(Transform3D(Basis(dx * w, dy, Vector3(0, 0, DECK_W)), Vector3(-0.5 * w, 0.0, 0.0)))
	return out


func _add_lock(s: Dictionary, xf: Transform3D) -> void:
	var sc: Vector3 = s["scale"]
	var rigid := Transform3D(xf.basis.orthonormalized(), xf.origin)
	var levels: Array = s.get("levels", [0.0, 0.0])
	var state := {"a": 0.0, "b": 0.0, "deck": 0.0, "level": float(levels[1])}
	var lk := {"pos": s["pos"], "dir": s["dir"], "rigid": rigid, "sc": sc, "gate": 2.6 * sc.z,
		"levels": levels, "holds": levels[0] != levels[1], "now": state, "want": state.duplicate(), "parts": []}
	var xfs := sluice_parts(sc, 0.0)
	for i in xfs.size():
		var mi := MeshInstance3D.new()
		mi.mesh = RegionModels.mesh("sluice_deck" if i == 4 else "sluice_leaf")
		mi.material_override = RegionModels.material()
		mi.transform = rigid * xfs[i]
		mi.visibility_range_end = KIT_RANGE
		_landmarks.add_child(mi)
		lk["parts"].append(mi)
	# The portal over the deck's hinge, true to size.
	var portal := MeshInstance3D.new()
	portal.mesh = RegionModels.mesh("sluice_portal")
	portal.material_override = RegionModels.material()
	portal.transform = rigid * Transform3D(Basis.IDENTITY, Vector3(-0.5 * sc.x, 0.0, 0.0))
	portal.visibility_range_end = KIT_RANGE
	_landmarks.add_child(portal)
	# The deck to walk on, moving with it.
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	_box_shape(body, Vector3(sc.x, 0.5, DECK_W), Transform3D(Basis.IDENTITY, Vector3(0.5 * sc.x, -0.25, 0.0)))
	_landmarks.add_child(body)
	lk["body"] = body
	# A lock holding a difference of level: its chamber's own water.
	if lk["holds"]:
		var wm := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(sc.x - 0.15, 2.0 * float(lk["gate"]) + 0.3)
		wm.mesh = plane
		wm.material_override = RegionLook.water_material()
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_landmarks.add_child(wm)
		lk["water"] = wm
	locks.append(lk)
	_pose_lock(lk)


## The sluice nearest a point, within reach, or {}.
func lock_near(p: Vector2, reach := 12.0) -> Dictionary:
	for lk in locks:
		if (lk["pos"] as Vector2).distance_to(p) < reach:
			return lk
	return {}


## Sets what a sluice is to do: gate pairs a and b, the deck, the
## chamber's level; it moves there a little each frame.
func work_lock(lk: Dictionary, want: Dictionary) -> void:
	(lk["want"] as Dictionary).merge(want, true)


## Whether a sluice is where it was told to be.
func lock_done(lk: Dictionary) -> bool:
	var now: Dictionary = lk["now"]
	var want: Dictionary = lk["want"]
	for k in now:
		if absf(float(now[k]) - float(want[k])) > 0.001:
			return false
	return true


func _work_locks(dt: float) -> void:
	for lk: Dictionary in locks:
		if lock_done(lk):
			continue
		var now: Dictionary = lk["now"]
		var want: Dictionary = lk["want"]
		for k in ["a", "b", "deck"]:
			# The drawbridge doesn't lift with someone on it: it waits.
			if k == "deck" and float(now[k]) < 0.001 and float(want[k]) > 0.0 and on_deck(lk, focus):
				continue
			now[k] = move_toward(now[k], want[k], dt / LOCK_TIME)
		now["level"] = move_toward(now["level"], want["level"], dt * LOCK_FILL)
		_pose_lock(lk)


## Whether a body stands on a sluice's drawbridge (down).
func on_deck(lk: Dictionary, who: Node3D) -> bool:
	if who == null or not who.is_inside_tree():
		return false
	var sc: Vector3 = lk["sc"]
	var q: Vector3 = (lk["rigid"] as Transform3D).affine_inverse() * who.global_position
	return absf(q.x) < 0.5 * sc.x + 0.5 and absf(q.z) < 0.5 * DECK_W + 0.3 and q.y > -0.5 and q.y < 2.5


## Sets a sluice at once (the lookdev, tests).
func set_lock(lk: Dictionary, state: Dictionary) -> void:
	(lk["now"] as Dictionary).merge(state, true)
	(lk["want"] as Dictionary).merge(state, true)
	_pose_lock(lk)


func _pose_lock(lk: Dictionary) -> void:
	var rigid: Transform3D = lk["rigid"]
	var sc: Vector3 = lk["sc"]
	var now: Dictionary = lk["now"]
	var xfs := sluice_parts(sc, smoothstep(0.0, 1.0, now["a"]), smoothstep(0.0, 1.0, now["b"]), smoothstep(0.0, 1.0, now["deck"]))
	for i in xfs.size():
		(lk["parts"][i] as Node3D).transform = rigid * xfs[i]
	var up := DECK_UP * smoothstep(0.0, 1.0, now["deck"])
	(lk["body"] as Node3D).transform = rigid * Transform3D(Basis(Vector3.BACK, up), Vector3(-0.5 * sc.x, 0.0, 0.0))
	if lk.has("water"):
		(lk["water"] as Node3D).global_transform = Transform3D(rigid.basis, Vector3(rigid.origin.x, float(now["level"]), rigid.origin.z))


func _box_shape(body: CollisionObject3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	body.add_child(cs)


func _box(body: StaticBody3D, size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.transform = xf
	body.add_child(cs)


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("props", t)


func _tick(dt: float) -> void:
	for s in _sails:
		s.rotate_object_local(Vector3.BACK, -dt * 0.9)
	_work_locks(dt)
	if focus == null or ground == null:
		return
	_check -= dt
	if _check > 0.0 and _pending.is_empty():
		return
	if _check <= 0.0:
		_check = 0.3
		_plan(focus.global_position)
	var n := 0
	while not _pending.is_empty() and n < cells_per_frame:
		_load_cell(_pending.pop_back())
		n += 1


var _pending: Array[Vector2i] = []


func _plan(p: Vector3) -> void:
	var at := Vector2(p.x, p.z)
	var r := int(ceil(near_radius / CELL))
	var c0 := cell_of(at)
	var want := {}
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dz)
			if not _cells.has(c) and not _wood_cells.has(c):
				continue
			var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CELL
			if mid.distance_to(at) < near_radius + CELL * 0.7:
				want[c] = mid.distance_squared_to(at)
	for c in _loaded.keys():
		var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CELL
		if mid.distance_to(at) > near_radius + CELL * 1.5:
			_loaded[c].queue_free()
			_loaded.erase(c)
			_show_canopy(c, true)
	_pending.clear()
	for c in want:
		if not _loaded.has(c):
			_pending.append(c)
	# Nearest last, so pop_back takes it first.
	_pending.sort_custom(func(a, b): return want[a] > want[b])


## Loads every cell within radius now (for the start and for tests).
func load_now(at: Vector3) -> void:
	_plan(at)
	while not _pending.is_empty():
		_load_cell(_pending.pop_back())


func _load_cell(c: Vector2i) -> void:
	if _loaded.has(c) or (not _cells.has(c) and not _wood_cells.has(c)):
		return
	var node := Node3D.new()
	node.name = "Cell_%d_%d" % [c.x, c.y]
	add_child(node)
	_loaded[c] = node
	var body := StaticBody3D.new()
	node.add_child(body)
	for i: int in _cells.get(c, []):
		var s: Dictionary = ground.sites.list[i]
		_add_collision(body, s, site_transform(s))
	if _wood_cells.has(c):
		_wood(node, c)


## The wood in a near cell, tree by tree, in place of its canopy.
func _wood(node: Node3D, c: Vector2i) -> void:
	var L := ground.layout
	var n := int(CELL / L.cell)
	var trees: Array = []
	var firs: Array = []
	for j in n:
		for i in n:
			var cx := c.x * n + i
			var cy := c.y * n + j
			if cx < 0 or cy < 0 or cx >= L.w or cy >= L.h or L.cover[L.idx(cx, cy)] != RegionLayout.Cover.WOOD:
				continue
			for k in WOOD_TREES:
				var p := L.centre_of(cx, cy) + Vector2(_hash(cx * 3 + k, cy) - 0.5, _hash(cx, cy * 3 + k) - 0.5) * L.cell
				if not ground.clear_at(p.x, p.y, 1.0):
					continue
				var xf := _tree_xf(p, cx * 3 + k, cy)
				xf.basis = xf.basis.scaled(Vector3(1.1, 1.15, 1.1))
				(firs if _hash(cx + k, cy + 29) < 0.12 else trees).append(xf)
	for pair: Array in [["tree", trees], ["fir", firs]]:
		if pair[1].is_empty():
			continue
		# The kit's trees near, the stand-ins further into the wood.
		var near := _multimesh(pair[0], pair[1])
		var kr: float = KIT_RANGE_OF[pair[0]]
		near.visibility_range_end = kr
		near.set_meta("kit", pair[0])
		node.add_child(near)
		_tree_proxy(near, pair[1], NodePath(), node)
		var far := _multimesh(pair[0], pair[1], true)
		far.visibility_range_begin = kr
		node.add_child(far)
	_show_canopy(c, false)


## Shows or hides a cell's wood masses (their trees stand there instead).
func _show_canopy(c: Vector2i, on: bool) -> void:
	if not _canopy.has(c) or _canopy_hidden.has(c) == not on:
		return
	var e: Dictionary = _canopy[c]
	var mm: MultiMesh = e["mm"]
	for k in e["idx"].size():
		var xf: Transform3D = e["xf"][k]
		mm.set_instance_transform(e["idx"][k], xf if on else Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
	if on:
		_canopy_hidden.erase(c)
	else:
		_canopy_hidden[c] = true


## Takes the country house's own garden away from a site, where the player
## is to lay one out.
func clear_garden(site: int) -> void:
	if _gardens.has(site):
		_gardens[site].queue_free()
		_gardens.erase(site)


## Far wood masses still shown within r of p (none should be, once the
## cells there are loaded: their trees stand in their place).
func canopy_shown_near(p: Vector3, r: float) -> int:
	var n := 0
	for c: Vector2i in _canopy:
		var mid := (Vector2(c) + Vector2(0.5, 0.5)) * CELL
		if not _canopy_hidden.has(c) and mid.distance_to(Vector2(p.x, p.z)) < r:
			n += 1
	return n


func has_garden(site: int) -> bool:
	return _gardens.has(site)


func loaded_cells() -> int:
	return _loaded.size()


func sail_count() -> int:
	return _sails.size()


## Takes out of view the trees within tree_r of p and the buildings within
## house_r (a house's neighbours), so build mode sees into the house; returns
## what to put back with show_again(). Works on the multimeshes' instances.
func hide_near(p: Vector3, tree_r: float, house_r: float) -> Array:
	var out := []
	var flat := Vector2(p.x, p.z)
	for n in find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var nm := String(mmi.name)
		var treeish := nm.contains("tree") or nm.contains("willow") or nm.contains("fir") or nm.contains("canopy")
		var r := tree_r if treeish else house_r
		if nm.contains("quay") or nm.contains("bridge") or nm.contains("wall"):
			r = 0.0  # the quay stays
		var mm := mmi.multimesh
		if mm == null:
			continue
		var g := mmi.global_transform
		for j in mm.instance_count:
			var xf := mm.get_instance_transform(j)
			var w := g * xf.origin
			if Vector2(w.x, w.z).distance_to(flat) < r:
				out.append([mmi, j, xf])
				mm.set_instance_transform(j, Transform3D(Basis().scaled(Vector3.ZERO), xf.origin))
	return out


func show_again(hidden: Array) -> void:
	for h: Array in hidden:
		var mmi: MultiMeshInstance3D = h[0]
		if is_instance_valid(mmi):
			mmi.multimesh.set_instance_transform(h[1], h[2])
