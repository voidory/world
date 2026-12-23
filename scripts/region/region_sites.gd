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
	_addresses()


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
		# Zijlmonde: the old church in the old core, between its first street
		# and canal east of the river, its tower to the north; a second
		# church out on the merchants' canals; the new church by the Dam,
		# without a tower (as Amsterdam's Oude, Wester- and Nieuwe Kerk).
		var spots: Array = [[c + Vector2(40, -30), Vector2.LEFT, true]]
		if id == "zijlmonde":
			var pl0 := layout.town_plan(id)
			var dam: Vector2 = pl0["c"]
			var oy := dam.y + 250.0
			var ny := dam.y + 120.0
			spots = [[Vector2(_river_x(oy) + 76.0, oy), Vector2.UP, true],
				[RegionLayout.plan_point(pl0, 1.5, 0.55), Vector2.LEFT, true],
				[Vector2(_river_x(ny) - 76.0, ny), Vector2.UP, false]]
		elif id == "spaarnhem":
			# My own reading (unverified here, no source to hand): Haarlem's
			# Grote Markt and its Grote Kerk (St-Bavo) stood set back from
			# the river Spaarne, not on the quay. So Spaarnhem's great church
			# faces an open market square set off the Spaar. SETBACK is a
			# game value: 120 m from the river's middle, out past the core's
			# river-parallel canals (the outer lines reach ~200 m, but the
			# church then stands a block in from the water, not on the quay).
			var setback := 120.0
			var ax := _river_near(c)  # [point on the Spaar, its tangent]
			var rp: Vector2 = ax[0]
			var tg: Vector2 = ax[1]
			# Off the river on the side the town centre lies.
			var off := tg.orthogonal()
			if off.dot(c - rp) < 0.0:
				off = -off
			var market := rp + off * setback
			# The church fronts the square, its tower to the market side.
			spots = [[market, -off, true]]
		for sp: Array in spots:
			var q2: Vector2 = sp[0] if id == "zijlmonde" else _clear_spot(sp[0], 30.0)
			var cd: Vector2 = sp[1]
			if sp[2]:
				_site("tower", q2, cd, Vector3.ZERO, true)
			var ch := _site("church", q2 - cd * 17.0, cd, Vector3.ZERO, true)
			ch["scale"] = Vector3(1.6, 1.4, 1.5) if sp[2] else Vector3(1.5, 1.3, 1.3)
			ch["town"] = id
		# Zijlmonde's town hall on the Dam, facing the harbour: where the
		# town board is (commissions, houses for sale).
		if id == "zijlmonde":
			var dam0 := Vector2(c.x, layout.shore_y(c.x) + 60.0)
			var th := _site("townhall", _clear_spot(dam0 + Vector2(0, 70), 44.0), Vector2.UP, Vector3.ZERO, true)
			th["town"] = id
			# The weigh house standing free on the Dam across the river from
			# the town hall, its front to the water (as Amsterdam's Waag on
			# the Dam, pulled down in 1808).
			var wy := dam0.y + 25.0
			var amel_hw: float = RegionGround.CHANNELS["amel"][0]
			var wg := _site("waag", Vector2(_river_x(wy) + amel_hw + 6.0 + 7.0, wy), Vector2.LEFT, Vector3.ZERO, true)
			wg["town"] = id
			_harbour(id, poly)
		# Spaarnhem's town hall beside the market square, across it from the
		# great church, both off the Spaar (the Grote Markt pattern). No
		# weigh house here: a town hall and an open square is the lower-risk
		# choice and keeps Zijlmonde's single waag the only one.
		if id == "spaarnhem":
			var chs: Array = list.filter(func(x): return x.get("town", "") == id and x["kind"] == "church")
			if not chs.is_empty():
				var cpos: Vector2 = chs[0]["pos"]
				var cdir: Vector2 = chs[0]["dir"]
				# The square opens in front of the church (the way it faces);
				# the town hall stands across it. 44 m square is a game value.
				var th := _site("townhall", _clear_spot(cpos + cdir * 44.0, 44.0), -cdir, Vector3.ZERO, true)
				th["town"] = id
		var keep_clear: Array[Vector2] = []
		for st2 in list:
			if st2["kind"] == "tower" or st2["kind"] == "church" or st2["kind"] == "gate":
				keep_clear.append(st2["pos"])
			elif st2["kind"] == "waag":
				for dz: float in [-9.0, 0.0, 9.0]:
					keep_clear.append((st2["pos"] as Vector2) + Vector2(0, dz))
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

