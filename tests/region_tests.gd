extends RefCounted
## Tests for the region layout (data/region_holland.json, RegionLayout).

var r: Object


func _init(runner: Object) -> void:
	r = runner


func run() -> void:
	print("region layout")
	var L := RegionLayout.load_file()
	var t0 := Time.get_ticks_msec()
	L.generate()
	var ms := Time.get_ticks_msec() - t0
	r.check(L.w == 1000 and L.h == 1000, "16 x 16 km at 16 m cells (%d x %d), generated in %d ms" % [L.w, L.h, ms])
	# The same seed gives the same region.
	var L2 := RegionLayout.load_file()
	L2.generate()
	r.check(L.cover == L2.cover and L.farms.size() == L2.farms.size() and L.parcels.size() == L2.parcels.size(),
		"deterministic for a seed")
	# The bands run from the sea inland.
	var y := 4000.0
	r.check(L.cover_at(Vector2(200, y)) == RegionLayout.Cover.SEA and L.cover_at(Vector2(15800, y)) in [RegionLayout.Cover.HEATH, RegionLayout.Cover.WOOD, RegionLayout.Cover.ES],
		"sea in the west, sand in the east")
	r.check(L.height[L.idx(int(1400.0 / L.cell), 250)] > 3.0 and L.height[L.idx(int(8600.0 / L.cell), 400)] < 0.0
		and L.height[L.idx(L.w - 2, 250)] > 10.0, "dunes and the sand stand high, the peat below sea level")
	# Towns on land, by the water they were built on.
	var z := L.settlement("zijlmonde")
	var s := L.settlement("spaarnhem")
	r.check(not z.is_empty() and not s.is_empty() and L.cover_at(z["pos"]) == RegionLayout.Cover.TOWN and L.cover_at(s["pos"]) in [RegionLayout.Cover.TOWN, RegionLayout.Cover.RIVER],
		"both towns are on the map")
	r.check(L.cover_at(Vector2(z["pos"].x, L.shore_y(z["pos"].x) - 80.0)) == RegionLayout.Cover.INLAND_SEA, "Zijlmonde fronts the Binnenzee")
	# Every water reaches where it should.
	var amel: PackedVector2Array = _water(L, "amel")["points"]
	r.check(amel[0].y > 6500.0 and L.cover_at(amel[0] + Vector2(0, 60)) == RegionLayout.Cover.PEAT and L.cover_at(amel[-1] + Vector2(0, -60)) == RegionLayout.Cover.INLAND_SEA,
		"the Amel rises in the peat and runs into the Binnenzee")
	# The great river across the middle: from the east edge to the sea, the Lecht leaving it.
	r.check(L.cover_at(Vector2(15900, L.breede_y(15900.0))) == RegionLayout.Cover.RIVER and L.cover_at(Vector2(L.coast_x(L.breede_y(800.0)) + 300.0, L.breede_y(800.0))) == RegionLayout.Cover.RIVER,
		"the Breede crosses the map to the sea")
	var lecht: PackedVector2Array = _water(L, "lecht")["points"]
	r.check(absf(lecht[0].y - L.breede_y(lecht[0].x)) < 700.0, "the Lecht branches off the Breede")
	# The south: sketched, its own zone, the border beyond the river.
	var wp := L.settlement("werpen")
	var zsouth := L.zone_index("south")
	r.check(not wp.is_empty() and L.cover_at(wp["pos"]) == RegionLayout.Cover.TOWN and wp["zone"] == zsouth and bool(L.zones[zsouth].get("sketch", false)),
		"Werpen at the head of the estuary, in the sketched southern zone")
	var bok := L.border.size() > 10
	for q in L.border:
		bok = bok and q.y > L.breede_y(q.x) + 1500.0
	r.check(bok, "the 1648 border runs south of the great river")
	# The Breede meanders: its course swings well clear of a straight line.
	# Threshold is a game value (great lowland rivers bend in broad meanders,
	# my own knowledge; no source gives a figure for this fictional river). The
	# old near-straight line swung only ~470 m peak-to-trough, so 1000 m proves
	# a real meander and fails the old form.
	var meander_swing_min := 1000.0  # game value
	var by_lo := INF
	var by_hi := -INF
	var bx := 0.0
	var band_in := true
	var clear := true
	while bx <= L.size.x:
		var by := L.breede_y(bx)
		by_lo = minf(by_lo, by)
		by_hi = maxf(by_hi, by)
		# The whole river band (centre +/- half, dikes at +/- 580) stays in-map.
		band_in = band_in and (by - L.breede_half(bx) - 580.0) > 0.0 and (by + L.breede_half(bx) + 580.0) < L.size.y
		# The course never runs through a town polygon.
		for tw in L.settlements:
			var poly: PackedVector2Array = tw.get("poly", PackedVector2Array())
			if poly.size() >= 3 and Geometry2D.is_point_in_polygon(Vector2(bx, by), poly):
				clear = false
		bx += 64.0
	var swing := by_hi - by_lo
	r.check(swing >= meander_swing_min and band_in and clear,
		"the Breede meanders (%.0f m swing >= %.0f m), its band in-map and clear of the towns" % [swing, meander_swing_min])
	var tv: PackedVector2Array = _water(L, "trekvaart")["points"]
	r.check(tv[0].distance_to(s["pos"]) < 400.0 and Geometry2D.is_point_in_polygon(tv[-1], z["poly"]), "the trekvaart joins Spaarnhem and Zijlmonde")
	_lecht_villages_differ(L)
	# Field patterns follow the sources.
	var P: Dictionary = L.data["parcels"]
	var ok_w := true
	var ok_d := true
	var copes := 0
	for pc: Dictionary in L.parcels:
		var poly: PackedVector2Array = pc["poly"]
		var width := poly[0].distance_to(poly[1])
		var depth := poly[1].distance_to(poly[2])
		if pc["kind"] == "cope":
			copes += 1
			ok_w = ok_w and width >= float(P["cope_width_m"][0]) - 0.01 and width <= float(P["cope_width_m"][1]) + 0.01
			ok_d = ok_d and depth <= float(P["cope_depth_m"]) + L.cell
	r.check(copes > 80 and ok_w and ok_d, "%d cope strips, 103-115 m wide and at most 1250 m deep" % copes)
	var drained := L.parcels.filter(func(p): return p["kind"] == "drained")
	var dw := true
	for pc: Dictionary in drained:
		var poly2: PackedVector2Array = pc["poly"]
		dw = dw and is_equal_approx(poly2[0].distance_to(poly2[1]), float(P["drained_block_m"]) / int(P["drained_plots_per_block"]))
	r.check(drained.size() >= 12 and dw, "the drained lake in 185 m plots (%d)" % drained.size())
	# Farms: on land, of the right kinds, in the right places.
	var types: Dictionary = L.data["farm_types"]
	var dry := true
	var known := true
	var placed := true
	for f: Dictionary in L.farms:
		dry = dry and not L.is_water(f["pos"])
		known = known and types.has(f["type"])
		var c: int = L.cover_at(f["pos"])
		if f["type"] == "stolp":
			placed = placed and c == RegionLayout.Cover.DRAINED
		if f["type"] == "hallehuis":
			placed = placed and c in [RegionLayout.Cover.HEATH, RegionLayout.Cover.WOOD, RegionLayout.Cover.ES, RegionLayout.Cover.VILLAGE]
	var st: Dictionary = L.stats()["farms"]
	r.check(dry and known, "every farm on land and of a known type (%s)" % st)
	r.check(placed, "stolps in the drained lake, hall houses on the sand")
	r.check(st.get("langhuis", 0) > 30 and st.get("stolp", 0) > 4 and st.get("hallehuis", 0) > 15 and st.get("buitenplaats", 0) > 3,
		"each zone has its farms")
	# Zones: the start holds Zijlmonde, each zone holds land, zones open in order.
	var zs := L.zone_index("zijlmonde")
	r.check(L.zones[zs]["order"] == 0 and z["zone"] == zs and s["zone"] == L.zone_index("spaarnhem"), "Zijlmonde is in the start zone, Spaarnhem in the next")
	var land := {}
	for k in L.zone.size():
		if not (L.cover[k] in RegionLayout.WATER_COVERS):
			land[L.zone[k]] = land.get(L.zone[k], 0) + 1
	var all_have := true
	for i in L.zones.size():
		all_have = all_have and land.get(i, 0) > 2000
	r.check(all_have, "every zone has land to work in (%s)" % land)
	var stolp_zone := true
	for f: Dictionary in L.farms:
		if f["type"] == "stolp":
			stolp_zone = stolp_zone and f["zone"] == L.zone_index("wijde")
	r.check(stolp_zone, "the drained lake is its own zone")
	var amel_zone := true
	for pc: Dictionary in L.parcels:
		if pc["kind"] == "cope" and absf((pc["base"] as Vector2).x - L._nearest_on(amel, pc["base"]).x) < 120.0:
			amel_zone = amel_zone and pc["zone"] == zs
	r.check(amel_zone, "both banks of the Amel belong to the start")
	_ground(L)


