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
		# Houses along the town canals, gables to the water, and along the
		# streets between the rings: narrow, tall, close-packed.
		var lines: Array = []
		for tc: Dictionary in layout.town_canals:
			if tc["town"] == id:
				lines.append([tc["points"], 19.0])
		if id == "zijlmonde":
			var dam := Vector2(c.x, layout.shore_y(c.x) + 60.0)
			for k: float in [-0.6, 0.5, 1.5, 2.5, 3.2, 3.9, 4.6]:
				var rx := 330.0 + 190.0 * k
				var ry := 250.0 + 140.0 * k
				var arc := PackedVector2Array()
				for i in 41:
					var a := PI * i / 40.0
					arc.append(dam + Vector2(-cos(a) * rx, sin(a) * ry))
				lines.append([arc, 8.0])
		else:
			# Spaarnhem: a cross of streets on the river.
			for ax in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1).normalized(), Vector2(1, -1).normalized()]:
				lines.append([PackedVector2Array([c - ax * 520.0, c + ax * 520.0]), 8.0])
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
		for ln: Array in lines:
			var pts2: PackedVector2Array = ln[0]
			var off: float = ln[1]
			for i in pts2.size() - 1:
				var a2 := pts2[i]
				var b2 := pts2[i + 1]
				var len := a2.distance_to(b2)
				var t := (b2 - a2) / len
				var d := 4.0
				while d < len:
					var p := a2 + t * d
					d += _rng.randf_range(7.0, 9.5)
					for side: float in [-1.0, 1.0]:
						var q3 := p + t.orthogonal() * side * off
						if not Geometry2D.is_point_in_polygon(q3, poly) or not _dry(q3, 6.0) or _crowded(q3, 6.5) or keep_clear.any(func(k): return k.distance_to(q3) < 30.0):
							continue
						var h := _site("house", q3, -t.orthogonal() * side, Vector3.ZERO, true)
						h["scale"] = Vector3(_rng.randf_range(0.95, 1.3), _rng.randf_range(1.0, 1.6), 1.0)
						h["town"] = id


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