## A town's blocks, from its plan: along each canal, ring street and the
## river's quays a terrace of narrow, deep houses shoulder to shoulder,
## gables to the street, each with its walled garden behind, out to the
## middle of the block where it meets the gardens of the next street's
## houses. Along the cross streets, houses face them between the terraces'
## corners, and the gardens beside them stop short. The canals and the
## river have quay walls and limes.
func _town_blocks(id: String, poly: PackedVector2Array, keep_clear: Array[Vector2]) -> void:
	var pl := layout.town_plan(id)
	if pl.is_empty():
		return
	var rings: Array = (pl["rings"] as Array).duplicate()
	rings.sort()
	var c: Vector2 = pl["c"]
	# Lines with houses along them: {pts, k (ring; NAN for the river),
	# front (middle to house fronts), canal (quays and limes), water (half
	# width of the water)}.
	var lines: Array = []
	for wt: Dictionary in layout.waters:
		if not wt["id"] in ["amel", "spaar"]:
			continue
		var hw: float = RegionGround.CHANNELS[wt["id"]][0]
		var run := PackedVector2Array()
		for p: Vector2 in wt["points"]:
			if layout.quayed(p) and Geometry2D.is_point_in_polygon(p, poly) and p.distance_to(c) > 90.0:
				run.append(p)
			else:
				if run.size() > 1:
					lines.append({"pts": run, "k": NAN, "front": hw + 6.0, "canal": true, "water": hw})
				run = PackedVector2Array()
		if run.size() > 1:
			lines.append({"pts": run, "k": NAN, "front": hw + 6.0, "canal": true, "water": hw})
	# The old core's lines first (after the river): solid blocks, no gardens.
	var core: Array = []
	for tc: Dictionary in layout.town_canals:
		if tc["town"] == id and tc.has("core"):
			core.append({"pts": tc["points"], "k": NAN, "front": float(tc["hw"]) + 4.0, "canal": true, "water": float(tc["hw"]), "core": tc["core"], "out": tc["out"]})
	for ts: Dictionary in layout.town_streets:
		if ts["town"] == id and ts.has("core"):
			core.append({"pts": ts["points"], "k": NAN, "front": float(ts["hw"]) + 0.5, "canal": false, "water": 0.0, "core": ts["core"], "out": ts["out"]})
	lines.append_array(core)
	# The canal behind the waterfront (RegionLayout._town_front): a canal
	# closing the ring on the sea side, joining the ends of the ring canals.
	# My reading (my own knowledge, unverified, no source to hand):
	# Amsterdam's canals were closed off behind the waterfront where goods
	# came in by water, and that back row was lined mostly with warehouses
	# (pakhuizen). So this is a canal with quay walls and limes like the
	# ring canals, its frontage mostly warehouses, carrying its own inward
	# normal so one side faces the sea and one the town.
	# Order is load-bearing: these lines feed one shared RNG (_rng) in the
	# order they are appended, so this front-canal block sits ahead of the
	# harbour and ring-canal blocks below on purpose. Reordering it shifts
	# every downstream building's draws and footprints (HANDOFF: "changing
	# the layout ripples"), so do not move it casually.
	for tc: Dictionary in layout.town_canals:
		if tc["town"] == id and tc.get("front_canal", false):
			lines.append({"pts": tc["points"], "k": NAN, "front": float(tc["hw"]) + 5.0, "canal": true, "water": float(tc["hw"]), "front_canal": true, "out": tc["out"]})
	# The waterfront along the sea dike (as Amsterdam's Zeedijk and
	# Nieuwendijk): houses and warehouses facing the dike's street, those
	# on the sea side backing onto the harbour; not over the river's mouth.
	for rd: Dictionary in layout.roads:
		if rd.get("name", "") != "Binnenzee dike":
			continue
		var run := PackedVector2Array()
		for p: Vector2 in rd["points"]:
			if Geometry2D.is_point_in_polygon(p, poly) and absf(p.x - _river_x(p.y)) > 60.0 and RegionLayout._edge_dist(p, poly) > 8.0:
				run.append(p)
			else:
				if run.size() > 1:
					lines.append({"pts": run, "k": NAN, "front": 6.0, "canal": false, "water": 0.0, "harbour": true})
				run = PackedVector2Array()
		if run.size() > 1:
			lines.append({"pts": run, "k": NAN, "front": 6.0, "canal": false, "water": 0.0, "harbour": true})
	for tc: Dictionary in layout.town_canals:
		if tc["town"] == id and not tc.has("core") and not tc.get("front_canal", false):
			lines.append({"pts": tc["points"], "k": float(tc["k"]), "front": CANAL_FRONT, "canal": true, "water": 10.0})
	var radials: Array = []
	var across: Array = []
	for ts: Dictionary in layout.town_streets:
		if ts["town"] != id:
			continue
		if ts.has("ring"):
			lines.append({"pts": ts["points"], "k": float(ts["ring"]), "front": STREET_FRONT, "canal": false, "water": 0.0})
		elif ts.has("radial"):
			radials.append(ts)
		elif ts.has("cross"):
			across.append(ts)
	# The country roads that run into the town (to a gate, a stop) stay
	# clear of houses, as the cross streets do.
	var through: Array = []
	for rd: Dictionary in layout.roads:
		if rd["kind"] == "ferry":
			continue
		var rp: PackedVector2Array = rd["points"]
		for j in rp.size() - 1:
			if Geometry2D.is_point_in_polygon(rp[j], poly) or Geometry2D.is_point_in_polygon(rp[j + 1], poly):
				# A road along the river's quay is the quay street: the
				# river's houses face it.
				if _by_river((rp[j] + rp[j + 1]) * 0.5, 40.0):
					continue
				# In the old core its own streets and alleys are the way.
				if RegionLayout.plan_k(pl, (rp[j] + rp[j + 1]) * 0.5) < 0.0:
					continue
				through.append({"points": PackedVector2Array([rp[j], rp[j + 1]]), "hw": 3.0, "dike": rd.get("name", "") == "Binnenzee dike"})
	var clear: Array = radials + through + across
	# The waterfront's houses front the dike's own street.
	var clear_front: Array = clear.filter(func(o): return not o.get("dike", false))
	var hofjes: Array[Vector2] = []
	var taken := {}  # 8 m cell -> [point, house], so houses don't overlap
	var gardens: Array = []  # [back, n, t, w, g, house], laid out last
	var house := 0
	for ln: Dictionary in lines:
		var pts: PackedVector2Array = ln["pts"]
		var k: float = ln["k"]
		var harbour: bool = ln.get("harbour", false)
		var front_canal: bool = ln.get("front_canal", false)
		var river := is_nan(k) and not ln.has("core") and not harbour and not front_canal
		var in_core := ln.has("core")
		var front: float = ln["front"]
		var canal: bool = ln["canal"]
		var i := rings.find(k)
		for side: float in [-1.0, 1.0]:
			# The middle of the block on this side: halfway to the next ring.
			var kn: float = k + side * 1.0
			if not river and side < 0.0 and i > 0:
				kn = rings[i - 1]
			elif not river and side > 0.0 and i < rings.size() - 1:
				kn = rings[i + 1]
			var half := absf(kn - k) * 0.5
			# The back canal's block is not a ring: give each side a
			# fixed half-depth (a game value, ~30 m like the non-core else
			# branch) so houses and gardens run to the middle of the block.
			var front_room := 30.0
			var walk := 0.0
			for j in pts.size() - 1:
				var a2 := pts[j]
				var b2 := pts[j + 1]
				var span := a2.distance_to(b2)
				var t := (b2 - a2) / span
				var n := t.orthogonal()
				if front_canal:
					# Base normal inward (toward the town centre, the carried
					# 'out'); side -1 faces the sea, +1 faces the town.
					var inw: Vector2 = ln["out"]
					if n.dot(inw) < 0.0:
						n = -n
				elif not river and not in_core and n.dot(a2 - c) < 0.0:
					n = -n
				n *= side
				while walk < span:
					var p0 := a2 + t * walk
					# An almshouse court on the outer streets, now and then, apart.
					if not canal and not is_nan(k) and k >= (2.5 if id == "zijlmonde" else 1.0) and hofjes.size() < 5 \
							and hofjes.all(func(o): return o.distance_to(p0) > 300.0) and _rng.randf() < 0.03:
						var hp := p0 + t * 12.0
						var hroom := half * RegionLayout.plan_spacing(pl, _plan_angle(pl, hp, k)) - front
						var hf := hp + n * front
						if hroom > 29.0 and _town_spot(hf, n, 28.0, 24.0, poly, keep_clear, clear, taken, true):
							var hj := _site("hofje", hf + n * 14.0, -n, Vector3.ZERO, true)
							hj["town"] = id
							house += 1
							_take(taken, hf, n, 28.0, house, 24.0)
							hofjes.append(p0)
							walk += 24.0
							continue
					# Warehouses where goods came in by water: on the waterfront,
					# along the river by the Dam, in the old core and on the
					# outermost canal.
					var wh := 0.0
					if front_canal:
						# The back canal closing the ring on the sea side is
						# mostly warehouses (pakhuizen), where goods came in by
						# water. 0.7 is a game value, chosen openly above the
						# waterfront's 0.55 so the row is clearly warehouse-led;
						# no source fixes it. The minority keep gardens to the
						# middle of the block.
						wh = 0.7
					elif harbour:
						wh = 0.55
					elif river:
						wh = 0.45 if p0.distance_to(c) < 450.0 else 0.15
					elif in_core:
						wh = 0.2 if canal else 0.05
					elif canal:
						wh = 0.25 if k == (pl["canals"] as Array).max() else 0.05
					var store := _rng.randf() < wh
					var w := _rng.randf_range(6.5, 8.0) if store else (_rng.randf_range(7.0, 9.5) if canal and not in_core else _rng.randf_range(5.5, 8.5))
					var p := a2 + t * (walk + w * 0.5)
					var room := 0.0
					var depth := 0.0
					if harbour:
						# On the sea side as deep as the land goes; inland, a
						# house with its garden.
						room = (p.y + n.y * front - layout.shore_y(p.x) - 22.0) if n.y < 0.0 else 30.0
						depth = minf(_rng.randf_range(15.0, 21.0) if store else _rng.randf_range(11.0, 16.0), room - (0.0 if n.y < 0.0 else 3.0))
						# Back to the town's edge at most.
						while depth > 8.0 and not Geometry2D.is_point_in_polygon(p + n * (front + depth), poly):
							depth -= 1.0
					elif in_core or (river and RegionLayout.plan_k(pl, p) < 0.0):
						# Built solid: back to back with the next line's houses.
						room = _core_room(absf(float(ln.get("core", 0.0))), n.dot(ln.get("out", n)) > 0.0 if in_core else true)
						depth = room - 0.3
					elif front_canal:
						# A warehouse or a house with its garden to the middle
						# of the block (warehouses run deeper than houses).
						room = front_room
						depth = minf(_rng.randf_range(15.0, 21.0) if store else _rng.randf_range(11.0, 16.0), room - 3.0)
					else:
						room = 34.0 if river else half * RegionLayout.plan_spacing(pl, _plan_angle(pl, p, k)) - front
						depth = minf((_rng.randf_range(16.0, 22.0) if store else _rng.randf_range(15.0, 21.0)) if canal else _rng.randf_range(11.0, 16.0), room - 3.0)
					var f0 := p + n * front
					if depth < 6.0 or not _town_spot(f0, n, depth, w, poly, keep_clear, clear_front if harbour else clear, taken, not river and not harbour):
						walk += 2.0
						continue
					walk += w
					if store:
						var wa := _site("warehouse", f0 + n * depth * 0.5, -n, Vector3.ZERO, true)
						wa["scale"] = Vector3(w / 7.0, _rng.randf_range(0.8, 1.1), depth / 18.0)
						wa["town"] = id
					else:
						var h := _site("house", f0 + n * depth * 0.5, -n, Vector3.ZERO, true)
						h["scale"] = Vector3(w / 6.0, _rng.randf_range(1.15, 1.6) if canal else _rng.randf_range(0.95, 1.35), depth / 9.0)
						h["town"] = id
						if in_core and canal:
							h["quay"] = true  # on a canal of the old core: an address for a house job
					house += 1
					_take(taken, f0, n, depth, house, w)
					if not store:
						gardens.append([f0 + n * depth, n, t, w, room - depth, house])
				walk -= span
			if canal:
				_quay_trees(pts, front - 3.5, side, c, radials, river)
				_quay_walls(pts, float(ln["water"]), side, c, river)
	# The cross streets' own houses, between the terraces' corners (out of
	# the old core, which is built solid along its own lines).
	for rs: Dictionary in radials:
		var pts: PackedVector2Array = rs["points"]
		var a0 := pts[0]
		var a1 := pts[pts.size() - 1]
		var span := a0.distance_to(a1)
		var t := (a1 - a0) / span
		var others := clear.filter(func(o): return o != rs)
		for side: float in [-1.0, 1.0]:
			var n := t.orthogonal() * side
			var walk := 0.0
			while walk < span:
				var w := _rng.randf_range(5.5, 7.5)
				var p := a0 + t * (walk + w * 0.5)
				var depth := _rng.randf_range(9.0, 12.0)
				var f0 := p + n * (float(rs["hw"]) + 0.5)
				if RegionLayout.plan_k(pl, f0) < 0.1 or not _off_rings(pl, rings, lines, f0, n, depth, w) or not _town_spot(f0, n, depth, w, poly, keep_clear, others, taken, true):
					walk += 2.0
					continue
				walk += w
				var h := _site("house", f0 + n * depth * 0.5, -n, Vector3.ZERO, true)
				h["scale"] = Vector3(w / 6.0, _rng.randf_range(0.95, 1.3), depth / 9.0)
				h["town"] = id
				house += 1
				_take(taken, f0, n, depth, house, w)
	# The gardens, each stopping short of any other house in its way.
	for gd: Array in gardens:
		var back: Vector2 = gd[0]
		var n: Vector2 = gd[1]
		var g: float = gd[4]
		var u := 1.0
		while u < g:
			if _taken_near(taken, back + n * u, 3.2, gd[5]):
				g = u - 2.0
				break
			u += 2.0
		_garden(back, n, gd[2], gd[3], g)
	# Spaarnhem's almshouse courts. It has no outer ring streets to tuck
	# them along as Zijlmonde does, and its core blocks are built solid; so
	# its hofjes sit off the far ends of the cross alleys, on dry inner land
	# clear of the houses. 24 m square and 140 m apart are game values.
	if id == "spaarnhem":
		var hofs: Array[Vector2] = []
		for cs: Dictionary in across:
			if hofs.size() >= 3:
				break
			var cpts: PackedVector2Array = cs["points"]
			# The alley's far end, back from the river.
			var e0: Vector2 = cpts[0]
			var e1: Vector2 = cpts[cpts.size() - 1]
			var endp: Vector2 = e0 if e0.distance_to(c) > e1.distance_to(c) else e1
			if not Geometry2D.is_point_in_polygon(endp, poly) or not _dry(endp, 14.0):
				continue
			if not hofs.all(func(o): return o.distance_to(endp) > 140.0):
				continue
			var cn := (endp - c).normalized()
			var hf := endp
			if not _town_spot(hf, cn, 24.0, 24.0, poly, keep_clear, [], taken, false):
				continue
			var hj := _site("hofje", hf + cn * 12.0, -cn, Vector3.ZERO, true)
			hj["town"] = id
			house += 1
			_take(taken, hf, cn, 24.0, house, 24.0)
			hofs.append(endp)