## RegionGround: the 1 m ground made from the layout.
func _ground(L: RegionLayout) -> void:
	print("region ground")
	var t0 := Time.get_ticks_msec()
	var g := RegionGround.new(L)
	r.check(g.size_m() == L.size, "the ground covers the whole map (made in %d ms)" % (Time.get_ticks_msec() - t0))
	var n := 32
	var hh := PackedFloat32Array()
	hh.resize(n * n)
	var gg := PackedByteArray()
	gg.resize(n * n)
	var ww := PackedFloat32Array()
	ww.resize(n * n)
	# One point at a time, for cross-sections.
	var at := func(x: float, y: float) -> Vector3:
		var h1 := PackedFloat32Array([0.0])
		var g1 := PackedByteArray([0])
		var w1 := PackedFloat32Array([0.0])
		g.fill(roundi(x), roundi(y), 1, h1, g1, w1)
		return Vector3(h1[0], w1[0], g1[0])
	# Across the Amel south of Zijlmonde: water in the middle, dry banks, a
	# dike higher than the fields on each side.
	var amel: PackedVector2Array = _water(L, "amel")["points"]
	var p := amel[int(amel.size() * 0.75)]
	var mid: Vector3 = at.call(p.x, p.y)
	r.check(is_equal_approx(mid.y, RegionGround.BOEZEM) and mid.y - mid.x > 2.0,
		"the Amel holds boezem water over a deep bed (%.1f m over %.1f m)" % [mid.y, mid.x])
	var crest := -INF
	for dx in range(26, 46):
		crest = maxf(crest, (at.call(p.x + dx, p.y) as Vector3).x)
	var field: Vector3 = at.call(p.x + 90, p.y)
	r.check(crest > field.x + 0.5 and crest > RegionGround.BOEZEM + 0.8,
		"a dike along the Amel stands above the fields and the water (crest %.2f, field %.2f)" % [crest, field.x])
	r.check(field.y == WorldData.NO_WATER or field.y < field.x, "the field beside it is dry")
	# Ditches: walk along a line 250 m east of the river; the ground dips
	# into water every so often, the water below the boezem (pumped out).
	var dips := 0
	var low := true
	var lv_ok := true
	for dy in range(-600, 600):
		var q: Vector3 = at.call(p.x + 250, p.y + dy)
		var wet := q.y != WorldData.NO_WATER and q.y > q.x
		if wet and not low:
			dips += 1
			lv_ok = lv_ok and q.y < RegionGround.BOEZEM
		low = wet
	r.check(dips >= 10 and lv_ok, "ditches cross the peat meadows, their water below the boezem (%d in 1.2 km)" % dips)
	_peat_below_boezem(L, at)
	_wijde_gang_waters(L, at)
	_molensloten(L, at)
	# The drained lake lies deep, inside a dike.
	var wijde := L.settlement("wijdemeer")
	var wp: Vector3 = at.call((wijde["pos"] as Vector2).x + 300, (wijde["pos"] as Vector2).y + 200)
	r.check(wp.x < -3.5, "the drained Wijde lies deep below sea level (%.1f m)" % wp.x)
	# The sea, the town.
	var sea: Vector3 = at.call(200, 4000)
	r.check(sea.y == 0.0 and sea.x < -1.0, "the North Sea's surface is at 0 m")
	var zs := L.zijlmonde_site()
	var town: Vector3 = at.call(zs.x - 250, zs.y + 150)
	r.check(int(town.z) in [RegionLayout.Cover.TOWN, RegionGround.GARDEN, RegionGround.QUAY] and town.x > 0.5 and not (town.y > town.x),
		"Zijlmonde stands dry on raised ground (%.1f m)" % town.x)
	# Where the sea dike runs through the town it is a paved street from
	# house front to house front (the Zeedijk line), not a narrow paved
	# crown with grass banks falling away to the houses. Walk across the
	# dike at a crest point well inside the Zijlmonde wall ring (about 300 m
	# east of the Amel's mouth) and check it is paved (TOWN) not just at the
	# centre but out to where the waterfront houses front it, about 6 m each
	# side. RegionGround.TOWN_DIKE_HALF (7 m, a game value) is the paved half
	# width; the houses sit ~6 m off the dike line.
	var zpoly: PackedVector2Array = L.settlement("zijlmonde")["poly"]
	var binnenzee := PackedVector2Array()
	var b_i := -1
	for rd: Dictionary in L.roads:
		if String(rd.get("name", "")) == "Binnenzee dike":
			binnenzee = rd["points"]
	var crest_p := Vector2.INF
	for ci in binnenzee.size():
		var cp: Vector2 = binnenzee[ci]
		if cp.x >= zs.x + 280.0 and Geometry2D.is_point_in_polygon(cp, zpoly):
			crest_p = cp
			b_i = ci
			break
	# The dike's local normal, to step across it.
	var dnorm := Vector2(0, 1)
	if b_i > 0 and b_i < binnenzee.size() - 1:
		dnorm = (binnenzee[b_i + 1] - binnenzee[b_i - 1]).normalized().orthogonal()
	var paved_across := crest_p != Vector2.INF
	var across_kinds := []
	for off: float in [-6.0, -3.0, 0.0, 3.0, 6.0]:
		var q: Vector2 = crest_p + dnorm * off
		var gk := int((at.call(q.x, q.y) as Vector3).z)
		across_kinds.append(gk)
		paved_across = paved_across and gk == RegionLayout.Cover.TOWN
	r.check(paved_across,
		"the in-town sea dike is a paved street across its width at (%.0f, %.0f), kinds %s" % [crest_p.x, crest_p.y, str(across_kinds)])
	# Outside the town the same dike is still a raised grass embankment: a
	# point on its slope is grass (DIKE), not a town street. Take a crest
	# well west of Zijlmonde and step onto its slope.
	var out_p := Vector2.INF
	for cp in binnenzee:
		if cp.x > 5000.0 and cp.x < zs.x - 1500.0 and not Geometry2D.is_point_in_polygon(cp, zpoly):
			out_p = cp
			break
	var out_slope := int((at.call(out_p.x, out_p.y + 4.0) as Vector3).z)
	r.check(out_p != Vector2.INF and out_slope == RegionGround.DIKE,
		"outside the town the sea dike's slope is still grass at (%.0f, %.0f), kind %d" % [out_p.x, out_p.y, out_slope])
	# The dike still holds the Binnenzee: the sea beyond the waterfront
	# stands at 0 m over a bed below the town's dry ground on the dike line.
	# Step out to sea (north, -y), not inland: 50 m inland is now the canal
	# behind the waterfront, whose boezem water would read as the sea.
	var seaward := dnorm if dnorm.y < 0.0 else -dnorm
	var sea_side: Vector3 = at.call(crest_p.x + seaward.x * 80.0, crest_p.y + seaward.y * 80.0)
	var dike_top: Vector3 = at.call(crest_p.x, crest_p.y)
	r.check(sea_side.y == 0.0 and sea_side.y > sea_side.x and dike_top.x > sea_side.y,
		"the Binnenzee is still held off the in-town dike (sea %.1f over bed %.1f, street at %.1f)" % [sea_side.y, sea_side.x, dike_top.x])
	# Chunks: deterministic, quick, and no bed shown above the water.
	var x0 := int(p.x) - 16
	var z0 := int(p.y) - 16
	g.fill(x0, z0, n, hh, gg, ww)
	var h_first := hh.duplicate()
	t0 = Time.get_ticks_msec()
	for i in 10:
		g.fill(x0, z0, n, hh, gg, ww)
	var per := (Time.get_ticks_msec() - t0) / 10.0
	r.check(hh == h_first, "a chunk comes out the same every time")
	r.check(per < 20.0, "a 32 m chunk is made in %.1f ms" % per)
	var shown := 0
	for k in n * n:
		if gg[k] == RegionGround.BED and not (ww[k] > hh[k]):
			shown += 1
	r.check(shown == 0, "river bed only under water")
	# On a TerrainWorld: the whole map, sampled lazily, and edits saved by chunk.
	var t := TerrainWorld.new()
	t.source = g
	t.build_visuals = false
	r.root.add_child(t)
	r.check(t.chunks_x == 500 and t.chunks_z == 500, "the terrain spans 500 x 500 chunks of 32 m")
	r.check(absf(t.get_height(p.x, p.y) - mid.x) < 0.01, "the terrain reads the region's heights")
	r.check(t.cached_bases() < 20, "only the chunks asked for are made (%d)" % t.cached_bases())
	t.apply_brush(TerrainWorld.Op.DIG, Vector3(p.x + 90, 0, p.y), 2.0, 0.3, 0.0)
	r.check(t.export_edits().size() >= 1 and t.get_height(p.x + 90, p.y) < field.x, "digging in the region is saved by chunk")
	_spawn_view(L, t)
	_threaded_chunks(t, L.farms[L.farms.size() / 2]["pos"])
	t.free()
	_sites(L, g, at)
	_street(g)
	_canal_clients(g)


## The opening view: the fresh spawn stands dry on the Amel's east dike in
## the start zone, facing a landmark (Zijlmonde's skyline) up the river. The
## real RegionWorld.start_point()/start_yaw() are exercised here, so the test
## fails if the orientation is reverted. Game values (no historical figure to
## source): "dry raised ground" is ground at least 0.5 m above its water and
## above +0.3 m; the landmark must lie within 25 degrees of the view and
## within 2000 m (Zijlmonde sits about 1.1 km north and its towers carry no
## draw range, so they stand on the horizon from the dike). The angle is
## tight (5 deg) on purpose: the landmark must sit near the centre of the
## opening view, so the default camera yaw (0, due north, about 10 deg off
## the town from this spawn) fails and only the aimed yaw passes.
func _spawn_view(L: RegionLayout, t: TerrainWorld) -> void:
	var dry_above_water := 0.5
	var dry_above_sea := 0.3
	var view_angle_deg := 5.0
	var view_dist_m := 2000.0
	var rw: Object = load("res://scripts/region/region_world.gd").new()
	rw.layout = L
	rw.terrain = t
	var spawn: Vector3 = rw.start_point()
	var yaw: float = rw.start_yaw(spawn)
	# Dry raised ground: height above its water and above the sea threshold.
	var water: float = _water_at(t, spawn.x, spawn.z)
	var dry := (water == WorldData.NO_WATER or spawn.y - water > dry_above_water) and spawn.y > dry_above_sea
	# In the start zone (Zijlmonde's).
	var c := L.cell_of(Vector2(spawn.x, spawn.z))
	var in_start := L.zone[L.idx(c.x, c.y)] == L.zone_index("zijlmonde")
	r.check(dry and in_start, "the fresh spawn stands dry on the Amel dike in the start zone (%.1f m at %.0f,%.0f)" % [spawn.y, spawn.x, spawn.z])
	# The view faces Zijlmonde: a Y rotation by yaw sends forward (0,0,-1)
	# to (-sin yaw, -cos yaw); the angle to the town must be small and the
	# town near enough to see.
	var zs := L.zijlmonde_site()
	var to_town := Vector2(zs.x - spawn.x, zs.y - spawn.z)
	var view := Vector2(-sin(yaw), -cos(yaw))
	var ang := rad_to_deg(view.angle_to(to_town))
	rw.free()
	r.check(absf(ang) < view_angle_deg and to_town.length() < view_dist_m,
		"the opening view faces Zijlmonde's skyline (yaw %.3f, %.1f deg off, town %.0f m north)" % [yaw, ang, to_town.length()])


## The water surface at a world point from a terrain, or NO_WATER if dry.
func _water_at(t: TerrainWorld, x: float, z: float) -> float:
	var w1 := PackedFloat32Array([0.0])
	var h1 := PackedFloat32Array([0.0])
	var g1 := PackedByteArray([0])
	(t.source as RegionGround).fill(roundi(x), roundi(z), 1, h1, g1, w1)
	return w1[0]


