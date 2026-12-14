class_name RegionSites
extends RefCounted
## Where every building and planted thing in the region stands: the farms
## the layout placed, the mills, village houses and churches, and later the
## town's walls, gates and towers, bridges, sluices and willows. Built once
## from the layout, deterministic; RegionGround raises a yard pad under each
## site that wants one, and RegionProps puts the models on them.
##
## A site: {kind, pos: Vector2, dir: Vector2 (the way its front faces),
## pad: Vector3 (half length along dir, half width across, raise; zero for
## none), landmark: bool (seen from afar, always loaded), scale: Vector3}.

## How far a yard stands above the field round it: a low mound, as farms
## on the peat were set (a few decimetres to keep the floor dry).
const PAD_RAISE := 0.4
const YARD := 7.0  # yard margin round a building, each side

var layout: RegionLayout
var list: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _init(p_layout: RegionLayout) -> void:
	layout = p_layout
	_rng.seed = layout.seed_value + 4242
	_farms()
	_mills()
	_villages()
	_towns()
	_willows()


## Adds a site from outside (the ground adds its bridges and sluices).
func add(kind: String, pos: Vector2, dir: Vector2) -> Dictionary:
	return _site(kind, pos, dir)


func _site(kind: String, pos: Vector2, dir: Vector2, pad := Vector3.ZERO, landmark := false) -> Dictionary:
	var s := {"kind": kind, "pos": pos, "dir": dir.normalized(), "pad": pad, "landmark": landmark, "scale": Vector3.ONE}
	list.append(s)
	return s


func _pad_for(kind: String) -> Vector3:
	var s: Vector3 = RegionModels.SIZES.get(kind, Vector3(8, 3, 8))
	return Vector3(s.z * 0.5 + YARD, s.x * 0.5 + YARD, PAD_RAISE)


func _farms() -> void:
	for f: Dictionary in layout.farms:
		var kind: String = f["type"]
		var pad := _pad_for(kind)
		if kind == "buitenplaats":
			pad.x += 18.0  # the garden behind
		var s := _site(kind, f["pos"], f["dir"], pad)
		if kind == "buitenplaats":
			s["pad_shift"] = 18.0


func _mills() -> void:
	for m: Dictionary in layout.mills:
		# Sails to the west-south-west, into the prevailing wind.
		var s := _site("mill", m["pos"], Vector2(-1.0, 0.35), Vector3(7, 7, 0.6), true)
		s["mill"] = m["kind"]


## Village houses along the roads through each village, gable ends to the
## road, a church on the green or by the road; the brinks and fishing
## villages have their farms and cottages already, so just a church.
func _villages() -> void:
	for st: Dictionary in layout.settlements:
		var kind: String = st["kind"]
		if kind == "town":
			continue
		var poly: PackedVector2Array = st["poly"]
		var centre: Vector2 = st["pos"]
		var church := _clear_spot(centre, 40.0)
		_site("church", church, Vector2.LEFT, _pad_for("church"), true)
		if kind in ["brink", "fishing"]:
			continue
		var placed := 0
		for rd: Dictionary in layout.roads:
			var pts: PackedVector2Array = rd["points"]
			var edge := 13.0 if rd["kind"] != "dike" else 17.0
			for i in pts.size() - 1:
				var a := pts[i]
				var b := pts[i + 1]
				var len := a.distance_to(b)
				if len < 1.0:
					continue
				var t := (b - a) / len
				var d := 0.0
				while d < len:
					var p := a + t * d
					d += _rng.randf_range(13.0, 19.0)
					if not Geometry2D.is_point_in_polygon(p, poly):
						continue
					for side: float in [-1.0, 1.0]:
						var q := p + t.orthogonal() * side * edge
						if q.distance_to(church) < 26.0 or not _dry(q, 8.0) or _rng.randf() < 0.15:
							continue
						if _crowded(q, 11.0):
							continue
						_site("house", q, -t.orthogonal() * side, _pad_for("house") - Vector3(4, 4, 0))
						placed += 1
		if placed == 0:
			# No road through: a short street east-west through the middle.
			for k in range(-6, 7):
				for side: float in [-1.0, 1.0]:
					var q := centre + Vector2(k * 16.0, side * 12.0)
					if q.distance_to(church) > 26.0 and _dry(q, 8.0):
						_site("house", q, Vector2(0, -side), _pad_for("house") - Vector3(4, 4, 0))


