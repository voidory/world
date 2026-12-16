class_name RegionLayout
extends RefCounted
## The layout of a whole region (data/region_holland.json): where the sea,
## dunes, peat, lakes, rivers, towns, villages, roads, field patterns and
## farms are, and which unlock zone each place belongs to. A coarse plan
## (16 m cells plus vector features), deterministic for a seed; the 3D
## terrain is to be built from it chunk by chunk.
##
## Coordinates are metres: x east, y south (north is y = 0, the top of the
## map). Heights are metres above mean sea level.
##
## The land runs in bands from the North Sea (west) inland (east):
## beach and dunes, the old dune ridges (geest), the peat with its lakes,
## the river Lecht with its levees and basins, then the sand. An inland
## sea (the Binnenzee) runs along the north edge, and the towns sit where
## the waters meet it. The field patterns follow the sources in the data:
## cope strips at right angles to the peat streams, a ruled grid in the
## drained lake.

enum Cover { SEA, INLAND_SEA, BEACH, DUNE, DUNE_VALLEY, GEEST, PEAT, LAKE, DRAINED, RIVER,
	CANAL, FLOODPLAIN, LEVEE, BASIN, HEATH, WOOD, ES, TOWN, VILLAGE, MARSH, CLAY }

const WATER_COVERS := [Cover.SEA, Cover.INLAND_SEA, Cover.LAKE, Cover.RIVER, Cover.CANAL]

var data: Dictionary
var seed_value := 1663
var size := Vector2(16000, 8000)
var cell := 16.0
var w := 0
var h := 0

## Rasters, w * h, row-major from the north-west corner.
var cover := PackedByteArray()
var height := PackedFloat32Array()
var zone := PackedByteArray()
var parcel := PackedInt32Array()

## Vector features.
## waters: {id, name, kind (river|canal|ringvaart), points, width}
var waters: Array = []
## lakes: {id, name, poly, drained}
var lakes: Array = []
## roads: {kind (dike|road|towpath|track|grid), points}
var roads: Array = []
## parcels: {id, kind (cope|drained|river_strip), poly, base: Vector2, dir: Vector2}
var parcels: Array = []
## farms: {pos, dir, type, zone}
var farms: Array = []
## settlements: {id, name, kind (town|lint|polder|geest|fishing|river|brink), pos, poly, zone}
var settlements: Array = []
## canals inside towns, drawn on the map: {town, points, k (its ring in the plan)}
var town_canals: Array = []
## Town plans: rings (canals and streets) round a centre, cut by straight
## cross streets: {town, c, r0: Vector2, step: Vector2 (ring k's radii are
## r0 + step * k), a0, a1 (the arc's angles), rings: [k], radials: [a]}
var town_plans: Array = []
## Streets inside the towns: {town, points, hw, ring (k, or none on a cross
## street), radial (a, on a cross street)}
var town_streets: Array = []
## mills: {pos, kind}
var mills: Array = []
## zones from the data, in unlock order: {id, name, order, reputation, ...}
var zones: Array = []

var _rng := RandomNumberGenerator.new()
var _n: Array[FastNoiseLite] = []
var _wijde_poly := PackedVector2Array()
var _grootmeer := PackedVector2Array()
var _lecht_x := PackedFloat32Array()  ## the Lecht's x per cell row
var _amel := PackedVector2Array()
var _breede_y := PackedFloat32Array()  ## the great river's centre per cell column
## Where the Dutch side's own land stops: south of this the great river's
## band takes over (the leeway where the two sides' terrain meets).
var north_h := 7200.0
## Half width of the great river's land (floodplain, levees, basins).
const BAND := 1300.0
## The 1648 border between the Republic and the Spanish Netherlands.
var border := PackedVector2Array()


static func load_file(path := "res://data/region_holland.json") -> RegionLayout:
	var r := RegionLayout.new()
	r.data = JSON.parse_string(FileAccess.get_file_as_string(path))
	r.seed_value = int(r.data.get("seed", 1663))
	var s: Array = r.data.get("size_m", [16000, 8000])
	r.size = Vector2(float(s[0]), float(s[1]))
	r.cell = float(r.data.get("cell_m", 16))
	return r


## Build everything. Takes a few seconds.
func generate() -> void:
	_rng.seed = seed_value
	_n.clear()
	for i in 12:
		var f := FastNoiseLite.new()
		f.seed = seed_value * 31 + i
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = 1.0
		_n.append(f)
	w = int(size.x / cell)
	h = int(size.y / cell)
	cover.resize(w * h)
	height.resize(w * h)
	zone.resize(w * h)
	parcel.resize(w * h)
	parcel.fill(-1)
	zones = (data.get("zones", []) as Array).duplicate(true)
	zones.sort_custom(func(a, b): return int(a["order"]) < int(b["order"]))
	waters.clear()
	lakes.clear()
	roads.clear()
	parcels.clear()
	farms.clear()
	settlements.clear()
	town_canals.clear()
	town_plans.clear()
	town_streets.clear()
	mills.clear()
	gang_waters.clear()
	mill_waters.clear()
	_breede_line()
	_lecht_line()
	_base_cover()
	_lakes()
	_rivers()
	_south()
	_towns()
	_cope_strips()
	_drained_grid()
	_sand()
	_villages()
	_roads()
	_farms()
	_peat_mills()
	_heights()
	_peat_kades()
	_zones()


# -- bands --------------------------------------------------------------------------------

## A smooth 1D noise in -1..1 with a wavelength in metres.
func _n1(i: int, t: float, wavelength: float) -> float:
	return _n[i].get_noise_1d(t / wavelength)


func _n2(i: int, p: Vector2, wavelength: float) -> float:
	return _n[i].get_noise_2d(p.x / wavelength, p.y / wavelength)


func coast_x(y: float) -> float:
	return 700.0 + 160.0 * _n1(0, y, 2500.0)


func dune_end(y: float) -> float:
	return coast_x(y) + 1350.0 + 260.0 * _n1(1, y, 1800.0)


func geest_end(y: float) -> float:
	return dune_end(y) + 1250.0 + 300.0 * _n1(2, y, 2200.0)


## The barge along the Binnenzee keeps this far off the shore (RegionTravel);
## the harbour's ships and palisade keep out of its way (RegionSites).
const BARGE_OFF := 90.0


## The Binnenzee's south shore at x, or -1 where there is no inland sea.
func shore_y(x: float) -> float:
	var x0 := 4100.0
	var x1 := 14300.0
	if x < x0 or x > x1:
		return -1.0
	var ramp := minf(smoothstep(x0, x0 + 700.0, x), 1.0 - smoothstep(x1 - 900.0, x1, x))
	# Along Zijlmonde's waterfront the small bays are gone: a port's front
	# was built out and straightened, level with the shore at the Amel's
	# mouth (zijlmonde_site's x), which stays where it was.
	var built := 0.85 * (1.0 - smoothstep(900.0, 1400.0, absf(x - 7650.0)))
	var bay := lerpf(_n1(4, x, 500.0), _n1(4, 7650.0, 500.0), built)
	return ramp * (1050.0 + 280.0 * _n1(3, x, 1600.0) + 160.0 * bay)


func lecht_x(y: float) -> float:
	var r := clampi(int(y / cell), 0, h - 1)
	return _lecht_x[r]


## Where the peat ends and the river's land begins, and where the sand begins.
func peat_end(y: float) -> float:
	return lecht_x(y) - 1150.0 - 200.0 * _n1(5, y, 1500.0)


func sand_start(y: float) -> float:
	return lecht_x(y) + 950.0 + 300.0 * _n1(6, y, 1700.0)


## The great river (the Breede), west to the sea across the middle of the
## map: the leeway between the Dutch side and Brabant and Flanders.
func _breede_line() -> void:
	_breede_y.resize(w)
	for c in w:
		var x := (c + 0.5) * cell
		# Great lowland rivers meander in broad bends, not a near-straight line
		# (my own knowledge of the lower Rhine/Meuse delta; no source gives a
		# figure for this fictional river, so the amplitudes and wavelengths
		# below are chosen openly as game values). A long primary bend sets the
		# main wander; a shorter sine and a low-frequency noise term break the
		# pure-sine regularity so the course reads as a natural meander.
		_breede_y[c] = 9450.0 \
			+ 820.0 * sin(x / 2550.0 + 0.3) \
			+ 240.0 * sin(x / 1150.0 + 1.7) \
			+ 220.0 * _n1(8, x, 4200.0)


func breede_y(x: float) -> float:
	return _breede_y[clampi(int(x / cell), 0, w - 1)]


## Half width of the great river: wider towards its mouth.
func breede_half(x: float) -> float:
	return 120.0 + 160.0 * (1.0 - smoothstep(600.0, 5000.0, x))


## The Lecht leaves the great river and winds north to the Binnenzee: a meander on
## top of a slow drift, sampled once per row so the bands can follow it.
func _lecht_line() -> void:
	_lecht_x.resize(h)
	for r in h:
		var y := (r + 0.5) * cell
		_lecht_x[r] = 12100.0 + 420.0 * _n1(7, y, 2600.0) + 230.0 * sin(y / 420.0 + 1.3) * (0.6 + 0.4 * _n1(8, y, 1500.0))


func idx(cx: int, cy: int) -> int:
	return cy * w + cx


func cell_of(p: Vector2) -> Vector2i:
	return Vector2i(clampi(int(p.x / cell), 0, w - 1), clampi(int(p.y / cell), 0, h - 1))


func centre_of(cx: int, cy: int) -> Vector2:
	return Vector2((cx + 0.5) * cell, (cy + 0.5) * cell)


func cover_at(p: Vector2) -> int:
	var c := cell_of(p)
	return cover[idx(c.x, c.y)]


func is_water(p: Vector2) -> bool:
	return cover_at(p) in WATER_COVERS