## The buildings and works the ground makes room for.
func _sites(L: RegionLayout, g: RegionGround, at: Callable) -> void:
	print("region sites")
	var by := {}
	for s: Dictionary in g.sites.list:
		if not by.has(s["kind"]):
			by[s["kind"]] = []
		by[s["kind"]].append(s)
	r.check(by.get("langhuis", []).size() > 20 and by.get("stolp", []).size() > 3 and by.get("hallehuis", []).size() > 10,
		"farms of each landscape's type are placed (%d long-house, %d stolp, %d hall-house)" % [by["langhuis"].size(), by["stolp"].size(), by["hallehuis"].size()])
	r.check(by.get("mill", []).size() == L.mills.size(), "a mill on every mill site (%d)" % L.mills.size())
	_mill_density(L)
	r.check(by.get("church", []).size() >= 9, "a church in each village and town (%d)" % by["church"].size())
	_village_streets(L, by)
	# A farm stands on a flat yard above the field round it.
	var f: Dictionary = by["langhuis"][0]
	var fp: Vector2 = f["pos"]
	var d: Vector2 = f["dir"]
	var hs := PackedFloat32Array()
	for o in [Vector2.ZERO, d * 10.0, d * -10.0, d.orthogonal() * 5.0, d.orthogonal() * -5.0]:
		hs.append((at.call(fp.x + o.x, fp.y + o.y) as Vector3).x)
	var lo := 99.0
	var hi := -99.0
	for h in hs:
		lo = minf(lo, h)
		hi = maxf(hi, h)
	var outside: Vector3 = at.call(fp.x + d.orthogonal().x * 40.0, fp.y + d.orthogonal().y * 40.0)
	r.check(hi - lo < 0.1 and lo > outside.x + 0.2, "a farm's yard is flat and raised (%.2f to %.2f over the field at %.2f)" % [lo, hi, outside.x])
	# Bridges: the channel runs on, wet, under the road.
	var b: Dictionary = by["bridge"][0]
	var under: Vector3 = at.call((b["pos"] as Vector2).x, (b["pos"] as Vector2).y)
	r.check(by["bridge"].size() >= 5 and under.y != WorldData.NO_WATER and under.y > under.x + 0.5,
		"%d bridges, the water carried on under them (%.1f m deep)" % [by["bridge"].size(), under.y - under.x])
	var drowned := 0
	for bb: Dictionary in by["bridge"]:
		var w: Vector3 = at.call((bb["pos"] as Vector2).x, (bb["pos"] as Vector2).y)
		if w.y != WorldData.NO_WATER and float(bb["y"]) < w.y + 0.5:
			drowned += 1
	r.check(drowned == 0, "every bridge's deck stands clear of the water it crosses (%d under)" % drowned)
	# And the road meets the deck at both ends (ramped up to a lifted one).
	var step := 0.0
	var wet_ends := 0
	for bb: Dictionary in by["bridge"]:
		var bd: Vector2 = bb["dir"]
		var reach: float = (bb["scale"] as Vector3).z * 0.5 + 0.5
		for sgn in [-1.0, 1.0]:
			var e: Vector2 = (bb["pos"] as Vector2) + bd * sgn * reach
			var hh: Vector3 = at.call(e.x, e.y)
			if hh.y != WorldData.NO_WATER and hh.y > hh.x:
				wet_ends += 1
			else:
				step = maxf(step, absf(hh.x - float(bb["y"])))
	r.check(step < 0.4 and wet_ends <= 1, "the road meets every bridge's deck at its dry ends (worst step %.2f m; %d ends over water)" % [step, wet_ends])
	r.check(by.get("sluice", []).size() >= 3, "sluices where dikes cross channels and rivers meet open water (%d)" % by["sluice"].size())
	# Each lock is 8 m at most, the channel dammed beside it, wet through it.
	var dammed := 0
	var wet_lock := 0
	var wide := 0
	var blocked := 0
	var cliff := 0.0
	for sl0: Dictionary in by["sluice"]:
		var lw0: float = (sl0["scale"] as Vector3).x * 0.5
		var sp0: Vector2 = sl0["pos"]
		var ac0: Vector2 = (sl0["dir"] as Vector2).orthogonal()
		var mid0: Vector3 = at.call(sp0.x, sp0.y)
		var lv0: Array = sl0.get("levels", [0.0, 0.0])
		if (mid0.y != WorldData.NO_WATER and mid0.y > mid0.x) or lv0[0] != lv0[1]:
			wet_lock += 1  # (a lock holding a difference: the game fills its chamber)
		# Water at both ends, past the gates (no dike left across them).
		for sg1 in [-1.0, 1.0]:
			var e1: Vector2 = sp0 + (sl0["dir"] as Vector2) * sg1 * (2.6 * (sl0["scale"] as Vector3).z + 2.0)
			var h1: Vector3 = at.call(e1.x, e1.y)
			if h1.y == WorldData.NO_WATER or h1.y <= h1.x:
				blocked += 1
				print("    lock at %s blocked at %s: %s" % [sp0, e1, h1])
		# Beside a dike's lock its slopes go down into the water, no cliffs.
		if sl0.has("road"):
			var rd1: Vector2 = sl0["road"]
			var cd1: Vector2 = sl0["dir"]
			for off1 in [lw0 + 3.0, lw0 + 8.0]:
				var reach1: float = off1 / maxf(absf(rd1.cross(cd1)), 0.2)
				var prev1 := NAN
				for k1 in range(-20, 21):
					var q1: Vector2 = sp0 + rd1 * reach1 + cd1 * k1
					var h2: float = (at.call(q1.x, q1.y) as Vector3).x
					if not is_nan(prev1):
						if absf(h2 - prev1) > 1.5:
							print("CLIFF ", sp0, " off ", off1, " k ", k1, " ", prev1, " -> ", h2, " ground ", (at.call(q1.x, q1.y) as Vector3).z, " QUAY=", RegionGround.QUAY)
						cliff = maxf(cliff, absf(h2 - prev1))
					prev1 = h2
		if lw0 < 3.99:
			continue
		wide += 1
		var dry0 := true
		# Beside the lock, along what dams the channel: the dike's line (at a
		# slant, as far along it as puts us 3 m past the lock's wall), or
		# straight across for the mouth sluices.
		var dam0: Vector2 = sl0.get("road", ac0)
		var reach0 := (lw0 + 3.0) / maxf(absf(dam0.cross(sl0["dir"])), 0.2)
		for sg0 in [-1.0, 1.0]:
			var q0: Vector2 = sp0 + dam0 * sg0 * reach0
			var h0: Vector3 = at.call(q0.x, q0.y)
			dry0 = dry0 and (h0.y == WorldData.NO_WATER or h0.y < h0.x)
		if dry0:
			dammed += 1
	var holds: Array = (by["sluice"] as Array).filter(func(x): return x.has("levels") and x["levels"][0] != x["levels"][1])
	r.check(blocked == 0, "every lock opens onto water at both ends (%d ends blocked)" % blocked)
	r.check(cliff < 1.5, "beside a dike's lock the dike slopes into the water (steepest %.1f m in 1 m)" % cliff)
	r.check(wet_lock == by["sluice"].size() and dammed == wide and holds.size() >= 1,
		"each sluice's lock is wet through (%d of %d), the wide ones dammed beside it (%d of %d); %d hold a difference of level" % [wet_lock, by["sluice"].size(), dammed, wide, holds.size()])
	r.check(by.get("willow", []).size() > 1000, "pollard willows round the farms (%d)" % by["willow"].size())
	# Trees by the farms and along the roads, none in water or on a road.
	var trees: Array = by.get("tree", [])
	var dry := 0
	for t: Dictionary in trees:
		var tp: Vector2 = t["pos"]
		var tw: Vector3 = at.call(tp.x, tp.y)
		if tw.y == WorldData.NO_WATER or tw.y < tw.x:
			dry += 1
	r.check(trees.size() > 800 and dry == trees.size() and g.clear_at(trees[0]["pos"].x, trees[0]["pos"].y, 0.5),
		"trees by the farms and along the roads (%d), all on dry ground off the roads" % trees.size())
	# Zijlmonde: gates, towers, the rampart above the town.
	var gates: Array = by.get("gate", []).filter(func(x): return x.get("town", "") == "zijlmonde")
	r.check(gates.size() >= 2 and by.get("tower", []).size() >= 2, "Zijlmonde has gates (%d) and towers" % gates.size())
	var z := L.settlement("zijlmonde")
	var top := -INF
	var poly: PackedVector2Array = z["poly"]
	for i in range(0, poly.size(), 4):
		if poly[i].y > L.shore_y(poly[i].x) + 60.0:
			top = maxf(top, (at.call(poly[i].x, poly[i].y) as Vector3).x)
	var town: Vector3 = at.call((z["pos"] as Vector2).x - 200.0, (z["pos"] as Vector2).y + 100.0)
	r.check(top > town.x + 3.0, "a rampart round Zijlmonde (%.1f m over the town)" % (top - town.x))
	var houses: Array = by["house"].filter(func(x): return x.get("town", "") == "zijlmonde")
	r.check(houses.size() > 1000, "Zijlmonde built up with houses (%d)" % houses.size())
	_town_blocks(L, g, by)
	_zones_and_routes(L, g)
	_gardens(L, g)
	_kit()


## Middelwijde (data id "wijdemeer") is the village laid out at the crossroads
## in the middle of the drained Wijde. A polder crossroads village fronts its
## two through streets (my own knowledge); RegionLayout._villages() now lays a
## crossroads of two streets (aligned to the 9 degree polder grid) through the
## village, and RegionSites._villages() lines the houses gable-end along them.
## This check proves the houses line that crossroads rather than scattering,
## and it fails for the old scatter fallback (which fills a short two-row block
## only +/-12 m across and +/-96 m along one axis, with no second street arm).
##
## It must also fail if only the deliberate crossroads is removed, leaving the
## village to the drained-lake farm-grid roads that already cross its blob.
## Those grid roads run on the same 9 degree axes, so the fraction-lining-a-
## street and arm-reach measures stay satisfied without the new streets; what
## they cannot reproduce is the house density the crossroads brings. Measured:
## 76 houses line the bare grid roads, 150 line the full crossroads. So the
## count threshold below (120, a game value chosen between the two levels)
## isolates the new streets: removing them drops the count under 120 and fails.
func _village_streets(L: RegionLayout, by: Dictionary) -> void:
	var wj := L.settlement("wijdemeer")
	var pos: Vector2 = wj["pos"]
	var poly: PackedVector2Array = wj["poly"]
	# The crossroads axes: the polder grid runs 9 degrees off east (u), the
	# cross street at a right angle (v). These are the street directions.
	var u := Vector2(cos(deg_to_rad(9.0)), sin(deg_to_rad(9.0)))
	var v := u.orthogonal()
	var houses: Array = by.get("house", []).filter(func(x: Dictionary) -> bool:
		return Geometry2D.is_point_in_polygon(x["pos"], poly))
	# Game values. tol: a house "lines" a street if it stands within edge + a
	# few metres of it (road edge is 13 m); reach: each street arm must carry
	# houses well past +/-120 m from the green, which the +/-96 m scatter block
	# never reaches on its long axis and never reaches at all on its short one.
	var tol := 19.0       # game value (road edge 13 m + 6 m)
	var reach := 120.0    # game value
	var frac_min := 0.7   # game value
	# count_min: the deliberate crossroads carries far more houses than the
	# bare farm-grid roads do on their own (150 vs 76, measured), so a house
	# count above this level can only come from the added streets. 120 (a game
	# value) sits clearly between the two so the check fails without them.
	var count_min := 120  # game value
	var along := 0
	var u_reach := -INF
	var v_reach := -INF
	for hh: Dictionary in houses:
		var h: Vector2 = hh["pos"]
		var du := (h - pos).dot(u)  # along the u street
		var dv := (h - pos).dot(v)  # along the v street
		# Nearer street: the one whose perpendicular offset is smaller.
		if absf(dv) <= absf(du):
			if absf(dv) <= tol:
				along += 1
			u_reach = maxf(u_reach, absf(du))
		else:
			if absf(du) <= tol:
				along += 1
			v_reach = maxf(v_reach, absf(dv))
	var n: int = houses.size()
	var frac := float(along) / maxi(n, 1)
	r.check(n >= count_min and frac >= frac_min and u_reach >= reach and v_reach >= reach,
		"Middelwijde's houses line a crossroads of two streets (%d houses, needs >= %d, %.0f%% within %.0f m of a street, arms reach %.0f m and %.0f m from the green)"
		% [n, count_min, frac * 100.0, tol, u_reach, v_reach])


## Lechtsluis (data id "lechtsluis") and Lechtveen (data id "lechtveen") are
## both Lecht river villages, so they used to share the same round blob and
## read as clones. The source now tags each with a "form": a "sluice" hamlet
## at the river mouth and a "ribbon" village strung up the bank. My own
## knowledge (no source for these fictional places): a sluice-and-fort hamlet
## is a tight knot of houses hugging the lock, set broad ACROSS the river,
## while a ribbon river village is a single line of houses drawn out ALONG the
## river. We measure each blob's extent along the Lecht's local tangent and
## across it: the elongation ratio (along / across) is well below 1 for the
## broad sluice cluster and well above 1 for the long ribbon. If both reverted
## to the same round _blob the two ratios would both fall near 1 and their
## difference would collapse below the margin, failing this check.
func _lecht_villages_differ(L: RegionLayout) -> void:
	var m := _lecht_form(L, "lechtsluis")
	var v := _lecht_form(L, "lechtveen")
	# Game values (no historical figure to source for these fictional places):
	# the sluice cluster must read broad across the river (ratio < 0.9) and the
	# ribbon must read long along it (ratio > 1.6); their ratios must differ by
	# at least 1.0. A round blob scores ratio ~1.0, so reverting either village
	# to the default blob fails both the per-form bound and the 1.0 margin.
	var sluice_max := 0.9    # game value: sluice is wider across than along
	var ribbon_min := 1.6    # game value: ribbon is far longer along than across
	var gap_min := 1.0       # game value: the two forms differ by this much
	r.check(m["ratio"] < sluice_max and v["ratio"] > ribbon_min and (v["ratio"] - m["ratio"]) >= gap_min,
		"Lechtsluis and Lechtveen are no longer clones (sluice along/across %.2f < %.2f, ribbon %.2f > %.2f, gap %.2f >= %.2f)"
		% [m["ratio"], sluice_max, v["ratio"], ribbon_min, v["ratio"] - m["ratio"], gap_min])