## The harbour before a port town's waterfront: a palisade of piles out
## in the water with openings to sail through (one before the river's
## mouth), merchant ships moored inside it, more lying out in the roads.
func _harbour(id: String, poly: PackedVector2Array) -> void:
	var x0 := INF
	var x1 := -INF
	for p: Vector2 in poly:
		if p.y < layout.shore_y(p.x) + 30.0:
			x0 = minf(x0, p.x)
			x1 = maxf(x1, p.x)
	var mouth := _river_x(layout.shore_y((x0 + x1) * 0.5) + 10.0)
	var gaps: Array[float] = [mouth, lerpf(x0, x1, 0.22), lerpf(x0, x1, 0.8)]
	# The barge to the Lecht leaves from inside (RegionTravel): its lane.
	var lane_x0 := (layout.settlement(id).get("pos", Vector2.ZERO) as Vector2).x - 150.0
	var in_lane := func(q: Vector2, r: float) -> bool:
		for k in 5:
			var lx := q.x + (k - 2) * r * 0.5
			if lx >= lane_x0 and absf(q.y - (layout.shore_y(lx) - RegionLayout.BARGE_OFF)) < r:
				return true
		return false
	# The palisade: 130 m out, along the shore; pieces of 6 m.
	var prev := Vector2(x0 - 100.0, layout.shore_y(x0 - 100.0) - 130.0)
	var x := x0 - 100.0
	while x < x1 + 100.0:
		x += 0.5
		var q := Vector2(x, layout.shore_y(x) - 130.0)
		if q.distance_to(prev) < 6.0:
			continue
		var mid := (q + prev) * 0.5
		var along := (q - prev).normalized()
		prev = q
		if gaps.any(func(g): return absf(mid.x - g) < 30.0) or not layout.is_water(mid) or in_lane.call(mid, 12.0):
			continue
		var pa := _site("palisade", mid, along.orthogonal(), Vector3.ZERO, true)
		pa["y"] = 0.05
		pa["town"] = id
	# Ships: inside the palisade, along the waterfront; out in the roads.
	var placed: Array[Vector2] = []
	for pass_: Array in [[30.0, 62.0, 75.0, 18], [190.0, 340.0, 260.0, 6]]:
		x = x0 + 60.0
		var n := 0
		while x < x1 - 60.0 and n < int(pass_[3]):
			x += float(pass_[2]) * _rng.randf_range(0.8, 1.3)
			if absf(x - mouth) < 90.0:
				continue
			var y := layout.shore_y(x) - _rng.randf_range(pass_[0], pass_[1])
			var tan := Vector2(20.0, layout.shore_y(x + 10.0) - layout.shore_y(x - 10.0)).normalized()
			var d := tan.rotated(_rng.randf_range(-0.3, 0.3)) * (1.0 if _rng.randf() < 0.5 else -1.0)
			var p := Vector2(x, y)
			var ok: bool = placed.all(func(o): return o.distance_to(p) > 45.0) and not in_lane.call(p, 28.0)
			for u: float in [-18.0, 18.0]:
				for v: float in [-5.0, 5.0]:
					ok = ok and layout.is_water(p + d * u + d.orthogonal() * v)
			if not ok:
				continue
			var sh := _site("ship", p, d, Vector3.ZERO, true)
			var k := _rng.randf_range(0.75, 1.0)
			sh["scale"] = Vector3(k, k, k)
			sh["y"] = 0.05
			sh["town"] = id
			placed.append(p)
			n += 1