func _base_cover() -> void:
	for cy in h:
		var y := (cy + 0.5) * cell
		var cx0 := coast_x(y)
		var de := dune_end(y)
		var ge := geest_end(y)
		var pe := peat_end(y)
		var ss := sand_start(y)
		var lx := lecht_x(y)
		for cx in w:
			var x := (cx + 0.5) * cell
			var p := Vector2(x, y)
			var c := Cover.PEAT
			var sy := shore_y(x)
			var dy := y - breede_y(x)
			if x < cx0:
				c = Cover.SEA
			elif absf(dy) < breede_half(x):
				c = Cover.RIVER
			elif absf(dy) < 560.0:
				c = Cover.FLOODPLAIN
			elif x < cx0 + 110.0:
				c = Cover.BEACH
			elif x < de:
				c = Cover.DUNE_VALLEY if _n2(9, p, 260.0) < -0.35 and x > cx0 + 450.0 else Cover.DUNE
			elif absf(dy) < 820.0 + 120.0 * _n2(10, p, 900.0):
				c = Cover.LEVEE
			elif absf(dy) < BAND:
				c = Cover.BASIN
			elif dy > 0.0:
				# The south: sea clay polders by the estuary, sand inland.
				c = Cover.CLAY if x < 5600.0 + 600.0 * _n1(9, y, 2000.0) else Cover.HEATH
			elif y < sy:
				c = Cover.INLAND_SEA
			elif y < sy + 70.0 and x > ge:
				c = Cover.MARSH
			elif x < ge:
				c = Cover.GEEST
			elif x < pe:
				c = Cover.PEAT
			elif x < ss:
				var d := absf(x - lx)
				c = Cover.FLOODPLAIN if d < 160.0 else (Cover.LEVEE if d < 520.0 + 120.0 * _n2(10, p, 900.0) else Cover.BASIN)
			else:
				c = Cover.HEATH
			cover[idx(cx, cy)] = c


# -- waters -------------------------------------------------------------------------------

## A blob outline: an ellipse with a noisy radius.
func _blob(c: Vector2, r: Vector2, noise_i: int, rough := 0.22, n := 72) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + rough * _n[noise_i].get_noise_2d(cos(a) * 1.6 + c.x * 0.001, sin(a) * 1.6 + c.y * 0.001)
		out.append(c + Vector2(cos(a) * r.x, sin(a) * r.y) * k)
	return out


## A blob whose long/short axes are turned to an angle (radians) rather than
## lying along x/y. Used to elongate a village along or across a river that
## itself runs at a slant. r.x is the radius along the turned axis, r.y across;
## the outline keeps the same per-centre noise as _blob (sampled at c).
func _blob_rot(c: Vector2, r: Vector2, ang: float, noise_i: int, rough := 0.22, n := 72) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		var k := 1.0 + rough * _n[noise_i].get_noise_2d(cos(a) * 1.6 + c.x * 0.001, sin(a) * 1.6 + c.y * 0.001)
		out.append(c + (Vector2(cos(a) * r.x, sin(a) * r.y) * k).rotated(ang))
	return out


func _fill_poly(poly: PackedVector2Array, value: int, only: Array = []) -> void:
	var bb := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		bb = bb.expand(p)
	var a := cell_of(bb.position)
	var b := cell_of(bb.end)
	for cy in range(a.y, b.y + 1):
		for cx in range(a.x, b.x + 1):
			if Geometry2D.is_point_in_polygon(centre_of(cx, cy), poly):
				var i := idx(cx, cy)
				if only.is_empty() or cover[i] in only:
					cover[i] = value


func _lakes() -> void:
	# The Grootmeer, between the geest and the Amel.
	var gc := Vector2(5350, 4700)
	_grootmeer = _blob(gc, Vector2(1250, 1650), 11, 0.18)
	lakes.append({"id": "grootmeer", "name": data["waters"]["grootmeer"]["name"], "poly": _grootmeer, "drained": false})
	_fill_poly(_grootmeer, Cover.LAKE, [Cover.PEAT, Cover.GEEST])
	# Smaller peat lakes in the south, where peat digging ate the land.
	var made := 0
	var tries := 0
	while made < 3 and tries < 60:
		tries += 1
		var p := Vector2(_rng.randf_range(geest_end(6200) + 500, peat_end(6200) - 600), _rng.randf_range(5400, north_h - 500.0))
		if p.distance_to(gc) < 2400.0 or absf(p.x - 7900.0) < 900.0:
			continue
		var r := Vector2(_rng.randf_range(260, 520), _rng.randf_range(220, 420))
		var poly := _blob(p, r, 11, 0.3, 40)
		lakes.append({"id": "plas_%d" % made, "name": "", "poly": poly, "drained": false})
		_fill_poly(poly, Cover.LAKE, [Cover.PEAT])
		made += 1
	# The Wijde: a drained lake east of the Amel, a ruled polder in a ring dike.
	var wc := Vector2(9700, 3650)
	var wp := PackedVector2Array()
	var n := 48
	for i in n:
		var a := TAU * i / n
		# A squarish blob: superellipse, then a little noise.
		var cs := cos(a)
		var sn := sin(a)
		var e := 0.45
		var v := Vector2(signf(cs) * pow(absf(cs), e) * 950.0, signf(sn) * pow(absf(sn), e) * 900.0)
		wp.append(wc + v * (1.0 + 0.07 * _n[11].get_noise_1d(i * 0.7)))
	_wijde_poly = wp
	lakes.append({"id": "wijde", "name": "The Wijde", "poly": wp, "drained": true})
	_fill_poly(wp, Cover.DRAINED, [Cover.PEAT])