## A village blob's extent along the Lecht's local tangent and across it, and
## their ratio. The tangent is taken from lecht_x a little up and down the bank
## (the river runs about 17 degrees off due north here), so "along" and
## "across" follow the real river rather than the x/y axes.
func _lecht_form(L: RegionLayout, id: String) -> Dictionary:
	var s := L.settlement(id)
	var pos: Vector2 = s["pos"]
	var poly: PackedVector2Array = s["poly"]
	var tang := Vector2(L.lecht_x(pos.y + 120.0) - L.lecht_x(pos.y - 120.0), 240.0).normalized()
	var across := tang.orthogonal()
	var along_lo := INF
	var along_hi := -INF
	var across_lo := INF
	var across_hi := -INF
	for p in poly:
		var da := (p - pos).dot(tang)
		var dc := (p - pos).dot(across)
		along_lo = minf(along_lo, da)
		along_hi = maxf(along_hi, da)
		across_lo = minf(across_lo, dc)
		across_hi = maxf(across_hi, dc)
	var along := along_hi - along_lo
	var acr := across_hi - across_lo
	return {"along": along, "across": acr, "ratio": along / maxf(acr, 0.001)}


## The towns are built in blocks: terraces of houses shoulder to shoulder
## (each with a neighbour at its side, none overlapping), walled gardens
## behind them, paved streets, bridges where the cross streets meet the
## canals, quay walls and limes along the canals.
func _town_blocks(L: RegionLayout, g: RegionGround, by: Dictionary) -> void:
	for id in ["zijlmonde", "spaarnhem"]:
		var hs: Array = (by["house"] + by.get("warehouse", []) + by.get("hofje", [])).filter(func(x): return x.get("town", "") == id)
		var cells := {}
		for h: Dictionary in hs:
			var c := Vector2i(floori((h["pos"] as Vector2).x / 12.0), floori((h["pos"] as Vector2).y / 12.0))
			if not cells.has(c):
				cells[c] = []
			cells[c].append(h)
		var terraced := 0
		var overlaps := 0
		for h: Dictionary in hs:
			var p: Vector2 = h["pos"]
			var w: float = _half(h).x * 2.0
			var side: Vector2 = (h["dir"] as Vector2).orthogonal()
			var c := Vector2i(floori(p.x / 12.0), floori(p.y / 12.0))
			var beside := false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					for o: Dictionary in cells.get(c + Vector2i(dx, dy), []):
						if o == h:
							continue
						var d: Vector2 = (o["pos"] as Vector2) - p
						if d.length() < 3.0:
							overlaps += 1
						var across := absf(d.dot(side))
						var w2: float = _half(o).x * 2.0
						if absf(d.dot(h["dir"])) < 4.0 and across < (w + w2) * 0.5 + 0.6:
							beside = true
			if beside:
				terraced += 1
		# Footprints (oriented rectangles) that cut into each other by more
		# than half a metre.
		var cut := 0
		for h: Dictionary in hs:
			var c := Vector2i(floori((h["pos"] as Vector2).x / 12.0), floori((h["pos"] as Vector2).y / 12.0))
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					for o: Dictionary in cells.get(c + Vector2i(dx, dy), []):
						if o != h and (o["pos"] as Vector2) < (h["pos"] as Vector2) and _boxes_cut(h, o, 0.5):
							cut += 1
		overlaps += cut
		print("    %s: %d footprints cut into another's" % [id, cut])
		r.check(hs.size() > 300 and terraced > hs.size() * 0.85 and overlaps == 0,
			"%s's houses stand in terraces (%d of %d with a neighbour wall to wall), none overlapping" % [id, terraced, hs.size()])
		if id == "spaarnhem":
			# Spaarnhem is laid out along the Spaar, not in concentric rings
			# round its centre (as, my own reading, Haarlem ran long along the
			# Spaarne). These checks would all fail under the old ring plan.
			# (a) Its plan now lays core lines (streets/canals along the
			# river); the old concentric plan laid none.
			var core_lines := 0
			for ts: Dictionary in L.town_streets:
				if ts.get("town", "") == id and ts.has("core"):
					core_lines += 1
			for tc: Dictionary in L.town_canals:
				if tc.get("town", "") == id and tc.has("core"):
					core_lines += 1
			r.check(core_lines >= 4, "spaarnhem is built along the Spaar: %d core lines parallel to the river" % core_lines)
			var spaar: PackedVector2Array
			for wt: Dictionary in L.waters:
				if wt["id"] == "spaar":
					spaar = wt["points"]
			var near_river := func(p: Vector2) -> float:
				var best := INF
				for i in spaar.size() - 1:
					best = minf(best, Geometry2D.get_closest_point_to_segment(p, spaar[i], spaar[i + 1]).distance_to(p))
				return best
			# (b) The town is built up across its whole walled polygon, not
			# just in a thin ribbon along the river. It keeps its
			# river-parallel core (a healthy share of houses sit in the ~230 m
			# band along the Spaar, 230 m a game value) AND fills the land
			# behind it (a healthy share stand beyond that band, out toward
			# the walls). The old thin-band plan put nearly every house within
			# the band and left the back land empty grass; this check would
			# fail under it. The river-parallel form itself is proved by (a)
			# the core lines and (c) the church and market set off the river.
			var in_band := 0
			var behind := 0
			for h: Dictionary in hs:
				if near_river.call(h["pos"] as Vector2) <= 230.0:
					in_band += 1
				else:
					behind += 1
			r.check(in_band > hs.size() * 0.2 and behind > hs.size() * 0.2,
				"spaarnhem is built across its polygon: %d of %d houses in the Spaar's core band, %d behind it toward the walls" % [in_band, hs.size(), behind])
			# (b2) A built town, not a thin quay ribbon: the house count is
			# comparable to a built river town. 1500 is a chosen game value,
			# well above the 421-house empty-field baseline (the defect left
			# only the river-parallel core) and safely below the ~3346 the
			# filled plan lays. The empty-rings version fails this.
			r.check(hs.size() > 1500,
				"spaarnhem is a built-up town, not a quay ribbon: %d houses (warehouses, hofjes)" % hs.size())
			# (c) The great church and its market sit off the Spaar (the
			# Grote Markt pattern), not on the quay.
			var churches: Array = by.get("church", []).filter(func(x): return x.get("town", "") == id)
			var halls: Array = by.get("townhall", []).filter(func(x): return x.get("town", "") == id)
			r.check(churches.size() >= 1 and halls.size() >= 1, "spaarnhem has a great church and a town hall by its market (%d, %d)" % [churches.size(), halls.size()])
			var ch_d: float = near_river.call(churches[0]["pos"] as Vector2)
			var th_d: float = near_river.call(halls[0]["pos"] as Vector2)
			r.check(ch_d > 60.0 and th_d > 60.0, "spaarnhem's church (%.0f m) and town hall (%.0f m) stand off the Spaar, not on the quay" % [ch_d, th_d])
			# (d) The land AWAY from the river is built up, not empty grass.
			# Modelled on Zijlmonde's garden/paved coverage grid below, but
			# centred on a 256 m patch of Spaarnhem's back land, offset into
			# the south-west of the walled polygon. The patch origin
			# (sc + (-430, 120)) and size (256 m) are chosen game values; its
			# centre (~2984, 3398) sits about 392 m from the Spaar, well
			# beyond the 230 m river core band, so it measures exactly the
			# land the defect left as empty grass.
			#
			# The key signal is PAVED cover (streets and quays). _fill_poly
			# stamps the whole walled polygon as GARDEN cover whether or not
			# houses stand on it, so on the empty-rings version this patch is
			# still ~92% "garden" but 0% paved: no street plan reaches the
			# back land. The filled plan lays streets here, so paved jumps to
			# ~16%. The threshold 8% (a chosen game value) sits safely between
			# the defect's 0% and the fill's ~16%; gardens must also stay high
			# (> 40%, the walled-garden land behind the terraces). This check
			# fails on the empty-rings version and passes once FEAT-001's fill
			# is in.
			var sheights := PackedFloat32Array()
			var sgnd := PackedByteArray()
			var swater := PackedFloat32Array()
			var sn := 256
			sheights.resize(sn * sn)
			sgnd.resize(sn * sn)
			swater.resize(sn * sn)
			var scn: Vector2 = L.settlement("spaarnhem")["pos"]
			g.fill(int(scn.x - 430), int(scn.y + 120), sn, sheights, sgnd, swater)
			var scounts := {}
			for k in sn * sn:
				scounts[sgnd[k]] = scounts.get(sgnd[k], 0) + 1
			var sgardens: int = scounts.get(RegionGround.GARDEN, 0)
			var spaved: int = scounts.get(RegionLayout.Cover.TOWN, 0) + scounts.get(RegionGround.QUAY, 0)
			r.check(sgardens > sn * sn * 0.4 and spaved > sn * sn * 0.08,
				"spaarnhem's back land (392 m off the Spaar) is a built-up town: gardens (%d%%) and paved streets (%d%%), not empty grass" % [100 * sgardens / (sn * sn), 100 * spaved / (sn * sn)])
	var walls: int = by.get("garden_wall", []).size()
	var limes: int = by.get("avenue_tree", []).size()
	var quays: int = by.get("quay_wall", []).size()
	r.check(walls > 4000 and limes > 300 and quays > 300, "walled gardens behind the houses (%d walls), limes (%d) and quay walls (%d) along the canals" % [walls, limes, quays])
	# Inside the blocks it's gardens; the streets are paved.
	var heights := PackedFloat32Array()
	var ground := PackedByteArray()
	var water := PackedFloat32Array()
	var counts := {}
	var n := 256
	heights.resize(n * n)
	ground.resize(n * n)
	water.resize(n * n)
	var zc: Vector2 = L.settlement("zijlmonde")["pos"]
	g.fill(int(zc.x - 128), int(zc.y + 100), n, heights, ground, water)
	for k in n * n:
		counts[ground[k]] = counts.get(ground[k], 0) + 1
	var gardens: int = counts.get(RegionGround.GARDEN, 0)
	var paved: int = counts.get(RegionLayout.Cover.TOWN, 0) + counts.get(RegionGround.QUAY, 0)
	r.check(gardens > n * n * 0.2 and paved > n * n * 0.04, "in Zijlmonde, gardens (%d%%) and paved streets and quays (%d%%)" % [100 * gardens / (n * n), 100 * paved / (n * n)])
	# The band behind the waterfront, between the sea dike and the ends of
	# the canal ring, filled by a canal that closes the ring on the sea side
	# by joining the ends of the ring canals (RegionLayout._town_front).
	# My reading (my own knowledge, unverified, no source to hand):
	# Amsterdam's canals were closed off behind the waterfront where goods
	# came in by water, that back row lined mostly with warehouses
	# (pakhuizen). This proves the new thing: real carved canal water behind
	# the front, frontage mostly warehouses, buildings on both sides, and a
	# count that falls to nothing if the back canal is not built.
	#
	# Read the back canal's own line from the layout (two runs, split by the
	# Amel's mouth). Its ends sit on the outer ring canal's seaward ends at
	# y = dam.y, x = c.x +/- 610.
	var back: Array = []
	for tc: Dictionary in L.town_canals:
		if tc.get("town", "") == "zijlmonde" and tc.get("front_canal", false):
			back.append(tc["points"] as PackedVector2Array)
	r.check(back.size() >= 1, "Zijlmonde has a canal behind its waterfront (%d runs)" % back.size())
	if back.is_empty():
		# Without the back canal the rest cannot be measured; the check above
		# has already failed, which is the point (removing it breaks the band).
		back.append(PackedVector2Array([Vector2(7650, 0), Vector2(7651, 0)]))
	# The nearest point on any back-canal run to p, and its distance.
	var near_canal := func(p: Vector2) -> float:
		var best := INF
		for ln: PackedVector2Array in back:
			for i in ln.size() - 1:
				var a2 := ln[i]
				var b2 := ln[i + 1]
				var t := clampf((p - a2).dot(b2 - a2) / maxf((b2 - a2).length_squared(), 1e-6), 0.0, 1.0)
				best = minf(best, p.distance_to(a2 + (b2 - a2) * t))
		return best
	# (a) Real carved water behind the waterfront. Sample a tile over the
	# middle of one back-canal run; RegionGround carves every town_canals
	# entry as F_QUAY water, so BED (water) and QUAY cells appear along it.
	var bn := 160
	var bh := PackedFloat32Array(); bh.resize(bn * bn)
	var bg := PackedByteArray(); bg.resize(bn * bn)
	var bw := PackedFloat32Array(); bw.resize(bn * bn)
	var mid: Vector2 = (back[0] as PackedVector2Array)[(back[0] as PackedVector2Array).size() / 2]
	g.fill(int(mid.x) - bn / 2, int(mid.y) - bn / 2, bn, bh, bg, bw)
	var bed := 0
	var bquay := 0
	for k in bn * bn:
		if bg[k] == RegionGround.BED:
			bed += 1
		elif bg[k] == RegionGround.QUAY:
			bquay += 1
	# Game values: a carved canal 20 m wide with its quays leaves hundreds
	# of each kind of cell in a 160 m tile over it. 400/400 clears that with
	# room, and is zero without the canal (no water is carved there). No
	# source fixes a figure.
	r.check(bed > 400 and bquay > 400, "carved canal water behind Zijlmonde's waterfront (%d water cells, %d quay cells over its line)" % [bed, bquay])
	# (b)/(c) Frontage mostly warehouses, on both sides of the canal. Count
	# the houses and warehouses within 60 m of the back-canal line, in the
	# waterfront band (dike front to just past the inland row), split by
	# which side of the canal's own line they stand on.
	var zwh := 0
	var zho := 0
	var sea_side := 0
	var town_side := 0
	for h2: Dictionary in (by["house"] + by.get("warehouse", [])):
		if h2.get("town", "") != "zijlmonde":
			continue
		var hp: Vector2 = h2["pos"]
		var sy := L.shore_y(hp.x)
		if sy <= 0.0 or hp.y <= sy + 45.0 or hp.y >= sy + 140.0 or absf(hp.x - 7650.0) >= 900.0:
			continue
		if near_canal.call(hp) >= 60.0:
			continue
		if h2["kind"] == "warehouse":
			zwh += 1
		else:
			zho += 1
		if hp.y < sy + 45.0 + RegionLayout.FRONT_INLAND:
			sea_side += 1
		else:
			town_side += 1
	var zband := zwh + zho
	# A count threshold that fails to nothing if the back canal is removed
	# (no canal line to stand along): 90 is a game value, well below the
	# ~137 built here and far above the 0 with the canal gone. No source
	# fixes a count.
	r.check(zband > 90, "the waterfront back canal is built up: %d houses and warehouses along it (of which %d warehouses)" % [zband, zwh])
	# Mostly warehouses: the share of warehouses is high (set by the 0.7
	# game value in RegionSites). 0.5 is the floor for "mostly", a game
	# value; the share comes out around 0.6.
	r.check(zwh > zho and float(zwh) / maxf(zband, 1) > 0.5, "the back canal's frontage is mostly warehouses (%d of %d, %d%%)" % [zwh, zband, 100 * zwh / maxi(zband, 1)])
	# Buildings on both sides of the canal (the sea side and the town side).
	r.check(sea_side > 10 and town_side > 10, "the back canal is built up on both sides (%d on the sea side, %d on the town side)" % [sea_side, town_side])
	# The port: warehouses on the waterfront, by the Dam and on the outer
	# canal, the weigh house on the Dam, almshouse courts in both towns, the
	# palisade and ships in the harbour.
	var stores: Array = by.get("warehouse", [])
	var zs := stores.filter(func(x): return x["town"] == "zijlmonde").size()
	var front := 0
	for wh: Dictionary in stores:
		var wp: Vector2 = wh["pos"]
		if wh["town"] == "zijlmonde" and wp.y < L.shore_y(wp.x) + 60.0:
			front += 1
	r.check(zs > 150 and front > 30, "Zijlmonde's warehouses (%d), %d of them on the waterfront" % [zs, front])
	var hof := {}
	for hj: Dictionary in by.get("hofje", []):
		hof[hj["town"]] = hof.get(hj["town"], 0) + 1
	r.check(hof.get("zijlmonde", 0) >= 2 and hof.get("spaarnhem", 0) >= 2, "almshouse courts: %s" % hof)
	var waag: Array = by.get("waag", [])
	var th: Array = by.get("townhall", [])
	r.check(waag.size() == 1 and (waag[0]["pos"] as Vector2).distance_to(L.town_plan("zijlmonde")["c"]) < 80.0
		and not L.is_water(waag[0]["pos"]) and (waag[0]["pos"] as Vector2).distance_to(th[0]["pos"]) > 40.0,
		"the weigh house on the Dam, on dry ground, apart from the town hall")
	# The town board lives at Zijlmonde's town hall (the open start town).
	# RegionWorld resolves it by scanning sites.list for a townhall tagged
	# zijlmonde. Pin that here so a second town hall (Spaarnhem's) can't
	# silently move the board to a town that starts closed: replicate the
	# resolution and assert it lands on Zijlmonde's hall, and prove the
	# scoping matters by showing Spaarnhem's hall comes later in the list
	# (so an unscoped "last townhall wins" would pick the wrong one).
	var board_hall := {}
	for s: Dictionary in g.sites.list:
		if s["kind"] == "townhall" and s.get("town", "") == "zijlmonde":
			board_hall = s
	var zhall := th.filter(func(x): return x.get("town", "") == "zijlmonde")
	var shall := th.filter(func(x): return x.get("town", "") == "spaarnhem")
	r.check(not board_hall.is_empty() and zhall.size() == 1 and board_hall["pos"] == zhall[0]["pos"]
		and shall.size() >= 1 and th[th.size() - 1].get("town", "") != "zijlmonde",
		"the town board resolves to Zijlmonde's town hall, not Spaarnhem's (which comes later in the list)")
	var ships: Array = by.get("ship", [])
	var piles: Array = by.get("palisade", [])
	var dry := ships.filter(func(x): return not L.is_water(x["pos"])).size() + piles.filter(func(x): return not L.is_water(x["pos"])).size()
	r.check(ships.size() >= 12 and piles.size() > 150 and dry == 0, "the harbour: %d ships, %d m of palisade, all on the water" % [ships.size(), piles.size() * 6])
	var spans := 0
	for b: Dictionary in by.get("bridge", []):
		if Geometry2D.is_point_in_polygon(b["pos"], L.settlement("zijlmonde")["poly"]) and (b["scale"] as Vector3).z < 40.0:
			spans += 1
	r.check(spans >= 20, "bridges where Zijlmonde's cross streets meet its canals (%d)" % spans)