## How deep a house in the old core may be: to the middle of the block,
## between its line's fronts and the next line's (the river's quay, its
## streets and canals: RegionLayout.CORE_LINES); d its line's distance
## from the river, out whether it faces away from the river.
static func _core_room(d: float, out: bool) -> float:
	var ds: Array = [[0.0, 30.0]]
	for cl: Array in RegionLayout.CORE_LINES:
		ds.append([float(cl[0]), float(cl[2]) + (4.0 if cl[1] == "canal" else 0.5)])
	var i := 0
	for j in ds.size():
		if absf(float(ds[j][0]) - d) < 1.0:
			i = j
	if out:
		if i == ds.size() - 1:
			return 14.0
		var f0: float = ds[i][0] + ds[i][1]
		var f1: float = ds[i + 1][0] - ds[i + 1][1]
		return (f1 - f0) * 0.5
	var g0: float = ds[i - 1][0] + ds[i - 1][1]
	var g1: float = ds[i][0] - ds[i][1]
	return (g1 - g0) * 0.5


## Whether a cross street's house (front at f0, n into the block) keeps
## clear of the ring streets' and canals' terraces: its corners further
## from each ring than that ring's house fronts.
func _off_rings(pl: Dictionary, rings: Array, lines: Array, f0: Vector2, n: Vector2, depth: float, w: float) -> bool:
	var t := n.orthogonal()
	var fronts := {}
	for ln: Dictionary in lines:
		if not is_nan(float(ln["k"])):
			fronts[float(ln["k"])] = float(ln["front"])
	for q: Vector2 in [f0 + t * w * 0.5, f0 - t * w * 0.5, f0 + n * depth + t * w * 0.5, f0 + n * depth - t * w * 0.5]:
		var kq := RegionLayout.plan_k(pl, q)
		var sp := RegionLayout.plan_spacing(pl, _plan_angle(pl, q, kq))
		for k: float in rings:
			if absf(kq - k) * sp < float(fronts.get(k, STREET_FRONT)) + 0.5:
				return false
	return true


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
func _quay_trees(pts: PackedVector2Array, off: float, side: float, c: Vector2, radials: Array, river := false) -> void:
	var walk := 5.0
	for j in pts.size() - 1:
		var a2 := pts[j]
		var b2 := pts[j + 1]
		var span := a2.distance_to(b2)
		var t := (b2 - a2) / span
		var n := t.orthogonal()
		if not river and n.dot(a2 - c) < 0.0:
			n = -n
		while walk < span:
			var p := a2 + t * walk + n * side * off
			walk += 10.0
			if (not river and layout.is_water(p)) or _near_street(p, radials, 6.0):
				continue
			var tr := _site("avenue_tree", p, Vector2.from_angle(_rng.randf() * TAU))
			var s := _rng.randf_range(0.85, 1.1)
			tr["scale"] = Vector3(s, s * _rng.randf_range(0.9, 1.1), s)
		walk -= span