## The walled towns: gatehouses where the roads come in through the walls,
## church towers to see them by from across the polders, and the houses
## along the town canals, gables to the water. Zijlmonde in full; Spaarnhem
## walled and towered; the southern city is only sketched.
func _towns() -> void:
	for st: Dictionary in layout.settlements:
		if st["kind"] != "town" or st.get("sketch", false):
			continue
		var poly: PackedVector2Array = st["poly"]
		var id: String = st["id"]
		# Gates: where a road crosses the town's outline, one per road end.
		for rd: Dictionary in layout.roads:
			if rd["kind"] == "ferry":
				continue
			var pts: PackedVector2Array = rd["points"]
			for i in pts.size() - 1:
				for k in poly.size():
					var hit: Variant = Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], poly[k], poly[(k + 1) % poly.size()])
					if hit == null:
						continue
					var q: Vector2 = hit
					if _near_kind(q, "gate", 40.0) or not _dry(q, 6.0):
						continue
					var g := _site("gate", q, (pts[i + 1] - pts[i]).normalized(), Vector3.ZERO, true)
					g["town"] = id
		# Towers: the great church by the old centre, a second further out.
		var c: Vector2 = st["pos"]
		var spots := [c + Vector2(-140, 40), c + Vector2(260, 260)] if id == "zijlmonde" else [c + Vector2(40, -30)]
		for sp: Vector2 in spots:
			var q2 := _clear_spot(sp, 30.0)
			_site("tower", q2, Vector2.LEFT, Vector3.ZERO, true)
			var ch := _site("church", q2 + Vector2(0, 0) + Vector2.RIGHT * 17.0, Vector2.LEFT, Vector3.ZERO, true)
			ch["scale"] = Vector3(1.6, 1.4, 1.5)
			ch["town"] = id
		# Zijlmonde's town hall on the Dam, facing the harbour: where the
		# town board is (commissions, houses for sale).
		if id == "zijlmonde":
			var dam0 := Vector2(c.x, layout.shore_y(c.x) + 60.0)
			var th := _site("townhall", _clear_spot(dam0 + Vector2(0, 70), 44.0), Vector2.UP, Vector3.ZERO, true)
			th["town"] = id
		var keep_clear: Array[Vector2] = []
		for st2 in list:
			if st2["kind"] == "tower" or st2["kind"] == "church" or st2["kind"] == "gate":
				keep_clear.append(st2["pos"])
			elif st2["kind"] == "townhall":
				# A square in front, the building's width either side.
				var tp: Vector2 = st2["pos"]
				for dx: float in [-18.0, 0.0, 18.0]:
					for dz: float in [-30.0, 0.0]:
						keep_clear.append(tp + Vector2(dx, dz))
		_town_blocks(id, poly, keep_clear)


## Where a canal's house fronts stand from its middle: 10 m of water, a
## quay of 5 m with its row of limes.
const CANAL_FRONT := 15.0
## A town street's half width, and its houses' fronts from its middle.
const STREET_FRONT := 4.5

## A town's blocks, from its plan: along each canal and ring street a
## terrace of narrow, deep houses shoulder to shoulder, gables to the
## street, each with its walled garden behind, out to the middle of the
## block where it meets the gardens of the next street's houses. The
## terraces break for the cross streets, and the canals have limes along
## their quays.
func _town_blocks(id: String, poly: PackedVector2Array, keep_clear: Array[Vector2]) -> void:
	var pl := layout.town_plan(id)
	if pl.is_empty():
		return
	var rings: Array = (pl["rings"] as Array).duplicate()
	rings.sort()
	var lines: Array = []  # [points, k, front, canal]
	for tc: Dictionary in layout.town_canals:
		if tc["town"] == id:
			lines.append([tc["points"], float(tc["k"]), CANAL_FRONT, true])
	var radials: Array = []
	for ts: Dictionary in layout.town_streets:
		if ts["town"] != id:
			continue
		if ts.has("ring"):
			lines.append([ts["points"], float(ts["ring"]), STREET_FRONT, false])
		else:
			radials.append(ts)
	var c: Vector2 = pl["c"]
	var taken := {}  # 8 m cell -> house centres, so terraces don't overlap
	for ln: Array in lines:
		var pts: PackedVector2Array = ln[0]
		var k: float = ln[1]
		var front: float = ln[2]
		var canal: bool = ln[3]
		var i := rings.find(k)
		for side: float in [-1.0, 1.0]:
			# The middle of the block on this side: halfway to the next ring.
			var kn: float = k + side * 1.0
			if side < 0.0 and i > 0:
				kn = rings[i - 1]
			elif side > 0.0 and i < rings.size() - 1:
				kn = rings[i + 1]
			var half := absf(kn - k) * 0.5
			var walk := 0.0
			for j in pts.size() - 1:
				var a2 := pts[j]
				var b2 := pts[j + 1]
				var span := a2.distance_to(b2)
				var t := (b2 - a2) / span
				var n := t.orthogonal()
				if n.dot(a2 - c) < 0.0:
					n = -n
				n *= side
				while walk < span:
					var w := _rng.randf_range(7.0, 9.5) if canal else _rng.randf_range(5.5, 8.0)
					var p := a2 + t * (walk + w * 0.5)
					var ang := _plan_angle(pl, p, k)
					var room := half * RegionLayout.plan_spacing(pl, ang) - front
					var depth := minf(_rng.randf_range(15.0, 21.0) if canal else _rng.randf_range(11.0, 16.0), room - 3.0)
					var f0 := p + n * front
					var q := f0 + n * depth * 0.5
					if depth < 8.0 or not _town_spot(f0, n, depth, w, poly, keep_clear, radials, taken):
						walk += 2.0
						continue
					walk += w
					var h := _site("house", q, -n, Vector3.ZERO, true)
					h["scale"] = Vector3(w / 6.0, _rng.randf_range(1.15, 1.6) if canal else _rng.randf_range(0.95, 1.35), depth / 9.0)
					h["town"] = id
					_take(taken, f0, n, depth)
					_garden(f0 + n * depth, n, t, w, room - depth)
				walk -= span
			if canal:
				_quay_trees(pts, front - 2.5, side, c, radials)
				_quay_walls(pts, side, c)