## A building's half width and half depth, from its model's size.
static func _half(h: Dictionary) -> Vector2:
	var sz: Vector3 = RegionModels.SIZES[h["kind"]]
	var sc: Vector3 = h["scale"]
	return Vector2(sz.x * sc.x, sz.z * sc.z) * 0.5


## Whether two houses' footprints overlap by more than tol (separating
## axes of the two rectangles, each shrunk by tol / 2).
func _boxes_cut(a: Dictionary, b: Dictionary, tol: float) -> bool:
	var axes: Array[Vector2] = []
	var boxes := []
	for h: Dictionary in [a, b]:
		var d: Vector2 = h["dir"]
		var e := _half(h) - Vector2(tol, tol) * 0.5
		boxes.append([h["pos"], d.orthogonal(), d, e])
		axes.append(d)
		axes.append(d.orthogonal())
	for ax: Vector2 in axes:
		var r := []
		for bx: Array in boxes:
			var c: float = (bx[0] as Vector2).dot(ax)
			var ext: float = absf((bx[1] as Vector2).dot(ax)) * (bx[3] as Vector2).x + absf((bx[2] as Vector2).dot(ax)) * (bx[3] as Vector2).y
			r.append([c - ext, c + ext])
		if r[0][1] <= r[1][0] or r[1][1] <= r[0][0]:
			return false
	return true


func _zones_and_routes(L: RegionLayout, g: RegionGround) -> void:
	print("region zones and routes")
	var z := RegionZones.new(L, g.sites)
	r.check(z.open_count() == 1 and z.is_open(L.zone_index("zijlmonde")), "only the start zone is open at first")
	r.check(z.contacts.size() == 5, "a contact for each zone but the start and the sketched south (%d)" % z.contacts.size())
	# Each contact lives somewhere you can reach before the zone they open.
	var reach_ok := true
	for c in z.contacts:
		var home := z.zone_at(c["pos"])
		if int(L.zones[home]["order"]) >= int(L.zones[c["zone"]]["order"]):
			reach_ok = false
			print("    ", c["name"], " lives in ", L.zones[home]["id"], " but opens ", c["id"])
	r.check(reach_ok, "every contact lives in a zone opened before theirs")
	var c0 := z.contact_for(L.zone_index("spaarnhem"))
	r.check(not z.talk(c0, 3.0)["opened"] and z.talk(c0, 10.0)["opened"] and z.is_open(L.zone_index("spaarnhem")),
		"a contact introduces you once your reputation is enough")
	var south := L.zone_index("south")
	r.check(z.why_closed(south, 99.0).contains("not built"), "the sketched south stays closed")
	# Routes: barges on water all the way, carts on dry land, each from
	# its place to the next zone's.
	var t := RegionTravel.new()
	t.setup(g, z, Career.new(), null)
	# A barge's sluices: shut, the gates meet mid-channel; open, the gates
	# and the drawbridge stand clear of the barge (2.7 m wide, 2.5 m high).
	var locks := 0
	var clear := true
	var meet := true
	for rt0 in t.routes:
		if rt0["kind"] != "barge":
			continue
		var pp: PackedVector3Array = rt0["path"]
		for st0: Dictionary in g.sites.list:
			if st0["kind"] != "sluice":
				continue
			var wl := INF
			for q0 in pp:
				if Vector2(q0.x, q0.z).distance_to(st0["pos"]) < 8.0:
					wl = q0.y
					break
			if wl == INF:
				continue
			locks += 1
			var top := wl - float(st0["y"]) + 2.6
			var sc0: Vector3 = st0["scale"]
			var shut := RegionProps.sluice_parts(sc0, 0.0)
			for i0 in 4:
				meet = meet and absf((shut[i0] * Vector3(1, 0, 0)).x) < 0.2
			for xf0: Transform3D in RegionProps.sluice_parts(sc0, 1.0):
				for k0 in 11:
					var q1 := xf0 * Vector3(k0 / 10.0, 0, 0)
					if absf(q1.x) < 1.7 and q1.y < top:
						clear = false
	r.check(locks >= 1 and meet and clear, "%d sluice on a barge route: gates meet shut, and open the barge passes clear" % locks)
	r.check(t.routes.size() == 5, "five barge and cart routes (%d)" % t.routes.size())
	for rt in t.routes:
		var path: PackedVector3Array = rt["path"]
		var wet := 0
		for i in range(0, path.size(), 10):
			var q := g.sample(path[i].x, path[i].z)
			if q.y != WorldData.NO_WATER and q.y > q.x:
				wet += 1
		var n := ceili(path.size() / 10.0)
		# Nothing moored or driven into the water in the way.
		var blocked := 0
		for h: Dictionary in g.sites.list:
			if not h["kind"] in ["ship", "palisade"]:
				continue
			var hp: Vector2 = h["pos"]
			for i in range(0, path.size(), 3):
				if Vector2(path[i].x, path[i].z).distance_to(hp) < (22.0 if h["kind"] == "ship" else 6.0):
					blocked += 1
					print("    in the way: %s at %s (path %s)" % [h["kind"], hp, path[i]])
					break
		r.check(blocked == 0, "%s: no ship or pile in the way (%d)" % [rt["name"], blocked])
		var ok: bool = (wet >= n * 0.9) if rt["kind"] == "barge" else (wet <= n * 0.1)
		var s0: Dictionary = rt["stops"][0]
		var s1: Dictionary = rt["stops"][1]
		var ends_ok: bool = (Vector2(s0["land"].x, s0["land"].z).distance_to(L.settlement(rt["from"])["pos"]) < 1200.0
			and Vector2(s1["land"].x, s1["land"].z).distance_to(L.settlement(rt["to"])["pos"]) < 1200.0)
		r.check(ok and ends_ok, "%s: %.1f km, %s, %s to %s" % [rt["name"], t.route_length(rt) / 1000.0,
			"on the water" if rt["kind"] == "barge" else "on land", s0["name"], s1["name"]])
		# Nowhere to step off inside a house.
		for st: Dictionary in [s0, s1]:
			var lp := Vector2(st["land"].x, st["land"].z)
			for h: Dictionary in g.sites.list:
				if not h["kind"] in ["house", "warehouse", "hofje", "waag", "townhall"] or (h["pos"] as Vector2).distance_to(lp) > 30.0:
					continue
				var hh := _half(h)
				var d: Vector2 = h["dir"]
				var off: Vector2 = lp - h["pos"]
				if absf(off.dot(d)) < hh.y + 0.5 and absf(off.dot(d.orthogonal())) < hh.x + 0.5:
					r.check(false, "%s's stop at %s is inside a %s" % [rt["name"], st["name"], h["kind"]])
	t.free()