## A town canal's brick quay walls, in lengths of about 6 m along its
## edge (its water 10 m from the middle; RegionGround cuts it sheer there,
## over a metre the wall covers).
func _quay_walls(pts: PackedVector2Array, water: float, side: float, c: Vector2, river := false) -> void:
	for j in pts.size() - 1:
		var a2 := pts[j]
		var b2 := pts[j + 1]
		var span := a2.distance_to(b2)
		var t := (b2 - a2) / span
		var n := t.orthogonal()
		if not river and n.dot(a2 - c) < 0.0:
			n = -n
		var m := ceili(span / 6.0)
		for i in m:
			var p := a2 + t * span * (i + 0.5) / m + n * side * (water + 0.75)
			if not river and layout.is_water(p):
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
		keep_clear: Array[Vector2], radials: Array, taken: Dictionary, front_dry := true) -> bool:
	var back := f0 + n * depth
	for p: Vector2 in [f0, back]:
		if not Geometry2D.is_point_in_polygon(p, poly) or ((p == back or front_dry) and not _dry(p, 4.0)):
			return false
		if _near_street(p, radials, w * 0.5 + 0.3):
			return false
	if keep_clear.any(func(kc): return kc.distance_to(f0) < 30.0 or kc.distance_to(back) < 30.0):
		return false
	return not _cuts(taken, f0 + n * depth * 0.5, n, w * 0.5 - 0.15, depth * 0.5 - 0.15)