## A walled garden behind a house: its back wall, the wall down one side
## (the next garden's wall is the other), and often a fruit tree or two.
func _garden(back: Vector2, n: Vector2, t: Vector2, w: float, g: float) -> void:
	if g < 3.0:
		return
	var sw := _site("garden_wall", back + n * g * 0.5 + t * w * 0.5, n)
	sw["scale"] = Vector3(1.0, 1.0, g)
	var bw := _site("garden_wall", back + n * g, t)
	bw["scale"] = Vector3(1.0, 1.0, w)
	if g > 6.0 and _rng.randf() < 0.6:
		var tr := _site("fruit_tree", back + n * g * _rng.randf_range(0.45, 0.8) + t * _rng.randf_range(-0.2, 0.2) * w, Vector2.from_angle(_rng.randf() * TAU))
		var s := _rng.randf_range(0.8, 1.2)
		tr["scale"] = Vector3(s, s, s)


## Limes along a canal's quay, every 10 m, clear of the bridges.
func _quay_trees(pts: PackedVector2Array, off: float, side: float, c: Vector2, radials: Array) -> void:
	var walk := 5.0
	for j in pts.size() - 1:
		var a2 := pts[j]
		var b2 := pts[j + 1]
		var span := a2.distance_to(b2)
		var t := (b2 - a2) / span
		var n := t.orthogonal()
		if n.dot(a2 - c) < 0.0:
			n = -n
		while walk < span:
			var p := a2 + t * walk + n * side * off
			walk += 10.0
			if layout.is_water(p) or _near_street(p, radials, 6.0):
				continue
			var tr := _site("avenue_tree", p, Vector2.from_angle(_rng.randf() * TAU))
			var s := _rng.randf_range(0.85, 1.1)
			tr["scale"] = Vector3(s, s * _rng.randf_range(0.9, 1.1), s)
		walk -= span


## A town canal's brick quay walls, in lengths of about 6 m along its
## edge (its water 10 m from the middle; RegionGround cuts it sheer there,
## over a metre the wall covers).
func _quay_walls(pts: PackedVector2Array, side: float, c: Vector2) -> void:
	for j in pts.size() - 1:
		var a2 := pts[j]
		var b2 := pts[j + 1]
		var span := a2.distance_to(b2)
		var t := (b2 - a2) / span
		var n := t.orthogonal()
		if n.dot(a2 - c) < 0.0:
			n = -n
		var m := ceili(span / 6.0)
		for i in m:
			var p := a2 + t * span * (i + 0.5) / m + n * side * 10.75
			if layout.is_water(p):
				continue
			var qw := _site("quay_wall", p, t)
			qw["scale"] = Vector3(1.0, 1.0, span / m + 0.3)


## The plan angle of a point on (or by) ring k.
static func _plan_angle(pl: Dictionary, p: Vector2, k: float) -> float:
	var r: Vector2 = (pl["r0"] as Vector2) + (pl["step"] as Vector2) * k
	var d := p - (pl["c"] as Vector2)
	return atan2(d.y / r.y, -d.x / r.x)