func _water(L: RegionLayout, id: String) -> Dictionary:
	for wt in L.waters:
		if wt["id"] == id:
			return wt
	return {}


## The yards and gardens: every piece has its model and its note's sources;
## every commission finds its house, in its zone, and only opens to the
## reputation its zone asks; the board lists them.
func _gardens(L: RegionLayout, g: RegionGround) -> void:
	print("region gardens")
	var gd := RegionGarden.load_data()
	var pieces: Dictionary = gd.get("pieces", {})
	var srcs: Dictionary = gd.get("sources", {})
	var bad := []
	for t: String in RegionGarden.ORDER:
		var m := RegionModels.mesh(t)
		if not pieces.has(t) or m.get_aabb().size.is_equal_approx(Vector3(2, 2, 2)):
			bad.append(t)
		for sid: String in pieces.get(t, {}).get("sources", []):
			if not srcs.has(sid):
				bad.append("%s cites %s" % [t, sid])
	r.check(bad.is_empty() and pieces.size() == RegionGarden.ORDER.size(), "every garden piece has a model and its sources (%d pieces) %s" % [pieces.size(), bad])
	var garden := RegionGarden.new()
	garden.data = gd
	var work := RegionWork.new()
	work.setup(g, null, garden, null, [], RegionZones.new(L, g.sites).contacts.map(func(c): return c["pos"]))
	var checks := ["raised", "water_round", "count", "count_behind", "count_front", "length_behind", "trees_round", "avenue", "length_near", "near_water", "symmetry"]
	var ok: bool = work.jobs.size() == gd["commissions"].size()
	var sites := {}
	for id: String in work.jobs:
		var j: Dictionary = work.jobs[id]
		var def: Dictionary = j["def"]
		var s: Dictionary = g.sites.list[j["site"]]
		var zone: Dictionary = L.zones[j["zone"]]
		if not s["kind"] in def["kinds"] or zone["id"] != def["zone"] or sites.has(j["site"]) or float(def["reputation_needed"]) < float(zone.get("reputation", 0)):
			ok = false
			print("    ", id, " ", s["kind"], " in ", zone["id"])
		sites[j["site"]] = true
		for goal: Dictionary in def["goals"]:
			if not goal["check"] in checks:
				ok = false
				print("    ", id, " unknown check ", goal["check"])
		for sid: String in def.get("note_sources", []):
			if not srcs.has(sid):
				ok = false
	r.check(ok, "each commission finds its own house of the asked kind in its zone, and asks no less reputation than the zone (%d)" % work.jobs.size())
	var c := Career.new()
	var listed := c.commissions().filter(func(x): return x.get("region", false))
	var open_now := listed.filter(func(x): return not x["locked"]).size()
	r.check(listed.size() == work.jobs.size() and open_now == 3 and c.take_commission("buiten_lecht").is_empty()
		and c.take_commission("erf_amel").get("kind", "") == "garden",
		"the board lists the region's work; three small jobs are open to a newcomer (%d)" % open_now)
	var tf: Dictionary = gd.get("taste", {}).get("features", {})
	var tok := not tf.is_empty()
	for fid: String in tf:
		for sid: String in tf[fid].get("sources", []):
			tok = tok and srcs.has(sid)
	r.check(tok, "every garden taste feature rests on named sources (%d)" % tf.size())
	var bj: Dictionary = work.jobs["buiten_lecht"]
	var fj: Dictionary = work.jobs["erf_amel"]
	garden.place("broderie", work.to_world(bj, Vector2(-30, 25)), 0.0)
	garden.place("broderie", work.to_world(bj, Vector2(-30, -25)), 0.0)
	var c2 := Career.new()
	work.career = c2
	c2.year = 1663
	var early := work.fashion(bj)
	c2.year = 1685
	var late := work.fashion(bj)
	work.career = null
	r.check("broderie" in early.get("features", []) and float(early["effect"]) < 0.0 and float(late["effect"]) > 0.0
		and work.fashion(fj).is_empty(),
		"broderie reads as for princes in 1663 (%+.2f) and the latest thing by 1685 (%+.2f); the farmer doesn't care" % [float(early.get("effect", 0)), float(late.get("effect", 0))])
	garden.free()
	work.free()


## The region's Blender kit (tools/region_kit): the long house is used in
## place of its stand-in, fits the stand-in's footprint, faces the same way,
## and carries its colours (sRGB) and surface kinds (eighths) in the vertex
## colours; the three house fronts fit the house's footprint; past
## KIT_RANGE the stand-ins are drawn instead.
func _kit() -> void:
	print("region kit")
	var m := RegionModels.mesh("langhuis")
	var box := m.get_aabb()
	var size: Vector3 = RegionModels.SIZES["langhuis"]
	var cols: PackedColorArray = m.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var kinds := {}
	for c in cols:
		kinds[roundi(c.a * 8.0)] = true
	var verts0: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var roof := AABB()
	var first := true
	for i in verts0.size():
		if roundi(cols[i].a * 8.0) == 4:
			roof = AABB(verts0[i], Vector3.ZERO) if first else roof.expand(verts0[i])
			first = false
	r.check(RegionModels.has_kit("langhuis") and absf(roof.size.x - size.x) < 2.5 and absf(roof.size.z - size.z) < 2.0
		and box.position.y > -0.01 and kinds.has(8) and kinds.has(6) and kinds.has(4) and kinds.has(2) and kinds.has(3),
		"the long house comes from the kit, its roof %.1f x %.1f m, with brick, thatch, boards, glass and plain surfaces" % [roof.size.x, roof.size.z])
	r.check(box.size.x < size.x + 2.0 * RegionSites.YARD and box.size.z < size.z + 2.0 * RegionSites.YARD,
		"its yard things (bench, pump, milk rack, woodpile, fence) stay on the raised yard (%.1f x %.1f m)" % [box.size.x, box.size.z])
	# The door end (the brick front) is towards -Z, as the stand-in's.
	var front_z := INF
	var verts: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		if roundi(cols[i].a * 8.0) == 6 and verts[i].y > 1.0:
			front_z = minf(front_z, verts[i].z)
	r.check(front_z < -size.z * 0.45, "its brick front faces -Z, like the stand-in's (%.1f)" % front_z)
	var hs: Vector3 = RegionModels.SIZES["house"]
	var fits := true
	for v in ["house_a", "house_b", "house_c"]:
		var hb := RegionModels.mesh(v).get_aabb()
		fits = fits and RegionModels.has_kit(v) and absf(hb.size.x - hs.x) < 1.0 and absf(hb.size.z - hs.z) < 1.5
	r.check(fits and RegionModels.stand_in("house_b") == RegionModels.stand_in("house"),
		"three house fronts from the kit fit the house's footprint, and share one stand-in for distance")
	_kit_landmarks()