func _taken_near(taken: Dictionary, q: Vector2, r: float, except: int) -> bool:
	var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for o: Array in taken.get(cell + Vector2i(dx, dy), []):
				if o[1] != except and (o[0] as Vector2).distance_to(q) < r:
					return true
	return false


func _take(taken: Dictionary, f0: Vector2, n: Vector2, depth: float, house: int, w := 6.0) -> void:
	for u: float in [0.15, 0.5, 0.85]:
		var q := f0 + n * depth * u
		var cell := Vector2i(floori(q.x / 8.0), floori(q.y / 8.0))
		if not taken.has(cell):
			taken[cell] = []
		taken[cell].append([q, house])
	# The footprint itself, for overlaps (by its middle's 32 m cell).
	var m := f0 + n * depth * 0.5
	var key := Vector3i(floori(m.x / 32.0), floori(m.y / 32.0), 1)
	if not taken.has(key):
		taken[key] = []
	taken[key].append([m, n, w * 0.5, depth * 0.5])


## Whether a footprint (middle m, n along its depth, half extents hw, hd)
## overlaps one already taken (separating axes of the two rectangles).
static func _cuts(taken: Dictionary, m: Vector2, n: Vector2, hw: float, hd: float) -> bool:
	var c := Vector2i(floori(m.x / 32.0), floori(m.y / 32.0))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for o: Array in taken.get(Vector3i(c.x + dx, c.y + dy, 1), []):
				var om: Vector2 = o[0]
				if om.distance_to(m) > hd + hw + float(o[2]) + float(o[3]):
					continue
				var on: Vector2 = o[1]
				var sep := false
				for ax: Vector2 in [n, n.orthogonal(), on, on.orthogonal()]:
					var e1 := absf(n.dot(ax)) * hd + absf(n.orthogonal().dot(ax)) * hw
					var e2 := absf(on.dot(ax)) * float(o[3]) + absf(on.orthogonal().dot(ax)) * float(o[2])
					if absf((om - m).dot(ax)) >= e1 + e2:
						sep = true
						break
				if not sep:
					return true
	return false