## Whether a house may stand with its front at f0, n into the block: in
## the town, dry, off the squares, clear of the cross streets and of the
## houses already placed.
func _town_spot(f0: Vector2, n: Vector2, depth: float, w: float, poly: PackedVector2Array,
		keep_clear: Array[Vector2], radials: Array, taken: Dictionary) -> bool:
	var back := f0 + n * depth
	for p: Vector2 in [f0, back]:
		if not Geometry2D.is_point_in_polygon(p, poly) or not _dry(p, 4.0):
			return false
		if _near_street(p, radials, w * 0.5 + 0.3):
			return false
	if keep_clear.any(func(kc): return kc.distance_to(f0) < 30.0 or kc.distance_to(back) < 30.0):
		return false
	for u: float in [0.15, 0.5, 0.85]:
		var q := f0 + n * depth * u
		var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for o: Vector2 in taken.get(cell + Vector2i(dx, dy), []):
					if o.distance_to(q) < 4.5:
						return false
	return true


func _take(taken: Dictionary, f0: Vector2, n: Vector2, depth: float) -> void:
	for u: float in [0.15, 0.5, 0.85]:
		var q := f0 + n * depth * u
		var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not taken.has(cell):
			taken[cell] = []
		taken[cell].append(q)


## Whether p is within r of a street's edge (its middle within r + hw).
static func _near_street(p: Vector2, streets: Array, r: float) -> bool:
	for ts: Dictionary in streets:
		var pts: PackedVector2Array = ts["points"]
		var q := Geometry2D.get_closest_point_to_segment(p, pts[0], pts[pts.size() - 1])
		if q.distance_to(p) < r + float(ts["hw"]):
			return true
	return false


func _near_kind(p: Vector2, kind: String, r: float) -> bool:
	for st in list:
		if st["kind"] == kind and (st["pos"] as Vector2).distance_to(p) < r:
			return true
	return false


## Pollard willows: in rows beside the farmyards, down the ditches of a
## farm's own strip for the first stretch behind it, and along the roads
## near farms. Topped every few years for poles and wattle, so they stay
## short and round-headed.
func _willows() -> void:
	var near := {}  # 128 m cell -> farm positions
	var farms: Array[Dictionary] = []
	for st in list:
		if st["pad"].z > 0.0 and st["kind"] != "house" and st["kind"] != "church" and st["kind"] != "mill":
			farms.append(st)
	for f in farms:
		var c := Vector2i((f["pos"] as Vector2) / 128.0)
		if not near.has(c):
			near[c] = []
		near[c].append(f["pos"])
	var is_near := func(p: Vector2, r: float) -> bool:
		var c := Vector2i(p / 128.0)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for q: Vector2 in near.get(c + Vector2i(dx, dz), []):
					if q.distance_to(p) < r:
						return true
		return false
	# Beside the yards.
	for f in farms:
		var pad: Vector3 = f["pad"]
		var d: Vector2 = f["dir"]
		var side := d.orthogonal()
		var t := -pad.x
		while t <= pad.x:
			for sd: float in [-1.0, 1.0]:
				if _rng.randf() < 0.7:
					_willow(f["pos"] + d * t + side * sd * (pad.y + 2.0))
			t += _rng.randf_range(6.0, 9.0)
	# Down the ditches of the farm's own strip.
	for pc: Dictionary in layout.parcels:
		var poly: PackedVector2Array = pc["poly"]
		var front := (poly[0] + poly[1]) * 0.5
		if not is_near.call(front + (pc["dir"] as Vector2) * 30.0, 30.0):
			continue
		for e in [[poly[0], poly[3], poly[1]], [poly[1], poly[2], poly[0]]]:
			var a: Vector2 = e[0]
			var along: Vector2 = (e[1] - a).normalized()
			var inward: Vector2 = (e[2] - a).normalized()
			var t2 := 25.0
			while t2 < 110.0:
				if _rng.randf() < 0.8:
					_willow(a + along * t2 + inward * 3.2)
				t2 += _rng.randf_range(7.0, 10.0)
	# Along the roads and tracks near farms.
	for rd: Dictionary in layout.roads:
		var kind: String = rd["kind"]
		if not kind in ["road", "track", "grid"]:
			continue
		var edge := 6.0 if kind == "road" or kind == "grid" else 5.0
		var pts: PackedVector2Array = rd["points"]
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var len := a.distance_to(b)
			if len < 1.0:
				continue
			var t3 := (b - a) / len
			var d3 := _rng.randf_range(0.0, 8.0)
			while d3 < len:
				var p := a + t3 * d3
				d3 += _rng.randf_range(8.0, 11.0)
				if _rng.randf() < 0.65 and is_near.call(p, 160.0):
					var q := p + t3.orthogonal() * (edge if _rng.randf() < 0.5 else -edge)
					if _dry(q, 2.0):
						_willow(q)