## Vertices of a kit mesh whose surface kind (eighths) is k.
func _verts_of(m: ArrayMesh, k: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := m.surface_get_arrays(0)
	var cols: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	for i in verts.size():
		if roundi(cols[i].a * 8.0) == k:
			out.append(verts[i])
	return out


func _aabb_of(pts: PackedVector3Array) -> AABB:
	var b := AABB(pts[0], Vector3.ZERO) if not pts.is_empty() else AABB()
	for p in pts:
		b = b.expand(p)
	return b


## The town hall, church, mill and stolp from the kit fit their stand-ins'
## footprints and face the same way; the mill's windshaft meets the sails'
## hub; the trees stand on the ground and carry leaves.
func _kit_landmarks() -> void:
	var th := RegionModels.mesh("townhall").get_aabb()
	var ts: Vector3 = RegionModels.SIZES["townhall"]
	var doors := _aabb_of(_verts_of(RegionModels.mesh("townhall"), 8))
	r.check(RegionModels.has_kit("townhall") and absf(th.size.x - ts.x) < 2.5 and absf(th.size.z - ts.z) < 5.0
		and th.end.y > 30.0 and th.end.y < 36.0 and th.position.y > -0.01,
		"the town hall from the kit: %.0f x %.0f m, its lantern at %.1f m" % [th.size.x, th.size.z, th.end.y])
	var ch := RegionModels.mesh("church")
	var slate := _aabb_of(_verts_of(ch, 1))
	var cs: Vector3 = RegionModels.SIZES["church"]
	r.check(RegionModels.has_kit("church") and absf(ch.get_aabb().size.x - cs.x) < 3.0 and ch.get_aabb().size.z < cs.z + 4.0
		and slate.end.y > 28.0 and slate.end.y < 33.0,
		"the church from the kit fits its footprint, its spire to %.1f m" % slate.end.y)
	# The tower (and its spire) is at the front, -Z, as the stand-in's.
	var spire_z := 0.0
	var top := -INF
	for v in _verts_of(ch, 1):
		if v.y > top:
			top = v.y
			spire_z = v.z
	r.check(spire_z < -9.0, "the church's tower stands at its front, -Z (%.1f)" % spire_z)
	var mb := RegionModels.mesh("mill_body")
	var iron := _aabb_of(_verts_of(mb, 8)).end
	var hub := RegionModels.sail_hub()
	var head := Vector3.ZERO
	var best := INF
	for v in _verts_of(mb, 8):
		if v.y > 12.5 and v.z < best:
			best = v.z
			head = v
	r.check(RegionModels.has_kit("mill_body") and absf(best - hub.z) < 0.6 and absf(head.y - hub.y) < 0.6,
		"the mill's windshaft comes out at the sails' hub (%.1f against %.1f)" % [best, hub.z])
	var sa := RegionModels.mesh("sails").get_aabb()
	r.check(RegionModels.has_kit("sails") and sa.size.x > 22.0 and sa.size.y > 22.0 and sa.size.z < 1.0
		and absf(sa.get_center().x) < 0.5 and absf(sa.get_center().y) < 0.5,
		"the sails from the kit turn about their hub, %.0f m across, flat across the shaft" % sa.size.x)
	var st := RegionModels.mesh("stolp")
	var sroof := _aabb_of(_verts_of(st, 4))
	var ss: Vector3 = RegionModels.SIZES["stolp"]
	var sbrick := _aabb_of(_verts_of(st, 6))
	r.check(RegionModels.has_kit("stolp") and absf(sroof.size.x - ss.x) < 2.5 and absf(sroof.size.z - ss.z) < 2.5
		and sroof.end.y > 12.0 and sbrick.position.z < -ss.z * 0.48,
		"the stolp from the kit: a %.0f m pyramid of thatch to %.1f m, its brick front to -Z" % [sroof.size.x, sroof.end.y])
	var trees_ok := true
	for t in ["tree", "fir", "avenue_tree", "fruit_tree", "willow"]:
		var tm := RegionModels.mesh(t)
		var leaves := _verts_of(tm, 0)
		var tb := tm.get_aabb()
		if not RegionModels.has_kit(t) or leaves.is_empty() or tb.position.y < -0.01 or tb.position.y > 0.01:
			trees_ok = false
			print("    ", t, " ", tb)
	r.check(trees_ok, "five trees from the kit stand on the ground with leaves")
	# The other farm types and houses fit their footprints, their fronts
	# (door, gable or the hall's big doors) towards -Z.
	var fits := []
	for kind in ["riverfarm", "geest_farm", "hallehuis", "cottage", "buitenplaats"]:
		var km := RegionModels.mesh(kind)
		var sz: Vector3 = RegionModels.SIZES[kind]
		var walls := _aabb_of(_verts_of(km, 6))
		var front := INF
		for v in _verts_of(km, 2) + _verts_of(km, 8):
			if v.y > 0.5 and v.y < 2.5 and absf(v.x) < 2.0:
				front = minf(front, v.z)
		var ok := (RegionModels.has_kit(kind) and absf(walls.size.x - sz.x) < 2.5 and absf(walls.size.z - sz.z) < 3.0
			and front < -sz.z * 0.45 and km.get_aabb().position.y > -0.01)
		if not ok:
			print("    ", kind, " walls ", walls, " front ", front)
		fits.append(ok)
	r.check(not false in fits, "river farm, geest farm, hall house, cottage and country house from the kit fit their footprints, fronts to -Z")
	var gt := RegionModels.mesh("town_gate")
	# The passage is clear down the middle, its sides where the collision is.
	var in_way := 0
	for v in _verts_of(gt, 6):
		if absf(v.x) < 1.9 and v.y > 0.1 and v.y < 4.3:
			in_way += 1
	r.check(RegionModels.has_kit("town_gate") and in_way == 0 and gt.get_aabb().size.z < 9.0,
		"the town gate from the kit has a clear passage through it")
	var tw := RegionModels.mesh("tower").get_aabb()
	r.check(RegionModels.has_kit("tower") and tw.end.y > 44.0 and tw.end.y < 50.0 and tw.size.x < 10.0,
		"the town's great tower from the kit rises to %.1f m" % tw.end.y)


## Drainage mills at the density the sources give (docs/HANDOFF.md): a
## drained lake about 145-165 ha a mill in one gang at one corner
## (Beemster, Starnmeer); a peat polder about 200-400 ha a mill at its
## outlet on the boezem (Delfland).
func _mill_density(L: RegionLayout) -> void:
	var wijde: Array = L.mills.filter(func(m): return m.get("polder", "") == "wijde")
	var wp := L._wijde_poly
	var area := 0.0
	for i in wp.size():
		var a := wp[i]
		var b := wp[(i + 1) % wp.size()]
		area += a.x * b.y - b.x * a.y
	var wha := absf(area) * 0.5 / 10000.0
	var spread := 0.0
	for m in wijde:
		for o in wijde:
			spread = maxf(spread, (m["pos"] as Vector2).distance_to(o["pos"]))
	var per := wha / maxf(wijde.size(), 1)
	r.check(wijde.size() >= 2 and per >= 100.0 and per <= 200.0 and spread < 130.0,
		"the Wijde (%.0f ha) is kept dry by one gang: %d mills, %.0f ha a mill, within %.0f m" % [wha, wijde.size(), per, spread])
	var peat: Array = L.mills.filter(func(m): return str(m.get("polder", "")).begins_with("peat"))
	var bad := []
	var inland := 0
	for m in peat:
		var p: Vector2 = m["pos"]
		var ha: float = m["polder_ha"]
		if m.get("inland", false):
			inland += 1
		var near := INF
		for o in L.mills:
			if o != m:
				near = minf(near, p.distance_to(o["pos"]))
		if ha < 150.0 or ha > 450.0 or L.cover_at(p) != RegionLayout.Cover.PEAT or L._near_settlement(p, 100.0) or near < 200.0:
			bad.append("%s %.0f ha at %.0f,%.0f, %.0f m to the next mill" % [m["polder"], ha, p.x, p.y, near])
	var total := 0.0
	for m in peat:
		total += float(m["polder_ha"])
	r.check(peat.size() >= 8 and bad.is_empty() and inland <= 2,
		"the peat (%.0f ha) is drained by %d polder mills, %.0f ha a mill, each on its own polder's peat clear of villages (%d stand back from the water)%s" % [total, peat.size(), total / maxf(peat.size(), 1), inland, "" if bad.is_empty() else ": " + ", ".join(bad)])



## The peat polders lie below their boezem, and every river, canal,
## wetering and mere through the peat is held off them by a kade: walking
## out from the water, the land rises above the boezem before it falls to
## the fields, and no boezem water stands over land below it.
func _peat_below_boezem(L: RegionLayout, at: Callable) -> void:
	var lines: Array = []
	for wt: Dictionary in L.waters:
		var p: Array = RegionGround.CHANNELS.get(wt["id"], RegionGround.CHANNELS.get(wt["kind"], []))
		if p.is_empty() or float(p[1]) != RegionGround.BOEZEM:
			continue
		lines.append([wt["id"], wt["points"], float(p[0])])
	for lk: Dictionary in L.lakes:
		if not lk.get("drained", false):
			var lp: PackedVector2Array = (lk["poly"] as PackedVector2Array).duplicate()
			lp.append(lp[0])
			lines.append([lk["id"], lp, 0.0])
	var walks := 0
	var bad := []
	var fields := PackedFloat32Array()
	for ln in lines:
		var pts: PackedVector2Array = ln[1]
		var hw: float = ln[2]
		var along := 0.0
		for i in range(1, pts.size()):
			along += pts[i].distance_to(pts[i - 1])
			if along < 250.0:
				continue
			along = 0.0
			var c := (pts[i] + pts[i - 1]) * 0.5
			var nrm := (pts[i] - pts[i - 1]).normalized().orthogonal()
			for side in [-1.0, 1.0]:
				var out: Vector2 = nrm * side
				# Only where peat lies beyond the bank, clear of anything else.
				var ok := true
				for dd in [hw + 40.0, hw + 70.0]:
					if L.cover_at(c + out * dd) != RegionLayout.Cover.PEAT:
						ok = false
				if not ok:
					continue
				walks += 1
				var crest := -INF
				var flooded := false
				var dry_run := 0
				for dd in range(int(hw) - 2, int(hw) + 70):
					var q: Vector3 = at.call(c.x + out.x * dd, c.y + out.y * dd)
					var wet: bool = q.y != WorldData.NO_WATER and q.y > q.x
					# Past the water's edge once 4 m in a row are dry (a reed
					# bar in the shallows is not the bank).
					if dry_run < 4:
						dry_run = 0 if wet else dry_run + 1
						if dry_run < 4:
							continue
					crest = maxf(crest, q.x)
					# Boezem water on the polder side of the kade, standing on
					# land (a bay of the same mere beyond a spit is not).
					# (the plan's water cells are 16 m; a channel's own water
					# may reach a few metres past them).
					var land := true
					for o in [Vector2.ZERO, Vector2(16, 0), Vector2(-16, 0), Vector2(0, 16), Vector2(0, -16)]:
						if L.cover_at(c + out * dd + o) in RegionLayout.WATER_COVERS:
							land = false
					if wet and land and q.y > RegionGround.BOEZEM - 0.1 and dd > hw + 6:
						flooded = true
				var field: Vector3 = at.call(c.x + out.x * (hw + 70.0), c.y + out.y * (hw + 70.0))
				fields.append(field.x)
				if crest < RegionGround.BOEZEM + 0.2 or flooded:
					bad.append("%s at %.0f,%.0f (crest %.2f%s)" % [ln[0], c.x, c.y, crest, ", flooded" if flooded else ""])
	var mean := 0.0
	for f in fields:
		mean += f
	mean /= maxf(fields.size(), 1)
	r.check(fields.size() > 30 and mean < RegionGround.BOEZEM - 0.25,
		"the peat polders lie below their boezem (fields %.2f m on average beside %d walks, boezem %.1f)" % [mean, fields.size(), RegionGround.BOEZEM])
	r.check(walks > 30 and bad.is_empty(),
		"every boezem water through the peat is held off the polder by a kade (%d walks)%s" % [walks, "" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 8)) + (" and %d more" % (bad.size() - 8) if bad.size() > 8 else "")])


## The Wijde's gang steps the water up stage by stage: the tocht at the
## polder ditches' level, then each basin higher, then the race at the
## boezem. Each water stands where it is drawn, its kades hold it on both
## sides, and a mill stands between each pair of waters.
func _wijde_gang_waters(L: RegionLayout, at: Callable) -> void:
	var gw: Array = L.gang_waters
	var mills: Array = L.mills.filter(func(m): return m.get("polder", "") == "wijde")
	var bad := []
	var last := -INF
	for i in gw.size():
		var w: Dictionary = gw[i]
		var pts: PackedVector2Array = w["points"]
		var mid := pts[pts.size() / 2]
		var lv: float = w["level"]
		if lv <= last:
			bad.append("%s %d not above the one before (%.2f)" % [w["kind"], i, lv])
		last = lv
		var q: Vector3 = at.call(mid.x, mid.y)
		if not is_equal_approx(q.y, lv) or q.y - q.x < 0.8:
			bad.append("%s %d: water %.2f over %.2f, not %.2f" % [w["kind"], i, q.y, q.x, lv])
		var nrm := (pts[pts.size() - 1] - pts[0]).normalized().orthogonal()
		for side in [-1.0, 1.0]:
			var off: float = float(w["hw"]) + 2.0
			var k: Vector3 = at.call(mid.x + nrm.x * off * side, mid.y + nrm.y * off * side)
			if k.x < lv + 0.2:
				bad.append("%s %d's kade at %.2f under its water %.2f" % [w["kind"], i, k.x, lv])
		# A mill between this water's end and the next water's start.
		if i + 1 < gw.size():
			var a := pts[pts.size() - 1]
			var b: Vector2 = (gw[i + 1]["points"] as PackedVector2Array)[0]
			var has := false
			for m in mills:
				var mp: Vector2 = m["pos"]
				if mp.distance_to(a) < 12.0 and mp.distance_to(b) < 12.0:
					has = true
			if not has:
				bad.append("no mill between %s %d and the next" % [w["kind"], i])
	# The race's mouth is open into the ringvaart.
	var race: PackedVector2Array = gw[gw.size() - 1]["points"]
	# (from 40 m up: the ring dike's road crosses it on a culvert at 64 m)
	var rgap := _open_mouth(L, at, race[0], race[race.size() - 1], 40)
	if rgap != "":
		bad.append("the race " + rgap)
	# The second basin stands above the polder floor beside it.
	var b2: PackedVector2Array = gw[2]["points"]
	var bn := (b2[b2.size() - 1] - b2[0]).normalized().orthogonal()
	var floor_q: Vector3 = at.call(b2[b2.size() / 2].x + bn.x * 30.0, b2[b2.size() / 2].y + bn.y * 30.0)
	r.check(gw.size() == 4 and mills.size() == 3 and bad.is_empty() and floor_q.x < float(gw[2]["level"]) - 1.5,
		"the Wijde's gang lifts the water in stages (%s), each basin on its kades, a mill between each pair; the upper basin stands %.1f m above the polder floor%s" % [
			", ".join(gw.map(func(w): return "%s %.2f" % [w["kind"], w["level"]])), float(gw[2]["level"]) - floor_q.x, "" if bad.is_empty() else ": " + ", ".join(bad)])