## Whether p is within r of a street's edge (its middle within r + hw).
static func _near_street(p: Vector2, streets: Array, r: float) -> bool:
	for ts: Dictionary in streets:
		var pts: PackedVector2Array = ts["points"]
		var q := Geometry2D.get_closest_point_to_segment(p, pts[0], pts[pts.size() - 1])
		if q.distance_to(p) < r + float(ts["hw"]):
			return true
	return false


## Whether p is within r of the Amel's or the Spaar's middle.
func _by_river(p: Vector2, r: float) -> bool:
	for wt: Dictionary in layout.waters:
		if wt["id"] in ["amel", "spaar"]:
			var pts: PackedVector2Array = wt["points"]
			for i in pts.size() - 1:
				if Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p) < r:
					return true
	return false


## The Spaar's point nearest p and its tangent there: [point, unit tangent].
## Used to set Spaarnhem's market and church off the river.
func _river_near(p: Vector2) -> Array:
	var best := p
	var tg := Vector2.RIGHT
	var bd := INF
	for wt: Dictionary in layout.waters:
		if wt["id"] != "spaar":
			continue
		var pts: PackedVector2Array = wt["points"]
		for i in pts.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
			var d := q.distance_to(p)
			if d < bd:
				bd = d
				best = q
				tg = (pts[i + 1] - pts[i]).normalized()
	return [best, tg]