## A winding line from a to b: points every `step` metres, displaced at
## right angles by noise, the displacement fading to nothing at both ends.
func _meander(a: Vector2, b: Vector2, amp: float, wavelength: float, noise_i: int, step := 24.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var length := a.distance_to(b)
	var n := maxi(int(length / step), 2)
	var nrm := (b - a).normalized().orthogonal()
	for i in n + 1:
		var t := float(i) / n
		var fade := sin(PI * t)
		var off := amp * fade * (0.7 * _n1(noise_i, t * length, wavelength) + 0.3 * _n1(noise_i, t * length + 999.0, wavelength * 0.37))
		out.append(a.lerp(b, t) + nrm * off)
	return out


func _stamp_line(points: PackedVector2Array, width: float, value: int, keep: Array = []) -> void:
	var r := width * 0.5
	var rc := int(ceil(r / cell)) + 1
	for i in points.size() - 1:
		var a := points[i]
		var b := points[i + 1]
		var steps := maxi(int(a.distance_to(b) / (cell * 0.5)), 1)
		for s in steps + 1:
			var p := a.lerp(b, float(s) / steps)
			var c := cell_of(p)
			for dy in range(-rc, rc + 1):
				for dx in range(-rc, rc + 1):
					var cx := c.x + dx
					var cy := c.y + dy
					if cx < 0 or cy < 0 or cx >= w or cy >= h:
						continue
					if centre_of(cx, cy).distance_to(p) <= maxf(r, cell * 0.55):
						var k := idx(cx, cy)
						if not (cover[k] in keep):
							cover[k] = value


func _rivers() -> void:
	var W: Dictionary = data["waters"]
	# The Amel: from the south edge to its dam at the Binnenzee.
	var mouth_x := 7650.0
	var mouth := Vector2(mouth_x, shore_y(mouth_x) - 40.0)
	# It rises in the peat, north of the great river's basins.
	_amel = _meander(Vector2(7950, north_h - 150.0), mouth, 380.0, 1100.0, 0)
	waters.append({"id": "amel", "name": W["amel"]["name"], "kind": "river", "points": _amel, "width": 48.0})
	_stamp_line(_amel, 48.0, Cover.RIVER, [Cover.INLAND_SEA])
	# The Lecht, from the south edge to the Binnenzee, through its own band.
	var lp := PackedVector2Array()
	var top := shore_y(lecht_x(1500)) - 40.0
	var r0 := int(maxf(top, 0.0) / cell)
	var r1 := int((breede_y(lecht_x(north_h)) - 560.0) / cell)
	for r in range(r1, r0 - 1, -1):
		lp.append(Vector2(_lecht_x[r], (r + 0.5) * cell))
	lp = _simplify(lp, 6.0)
	waters.append({"id": "lecht", "name": W["lecht"]["name"], "kind": "river", "points": lp, "width": 42.0})
	_stamp_line(lp, 42.0, Cover.RIVER, [Cover.INLAND_SEA])
	# The Spaar: out of the Grootmeer's north-west shore, past Spaarnhem, to the Binnenzee.
	var lake_exit := _poly_point_towards(_grootmeer, Vector2(3000, 2600))
	var sp := spaarnhem_site()
	var sm := Vector2(4700, shore_y(4700) - 30.0)
	var spaar := _meander(lake_exit, sp, 120.0, 500.0, 1)
	var spaar2 := _meander(sp, sm, 200.0, 700.0, 2)
	for i in range(1, spaar2.size()):
		spaar.append(spaar2[i])
	waters.append({"id": "spaar", "name": W["spaar"]["name"], "kind": "river", "points": spaar, "width": 36.0})
	_stamp_line(spaar, 36.0, Cover.RIVER, [Cover.INLAND_SEA, Cover.LAKE])
	# The trekvaart: dead straight from Spaarnhem to Zijlmonde's west gate.
	var zs := zijlmonde_site()
	var tv := PackedVector2Array([sp + Vector2(120, -40), Vector2(sp.x + 1400, 2350), zs + Vector2(-700, 250)])
	tv = _densify(tv, 40.0)
	waters.append({"id": "trekvaart", "name": W["trekvaart"]["name"], "kind": "canal", "points": tv, "width": 22.0})
	_stamp_line(tv, 22.0, Cover.CANAL, [Cover.INLAND_SEA, Cover.LAKE, Cover.RIVER])
	# The Wijde's ring canal, just outside its dike.
	var ring := _offset_poly(_wijde_poly, 70.0)
	ring.append(ring[0])
	waters.append({"id": "wijde_ringvaart", "name": "Ringvaart", "kind": "ringvaart", "points": ring, "width": 26.0})
	_stamp_line(ring, 26.0, Cover.CANAL, [Cover.INLAND_SEA, Cover.RIVER])
	_wijde_gang(ring)


## The Wijde's mills: one gang (molengang) of three, standing in a line
## from the polder floor out to the ring dike on the side nearest the
## Amel, each lifting the water a stage higher into the ringvaart.
## Sources (see docs/HANDOFF.md): the Beemster, 7,100 ha, had 43 mills in
## three stages in 1612, about 165 ha a mill (Renes 1998, citing Bouman
## 1853); the Starnmeer, about 575 ha, had 4 mills standing together in
## its deepest corner, about 144 ha a mill (Thurkow 1988). The Wijde is
## about 320 ha: three mills, about 107 ha a mill, is a game value drawn
## from those cases.
##
## The waters of the gang (gang_waters): a tocht brings the polder's
## water to the lower mill; it lifts into a basin (tussenboezem) held up
## by kades, the middle mill into a second, higher one, and the upper mill
## through a race cut in the ring dike into the ringvaart. Each stage
## lifts a third of the way from the polder ditches (-4.65 m) to the
## boezem (-0.6 m), about 1.35 m. The Beemster's gang grew a fourth stage
## when its ground sank by up to a metre (Renes 1998), so a stage lifted
## well under the polder's depth; the exact lift here is a game value.
const GANG_LEVELS := [-4.65, -3.3, -1.95, -0.6]
## Offsets (m) along the gang's line from the ring dike's crest, inwards
## negative: the mills, and each water's two ends.
const GANG_MILLS := [-105.0, -55.0, -10.0]
const GANG_WATERS := [[-175.0, -111.0, 3.0, "tocht"], [-99.0, -61.0, 5.0, "basin"], [-49.0, -16.0, 5.0, "basin"], [-4.0, 60.0, 3.0, "race"]]
## {kind, points, level, hw} for the ground to cut.
var gang_waters: Array = []
## The same for the molensloten of mills standing back from the boezem.
var mill_waters: Array = []


func _wijde_gang(ring: PackedVector2Array) -> void:
	var best := 0
	var best_d := INF
	for i in _wijde_poly.size():
		var d := _wijde_poly[i].distance_to(_nearest_on(_amel, _wijde_poly[i]))
		if d < best_d:
			best_d = d
			best = i
	var edge := _wijde_poly[best]
	var out := (ring[best] - edge).normalized()
	# 45-60 m apart: room for 25 m sails, and a basin between each pair.
	for i in GANG_MILLS.size():
		mills.append({"pos": edge + out * float(GANG_MILLS[i]), "kind": "polder mill", "polder": "wijde", "stage": i})
	for i in GANG_WATERS.size():
		var gw: Array = GANG_WATERS[i]
		gang_waters.append({"kind": gw[3], "points": _densify(PackedVector2Array([edge + out * float(gw[0]), edge + out * float(gw[1])]), 8.0), "level": GANG_LEVELS[i], "hw": gw[2]})


## Peat polders, each kept dry by its own mill at its outlet on the boezem
## (a river or canal). Sources (see docs/HANDOFF.md): in Delfland the
## Veenpolder, 795 ha, had one mill, too few, and got a second in 1654;
## the Binkhorstpolder, 220 ha, had one (Historisch Voorburg 2021). That
## mills drained most peat polders in Holland by 1650 is unverified own
## knowledge. PEAT_HA_PER_MILL is a game value inside that range.
const PEAT_HA_PER_MILL := 300.0


func _peat_mills() -> void:
	# Sample the peat on a 64 m grid, leaving out towns and villages.
	var pts := PackedVector2Array()
	var step := 4
	for cy in range(0, h, step):
		for cx in range(0, w, step):
			if cover[idx(cx, cy)] == Cover.PEAT:
				pts.append(centre_of(cx, cy))
	var ha := pts.size() * pow(cell * step, 2) / 10000.0
	var n := int(round(ha / PEAT_HA_PER_MILL))
	if n < 1:
		return
	# Cut the peat into n polders: farthest-point seeds, then a few rounds
	# of Lloyd's relaxation, so polders come out of similar size.
	var seeds := PackedVector2Array([pts[0]])
	var dmin := PackedFloat32Array()
	dmin.resize(pts.size())
	dmin.fill(INF)
	while seeds.size() < n:
		var far := 0
		for i in pts.size():
			dmin[i] = minf(dmin[i], pts[i].distance_squared_to(seeds[seeds.size() - 1]))
			if dmin[i] > dmin[far]:
				far = i
		seeds.append(pts[far])
	var owner := PackedInt32Array()
	owner.resize(pts.size())
	for round_i in 8:
		var sum := PackedVector2Array()
		sum.resize(n)
		var cnt := PackedInt32Array()
		cnt.resize(n)
		for i in pts.size():
			var b := 0
			var bd := INF
			for j in n:
				var d := pts[i].distance_squared_to(seeds[j])
				if d < bd:
					bd = d
					b = j
			owner[i] = b
			sum[b] += pts[i]
			cnt[b] += 1
		for j in n:
			if cnt[j] > 0:
				seeds[j] = sum[j] / cnt[j]
	# Each polder's mill: on its own peat, at the edge of a river or canal,
	# as near the polder's middle as the water allows, clear of farms,
	# roads and settlements. Spots stand 22 m back from the bank of a
	# river, canal, wetering or mere (the boezem).
	var lines: Array = []
	for wt in waters:
		if wt["kind"] in ["river", "canal", "ringvaart", "stream"]:
			lines.append([wt["points"], float(wt["width"]) * 0.5])
	# The meren were boezem water too.
	for lk in lakes:
		if not lk.get("drained", false):
			var lp: PackedVector2Array = (lk["poly"] as PackedVector2Array).duplicate()
			lp.append(lp[0])
			lines.append([lp, 0.0])
	var spots: Array = []
	for ln in lines:
		var line := _densify(ln[0], 24.0)
		for i in range(1, line.size()):
			var nrm := (line[i] - line[i - 1]).normalized().orthogonal()
			for side in [-1.0, 1.0]:
				# Step out from the bank to the first peat with peat behind it,
				# then 22 m further inland.
				var off: float = ln[1] + 4.0
				var at := Vector2.INF
				while off < ln[1] + 70.0:
					var q: Vector2 = line[i] + nrm * off * side
					if cover_at(q) == Cover.PEAT:
						at = q + nrm * 22.0 * side
						break
					off += 6.0
				if at == Vector2.INF or cover_at(at) != Cover.PEAT or cover_at(at + nrm * 12.0 * side) != Cover.PEAT:
					continue
				var b := 0
				var bd := INF
				for k in n:
					var d := at.distance_squared_to(seeds[k])
					if d < bd:
						bd = d
						b = k
				spots.append([at, b])
	for j in n:
		var ha_j := _cnt_of(owner, j) * pow(cell * step, 2) / 10000.0
		# Spacing to the nearest mill: strict first, then looser for a
		# polder hemmed in by its neighbours' mills.
		for spacing in [400.0, 200.0]:
			var best := Vector2.INF
			var best_d := INF
			for sp in spots:
				if sp[1] != j:
					continue
				var d: float = (sp[0] as Vector2).distance_to(seeds[j])
				if d < best_d and _mill_clear(sp[0], spacing):
					best_d = d
					best = sp[0]
			if best != Vector2.INF:
				mills.append({"pos": best, "kind": "polder mill", "polder": "peat %d" % j, "polder_ha": ha_j})
				break
		if mills[mills.size() - 1].get("polder", "") == "peat %d" % j:
			continue
		# No boezem water on this polder: the mill stands at its edge nearest
		# the boezem, where a ditch (tocht) would carry the water on.
		var best2 := Vector2.INF
		var best2_d := INF
		for i in pts.size():
			if owner[i] != j or not _mill_clear(pts[i], 200.0):
				continue
			for sp in spots:
				var d: float = pts[i].distance_squared_to(sp[0])
				if d < best2_d:
					best2_d = d
					best2 = pts[i]
		if best2 != Vector2.INF:
			mills.append({"pos": best2, "kind": "polder mill", "polder": "peat %d" % j, "polder_ha": ha_j, "inland": true})
			_molensloot(best2, lines)


## The molensloot of a mill standing back from the boezem: a ditch at the
## boezem's level, on kades, carrying the lifted water from the mill to the
## nearest boezem water. Source (see docs/HANDOFF.md): Delfland's
## Binnenmolen, built mid-polder in 1621, "loosde via een molensloot op de
## Broeksloot"; the Nieuwe Veenmolen of 1654 was "via een haaks op de
## Schenk gelegen molensloot verbonden met een vaart" (Historisch
## Voorburg 2021). Drawn straight, as a dug ditch; its width is a game
## value.
const MOLENSLOOT_HW := 2.5


func _molensloot(mill: Vector2, lines: Array) -> void:
	var best := Vector2.INF
	var best_hw := 0.0
	for ln in lines:
		var pts: PackedVector2Array = ln[0]
		for i in range(1, pts.size()):
			var q := Geometry2D.get_closest_point_to_segment(mill, pts[i - 1], pts[i])
			if q.distance_to(mill) < best.distance_to(mill):
				best = q
				best_hw = ln[1]
	if best == Vector2.INF:
		return
	var dir := (best - mill).normalized()
	# From the mill's dam to 20 m past the boezem water's edge, so its
	# mouth ends in open water (a mere's edge in the plan is coarse).
	var a := mill + dir * 6.0
	var b := best - dir * best_hw + dir * 20.0
	mill_waters.append({"kind": "molensloot", "points": _densify(PackedVector2Array([a, b]), 8.0), "level": RegionGround.BOEZEM, "hw": MOLENSLOOT_HW})


static func _cnt_of(owner: PackedInt32Array, j: int) -> int:
	var c := 0
	for o in owner:
		if o == j:
			c += 1
	return c


func _mill_clear(p: Vector2, spacing: float) -> bool:
	if _near_settlement(p, 150.0):
		return false
	for f in farms:
		if (f["pos"] as Vector2).distance_to(p) < 60.0:
			return false
	for r in roads:
		var pts: PackedVector2Array = r["points"]
		for i in range(1, pts.size()):
			if Geometry2D.get_closest_point_to_segment(p, pts[i - 1], pts[i]).distance_to(p) < 14.0:
				return false
	for m in mills:
		if (m["pos"] as Vector2).distance_to(p) < spacing:
			return false
	return true


func _poly_point_towards(poly: PackedVector2Array, target: Vector2) -> Vector2:
	var best := poly[0]
	for p in poly:
		if p.distance_to(target) < best.distance_to(target):
			best = p
	return best


func _offset_poly(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	var c := Vector2.ZERO
	for p in poly:
		c += p
	c /= poly.size()
	var out := PackedVector2Array()
	for p in poly:
		out.append(p + (p - c).normalized() * d)
	return out


func _densify(pts: PackedVector2Array, step: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for i in pts.size() - 1:
		var n := maxi(int(pts[i].distance_to(pts[i + 1]) / step), 1)
		for s in range(1, n + 1):
			out.append(pts[i].lerp(pts[i + 1], float(s) / n))
	return out


func _simplify(pts: PackedVector2Array, tol: float) -> PackedVector2Array:
	# Keep every few points (the row sampling is already smooth).
	var out := PackedVector2Array()
	for i in pts.size():
		if i % 3 == 0 or i == pts.size() - 1:
			out.append(pts[i])
	return out


# -- the south (sketched, to be built later) -----------------------------------------------

func _south() -> void:
	var W: Dictionary = data["waters"]
	# The great river itself, for the map and the routes.
	var br := PackedVector2Array()
	var x := 0.0
	while x <= size.x:
		br.append(Vector2(x, breede_y(x)))
		x += 64.0
	waters.append({"id": "breede", "name": W["breede"]["name"], "kind": "great_river", "points": br, "width": 240.0})
	# Its dikes, both banks.
	for side in [-1.0, 1.0]:
		var dk := PackedVector2Array()
		x = coast_x(breede_y(0.0)) + 200.0
		while x <= size.x:
			dk.append(Vector2(x, breede_y(x) + side * 580.0))
			x += 64.0
		roads.append({"kind": "dike", "points": dk})
	# The estuary in the south-west, widening to the sea, and the city at its head.
	var head := Vector2(5300, 13400)
	var mouth := Vector2(coast_x(13900) - 200.0, 13900)
	var est := _meander(mouth, head, 380.0, 1600.0, 5, 32.0)
	for i in est.size():
		var t := float(i) / (est.size() - 1)
		_stamp_line(PackedVector2Array([est[i]]) + PackedVector2Array([est[i] + Vector2(1, 0)]), lerpf(1500.0, 320.0, t), Cover.SEA)
	waters.append({"id": "scheer", "name": W["scheer"]["name"], "kind": "estuary", "points": est, "width": 600.0})
	# The 1648 border, south of the river's land: the States' Brabant to the
	# north of it, the Spanish Netherlands beyond.
	border.clear()
	x = coast_x(12000.0)
	while x <= size.x:
		border.append(Vector2(x, breede_y(x) + 2300.0 + 450.0 * _n1(6, x, 2600.0)))
		x += 64.0
	# A ferry over the great river, where the geest road meets it.
	var fx := (dune_end(north_h) + geest_end(north_h)) * 0.5 + 120.0
	roads.append({"kind": "ferry", "points": PackedVector2Array([Vector2(fx, breede_y(fx) - 600.0), Vector2(fx, breede_y(fx) + 600.0)])})
	roads.append({"kind": "track", "points": _meander(Vector2(fx, breede_y(fx) + 600.0), head + Vector2(380, -250), 350.0, 1200.0, 4)})


# -- towns --------------------------------------------------------------------------------

## Zijlmonde: behind the Amel's dam on the Binnenzee.
func zijlmonde_site() -> Vector2:
	return Vector2(7650, shore_y(7650) + 520.0)  # x: shore_y's straightened front


## Spaarnhem: on the Spaar at the east edge of the old dune ridges.
func spaarnhem_site() -> Vector2:
	var y := 3150.0
	return Vector2(geest_end(y) + 80.0, y)


func _towns() -> void:
	var T: Dictionary = data["towns"]
	# Zijlmonde: a half-moon of canal rings round the dam, walled with bastions,
	# the harbour open to the inland sea on the north.
	var zc := zijlmonde_site()
	var zpoly := _bastioned(zc + Vector2(0, -120), Vector2(980, 700), 11, 0.18, true)
	settlements.append({"id": "zijlmonde", "name": T["zijlmonde"]["name"], "kind": "town", "pos": zc, "poly": zpoly})
	_fill_poly(zpoly, Cover.TOWN, [Cover.PEAT, Cover.MARSH, Cover.GEEST, Cover.LAKE])
	# The canal rings: half-ellipses round the old town at the dam. The
	# innermost is the old town moat (as Amsterdam's Singel), round a core
	# that runs long and narrow up the river; the next two the merchants'
	# canals of the 17th-century extension.
	var dam := Vector2(zc.x, shore_y(zc.x) + 60.0)
	var zrad: Array = []
	for a: float in [0.2, 0.42, 0.64, 0.88, 1.12, 1.36]:
		zrad.append(a)
		zrad.append(PI - a)
	# Between the merchants' canals no street: the gardens meet back to
	# back. Beyond the outer canal, a district of narrow lanes.
	var zplan := {"town": "zijlmonde", "c": dam, "r0": Vector2(250, 480), "step": Vector2(180, 150),
		"a0": 0.0, "a1": PI, "rings": [0.0, 1.0, 2.0, 2.5, 3.0, 3.5, 4.0, 4.4], "canals": [0.0, 1.0, 2.0],
		"radials": zrad, "k_in": -0.25, "k_out": 5.2}
	for k in 3:
		var arc := PackedVector2Array()
		for i in 41:
			arc.append(plan_point(zplan, float(k), PI * i / 40.0))
		town_canals.append({"town": "zijlmonde", "points": arc, "k": float(k), "hw": 10.0, "name": ["Oude Singel", "Herenwal", "Tuinen"][k]})
	# A moat round the walls.
	var moat := _offset_poly(zpoly, 45.0)
	moat.append(moat[0])
	waters.append({"id": "zijlmonde_singel", "name": "", "kind": "moat", "points": moat, "width": 30.0})
	_stamp_line(moat, 30.0, Cover.CANAL, [Cover.INLAND_SEA, Cover.TOWN])
	# Spaarnhem: an older round town on its river, medieval walls.
	var sc := spaarnhem_site()
	var spoly := _bastioned(sc, Vector2(560, 480), 0, 0.0, false)
	settlements.append({"id": "spaarnhem", "name": T["spaarnhem"]["name"], "kind": "town", "pos": sc, "poly": spoly})
	_fill_poly(spoly, Cover.TOWN, [Cover.PEAT, Cover.GEEST, Cover.LAKE, Cover.MARSH])
	var smoat := _offset_poly(spoly, 40.0)
	smoat.append(smoat[0])
	waters.append({"id": "spaarnhem_singel", "name": "", "kind": "moat", "points": smoat, "width": 24.0})
	_stamp_line(smoat, 24.0, Cover.CANAL, [Cover.TOWN])
	# The southern city at the head of the estuary (sketched).
	if T.has("werpen"):
		var wc := Vector2(5300, 13400) + Vector2(560, -60)
		var wpoly := _bastioned(wc, Vector2(780, 640), 9, 0.2, false)
		settlements.append({"id": "werpen", "name": T["werpen"]["name"], "kind": "town", "pos": wc, "poly": wpoly, "sketch": true})
		_fill_poly(wpoly, Cover.TOWN, [Cover.CLAY, Cover.HEATH, Cover.BASIN])
	# Rivers run through the towns: stamp them again over the town cover.
	for wt in waters:
		if wt["id"] in ["amel", "spaar"]:
			_stamp_line(wt["points"], wt["width"], Cover.RIVER, [Cover.INLAND_SEA])
	# The street plans. Zijlmonde: the old core along the river, the lanes
	# beyond the canals, cross streets on straight lines out from the dam.
	_town_plan(zplan, zpoly)
	_town_core(zplan, zpoly)
	_town_front(zplan, zpoly)
	# Spaarnhem ran long along its river, as (my own reading, unverified
	# here) Haarlem grew out either side of the Spaarne, its Grote Markt and
	# Grote Kerk set back from the water. So the town takes two layers, as
	# Zijlmonde does. _town_core lays the river-parallel lines (the oldest
	# part, along the Spaar). _town_plan + RegionSites._town_blocks fill the
	# land away from the river with a street plan, so the whole walled
	# polygon reads as a built-up town rather than a thin ribbon on the quay
	# with empty grass behind it.
	#
	# Haarlem did not grow in true concentric rings (that is Zijlmonde's
	# planned 17th-century extension), but RegionSites drives block depth
	# off a ring plan, so the back land is laid out on a set of streets
	# running round the town centred on sc; against the river-parallel core
	# this reads as the irregular built-up land behind the quays, not as a
	# ringed centre. The ellipse is centred in the walled polygon (spoly is
	# about 1120 m x by 960 m z, i.e. +/-560 x, +/-480 z round sc), so the
	# streets span from clear of the river's core band out to near the
	# walls. All of the following are chosen game values, not sourced
	# figures: r0 (250 x, 220 z) puts the innermost street beyond the ~230 m
	# core band so the two layers do not fight; step (80 x, 70 z) over the
	# rings [0,1,2,2.5,3,3.5] reaches to about 530 x, 465 z, short of the
	# walls (_town_plan drops any point within 24 m of the rampart or the
	# water); the eight radial angles divide the blocks with cross streets.
	var srad: Array = []
	for i in 8:
		srad.append(TAU * i / 8.0)
	var splan := {"town": "spaarnhem", "c": sc, "r0": Vector2(250, 220), "step": Vector2(80, 70),
		"a0": 0.0, "a1": TAU, "rings": [0.0, 1.0, 2.0, 2.5, 3.0, 3.5], "canals": [],
		"radials": srad, "k_in": 0.0, "k_out": 4.0}
	_town_plan(splan, spoly)
	_town_core(splan, spoly)


## Whether a river runs between quays here: inside a built town, well in
## from its walls.
func quayed(p: Vector2) -> bool:
	for pl: Dictionary in town_plans:
		var st := settlement(String(pl["town"]))
		var poly: PackedVector2Array = st["poly"]
		if Geometry2D.is_point_in_polygon(p, poly) and _edge_dist(p, poly) > 60.0:
			return true
	return false


## The ring a point lies on in a town plan (fractional k), by bisection.
static func plan_k(pl: Dictionary, p: Vector2) -> float:
	var d := p - (pl["c"] as Vector2)
	var lo := -3.0
	var hi := 12.0
	for i in 24:
		var k := (lo + hi) * 0.5
		var r: Vector2 = (pl["r0"] as Vector2) + (pl["step"] as Vector2) * k
		if (d.x / r.x) * (d.x / r.x) + (d.y / r.y) * (d.y / r.y) > 1.0:
			lo = k
		else:
			hi = k
	return (lo + hi) * 0.5


## Zijlmonde's old core, inside its old moat: streets and two town-wall
## canals (burgwallen) running with the river either side of it, as the
## medieval town grew, the blocks between them built solid; narrow alleys
## across, down to the river, and every third a street bridging the
## canals. Lines along the river: {town, points, core: d (signed distance
## from the river, east +), hw} in town_streets or (canals) town_canals.
const CORE_LINES := [[60.0, "street", 3.0], [100.0, "canal", 8.0], [150.0, "canal", 8.0], [200.0, "street", 3.0]]

# My own reading (unverified here, no source to hand): Haarlem, Spaarnhem's
# model, did not grow in concentric rings but ran long along the river
# Spaarne, the town stretched out either side of the water; its Grote Markt
# and the Grote Kerk (St-Bavo) stood set back from the river, not on the
# quay. So Spaarnhem is laid out like Zijlmonde's old core - lines parallel
# to the river - rather than as rings round a centre. Zijlmonde's own core
# (the Amel, behind its dam) is unchanged below; the river-parallel path is
# shared, with the town-specific bits (which river, where the core sits)
# parameterised.
func _town_core(pl: Dictionary, poly: PackedVector2Array) -> void:
	var id: String = pl["town"]
	var rng := RandomNumberGenerator.new()
	# A distinct, deterministic seed per town so the cross-street RNG of one
	# does not collide with the other's (Zijlmonde keeps seed_value + 77).
	rng.seed = seed_value + (77 if id == "zijlmonde" else 91)
	var dam: Vector2 = pl["c"]
	var river_id := "amel" if id == "zijlmonde" else "spaar"
	var ok: Callable
	if id == "zijlmonde":
		ok = func(p: Vector2, margin: float) -> bool:
			if not Geometry2D.is_point_in_polygon(p, poly) or p.y < dam.y + 55.0 or is_water(p):
				return false
			var kq := plan_k(pl, p)
			return kq * plan_spacing(pl, atan2((p - dam).y, -(p - dam).x)) < -margin
	else:
		# River-parallel towns (Spaarnhem): no ring plan to sit inside, so
		# accept any dry point well inside the walls. The margin keeps the
		# core lines and their alleys clear of the rampart; 24 m from the
		# walls is a game value (it matches _town_plan's own wall set-back).
		ok = func(p: Vector2, _margin: float) -> bool:
			if not Geometry2D.is_point_in_polygon(p, poly) or is_water(p):
				return false
			return _edge_dist(p, poly) > 24.0
	# The river's line through the core, smoothed. For Zijlmonde: south from
	# the dam, inside the old moat. For Spaarnhem: the Spaar's reach that
	# runs through the town polygon, ordered along the river.
	var axis := PackedVector2Array()
	for wt in waters:
		if wt["id"] != river_id:
			continue
		for p: Vector2 in wt["points"]:
			if id == "zijlmonde":
				if p.y >= dam.y and plan_k(pl, p) < 0.3:
					axis.append(p)
			else:
				# Keep the river's points inside (or just outside) the town,
				# in river order; a 60 m margin outside the wall so the core
				# lines reach the edge. The 60 m is a game value.
				if _edge_dist(p, poly) < 60.0 or Geometry2D.is_point_in_polygon(p, poly):
					axis.append(p)
	if id == "zijlmonde":
		axis.reverse()  # north to south
	var sm := axis.duplicate()
	for i in range(2, axis.size() - 2):
		sm[i] = (axis[i - 2] + axis[i - 1] + axis[i] + axis[i + 1] + axis[i + 2]) / 5.0
	axis = sm
	if id != "zijlmonde":
		# The Spaar bends sharply where it enters the town; core lines run
		# true only where the river is locally straight. Keep the central,
		# gently-turning reach nearest the market, dropping points once the
		# river's tangent turns more than ~35 deg from the market's (so the
		# parallel canals never converge and cross-street bridges don't
		# overshoot into the water). 35 deg and the market anchor are game
		# values.
		var sc0: Vector2 = pl["c"]
		var anchor := 0
		var abest := INF
		for i in axis.size():
			var da := axis[i].distance_to(sc0)
			if da < abest:
				abest = da
				anchor = i
		# Tangents over a long baseline (+/-5 points) so the river's fine
		# meander does not count as a turn; only the overall bend does.
		var span_t := PackedVector2Array()
		for i in axis.size():
			var a := axis[maxi(i - 5, 0)]
			var b := axis[mini(i + 5, axis.size() - 1)]
			span_t.append((b - a).normalized())
		var ref_t := span_t[anchor]
		var lo := anchor
		var hi := anchor
		var limit := cos(deg_to_rad(35.0))
		while lo > 0 and ref_t.dot(span_t[lo - 1]) >= limit:
			lo -= 1
		while hi < axis.size() - 1 and ref_t.dot(span_t[hi + 1]) >= limit:
			hi += 1
		axis = axis.slice(lo, hi + 1)
	var mean_t := (axis[axis.size() - 1] - axis[0]).normalized()
	for side: float in [-1.0, 1.0]:
		var out := Vector2(-mean_t.y, mean_t.x) * side
		for cl: Array in CORE_LINES:
			var d: float = cl[0] * side
			var run := PackedVector2Array()
			var lines: Array = []
			for i in axis.size():
				var t := (axis[mini(i + 1, axis.size() - 1)] - axis[maxi(i - 1, 0)]).normalized()
				var q := axis[i] + Vector2(-t.y, t.x) * d
				if ok.call(q, 30.0):
					run.append(q)
				elif run.size() > 1:
					lines.append(run)
					run = PackedVector2Array()
				else:
					run = PackedVector2Array()
			if run.size() > 1:
				lines.append(run)
			for ln: PackedVector2Array in lines:
				if cl[1] == "canal":
					town_canals.append({"town": id, "points": ln, "k": NAN, "core": d, "out": out, "hw": cl[2], "name": ""})
				else:
					town_streets.append({"town": id, "points": ln, "hw": cl[2], "core": d, "out": out})
	# Across: alleys every 50-60 m, every third a street over the canals.
	var walk := 70.0
	var n := 0
	var along := 0.0
	for i in axis.size() - 1:
		var a := axis[i]
		var b := axis[i + 1]
		var span := a.distance_to(b)
		var t := (b - a) / span
		while walk < along + span:
			var p := a + t * (walk - along)
			var street := n % 3 == 1
			for side: float in [-1.0, 1.0]:
				var nn := Vector2(-t.y, t.x) * side
				# Alleys run between the canals, not over them.
				var spans: Array = [[30.0, 280.0]] if street else [[30.0, 91.0], [109.0, 141.0], [159.0, 280.0]]
				for sp: Array in spans:
					var run := PackedVector2Array()
					var dd: float = sp[0]
					while dd <= sp[1]:
						var q := p + nn * dd
						if ok.call(q, 15.0):
							run.append(q)
						elif run.size() > 1:
							break
						dd += 4.0
					if run.size() > 1:
						town_streets.append({"town": id, "points": run, "hw": 3.0 if street else 1.2, "cross": true})
			walk += rng.randf_range(50.0, 60.0)
			n += 1
		along += span


## A canal behind the waterfront, parallel to the sea front, inland of
## the Binnenzee dike, that closes the canal ring on the sea side by
## joining the seaward ends of the three ring canals. My reading (my own
## knowledge, no source to hand, so unverified): Amsterdam's canal ring
## was closed off behind the waterfront, its outer canals meeting the
## front where goods came in, and the waterfront and its back canals were
## lined with warehouses (pakhuizen) for the storing of those goods. This
## follows that pattern: a back canal running behind the front row, its
## two ends bending in to meet the ring canals' seaward ends, lined mostly
## with warehouses (set in RegionSites).
## The pipeline builds _towns() before _roads(), so the "Binnenzee dike"
## road is not there yet: take the front from the shore. The dike crest
## sits at shore_y(x) + 45 (see _roads), and FRONT_INLAND m further inland
## (toward the town centre, +y) runs this canal's main line. FRONT_INLAND
## and the canal half-width below are game values, picked so the canal
## clears the depth of the waterfront's own row (its inland houses run
## ~30 m back off a 6 m front) and matches the ring canals' own width
## (hw 10.0): no source fixes either number.
const FRONT_INLAND := 48.0
## The back canal's half-width (m), a game value matched to the ring
## canals (which use hw 10.0); no source fixes it.
const FRONT_CANAL_HW := 10.0
## How near a run's end must come to a ring end (m) for it to bend in and
## join it. A game value, no source fixes it: picked wide enough to catch
## the real gap (measured at ~63 m on the live layout) while staying short
## of the ~546 m to the far ring end, so only the end that sits by a ring
## end bends and the mouth-side ends are left open.
const FRONT_BEND_REACH := 160.0

func _town_front(pl: Dictionary, poly: PackedVector2Array) -> void:
	var id: String = pl["town"]
	# The seaward ends of the ring canals sit on the line y = dam.y at
	# x = c.x +/- r.x (plan_point(pl, k, 0) and plan_point(pl, k, PI)); the
	# outermost ring (k = 2) reaches widest. The back canal spans between
	# those outermost ends and bends in to meet them, closing the ring.
	var left_end := plan_point(pl, 2.0, 0.0)   # x = c.x - r.x, y = dam.y (pl["c"])
	var right_end := plan_point(pl, 2.0, PI)   # x = c.x + r.x, y = dam.y
	var mouth := zijlmonde_site().x  # the Amel's mouth; keep the canal off the river
	# The main line, at the FRONT_INLAND offset behind the front, between
	# the ring ends.
	var run := PackedVector2Array()
	var lines: Array = []
	var x := left_end.x
	while x <= right_end.x:
		var q := Vector2(x, shore_y(x) + 45.0 + FRONT_INLAND)
		# Inside the town, on land, and clear of the river's mouth (mirrors
		# the waterfront guard in RegionSites: absf(p.x - river) > 60).
		if shore_y(x) > 0.0 and Geometry2D.is_point_in_polygon(q, poly) and not is_water(q) \
				and _edge_dist(q, poly) > 8.0 and absf(x - mouth) > 60.0:
			run.append(q)
		elif run.size() > 1:
			lines.append(run)
			run = PackedVector2Array()
		else:
			run = PackedVector2Array()
		x += 8.0
	if run.size() > 1:
		lines.append(run)
	# Bend each kept run's ends back to the ring ends they are near, so the
	# back canal joins the ring (closes it on the sea side). The ring ends
	# sit on y = dam.y at the outer ring's seaward ends; a short curved run
	# of points carries the line from the FRONT_INLAND offset up to them.
	for li in lines.size():
		var ln: PackedVector2Array = lines[li]
		# The head (index 0) bends to whichever ring end it is nearest.
		var head: Vector2 = ln[0]
		var tail: Vector2 = ln[ln.size() - 1]
		var head_end := left_end if head.distance_to(left_end) <= head.distance_to(right_end) else right_end
		var tail_end := left_end if tail.distance_to(left_end) <= tail.distance_to(right_end) else right_end
		var out := PackedVector2Array()
		if head.distance_to(head_end) < FRONT_BEND_REACH:
			for s: float in [1.0, 0.75, 0.5, 0.25]:
				out.append(head_end.lerp(head, 1.0 - s))
		out.append_array(ln)
		if tail.distance_to(tail_end) < FRONT_BEND_REACH and tail_end != head_end:
			for s: float in [0.75, 0.5, 0.25, 0.0]:
				out.append(tail.lerp(tail_end, 1.0 - s))
		lines[li] = out
	# The inward normal points from the sea toward the town centre (+y).
	for ln: PackedVector2Array in lines:
		town_canals.append({"town": id, "points": ln, "k": NAN, "hw": FRONT_CANAL_HW,
			"out": Vector2(0, 1), "front_canal": true, "name": ""})


## A point of a town plan: ring k, angle a.
static func plan_point(pl: Dictionary, k: float, a: float) -> Vector2:
	var r: Vector2 = (pl["r0"] as Vector2) + (pl["step"] as Vector2) * k
	return (pl["c"] as Vector2) + Vector2(-cos(a) * r.x, sin(a) * r.y)


## How far apart rings are (m per unit of k) at angle a.
static func plan_spacing(pl: Dictionary, a: float) -> float:
	var st: Vector2 = pl["step"]
	return Vector2(cos(a) * st.x, sin(a) * st.y).length()


func town_plan(id: String) -> Dictionary:
	for pl: Dictionary in town_plans:
		if pl["town"] == id:
			return pl
	return {}


## A town's streets from its plan: the rings that aren't canals, and the
## cross streets, each cut where it leaves the town (short of the rampart)
## or meets the river.
func _town_plan(pl: Dictionary, poly: PackedVector2Array) -> void:
	town_plans.append(pl)
	var id: String = pl["town"]
	var ok := func(p: Vector2) -> bool:
		if not Geometry2D.is_point_in_polygon(p, poly) or _edge_dist(p, poly) < 24.0:
			return false
		for o: Vector2 in [Vector2.ZERO, Vector2(7, 0), Vector2(-7, 0), Vector2(0, 7), Vector2(0, -7)]:
			if is_water(p + o):
				return false
		return true
	for k: float in pl["rings"]:
		if k in pl["canals"]:
			continue
		var n := 160
		var run := PackedVector2Array()
		for i in n + 1:
			var a := lerpf(pl["a0"], pl["a1"], float(i) / n)
			var p := plan_point(pl, k, a)
			if ok.call(p):
				run.append(p)
			else:
				_add_street(id, run, 4.0, {"ring": k})
				run = PackedVector2Array()
		_add_street(id, run, 4.0, {"ring": k})
	for a: float in pl["radials"]:
		var k0: float = pl["k_in"]
		var k1: float = pl["k_out"]
		var n := ceili(plan_spacing(pl, a) * (k1 - k0) / 8.0)
		var run := PackedVector2Array()
		for i in n + 1:
			var p := plan_point(pl, lerpf(k0, k1, float(i) / n), a)
			if ok.call(p):
				run.append(p)
			else:
				_add_street(id, run, 3.5, {"radial": a})
				run = PackedVector2Array()
		_add_street(id, run, 3.5, {"radial": a})


func _add_street(id: String, run: PackedVector2Array, hw: float, extra: Dictionary) -> void:
	if run.size() < 3:
		return
	var st := {"town": id, "points": run, "hw": hw}
	st.merge(extra)
	town_streets.append(st)


static func _edge_dist(p: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, q.distance_to(p))
	return best


## An ellipse with bastions (points pushed out) for a 17th-century town,
## or plain for an older one. With `harbour`, the north side is left open.
func _bastioned(c: Vector2, r: Vector2, bastions: int, depth: float, harbour: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := 96
	for i in n:
		var a := TAU * i / n
		var k := 1.0
		if bastions > 0:
			var ph := fposmod(a * bastions / TAU, 1.0)
			k += depth * maxf(0.0, 1.0 - absf(ph - 0.5) * 6.0)
		var p := c + Vector2(cos(a) * r.x, sin(a) * r.y) * k
		if harbour:
			# The waterfront follows the shore of the inland sea.
			p.y = maxf(p.y, shore_y(p.x) + 25.0)
		out.append(p)
	return out


# -- field patterns -----------------------------------------------------------------------

## Cope strips: the peat was let out in strips of fixed width running at
## right angles from a stream, each farmer draining his own strip.
func _cope_strips() -> void:
	var P: Dictionary = data["parcels"]
	var widths: Array = P["cope_width_m"]
	var depth := float(P["cope_depth_m"])
	# Along both banks of the Amel.
	_strips_along(_amel, 30.0, depth, widths, [Cover.PEAT], "cope", 1)
	_strips_along(_amel, 30.0, depth, widths, [Cover.PEAT], "cope", -1)
	# Along the Spaar's peat reach and the Grootmeer's east shore stream.
	for wt in waters:
		if wt["id"] == "spaar":
			_strips_along(wt["points"], 25.0, depth * 0.8, widths, [Cover.PEAT], "cope", 1)
			_strips_along(wt["points"], 25.0, depth * 0.8, widths, [Cover.PEAT], "cope", -1)
	# Two older side streams (weteringen) off the Amel, westward and eastward.
	for s in [[0.55, -1], [0.78, 1], [0.32, -1], [0.2, -1], [0.42, 1], [0.66, -1], [0.9, 1]]:
		var a := _amel[int(float(s[0]) * (_amel.size() - 1))]
		var dir := Vector2(float(s[1]), 0.15 * _rng.randf_range(-1, 1)).normalized()
		var b := a + dir * 2400.0
		var stream := _meander(a, b, 120.0, 600.0, 3)
		var cut := PackedVector2Array()
		for p in stream:
			if cut.is_empty() and cover_at(p) in [Cover.TOWN, Cover.RIVER, Cover.CANAL]:
				continue  # start outside the town and the river itself
			if cover_at(p) == Cover.TOWN:
				break
			if p.x < geest_end(p.y) + 200 or p.x > peat_end(p.y) - 100 or Geometry2D.is_point_in_polygon(p, _grootmeer) or Geometry2D.is_point_in_polygon(p, _wijde_poly):
				break
			cut.append(p)
		if cut.size() < 10:
			continue
		waters.append({"id": "wetering_%d" % waters.size(), "name": "", "kind": "stream", "points": cut, "width": 12.0})
		_stamp_line(cut, 12.0, Cover.CANAL, [Cover.RIVER, Cover.INLAND_SEA, Cover.TOWN])
		_strips_along(cut, 15.0, depth, widths, [Cover.PEAT], "cope", 1)
		_strips_along(cut, 15.0, depth, widths, [Cover.PEAT], "cope", -1)
	# The Lecht's basins: strips from the levee out across the wet meadow.
	for wt in waters:
		if wt["id"] == "lecht":
			_strips_along(wt["points"], 380.0, 1000.0, widths, [Cover.BASIN, Cover.LEVEE], "river_strip", 1)
			_strips_along(wt["points"], 380.0, 1000.0, widths, [Cover.BASIN, Cover.LEVEE], "river_strip", -1)


## Lay strips along a base line on one side (side = +1 left of travel,
## -1 right), starting `gap` from it, each `widths` wide, reaching up to
## `depth` until they meet water, other land or another strip.
func _strips_along(base: PackedVector2Array, gap: float, depth: float, widths: Array, on: Array, kind: String, side: int) -> void:
	var dist := 0.0
	var next_at := 0.0
	var wmin := float(widths[0])
	var wmax := float(widths[1])
	# The strip laid just before on this side: its 16 m cells may overlap the
	# next strip's edge, which shouldn't stop it (that left every other strip
	# out where the stream bends).
	var prev_id := -1
	for i in range(1, base.size() - 1):
		var seg := base[i].distance_to(base[i - 1])
		dist += seg
		if dist < next_at:
			continue
		var width := _rng.randf_range(wmin, wmax)
		next_at = dist + width
		# Tangent smoothed over about 500 m, so neighbouring strips run
		# parallel in blocks, as laid out, rather than fanning with each bend.
		var a := base[maxi(i - 20, 0)]
		var b := base[mini(i + 20, base.size() - 1)]
		var t := (b - a).normalized()
		var nrm := t.orthogonal() * side
		var start := base[i] + nrm * gap
		# Walk out along both long edges and the middle until the land
		# changes or another strip is reached.
		var reach := 0.0
		var step := cell * 0.75
		var blocked := false
		while reach < depth and not blocked:
			for lat in [-0.42, 0.0, 0.42]:
				var p := start + t * width * float(lat) + nrm * (reach + step)
				if p.x < 0 or p.y < 0 or p.x >= size.x or p.y >= size.y:
					blocked = true
					break
				var c := cell_of(p)
				var k := idx(c.x, c.y)
				if not (cover[k] in on) or (parcel[k] >= 0 and parcel[k] != prev_id):
					blocked = true
					break
			if not blocked:
				reach += step
		if reach < 180.0:
			continue
		var half := t * width * 0.5
		var poly := PackedVector2Array([start - half, start + half, start + half + nrm * reach, start - half + nrm * reach])
		var id := parcels.size()
		parcels.append({"id": id, "kind": kind, "poly": poly, "base": start, "dir": nrm, "zone": -1})
		_mark_parcel(poly, id, on)
		prev_id = id


func _mark_parcel(poly: PackedVector2Array, id: int, on: Array) -> void:
	var bb := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		bb = bb.expand(p)
	var a := cell_of(bb.position)
	var b := cell_of(bb.end)
	for cy in range(a.y, b.y + 1):
		for cx in range(a.x, b.x + 1):
			var k := idx(cx, cy)
			if parcel[k] < 0 and cover[k] in on and Geometry2D.is_point_in_polygon(centre_of(cx, cy), poly):
				parcel[k] = id


## The drained lake: a ruled grid. Roads every two blocks, waterways
## halfway, and each block cut into five long plots.
func _drained_grid() -> void:
	var P: Dictionary = data["parcels"]
	var block := float(P["drained_block_m"])
	var plots := int(P["drained_plots_per_block"])
	var c := Vector2.ZERO
	for p in _wijde_poly:
		c += p
	c /= _wijde_poly.size()
	var ang := deg_to_rad(9.0)
	var u := Vector2(cos(ang), sin(ang))
	var v := u.orthogonal()
	var inner := _offset_poly(_wijde_poly, -60.0)
	var span := 1200.0
	var origin := c - u * span - v * span
	var nb := int(ceil(span * 2.0 / block))
	var plot_w := block / plots
	# Each column of plots runs across the whole polder; cut it into blocks
	# and keep the part of each block inside the ring dike (shortened at
	# the edges, as the real plots were where the ring dike curved).
	for col in int(span * 2.0 / plot_w):
		var o0 := origin + u * (col * plot_w)
		var o1 := o0 + u * plot_w
		var vin := -1.0
		var vout := -1.0
		var vv := 0.0
		while vv <= span * 2.0:
			var ins := Geometry2D.is_point_in_polygon(o0 + v * vv, inner) and Geometry2D.is_point_in_polygon(o1 + v * vv, inner)
			if ins and vin < 0.0:
				vin = vv
			if ins:
				vout = vv
			vv += 20.0
		if vin < 0.0:
			continue
		for bj in nb:
			var lo := maxf(bj * block, vin)
			var hi := minf((bj + 1) * block, vout)
			if hi - lo < 200.0:
				continue
			var poly := PackedVector2Array([o0 + v * lo, o1 + v * lo, o1 + v * hi, o0 + v * hi])
			var id := parcels.size()
			# The farm stands at the road end: the block edge on a road line.
			var road_end := lo if bj % 2 == 1 else hi
			parcels.append({"id": id, "kind": "drained", "poly": poly, "base": (o0 + o1) * 0.5 + v * road_end, "dir": v * (1.0 if road_end == lo else -1.0), "zone": -1})
			_mark_parcel(poly, id, [Cover.DRAINED])
	# Grid roads every two blocks, through the middle, clipped to the polder.
	for k in range(-1, 2):
		for axis in [u, v]:
			var other: Vector2 = v if axis == u else u
			var a: Vector2 = c + other * (k * block * 2.0 + block * 0.0) - axis * span
			var line := _densify(PackedVector2Array([a, a + axis * span * 2.0]), 40.0)
			var clipped := PackedVector2Array()
			for p in line:
				if Geometry2D.is_point_in_polygon(p, inner):
					clipped.append(p)
			if clipped.size() > 4:
				roads.append({"kind": "grid", "points": clipped})


# -- the sand -----------------------------------------------------------------------------

func _sand() -> void:
	for cy in h:
		for cx in w:
			var k := idx(cx, cy)
			if cover[k] != Cover.HEATH:
				continue
			var p := centre_of(cx, cy)
			var east := smoothstep(sand_start(p.y) + 400.0, size.x, p.x)
			var wv := _n2(9, p, 700.0) + 0.6 * east
			if wv > 0.35:
				cover[k] = Cover.WOOD


# -- villages -----------------------------------------------------------------------------

func _point_on(line: PackedVector2Array, t: float) -> Vector2:
	return line[clampi(int(t * (line.size() - 1)), 0, line.size() - 1)]


func _villages() -> void:
	for v: Dictionary in data.get("villages", []):
		var kind: String = v["kind"]
		var t := float(v.get("at", 0.5))
		var pos := Vector2.ZERO
		match String(v["place"]):
			"amel":
				# t measured from the mouth.
				var p := _point_on(_amel, 1.0 - t)
				pos = p + Vector2(70, 0)
			"drained":
				for l in lakes:
					if l["drained"]:
						var c := Vector2.ZERO
						for q in l["poly"]:
							c += q
						pos = c / (l["poly"] as PackedVector2Array).size()
			"geest":
				var y := t * north_h
				pos = Vector2((dune_end(y) + geest_end(y)) * 0.5, y)
			"coast":
				var y2 := t * north_h
				pos = Vector2(coast_x(y2) + 330.0, y2)
			"lecht":
				var y3 := lerpf(shore_y(lecht_x(1500)), north_h, t)
				pos = Vector2(lecht_x(y3) + 90.0, y3)
			"sand":
				var y4 := t * north_h
				pos = Vector2(sand_start(y4) + 1300.0 + 300.0 * _n1(10, y4, 900.0), y4)
		var r := 170.0 if kind in ["lint", "river"] else 210.0
		var poly := _blob(pos, Vector2(r * (1.6 if kind == "lint" else 1.0), r * (0.7 if kind == "lint" else 1.0)), 10, 0.25, 24)
		# The two Lecht villages share kind "river", so without a per-village
		# form they came out as the same round blob and read as clones. The
		# authoritative source (data/region_holland.json) now tags each with a
		# "form": Lechtsluis a "sluice" hamlet at the river mouth, Lechtveen a
		# "ribbon" village strung along the Lecht between country houses. We
		# shape the blob (and, for the ribbon, give it a street) from that tag
		# so the difference is driven per-village, not across all "river"
		# villages. My own knowledge (no source for these fictional places,
		# so the sizes/aspects below are labelled game values): a sluice-and-
		# fort hamlet at a river mouth is a tight knot of houses hugging the
		# lock, while a ribbon river village is a single line of houses drawn
		# out along the dike between the buitenplaatsen.
		var form := String(v.get("form", ""))
		var lecht_street := PackedVector2Array()
		if form in ["sluice", "ribbon"]:
			# The Lecht runs about 17 degrees off due north here; take its local
			# tangent so "along" and "across" follow the actual river, not x/y.
			var tang := Vector2(lecht_x(pos.y + 120.0) - lecht_x(pos.y - 120.0), 240.0).normalized()
			var ang := tang.angle()  # angle of the along-river (long) axis
			if form == "sluice":
				# Game values: a compact cluster at the sluice, smaller in area
				# than the default round village (about half), its long axis set
				# ACROSS the river so the houses stand along the lock and dam
				# rather than strung up the bank. No through street: the scatter
				# fallback gives the tight knot that suits a sluice hamlet.
				poly = _blob_rot(pos, Vector2(95.0, 185.0), ang, 10, 0.25, 24)
			else:
				# Game values: a long, narrow ribbon drawn out ALONG the Lecht
				# (about 320 m up/down the bank, only ~105 m across), given its
				# own street down the middle so RegionSites lines the houses in
				# a single row along the river the way a ribbon village reads.
				poly = _blob_rot(pos, Vector2(320.0, 105.0), ang, 10, 0.25, 24)
				var reach := 320.0 + 30.0  # game value: span the ribbon and a little past
				lecht_street = _densify(PackedVector2Array([pos - tang * reach, pos + tang * reach]), 40.0)
		settlements.append({"id": v["id"], "name": v["name"], "kind": kind, "pos": pos, "poly": poly})
		if lecht_street.size() > 1:
			roads.append({"kind": "road", "points": lecht_street})
		_fill_poly(poly, Cover.VILLAGE, [Cover.PEAT, Cover.GEEST, Cover.DUNE, Cover.DUNE_VALLEY, Cover.LEVEE, Cover.BASIN, Cover.HEATH, Cover.WOOD, Cover.DRAINED, Cover.FLOODPLAIN])
		if kind == "brink":
			# Open fields (the es) on the higher ground beside the village.
			var es := _blob(pos + Vector2(-380, -120), Vector2(520, 380), 9, 0.3, 32)
			_fill_poly(es, Cover.ES, [Cover.HEATH, Cover.WOOD])
		if kind == "polder":
			mills.append({"pos": pos + Vector2(260, -60), "kind": "corn mill"})
			# A crossroads village: two straight streets meeting at the green
			# in the middle of the drained polder, aligned to the polder grid
			# (the same 9 degree u/v axes the drained-grid farms run on), so the
			# village street continues the grid rather than cutting across it.
			# RegionSites._villages() lines the houses gable-end along any road
			# that crosses the village polygon, so these give Middelwijde its
			# streets instead of the scatter fallback. A polder crossroads
			# village fronts its two through roads (my own knowledge). The
			# street length (blob radius + 30 m, a game value) lets houses line
			# most of each arm out to the edge of the village.
			var vang := deg_to_rad(9.0)
			var vu := Vector2(cos(vang), sin(vang))
			var reach := r + 30.0  # game value: span the blob and a little past
			for axis: Vector2 in [vu, vu.orthogonal()]:
				roads.append({"kind": "road", "points": _densify(PackedVector2Array([pos - axis * reach, pos + axis * reach]), 40.0)})


func settlement(id: String) -> Dictionary:
	for s in settlements:
		if s["id"] == id:
			return s
	return {}


# -- roads --------------------------------------------------------------------------------

func _roads() -> void:
	# The Binnenzee dike, all along the inland sea.
	var sea := PackedVector2Array()
	var x := 4500.0
	while x < 14100.0:
		var sy := shore_y(x)
		if sy > 0.0:
			sea.append(Vector2(x, sy + 45.0))
		x += 40.0
	roads.append({"kind": "dike", "points": sea, "name": "Binnenzee dike"})
	# The Amel dikes, both banks: the ribbons the farms stand along.
	for side in [-1, 1]:
		roads.append({"kind": "dike", "points": _offset_line(_amel, 34.0 * side)})
	# The Lecht dikes.
	for wt in waters:
		if wt["id"] == "lecht":
			for side in [-1, 1]:
				roads.append({"kind": "dike", "points": _offset_line(wt["points"], 210.0 * side)})
		if wt["id"] == "trekvaart":
			roads.append({"kind": "towpath", "points": _offset_line(wt["points"], -20.0)})
		if wt["id"] == "spaar":
			roads.append({"kind": "road", "points": _offset_line(wt["points"], 30.0)})
	# The Wijde's ring dike.
	var ring := _wijde_poly.duplicate()
	ring.append(ring[0])
	roads.append({"kind": "dike", "points": ring})
	# Along the geest, north to south through Heemwijk and Spaarnhem.
	var gx := func(y: float) -> float: return (dune_end(y) + geest_end(y)) * 0.5 + 120.0
	var geest_road := PackedVector2Array([Vector2(gx.call(0.0), 0), settlement("heemwijk")["pos"], spaarnhem_site() + Vector2(-200, 0), Vector2(gx.call(5500.0), 5500), Vector2(gx.call(north_h), breede_y(gx.call(north_h)) - 600.0)])
	roads.append({"kind": "road", "points": _wiggle(geest_road, 50.0)})
	# Through the dunes from Spaarnhem to the coast village.
	roads.append({"kind": "track", "points": _meander(spaarnhem_site() + Vector2(-300, 0), settlement("duinmonde")["pos"], 220.0, 600.0, 4)})
	# From the Amel dike to the Wijde, and the Binnenzee dike to Lechtsluis.
	var wv := settlement("wijdemeer")["pos"] as Vector2
	var amel_y := wv.y
	var from := _nearest_on(_amel, Vector2(_amel[0].x, amel_y)) + Vector2(40, 0)
	roads.append({"kind": "road", "points": _densify(PackedVector2Array([from, _poly_point_towards(_wijde_poly, from)]), 40.0)})
	# On the sand: tracks between the villages and down to the Lecht.
	var lv := settlement("lechtveen")["pos"] as Vector2
	var bh := settlement("brinkhoven")["pos"] as Vector2
	var lf := settlement("laarveld")["pos"] as Vector2
	var ls := settlement("lechtsluis")["pos"] as Vector2
	roads.append({"kind": "track", "points": _meander(lv + Vector2(220, 0), bh, 250.0, 700.0, 5)})
	roads.append({"kind": "track", "points": _meander(bh, lf, 300.0, 800.0, 6)})
	roads.append({"kind": "track", "points": _meander(ls + Vector2(220, 0), bh, 280.0, 900.0, 7)})
	roads.append({"kind": "track", "points": _meander(bh, Vector2(size.x, bh.y - 600.0), 300.0, 900.0, 8)})
	roads.append({"kind": "track", "points": _meander(lf, Vector2(size.x, lf.y + 400.0), 300.0, 900.0, 9)})


func _offset_line(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a := pts[maxi(i - 2, 0)]
		var b := pts[mini(i + 2, pts.size() - 1)]
		out.append(pts[i] + (b - a).normalized().orthogonal() * d)
	return out


func _wiggle(pts: PackedVector2Array, amp: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var m := _meander(pts[i], pts[i + 1], amp, 500.0, 10)
		for j in m.size():
			if j > 0 or i == 0:
				out.append(m[j])
	return out


func _nearest_on(pts: PackedVector2Array, p: Vector2) -> Vector2:
	var best := pts[0]
	for q in pts:
		if q.distance_squared_to(p) < best.distance_squared_to(p):
			best = q
	return best


# -- farms --------------------------------------------------------------------------------

func _farms() -> void:
	# Peat and river strips: a farm at the head of about every other strip.
	var n := 0
	for pc: Dictionary in parcels:
		var kind: String = pc["kind"]
		var base: Vector2 = pc["base"]
		var dir: Vector2 = pc["dir"]
		if kind == "cope":
			n += 1
			if n % 2 == 0 and not _near_settlement(base, 120.0):
				farms.append({"pos": base + dir * 30.0, "dir": -dir, "type": "langhuis"})
		elif kind == "river_strip":
			n += 1
			if n % 3 == 0 and not _near_settlement(base, 120.0):
				farms.append({"pos": base + dir * 20.0, "dir": -dir, "type": "riverfarm"})
		elif kind == "drained":
			n += 1
			if n % 2 == 0:
				farms.append({"pos": base + dir * 40.0, "dir": -dir, "type": "stolp"})
	# Country houses along the Lecht, on the levee near the water.
	for wt in waters:
		if wt["id"] != "lecht":
			continue
		var pts: PackedVector2Array = wt["points"]
		var d := 0.0
		var next := 300.0
		var side := 1
		for i in range(1, pts.size() - 1):
			d += pts[i].distance_to(pts[i - 1])
			if d < next:
				continue
			next = d + _rng.randf_range(450.0, 800.0)
			side = -side
			var t := (pts[i + 1] - pts[i - 1]).normalized()
			var p := pts[i] + t.orthogonal() * side * 110.0
			if not _near_settlement(p, 300.0) and p.y > shore_y(p.x) + 300.0:
				farms.append({"pos": p, "dir": -t.orthogonal() * side, "type": "buitenplaats"})
	# Hall houses round the village greens on the sand, and a few out on the heath.
	for s in settlements:
		if s["kind"] == "brink":
			var c: Vector2 = s["pos"]
			var k := 10 + _rng.randi_range(0, 4)
			for i in k:
				var a := TAU * i / k + _rng.randf_range(-0.2, 0.2)
				var p: Vector2 = c + Vector2(cos(a), sin(a)) * _rng.randf_range(120.0, 260.0)
				farms.append({"pos": p, "dir": (c - p).normalized(), "type": "hallehuis"})
		if s["kind"] == "fishing":
			var c2: Vector2 = s["pos"]
			for i in 18:
				var p2: Vector2 = c2 + Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-200, 200))
				farms.append({"pos": p2, "dir": Vector2.LEFT, "type": "cottage"})
	for i in 40:
		var p := Vector2(_rng.randf_range(0, size.x), _rng.randf_range(0, north_h))
		var c := cover_at(p)
		if c == Cover.HEATH or c == Cover.ES:
			if not _near_settlement(p, 400.0):
				farms.append({"pos": p, "dir": Vector2.DOWN.rotated(_rng.randf_range(-1, 1)), "type": "hallehuis"})
		elif c == Cover.GEEST and not _near_settlement(p, 300.0):
			farms.append({"pos": p, "dir": Vector2.RIGHT, "type": "geest_farm"})
	# Small farms along the road on the old dune ridges.
	for r in roads:
		if r["kind"] != "road":
			continue
		var pts: PackedVector2Array = r["points"]
		var d := 0.0
		var next := 0.0
		for i in range(1, pts.size() - 1):
			d += pts[i].distance_to(pts[i - 1])
			if d < next:
				continue
			next = d + _rng.randf_range(220.0, 420.0)
			var t := (pts[i + 1] - pts[i - 1]).normalized()
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var p := pts[i] + t.orthogonal() * side * 45.0
			if cover_at(p) == Cover.GEEST and not _near_settlement(p, 150.0):
				farms.append({"pos": p, "dir": -t.orthogonal() * side, "type": "geest_farm"})
	# Drop any that landed in water or in a town.
	farms = farms.filter(func(f): return not is_water(f["pos"]) and cover_at(f["pos"]) != Cover.TOWN)


func _near_settlement(p: Vector2, margin: float) -> bool:
	for s in settlements:
		var poly: PackedVector2Array = s["poly"]
		if Geometry2D.is_point_in_polygon(p, poly):
			return true
		var c: Vector2 = s["pos"]
		var r := 0.0
		for q in poly:
			r = maxf(r, q.distance_to(c))
		if p.distance_to(c) < r + margin:
			return true
	return false


# -- heights ------------------------------------------------------------------------------

func _heights() -> void:
	for cy in h:
		for cx in w:
			var k := idx(cx, cy)
			var p := centre_of(cx, cy)
			var e := 0.0
			match cover[k]:
				Cover.SEA:
					e = -2.0 - 0.004 * (coast_x(p.y) - p.x)
				Cover.INLAND_SEA:
					e = -3.0
				Cover.BEACH:
					e = 1.0
				Cover.DUNE, Cover.DUNE_VALLEY:
					var into := (p.x - coast_x(p.y)) / maxf(dune_end(p.y) - coast_x(p.y), 1.0)
					var ridge := 1.0 - absf(_n2(11, p, 240.0))
					e = 3.0 + (18.0 * (1.0 - into * 0.6)) * ridge * ridge
					if cover[k] == Cover.DUNE_VALLEY:
						e = 2.0 + 1.5 * ridge
				Cover.GEEST:
					e = 1.2 + 1.4 * sin(p.x / 180.0 + _n2(1, p, 800.0)) * 0.5 + 0.6
				Cover.PEAT:
					# Below the boezem (the drained-into waters, -0.6 m): by
					# the 17th century the drained peat had shrunk and sunk
					# below its outlet water, which is why the polders needed
					# mills (reviewer's own knowledge, unverified). 0.4 m
					# below it is a game value; kades hold the boezem off
					# (_peat_kades).
					e = PEAT_LEVEL + 0.12 * _n2(2, p, 400.0)
				Cover.MARSH:
					# Unembanked, just above the boezem.
					e = -0.3 + 0.12 * _n2(2, p, 400.0)
				Cover.LAKE:
					e = -3.2
				Cover.DRAINED:
					e = -4.2
				Cover.RIVER, Cover.CANAL:
					e = -2.0
				Cover.FLOODPLAIN:
					e = 1.4  # above the great river's normal water
				Cover.LEVEE:
					e = 1.3
				Cover.BASIN:
					e = -0.3
				Cover.HEATH, Cover.WOOD, Cover.ES:
					var east := smoothstep(sand_start(p.y), size.x, p.x)
					e = 2.0 + 34.0 * east * east + 5.0 * _n2(3, p, 900.0) * east + 1.5 * _n2(4, p, 300.0)
				Cover.TOWN:
					e = 0.9  # raised ground, quays above the canals
				Cover.VILLAGE:
					e = 0.6
				Cover.CLAY:
					e = -0.4 + 0.3 * _n2(2, p, 500.0)
			height[k] = e


## The peat polders' field level (m).
const PEAT_LEVEL := -1.0
## A boezem kade's crown (m): the boezem (-0.6) plus a little freeboard.
const KADE_LEVEL := -0.2


## Low kades along the boezem: peat beside a river, canal, wetering or
## mere is held up to KADE_LEVEL and falls to the polder over the next
## cell, so the boezem water stands behind a bank, not above the fields.
## The 1 m ground then cuts the channel through it.
func _peat_kades() -> void:
	var boezem := [Cover.RIVER, Cover.CANAL, Cover.LAKE]
	for cy in h:
		for cx in w:
			var k := idx(cx, cy)
			if cover[k] != Cover.PEAT:
				continue
			var near := 9
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					var nx := cx + dx
					var ny := cy + dy
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					if cover[idx(nx, ny)] in boezem:
						near = mini(near, maxi(absi(dx), absi(dy)))
			if near == 1:
				height[k] = maxf(height[k], KADE_LEVEL)
			elif near == 2:
				height[k] = maxf(height[k], lerpf(KADE_LEVEL, PEAT_LEVEL, 0.55))


# -- zones --------------------------------------------------------------------------------

func zone_index(id: String) -> int:
	for i in zones.size():
		if zones[i]["id"] == id:
			return i
	return -1


func _zones() -> void:
	var z_start := zone_index("zijlmonde")
	var z_sp := zone_index("spaarnhem")
	var z_wijde := zone_index("wijde")
	var z_coast := zone_index("coast")
	var z_lecht := zone_index("lecht")
	var z_sand := zone_index("sand")
	var z_south := zone_index("south")
	var ring := _offset_poly(_wijde_poly, 120.0)
	# The start zone reaches west to between the Grootmeer and the Amel.
	var lake_east := 0.0
	for p in _grootmeer:
		lake_east = maxf(lake_east, p.x)
	for cy in h:
		var y := (cy + 0.5) * cell
		var de := dune_end(y)
		var ge := geest_end(y)
		var pe := peat_end(y)
		var ss := sand_start(y)
		# All of the Amel's peat belongs to the start; the Grootmeer to Spaarnhem.
		var split := lake_east - 150.0
		for cx in w:
			var x := (cx + 0.5) * cell
			var z := z_start
			if y - breede_y(x) > -BAND and z_south >= 0:
				z = z_south
			elif x < de:
				z = z_coast
			elif x < ge or x < split:
				z = z_sp
			elif x >= ss:
				z = z_sand
			elif x >= pe:
				z = z_lecht
			if z == z_start and Geometry2D.is_point_in_polygon(Vector2(x, y), ring):
				z = z_wijde
			zone[idx(cx, cy)] = z
	for s in settlements:
		var c := cell_of(s["pos"])
		s["zone"] = zone[idx(c.x, c.y)]
	for f in farms:
		var c := cell_of(f["pos"])
		f["zone"] = zone[idx(c.x, c.y)]
	for pc in parcels:
		var c := cell_of(pc["base"])
		pc["zone"] = zone[idx(c.x, c.y)]


## A short summary for tests and the map legend.
func stats() -> Dictionary:
	var counts := {}
	for k in cover:
		counts[k] = counts.get(k, 0) + 1
	var ft := {}
	for f in farms:
		ft[f["type"]] = ft.get(f["type"], 0) + 1
	var pk := {}
	for pc in parcels:
		pk[pc["kind"]] = pk.get(pc["kind"], 0) + 1
	return {"cover": counts, "farms": ft, "parcels": pk, "settlements": settlements.size()}
