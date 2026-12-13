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
	var tv: PackedVector2Array = _water(L, "trekvaart")["points"]
	r.check(tv[0].distance_to(s["pos"]) < 400.0 and Geometry2D.is_point_in_polygon(tv[-1], z["poly"]), "the trekvaart joins Spaarnhem and Zijlmonde")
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


func _water(L: RegionLayout, id: String) -> Dictionary:
	for wt in L.waters:
		if wt["id"] == id:
			return wt
	return {}