## The Amel's middle (x) at a given y, where it runs north to the dam.
func _river_x(y: float) -> float:
	for wt: Dictionary in layout.waters:
		if wt["id"] == "amel":
			var pts: PackedVector2Array = wt["points"]
			for i in pts.size() - 1:
				if (pts[i].y - y) * (pts[i + 1].y - y) <= 0.0:
					return lerpf(pts[i].x, pts[i + 1].x, (y - pts[i].y) / (pts[i + 1].y - pts[i].y + 1e-6))
	return 0.0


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


## Houses that a job or listing lives in: the town house sites given over
## to a house written as data (HouseData), keyed by address id. One for now:
## the merchant Mol's house of c. 1600 (data/houses/oude_huis_1600.json),
## 6 m wide and 11 m deep, on a canal of Zijlmonde's old core (the Oude
## Kade district: the town's old merchant centre). It takes the core canal
## house nearest the town hall whose plot is within 0.3 m of 6 m wide and at
## least 11 m deep, so its neighbours stay where they were; the site is made
## exactly 6 x 11 m, front to the street as before. No random draws here, so
## nothing else in the region moves.
const ADDRESSES := {
	"koopman_mol": {"town": "zijlmonde", "street": "Oude Kade", "width": 6.0, "depth": 11.0},
}
var addresses := {}  # address id -> site index


## Every address: ADDRESSES, and the clients whose house is a canal house
## of the old core ("street_house" in data/clients_1660.json: its town and
## street, its type by width as in data/street_1660.json, which of the
## matching houses counting out from the town hall, and the year it was
## built).
static func all_addresses() -> Dictionary:
	var out := ADDRESSES.duplicate(true)
	var cl: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))
	for id: String in (cl as Dictionary if cl is Dictionary else {}):
		if cl[id].has("street_house"):
			out[id] = cl[id]["street_house"]
	return out


func _addresses() -> void:
	var all := all_addresses()
	var types: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(StreetHouses.DATA))["types"]
	var ids := all.keys()
	ids.sort()
	# Mol's first: his was placed before the others existed.
	ids.erase("koopman_mol")
	ids.push_front("koopman_mol")
	for id: String in ids:
		var a: Dictionary = all[id]
		var hall := Vector2.INF
		for st in list:
			if st["kind"] == "townhall" and st.get("town", "") == a["town"]:
				hall = st["pos"]
		var found := []  # [distance, index]
		for i in list.size():
			var st: Dictionary = list[i]
			if st["kind"] != "house" or not st.get("quay", false) or st.get("town", "") != a["town"] or st.has("address"):
				continue
			var sc: Vector3 = st["scale"]
			if a.has("type"):
				var wr: Array = types[a["type"]]["width"]
				var w := snappedf(sc.x * 6.0, HouseData.CELL)
				if w < float(wr[0]) or w >= float(wr[1]):
					continue
			elif absf(sc.x * 6.0 - float(a["width"])) > 0.3 or sc.z * 9.0 < float(a["depth"]):
				continue
			found.append([(st["pos"] as Vector2).distance_to(hall) if hall != Vector2.INF else 0.0, i])
		if found.is_empty():
			push_warning("no site for the address %s" % id)
			continue
		found.sort_custom(func(x, y): return x[0] < y[0])
		var best: int = found[mini(int(a.get("rank", 0)), found.size() - 1)][1]
		var st: Dictionary = list[best]
		if not a.has("type"):
			var dir: Vector2 = st["dir"]
			var depth_was: float = (st["scale"] as Vector3).z * 9.0
			# Keep the front where it was; the house runs back from it.
			var front: Vector2 = (st["pos"] as Vector2) + dir * depth_was * 0.5
			st["pos"] = front - dir * float(a["depth"]) * 0.5
			st["scale"] = Vector3(float(a["width"]) / 6.0, (st["scale"] as Vector3).y, float(a["depth"]) / 9.0)
		else:
			st["built"] = int(a.get("built", 1610))
		st["address"] = id
		st["street"] = a["street"]
		addresses[id] = best


## The site of an address, or {}.
func address(id: String) -> Dictionary:
	return list[addresses[id]] if addresses.has(id) else {}