func _willow(p: Vector2) -> void:
	if p.x < 0 or p.y < 0 or p.x >= layout.size.x or p.y >= layout.size.y or layout.is_water(p):
		return
	var s := _site("willow", p, Vector2.from_angle(_rng.randf() * TAU))
	var k := _rng.randf_range(0.8, 1.25)
	s["scale"] = Vector3(k, k * _rng.randf_range(0.9, 1.1), k)


## Trees round the farmyards (the elms and ash planted behind a farm for
## shelter and timber) and lines of trees along the roads off the peat.
## Called by the ground once its roads and ditches exist, to keep clear of
## them.
func add_trees(ground: RegionGround) -> void:
	var farms: Array[Dictionary] = []
	for st in list:
		if st["kind"] in ["langhuis", "riverfarm", "stolp", "geest_farm", "hallehuis", "buitenplaats"]:
			farms.append(st)
	for f in farms:
		var d: Vector2 = f["dir"]
		var pad: Vector3 = f["pad"]
		var n := _rng.randi_range(3, 6)
		for k in n:
			# Behind the house and to one side, out of the yard.
			var p: Vector2 = f["pos"] - d * (pad.x * _rng.randf_range(0.4, 1.1)) + d.orthogonal() * (pad.y + _rng.randf_range(3.0, 12.0)) * (1.0 if k % 2 == 0 else -1.0)
			if ground.clear_at(p.x, p.y, 2.0):
				_tree(p, "tree", 0.9, 1.25)
	var lined := [RegionLayout.Cover.GEEST, RegionLayout.Cover.LEVEE, RegionLayout.Cover.VILLAGE,
		RegionLayout.Cover.DUNE_VALLEY, RegionLayout.Cover.HEATH, RegionLayout.Cover.ES, RegionLayout.Cover.BASIN]
	for rd: Dictionary in layout.roads:
		if rd["kind"] != "road":
			continue
		var pts: PackedVector2Array = rd["points"]
		for i in pts.size() - 1:
			var a := pts[i]
			var b := pts[i + 1]
			var len := a.distance_to(b)
			if len < 1.0:
				continue
			var t := (b - a) / len
			var dd := 0.0
			while dd < len:
				var p := a + t * dd
				dd += 13.0
				if not layout.cover_at(p) in lined:
					continue
				for side: float in [-1.0, 1.0]:
					var q := p + t.orthogonal() * side * 7.5
					if ground.clear_at(q.x, q.y, 1.0):
						_tree(q, "tree", 0.85, 1.1)


func _tree(p: Vector2, kind: String, lo: float, hi: float) -> void:
	var s := _site(kind, p, Vector2.from_angle(_rng.randf() * TAU))
	var k := _rng.randf_range(lo, hi)
	s["scale"] = Vector3(k, k * _rng.randf_range(0.9, 1.15), k)


## Dry ground within r: not water, a channel, or a town.
func _dry(p: Vector2, r: float) -> bool:
	for o in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var q: Vector2 = p + o
		if q.x < 0 or q.y < 0 or q.x >= layout.size.x or q.y >= layout.size.y:
			return false
		if layout.is_water(q):
			return false
	return true


func _crowded(p: Vector2, r: float) -> bool:
	for i in range(list.size() - 1, maxi(list.size() - 40, -1), -1):
		if (list[i]["pos"] as Vector2).distance_to(p) < r:
			return true
	return false


## The nearest dry spot to p, searching outward.
func _clear_spot(p: Vector2, r: float) -> Vector2:
	if _dry(p, r * 0.5):
		return p
	for ring in range(1, 8):
		for k in 12:
			var q := p + Vector2.from_angle(TAU * k / 12.0) * ring * 25.0
			if _dry(q, r * 0.5):
				return q
	return p


## The yard pad as a segment along the site's axis: from a to b, half width hw.
static func pad_segment(s: Dictionary) -> Array:
	var pad: Vector3 = s["pad"]
	var dir: Vector2 = s["dir"]
	var c: Vector2 = s["pos"] + dir * -float(s.get("pad_shift", 0.0))
	var half := maxf(pad.x - pad.y, 0.0)
	return [c - dir * half, c + dir * half, pad.y]