## A mill standing back from the boezem lets its water out by a molensloot
## at the boezem's level, on kades over the sunken peat, that reaches the
## boezem water.
func _molensloten(L: RegionLayout, at: Callable) -> void:
	var inland: Array = L.mills.filter(func(m): return m.get("inland", false))
	var bad := []
	var total := 0.0
	for m in inland:
		var mp: Vector2 = m["pos"]
		var mine: Dictionary = {}
		for mw: Dictionary in L.mill_waters:
			if (mw["points"] as PackedVector2Array)[0].distance_to(mp) < 10.0:
				mine = mw
		if mine.is_empty():
			bad.append("no molensloot from the mill at %.0f,%.0f" % [mp.x, mp.y])
			continue
		var pts: PackedVector2Array = mine["points"]
		var a := pts[0]
		var b := pts[pts.size() - 1]
		total += a.distance_to(b)
		var nrm := (b - a).normalized().orthogonal()
		var hw: float = mine["hw"]
		var n := int(a.distance_to(b) / 40.0)
		for i in range(1, n):
			var c := a.lerp(b, float(i) / n)
			var q: Vector3 = at.call(c.x, c.y)
			if not is_equal_approx(q.y, RegionGround.BOEZEM) or q.y <= q.x:
				bad.append("dry or off the boezem at %.0f,%.0f (%.2f over %.2f)" % [c.x, c.y, q.y, q.x])
			for side in [-1.0, 1.0]:
				var k: Vector3 = at.call(c.x + nrm.x * (hw + 2.0) * side, c.y + nrm.y * (hw + 2.0) * side)
				if k.x < RegionGround.BOEZEM + 0.2:
					bad.append("kade low at %.0f,%.0f (%.2f)" % [c.x, c.y, k.x])
		# Its mouth is open: water all the way, metre by metre, from 60 m
		# up the sloot into the boezem water.
		var gap := _open_mouth(L, at, a, b)
		if gap != "":
			bad.append("the molensloot from %.0f,%.0f %s" % [mp.x, mp.y, gap])
	r.check(bad.is_empty(),
		"each mill standing back from the boezem lets out by a molensloot on kades (%d, %.0f m)%s" % [inland.size(), total, "" if bad.is_empty() else ": " + ", ".join(bad.slice(0, 6))])


## Walks from `back` m up a channel (a to b) through its end and on, metre by
## metre, until it is out in mapped water: "" if the water is unbroken,
## else where it is cut off.
func _open_mouth(L: RegionLayout, at: Callable, a: Vector2, b: Vector2, back := 60) -> String:
	var dir := (b - a).normalized()
	for dd in range(-back, 60):
		var p := b + dir * dd
		if dd > 0 and L.cover_at(p) in [RegionLayout.Cover.RIVER, RegionLayout.Cover.CANAL, RegionLayout.Cover.LAKE]:
			var q0: Vector3 = at.call(p.x, p.y)
			if q0.y != WorldData.NO_WATER and q0.y > q0.x:
				return ""
		var q: Vector3 = at.call(p.x, p.y)
		if q.y == WorldData.NO_WATER or q.y <= q.x:
			return "is shut at its mouth, %d m from its end (ground %.2f)" % [dd, q.x]
	return "never reaches the boezem water"


## A chunk built on a worker from a TerrainSnapshot must come out exactly as
## one built on the main thread from the world: the ground mesh, collision
## heights, water and plants, on edited ground and beside a locked footprint
## too. One is built through WorkerThreadPool. And an edit made while a build
## is out marks it stale (its serial no longer matches).
func _threaded_chunks(t: TerrainWorld, farm: Vector2) -> void:
	var veg := Vegetation.new()
	veg.terrain = t
	veg.min_height = -20.0
	veg.tufts = true
	veg.grass_per_chunk = 500
	veg.reeds_per_chunk = 500
	veg.flowers_per_chunk = 220
	var cs := t.chunk_cells * TerrainWorld.CELL_SIZE
	var dug := Vector2i(floori((farm.x + 6) / cs), floori((farm.y + 6) / cs))
	t.apply_brush(TerrainWorld.Op.DIG, Vector3(farm.x + 6, 0, farm.y + 6), 3.0, 0.4, 0.0)
	var dug_ok := t.edit_depth_at(farm.x + 6, farm.y + 6) > 0.05
	var locked := dug + Vector2i(3, 0)
	t.lock_rect(Rect2(locked.x * cs + 4, locked.y * cs + 4, 12, 9))
	# A chunk with water: walk out from the dug one until one has some.
	var wet := Vector2i(-1, -1)
	var c0 := dug + Vector2i(0, 2)
	for k in 81:
		var c := dug + Vector2i(k % 9 - 4, k / 9 - 4)
		if not (TerrainChunk.compute(t, c)["water"] as PackedVector3Array).is_empty():
			wet = c
			break
	var same := true
	var why := ""
	var waters := 0
	var plants := 0
	for c: Vector2i in [dug, locked, wet, c0]:
		var snap := TerrainSnapshot.new(t, c)
		snap.make_bases()
		var a := TerrainChunk.compute(t, c)
		var b := TerrainChunk.compute(snap, c)
		for key in a:
			if a[key] != b[key]:
				same = false
				why += " %s:%s" % [c, key]
		var va := veg.compute_chunk(t, c)
		var vb := veg.compute_chunk(snap, c)
		for key in ["grass", "trees", "reeds", "flowers"]:
			if va[key] != vb[key]:
				same = false
				why += " %s:%s" % [c, key]
			plants += (va[key] as Array).size()
		waters += (a["water"] as PackedVector3Array).size()
	r.check(same and dug_ok and wet.x >= 0 and waters > 0 and plants > 0,
		"a chunk built from a snapshot matches one built from the world (edited, locked, wet; %d water verts, %d plants)%s" % [waters, plants, why])
	# Through the worker pool, as streaming does.
	var job := TerrainSnapshot.new(t, wet)
	var id := WorkerThreadPool.add_task(TerrainWorld._run_job.bind(job, [veg]))
	WorkerThreadPool.wait_for_task_completion(id)
	var direct := TerrainChunk.compute(t, wet)
	r.check(not job.result.is_empty() and job.result["chunk"]["verts"] == direct["verts"] and job.result["chunk"]["water"] == direct["water"]
		and job.result[0]["reeds"] == veg.compute_chunk(t, wet)["reeds"], "a chunk built on a worker thread matches")
	var stale := TerrainSnapshot.new(t, dug)
	t.apply_brush(TerrainWorld.Op.DIG, Vector3(farm.x + 6, 0, farm.y + 6), 2.0, 0.3, 0.0)
	r.check(stale.serial != t.chunk_serial(dug), "an edit while a chunk is being built marks that build stale")
	t.unlock_all_rects()
	veg.free()


## The old cores' canal houses as whole houses: every one generated from its
## plot passes build mode's rules, has its two stairs, and its front follows
## the district's taste as the years pass (faster where the player's work has
## moved the district on).
## The clients at canal houses of the old cores: placed, their houses
## generated like their neighbours, each with work to do, offered a few at
## a time.
func _canal_clients(g: RegionGround) -> void:
	print("clients on the canals")
	var career := Career.new()
	var st := StreetHouses.new(career.taste, career.kit)
	var base := st.address_houses(g.sites)
	var placed := 0
	var wrong := []
	var todo := []
	for id: String in career.clients:
		var c: Dictionary = career.clients[id]
		if not c.has("street_house"):
			continue
		var site := g.sites.address(id)
		var hd: HouseData = base.get(id)
		if site.is_empty() or hd == null or site.get("town", "") != c["street_house"]["town"] or st.type_for(hd.width) != c["street_house"]["type"]:
			wrong.append(id)
			continue
		placed += 1
		var res := RenovationJudge.judge(hd, c, 0.0, career.taste, 1663.0)
		var open := []
		for gl: Dictionary in res["goals"]:
			if not gl["done"] and gl["id"] != "way_through":
				open.append(gl["id"])
		todo.append("%s: %s" % [id, ", ".join(open)])
		if open.is_empty():
			wrong.append(id + " (nothing to do)")
	r.check(placed >= 5 and wrong.is_empty(), "%d clients live in canal houses of their kind, each with work to do (%s; wrong: %s)" % [placed, "; ".join(todo), str(wrong)])
	# Offers: a few at a time, by reputation and year.
	var ids := career.commissions().map(func(c): return c["id"])
	var open_now := career.street_offers().map(func(c): return c["id"])
	r.check("weduwe_pieters" in ids and "kuiper_brouwer" in ids and not "de_coster" in ids and open_now.size() <= Career.OPEN_AT_ONCE,
		"in 1663 the first canal clients ask on the board (%s)" % str(open_now))
	career.year = 1667
	career.done.append_array(["weduwe_pieters", "kuiper_brouwer"])
	open_now = career.street_offers().map(func(c): return c["id"])
	r.check("de_coster" in open_now and open_now.size() <= Career.OPEN_AT_ONCE, "years and jobs on, others come forward (%s)" % str(open_now))
	# Build mode works on a copy: the house before any work stays as it was.
	career.base_houses = base
	var h := career.house_at("weduwe_pieters")
	h.facade["gable"] = "klokgevel"
	r.check(career.client_at("weduwe_pieters") == "weduwe_pieters" and (base["weduwe_pieters"] as HouseData).facade["gable"] != "klokgevel",
		"a client's house is found by its address, and working on it leaves the original alone")


func _street(g: RegionGround) -> void:
	print("the old cores' streets")
	var taste := Taste.load_file()
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/building_1660.json"))
	var st := StreetHouses.new(taste, kit)
	st.setup(g.sites)
	var types := {}
	for h in st.houses:
		types[h["type"]] = types.get(h["type"], 0) + 1
	r.check(st.houses.size() > 200 and types.size() == 3, "the old cores' canals hold %d houses of three types (%s)" % [st.houses.size(), str(types)])
	var dropped := 0
	var bad := []
	var no_stairs := 0
	var t0 := Time.get_ticks_usec()
	for h in st.houses:
		var hd := st.house_data(h)
		dropped += st.last_dropped
		if st.last_dropped > 0 and bad.size() < 4:
			bad.append("%s %s %.2fx%.2f" % [h["id"], h["type"], h["width"], h["depth"]])
		var stairs := 0
		for f in hd.fixtures:
			stairs += 1 if hd.fixture_type(f).get("stair", false) else 0
		no_stairs += 1 if stairs < 2 else 0
	var ms := (Time.get_ticks_usec() - t0) / 1000.0 / st.houses.size()
	r.check(dropped == 0 and no_stairs == 0, "every one is a house build mode accepts, stairs to the attic and all (%d refused, %d short of stairs: %s)" % [dropped, no_stairs, str(bad)])
	r.check(ms < 20.0, "and a house is made in %.1f ms" % ms)
	var gables := _gable_count(st)
	r.check(gables.get("trapgevel", 0) > st.houses.size() / 2 and gables.get("halsgevel", 0) > 0,
		"in 1663 stepped gables still line most of the canals, a few neck gables among them (%s)" % str(gables))
	var saved := st.fronts_dict()
	var n := st.drift(1663, 1683, {})
	var later := _gable_count(st)
	r.check(n > 0 and later.get("trapgevel", 0) < gables.get("trapgevel", 0) and later.get("trapgevel", 0) > 0,
		"twenty years on, owners have brought %d fronts up to date and fewer stepped gables are left (%s)" % [n, str(later)])
	var back := StreetHouses.new(taste, kit)
	back.setup(g.sites)
	back.apply_fronts(st.fronts_dict())
	var same := true
	for h in st.houses:
		same = same and back.get_house(h["id"])["front"] == h["front"]
	r.check(same and saved.is_empty(), "the fronts are saved by what changed, and come back the same")
	var led := StreetHouses.new(taste, kit)
	led.setup(g.sites)
	var m := led.drift(1663, 1683, {"oude_kade": 2.0, "spaarnhem_markt": 2.0})
	r.check(m > n, "where the player's work has moved the districts on, more fronts follow (%d against %d)" % [m, n])


func _gable_count(st: StreetHouses) -> Dictionary:
	var out := {}
	for h in st.houses:
		var gb: String = h["front"]["gable"]
		out[gb] = out.get(gb, 0) + 1
	return out
