class_name RegionGround
extends TerrainSource
## The region's ground at 1 m, made chunk by chunk from a RegionLayout.
##
## The layout is a 16 m plan; this adds what only shows up close:
##   - the land: the plan's heights, smoothed between cells, with a little
##     relief (dunes get their own), and its cover read through a slight
##     warp so field and heath edges don't follow the 16 m grid;
##   - channels (rivers, canals, streams, moats) cut to their width, with
##     sloping banks, quays in towns, and the forelands inside river dikes
##     kept above the water;
##   - ditches along every strip and plot, their water a little below the
##     field (pumped out by the mills);
##   - dikes with a road along the crest, and roads, towpaths and tracks;
##     where a road meets a ditch or small channel it crosses on a dam;
##   - water levels: the sea at 0 m, the boezem (the waters the polders
##     drain into: the Amel, the Spaar, the canals, the lakes) at -0.6 m,
##     the Lecht above it and the great river higher still towards the east.
##
## Layout coordinates are x east, y south; the terrain's are x and z, so
## terrain z is layout y. Ground kinds are RegionLayout.Cover, plus the
## close-up kinds below.

enum { ROAD = 32, TRACK, DIKE, BED, REED, QUAY, YARD, GARDEN }

const Cover := RegionLayout.Cover
## The boezem's level (m): the drainage waters the polder mills pump into.
## Rijnland's and Amstelland's were about half a metre below sea level.
const BOEZEM := -0.6
## Ditch water stands this far below the field.
const DITCH_DROP := 0.45
## Where digging reaches ground water (see water_table).
const WET_COVERS := [Cover.PEAT, Cover.CLAY, Cover.DRAINED, Cover.BASIN, Cover.FLOODPLAIN, Cover.MARSH, Cover.LEVEE, Cover.VILLAGE]

enum { F_CHANNEL, F_GREAT, F_DITCH, F_DIKE, F_ROAD, F_QUAY, F_PAD, F_BRIDGE, F_WALL, F_RAMP, F_POOL, F_DAM, F_STREET, F_SHORE, F_BASIN }

## Channel shapes by water id or kind: half width, level, depth, bank (out
## to where the land is kept above the water), slope (run per metre of rise).
const CHANNELS := {
	"amel": [24.0, BOEZEM, 2.6, 30.0, 3.0],
	"spaar": [18.0, BOEZEM, 2.2, 26.0, 3.0],
	"lecht": [21.0, 0.4, 2.6, 205.0, 3.0],
	"canal": [11.0, BOEZEM, 2.0, 18.0, 2.0],
	# Boezem waters through the sunken peat: the bank is the kade's crown,
	# which the polder ditches stop at (RegionLayout._peat_kades).
	"ringvaart": [13.0, BOEZEM, 2.0, 20.0, 2.0],
	"stream": [6.0, BOEZEM, 1.4, 12.0, 1.5],
	"moat": [14.0, BOEZEM, 2.0, 20.0, 1.0],
}

const BUCKET := 64.0

const COLOURS := {
	Cover.SEA: Color(0.6, 0.57, 0.44), Cover.INLAND_SEA: Color(0.5, 0.48, 0.38),
	Cover.BEACH: Color(0.9, 0.84, 0.64), Cover.DUNE: Color(0.8, 0.77, 0.56),
	Cover.DUNE_VALLEY: Color(0.56, 0.66, 0.42), Cover.GEEST: Color(0.6, 0.7, 0.4),
	Cover.PEAT: Color(0.44, 0.66, 0.33), Cover.LAKE: Color(0.36, 0.34, 0.26),
	Cover.DRAINED: Color(0.5, 0.7, 0.34), Cover.RIVER: Color(0.36, 0.34, 0.26),
	Cover.CANAL: Color(0.36, 0.34, 0.26), Cover.FLOODPLAIN: Color(0.5, 0.69, 0.36),
	Cover.LEVEE: Color(0.56, 0.68, 0.37), Cover.BASIN: Color(0.42, 0.62, 0.4),
	Cover.HEATH: Color(0.6, 0.52, 0.5), Cover.WOOD: Color(0.32, 0.44, 0.25),
	Cover.ES: Color(0.72, 0.63, 0.44), Cover.TOWN: Color(0.62, 0.55, 0.49),
	Cover.VILLAGE: Color(0.55, 0.64, 0.4), Cover.MARSH: Color(0.48, 0.6, 0.42),
	Cover.CLAY: Color(0.5, 0.68, 0.35),
	ROAD: Color(0.66, 0.56, 0.42), TRACK: Color(0.7, 0.62, 0.46), DIKE: Color(0.52, 0.68, 0.37),
	BED: Color(0.36, 0.34, 0.26), REED: Color(0.64, 0.66, 0.4), QUAY: Color(0.58, 0.44, 0.38),
	YARD: Color(0.6, 0.6, 0.4), GARDEN: Color(0.4, 0.56, 0.3),
}

const NAMES := {
	Cover.SEA: "Sea", Cover.INLAND_SEA: "Binnenzee", Cover.BEACH: "Beach", Cover.DUNE: "Dunes",
	Cover.DUNE_VALLEY: "Dune valley", Cover.GEEST: "Old dune ridge", Cover.PEAT: "Peat meadow",
	Cover.LAKE: "Lake", Cover.DRAINED: "Drained lake", Cover.RIVER: "River", Cover.CANAL: "Canal",
	Cover.FLOODPLAIN: "Floodplain", Cover.LEVEE: "Levee", Cover.BASIN: "River basin",
	Cover.HEATH: "Heath", Cover.WOOD: "Wood", Cover.ES: "Open field", Cover.TOWN: "Town",
	Cover.VILLAGE: "Village", Cover.MARSH: "Marsh", Cover.CLAY: "Sea clay",
	ROAD: "Road", TRACK: "Track", DIKE: "Dike", BED: "Water", REED: "Reed", QUAY: "Quay",
	YARD: "Farmyard", GARDEN: "Garden",
}

## Grass and tree density per kind, 0..1 (kinds not listed: open grass, no trees).
const DENSITY := {
	Cover.BEACH: [0.05, 0.0], Cover.DUNE: [0.3, 0.0], Cover.DUNE_VALLEY: [0.8, 0.0],
	Cover.GEEST: [0.9, 0.0], Cover.HEATH: [0.5, 0.0], Cover.WOOD: [0.5, 0.0], Cover.ES: [0.15, 0.0],
	Cover.TOWN: [0.0, 0.0], Cover.VILLAGE: [0.6, 0.0], Cover.LEVEE: [1.0, 0.0],
	ROAD: [0.0, 0.0], TRACK: [0.05, 0.0], QUAY: [0.0, 0.0], YARD: [0.2, 0.0], GARDEN: [0.5, 0.0], BED: [0.0, 0.0], REED: [1.0, 0.0],
	Cover.SEA: [0.0, 0.0], Cover.INLAND_SEA: [0.0, 0.0], Cover.LAKE: [0.0, 0.0],
	Cover.RIVER: [0.0, 0.0], Cover.CANAL: [0.0, 0.0],
}

var layout: RegionLayout
## Where the buildings stand; each wants a yard pad.
var sites: RegionSites
## Land height per layout cell: the plan's heights with river and canal
## cells filled from their banks (channels are cut at 1 m instead).
var _land := PackedFloat32Array()
## Big waters per cell (sea, inland sea, lakes): the surface level, or NO_WATER.
var _big := PackedFloat32Array()
## Cover per cell with river and canal cells given their banks' cover
## (channels are cut from their lines at 1 m, narrower than the cells).
var _cover := PackedByteArray()

# Segments, as parallel arrays.
var _ax := PackedFloat32Array()
var _ay := PackedFloat32Array()
var _bx := PackedFloat32Array()
var _by := PackedFloat32Array()
var _kind := PackedByteArray()
var _hw := PackedFloat32Array()
var _level := PackedFloat32Array()
var _depth := PackedFloat32Array()
var _bank := PackedFloat32Array()
var _slope := PackedFloat32Array()
var _rad := PackedFloat32Array()
var _buckets := {}  # Vector2i -> Array[int]
## A sluice's lock is at most twice this wide.
const LOCK_HALF := 4.0
var _moat := {}  # segment -> true, for the town moats (crossed by bridges)
var _town_dike := {}  # segment -> true, dike segments whose crest runs through a town
## Inside a town the sea dike is a low paved street, flush enough with the
## town that the houses on both sides front it (the waterfront row sits
## about 6 m off the dike line). Paved and near-flat out to this half width,
## then it ties down to the town's grade; it keeps a slight camber above the
## ground so it still reads as a raised street. Both numbers are game values
## (my own choice, no source fixes them), sized to reach the house fronts.
const TOWN_DIKE_HALF := 7.0
const TOWN_DIKE_CAMBER := 0.3

var _relief := FastNoiseLite.new()
var _dune := FastNoiseLite.new()
var _warp := FastNoiseLite.new()
var _tint := FastNoiseLite.new()


func _init(p_layout: RegionLayout) -> void:
	layout = p_layout
	for f in [_relief, _dune, _warp, _tint]:
		f.seed = layout.seed_value + [_relief, _dune, _warp, _tint].find(f) * 101
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief.frequency = 1.0 / 9.0
	_dune.frequency = 1.0 / 45.0
	_dune.fractal_type = FastNoiseLite.FRACTAL_FBM
	_dune.fractal_octaves = 3
	_warp.frequency = 1.0 / 40.0
	_tint.frequency = 1.0 / 70.0
	_make_land()
	sites = RegionSites.new(layout)
	_make_segments()
	_crossings()
	_mouths()
	sites.add_trees(self)


func size_m() -> Vector2:
	return layout.size


# -- the land raster ------------------------------------------------------------------------

func _is_channel_cell(c: int) -> bool:
	return c == Cover.RIVER or c == Cover.CANAL


func _make_land() -> void:
	var w := layout.w
	var h := layout.h
	var cov := layout.cover
	_land = layout.height.duplicate()
	_cover = cov.duplicate()
	_big.resize(w * h)
	_big.fill(WorldData.NO_WATER)
	for k in w * h:
		match cov[k]:
			Cover.SEA, Cover.INLAND_SEA:
				_big[k] = 0.0
			Cover.LAKE:
				_big[k] = BOEZEM
	# Fill river and canal cells from the land beside them, front by front.
	var done := PackedByteArray()
	done.resize(w * h)
	var queued := PackedByteArray()
	queued.resize(w * h)
	var front := PackedInt32Array()
	for k in w * h:
		var c := cov[k]
		done[k] = 0 if _is_channel_cell(c) else 1
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for k in w * h:
		if done[k] == 0:
			var cx := k % w
			var cy := k / w
			for d: Vector2i in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and done[ny * w + nx] == 1 and not (cov[ny * w + nx] in RegionLayout.WATER_COVERS):
					front.append(k)
					queued[k] = 1
					break
	while not front.is_empty():
		var vals := PackedFloat32Array()
		vals.resize(front.size())
		for i in front.size():
			var k := front[i]
			var cx := k % w
			var cy := k / w
			var total := 0.0
			var n := 0
			for d: Vector2i in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h:
					var j := ny * w + nx
					if done[j] == 1 and not (cov[j] in [Cover.SEA, Cover.INLAND_SEA, Cover.LAKE]):
						total += _land[j]
						n += 1
						_cover[k] = _cover[j]
			vals[i] = total / n if n > 0 else _land[k]
		var next := PackedInt32Array()
		for i in front.size():
			_land[front[i]] = vals[i]
			done[front[i]] = 1
		for k in front:
			var cx := k % w
			var cy := k / w
			for d: Vector2i in dirs:
				var nx: int = cx + d.x
				var ny: int = cy + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h:
					var j := ny * w + nx
					if done[j] == 0 and queued[j] == 0:
						queued[j] = 1
						next.append(j)
		front = next
	# A foreland along open water: low land within ~50 m of the sea or the
	# inland sea is kept just above it (the dikes stand behind).
	for k in w * h:
		if cov[k] != Cover.SEA and cov[k] != Cover.INLAND_SEA:
			continue
		var cx := k % w
		var cy := k / w
		for dy in range(-3, 4):
			for dx in range(-3, 4):
				var nx := cx + dx
				var ny := cy + dy
				if nx < 0 or ny < 0 or nx >= w or ny >= h:
					continue
				var j := ny * w + nx
				if not (cov[j] in RegionLayout.WATER_COVERS) and _land[j] < 0.4:
					_land[j] = 0.4


## The land height (no channels or ditches) at a point, bilinear.
func land_at(x: float, y: float) -> float:
	var fx := clampf(x / layout.cell - 0.5, 0.0, layout.w - 1.001)
	var fy := clampf(y / layout.cell - 0.5, 0.0, layout.h - 1.001)
	var ix := int(fx)
	var iy := int(fy)
	var tx := fx - ix
	var ty := fy - iy
	var k := iy * layout.w + ix
	var a := _land[k]
	var b := _land[k + 1]
	var c := _land[k + layout.w]
	var d := _land[k + layout.w + 1]
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


## The ground water where you dig: in the low, wet country (peat, clay,
## the drained lakes, the river basins) it stands at the ditches' level, a
## little below the field, so a hole dug deeper than that fills and a new
## ditch, moat or pond holds water. On the sand, the dunes and in town it
## is too deep to reach: NO_WATER.
func water_table(x: float, z: float) -> float:
	var c := layout.cell_of(Vector2(clampf(x, 0.0, layout.size.x - 1.0), clampf(z, 0.0, layout.size.y - 1.0)))
	var g := _cover[layout.idx(c.x, c.y)]
	if not g in WET_COVERS:
		return WorldData.NO_WATER
	return land_at(x, z) - DITCH_DROP


## Big-water level near a point: the highest of the four cells around it.
func _big_at(x: float, y: float) -> float:
	var fx := clampf(x / layout.cell - 0.5, 0.0, layout.w - 1.001)
	var fy := clampf(y / layout.cell - 0.5, 0.0, layout.h - 1.001)
	var k := int(fy) * layout.w + int(fx)
	return maxf(maxf(_big[k], _big[k + 1]), maxf(_big[k + layout.w], _big[k + layout.w + 1]))


## The great river's level: higher upstream (east).
## Whether a tree could stand here: not in open water, a channel, a ditch,
## on a road or dike, or in a yard (margin metres clear of their edges).
func clear_at(x: float, z: float, margin := 1.5) -> bool:
	if _big_at(x, z) != WorldData.NO_WATER:
		return false
	for sg: int in _buckets.get(Vector2i(floori(x / BUCKET), floori(z / BUCKET)), []):
		var ax := _ax[sg]
		var ay := _ay[sg]
		var vx := _bx[sg] - ax
		var vy := _by[sg] - ay
		var t := clampf(((x - ax) * vx + (z - ay) * vy) / maxf(vx * vx + vy * vy, 1e-6), 0.0, 1.0)
		var d := Vector2(x - ax - t * vx, z - ay - t * vy).length()
		var reach := _hw[sg] + margin
		match _kind[sg]:
			F_DIKE, F_WALL:
				reach += _slope[sg] * 3.0
			F_CHANNEL, F_QUAY:
				reach = maxf(reach, _bank[sg] * 0.5)
			F_GREAT:
				reach = layout.breede_half(x) + 8.0
			F_BRIDGE:
				continue
		if d < reach:
			return false
	return true


## The built ground at one point, as the terrain has it before any
## digging: (height, water level or NO_WATER, ground kind).
func sample(x: float, z: float) -> Vector3:
	var h := PackedFloat32Array([0.0])
	var g := PackedByteArray([0])
	var w := PackedFloat32Array([0.0])
	fill(roundi(x), roundi(z), 1, h, g, w)
	return Vector3(h[0], w[0], g[0])


func great_level(x: float) -> float:
	return 0.2 + 0.8 * x / layout.size.x


# -- segments -------------------------------------------------------------------------------

func _add(a: Vector2, b: Vector2, kind: int, hw: float, level: float, depth: float, bank: float, slope: float, rad: float) -> void:
	var i := _ax.size()
	_ax.append(a.x)
	_ay.append(a.y)
	_bx.append(b.x)
	_by.append(b.y)
	_kind.append(kind)
	_hw.append(hw)
	_level.append(level)
	_depth.append(depth)
	_bank.append(bank)
	_slope.append(slope)
	_rad.append(rad)
	var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2(rad, rad)
	var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2(rad, rad)
	for by in range(floori(lo.y / BUCKET), floori(hi.y / BUCKET) + 1):
		for bx in range(floori(lo.x / BUCKET), floori(hi.x / BUCKET) + 1):
			var key := Vector2i(bx, by)
			if not _buckets.has(key):
				_buckets[key] = []
			_buckets[key].append(i)


func _add_line(pts: PackedVector2Array, kind: int, hw: float, level: float, depth: float, bank: float, slope: float, rad: float) -> void:
	for i in pts.size() - 1:
		_add(pts[i], pts[i + 1], kind, hw, level, depth, bank, slope, rad)


func _make_segments() -> void:
	for wt: Dictionary in layout.waters:
		var pts: PackedVector2Array = wt["points"]
		var id: String = wt["id"]
		var kind: String = wt["kind"]
		if kind == "great_river":
			_add_line(pts, F_GREAT, 0.0, 0.0, 4.5, 0.0, 4.0, layout.breede_half(0.0) + 30.0)
			continue
		var p: Array = CHANNELS.get(id, CHANNELS.get(kind, []))
		if p.is_empty():
			continue  # the estuary is drawn as sea in the plan
		var hw: float = p[0]
		var slope: float = p[4]
		var first := _ax.size()
		if id in ["amel", "spaar"]:
			# Through the towns, between quay walls; sloping banks outside.
			var run := PackedVector2Array([pts[0]])
			var q0 := layout.quayed(pts[0])
			for i in range(1, pts.size()):
				var qi := layout.quayed((pts[i - 1] + pts[i]) * 0.5)
				if qi != q0:
					_river_run(run, q0, p)
					run = PackedVector2Array([pts[i - 1]])
					q0 = qi
				run.append(pts[i])
			_river_run(run, q0, p)
			continue
		_add_line(pts, F_CHANNEL, hw, p[1], p[2], p[3], slope, maxf(p[3], hw + slope * 3.0) + 2.0)
		if kind == "moat":
			for sg in range(first, _ax.size()):
				_moat[sg] = true
	# The Wijde's gang: the tocht, the basins between the stages on their
	# kades, and the race through the ring dike (RegionLayout._wijde_gang).
	# Also the molensloten carrying a mill's water to the boezem.
	for gw: Dictionary in layout.gang_waters + layout.mill_waters:
		var ghw: float = gw["hw"]
		_add_line(gw["points"], F_BASIN, ghw, gw["level"], 1.2, ghw + 3.0, 1.5, ghw + 3.0 + 2.0 * 4.0 + 2.0)
	# The meren's kades: the land round a mere (not the water) is kept up to
	# the kade's crown, so the boezem in the mere stands behind a bank, not
	# above the sunken peat (RegionLayout._peat_kades).
	for lk: Dictionary in layout.lakes:
		if lk.get("drained", false):
			continue
		var shore: PackedVector2Array = (lk["poly"] as PackedVector2Array).duplicate()
		shore.append(shore[0])
		_add_line(shore, F_SHORE, 0.0, BOEZEM, 0.0, 20.0, 1.0, 22.0)
	for tc: Dictionary in layout.town_canals:
		var chw: float = tc.get("hw", 10.0)
		_add_line(tc["points"], F_QUAY, chw, BOEZEM, 2.0, 0.0, 0.3, chw + 6.0)
	# The town streets, paved; the rest of the town is its gardens. Squares
	# before the churches and the town hall (depth 1: a square, which
	# bridges nothing).
	for ts: Dictionary in layout.town_streets:
		_add_line(ts["points"], F_STREET, ts["hw"], 0.0, 0.0, 0.0, 1.0, float(ts["hw"]) + 1.0)
	# The market in the middle of the rings. River-parallel towns (empty
	# rings) have no central market square here; their market is placed by
	# RegionSites off the river, paved with the church/town-hall squares below.
	for pl: Dictionary in layout.town_plans:
		if (pl["rings"] as Array).is_empty():
			continue
		var r: Vector2 = (pl["r0"] as Vector2) + (pl["step"] as Vector2) * float((pl["rings"] as Array).min())
		var sq := minf(minf(r.x, r.y) - 20.0, 70.0)
		_add(pl["c"], (pl["c"] as Vector2) + Vector2(0.01, 0), F_STREET, sq, 0.0, 1.0, 0.0, 1.0, sq + 1.0)
	for st: Dictionary in sites.list:
		if st.has("town") and st["kind"] in ["church", "townhall", "waag"]:
			var sp: Vector2 = st["pos"] + (st["dir"] as Vector2) * (30.0 if st["kind"] == "townhall" else 0.0)
			_add(sp, sp + Vector2(0.01, 0), F_STREET, 30.0, 0.0, 1.0, 0.0, 1.0, 31.0)
	# Ditches: along both long edges of every strip and plot (strips don't
	# quite abut, so each keeps its own), across the back, and down the
	# middle of the wide peat strips.
	for pc: Dictionary in layout.parcels:
		var poly: PackedVector2Array = pc["poly"]
		var r := 1.3 + 1.2 * 1.6 + 1.0
		# The level slot caps the ditch water: in the sunken peat (the cope
		# strips) it is the polder's water, also where a ditch runs up onto
		# a kade's flank; elsewhere it just follows the field.
		var cap := RegionLayout.PEAT_LEVEL + 0.12 - DITCH_DROP if pc["kind"] == "cope" else INF
		_add(poly[0], poly[3], F_DITCH, 1.3, cap, 0.7, 0.0, 1.2, r)
		_add(poly[1], poly[2], F_DITCH, 1.3, cap, 0.7, 0.0, 1.2, r)
		_add(poly[2], poly[3], F_DITCH, 1.3, cap, 0.7, 0.0, 1.2, r)
		if pc["kind"] == "cope":
			_add((poly[0] + poly[1]) * 0.5, (poly[2] + poly[3]) * 0.5, F_DITCH, 1.0, cap, 0.6, 0.0, 1.2, r)
	for rd: Dictionary in layout.roads:
		var pts: PackedVector2Array = rd["points"]
		match String(rd["kind"]):
			"dike":
				var crest := _dike_crest(pts, String(rd.get("name", "")))
				var first := _kind.size()
				_add_line(pts, F_DIKE, 3.0, crest, 0.0, 0.0, 2.5, 3.0 + 2.5 * 6.0)
				# Inside a town the dike's crest is a paved street, not a
				# grass embankment: Amsterdam's sea dike carried the Zeedijk
				# and Nieuwendijk (as the waterfront comments in
				# region_sites.gd note). Tag each crest segment that falls in
				# a town so _apply_segment paves it (cheaper than testing the
				# town polygons per raster cell).
				for sg in range(first, _kind.size()):
					var mid := Vector2((_ax[sg] + _bx[sg]) * 0.5, (_ay[sg] + _by[sg]) * 0.5)
					if _in_town(mid):
						_town_dike[sg] = true
			"road", "grid":
				# Not through a town's old core, built solid on its own
				# streets (RegionLayout.town_core).
				var zp := layout.town_plan("zijlmonde")
				for i in pts.size() - 1:
					if zp.is_empty() or RegionLayout.plan_k(zp, (pts[i] + pts[i + 1]) * 0.5) >= 0.0:
						_add(pts[i], pts[i + 1], F_ROAD, 2.5, 0.3, 0.0, 0.0, 2.0, 4.5)
			"towpath":
				_add_line(pts, F_ROAD, 1.3, 0.2, 0.0, 0.0, 2.0, 3.0)
			"track":
				_add_line(pts, F_ROAD, 1.6, 0.05, 1.0, 0.0, 2.0, 2.5)  # depth 1: a track
	# The ramparts: an earth wall inside the moat, broken at the gates.
	for st: Dictionary in layout.settlements:
		if st["kind"] != "town" or st.get("sketch", false):
			continue
		var poly: PackedVector2Array = st["poly"]
		var gates: Array[Vector2] = []
		for g: Dictionary in sites.list:
			if g["kind"] == "gate" and g.get("town", "") == st["id"]:
				gates.append(g["pos"])
		var run := PackedVector2Array()
		var ring := poly.duplicate()
		ring.append(poly[0])
		for i in ring.size() - 1:
			var a := ring[i]
			var b := ring[i + 1]
			var steps := maxi(1, ceili(a.distance_to(b) / 6.0))
			for k in steps:
				var q := a.lerp(b, float(k) / steps)
				var open := false
				for g in gates:
					if g.distance_to(q) < 22.0:
						open = true
				# The harbour side, along the inland sea, has quays, not a wall.
				if q.y < layout.shore_y(q.x) + 40.0:
					open = true
				if open:
					if run.size() > 1:
						_add_line(run, F_WALL, 4.0, 4.2, 0.0, 0.0, 1.2, 4.0 + 1.2 * 4.5)
					run = PackedVector2Array()
				else:
					run.append(q)
		if run.size() > 1:
			_add_line(run, F_WALL, 4.0, 4.2, 0.0, 0.0, 1.2, 4.0 + 1.2 * 4.5)
	# Yards: a low flat mound under each building, over the ditches.
	for st: Dictionary in sites.list:
		var pad: Vector3 = st["pad"]
		if pad.z <= 0.0:
			continue
		var seg := RegionSites.pad_segment(st)
		# One level for the whole yard: the mean land under it, so a yard on
		# a slope (a kade's flank) is flat too. Carried in the depth slot.
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var nrm := (b - a).normalized().orthogonal() if a != b else Vector2.UP
		var base := 0.0
		for q in [a, b, (a + b) * 0.5, (a + b) * 0.5 + nrm * float(seg[2]), (a + b) * 0.5 - nrm * float(seg[2])]:
			base += land_at(q.x, q.y)
		_add(a, b, F_PAD, seg[2], pad.z, base / 5.0, 0.0, 2.0, seg[2] + pad.z * 2.0 + 2.0)


## Where roads cross channels: a bridge, the channel carved on under it;
## where a dike crosses one, a sluice in the dike. Found by testing road
## against channel segments that share a bucket.
func _crossings() -> void:
	var hits := {}
	var found: Array = []
	for key: Vector2i in _buckets:
		var roads: Array[int] = []
		var chans: Array[int] = []
		for sg: int in _buckets[key]:
			if _kind[sg] == F_ROAD or _kind[sg] == F_DIKE or (_kind[sg] == F_STREET and _depth[sg] == 0.0):
				roads.append(sg)
			elif (_kind[sg] == F_CHANNEL or _kind[sg] == F_QUAY) and _hw[sg] <= 30.0:
				chans.append(sg)
		for r in roads:
			for c in chans:
				if _kind[r] == F_DIKE and _kind[c] == F_QUAY:
					continue  # a dike by a town canal crosses it nowhere
				var pair := r * 1000003 + c
				if hits.has(pair):
					continue
				hits[pair] = true
				var hit: Variant = Geometry2D.segment_intersects_segment(
					Vector2(_ax[r], _ay[r]), Vector2(_bx[r], _by[r]),
					Vector2(_ax[c], _ay[c]), Vector2(_bx[c], _by[c]))
				if hit == null:
					continue
				var p: Vector2 = hit
				var dup := false
				var sep := 60.0 if _kind[r] == F_DIKE else 14.0
				for f: Array in found:
					if (f[0] as Vector2).distance_to(p) < sep:
						dup = true
						break
				if not dup:
					found.append([p, r, c])
	for f: Array in found:
		var p: Vector2 = f[0]
		var r: int = f[1]
		var c: int = f[2]
		var rd := Vector2(_bx[r] - _ax[r], _by[r] - _ay[r]).normalized()
		var cd := Vector2(_bx[c] - _ax[c], _by[c] - _ay[c]).normalized()
		var sn := maxf(absf(rd.cross(cd)), 0.35)
		var half := (_hw[c] + 1.5) / sn
		var land := land_at(p.x, p.y)
		# Out in open water (a pier over a moat's line that runs on under
		# the sea floor) there's nothing to cross: the pier stays whole.
		if _big_at(p.x, p.y) != WorldData.NO_WATER:
			continue
		# A dike over a channel is a sluice in it; over a town moat a bridge
		# (a road into the town), unless the bridge's end would stand in
		# water (the sea dike over the moat's mouth, at a slant).
		var to_open := false
		for sgn in [-1.0, 1.0]:
			for k in [0.0, 4.0, 8.0]:
				var q: Vector2 = p + rd * sgn * (half + k)
				var wq := sample(q.x, q.y)
				if _big_at(q.x, q.y) != WorldData.NO_WATER or (wq.y != WorldData.NO_WATER and wq.y > wq.x):
					to_open = true
		if _kind[r] == F_DIKE and (not _moat.has(c) or to_open):
			var crest := _level[r]
			var foot := _hw[r] + _slope[r] * maxf(crest - land, 0.0) + 2.0
			# A lock 8 m wide at most, as they were; the dike dams the rest
			# of a wider channel (the channel is carved on only through it).
			var lw := minf(_hw[c] + 1.5, LOCK_HALF)
			# Through a dike at a slant the lock is longer: as long as the
			# dike is wide, measured along the channel, at its walls.
			foot = (foot + lw * absf(rd.dot(cd))) / sn
			_add(p - cd * foot, p + cd * foot, F_BRIDGE, lw + 0.3, 0.0, 0.0, 0.0, 1.0, lw + foot + 2.0)
			# The dike, slopes and all, across the channel either side of it:
			# its own segments near the lock, as they bend.
			var dam_r := (_hw[c] + _bank[c] + 6.0) / sn
			var reach_d := _hw[r] + _slope[r] * (crest - land + 4.0)
			var near_dike := {}
			var b0 := Vector2i(floori((p.x - dam_r) / BUCKET), floori((p.y - dam_r) / BUCKET))
			var b1 := Vector2i(floori((p.x + dam_r) / BUCKET), floori((p.y + dam_r) / BUCKET))
			for by in range(b0.y, b1.y + 1):
				for bx in range(b0.x, b1.x + 1):
					for sg: int in _buckets.get(Vector2i(bx, by), []):
						if _kind[sg] != F_DIKE or near_dike.has(sg):
							continue
						var sa := Vector2(_ax[sg], _ay[sg])
						var sb := Vector2(_bx[sg], _by[sg])
						if Geometry2D.get_closest_point_to_segment(p, sa, sb).distance_to(p) < dam_r:
							near_dike[sg] = true
			for sg: int in near_dike:
				_add(Vector2(_ax[sg], _ay[sg]), Vector2(_bx[sg], _by[sg]), F_DAM, _hw[sg], _level[sg], 0.0, 0.0, _slope[sg], reach_d)
			# The drawbridge lies square across the lock: flat ground at the
			# crest off each end of it, so the way over is square to it
			# where the dike crosses at a slant.
			var across := Vector2(-cd.y, cd.x)
			for sgn in [-1.0, 1.0]:
				var e0: Vector2 = p + across * sgn * (lw + 0.3)
				_add(e0, e0 + across * sgn * 8.0, F_DAM, 2.8, crest, 0.0, 0.0, _slope[r], 2.8 + _slope[r] * (crest - land + 4.0))
			var sl := sites.add("sluice", p, cd)
			sl["y"] = crest
			sl["scale"] = Vector3(lw * 2.0, 1.0, foot * 2.0 / 6.4)
			sl["road"] = rd  # the dike's line, which dams the channel beside the lock
			# Where the channel runs on to open water at another level, the
			# lock holds the difference: the chamber between its gates, and
			# beyond the outer gates the open water's level.
			var gate := 2.6 * foot * 2.0 / 6.4
			var levels := [_level[c], _level[c]]
			for side in [0, 1]:
				var sgn := -1.0 if side == 0 else 1.0
				for k in range(1, 40):
					var q := p + cd * sgn * k * 4.0
					var lv := _big_at(q.x, q.y)
					if lv == WorldData.NO_WATER:
						continue
					if absf(lv - _level[c]) > 0.05:
						levels[side] = lv
						_add(p + cd * sgn * gate, q + cd * sgn * 8.0, F_POOL, _hw[c] + 1.5, lv, 0.0, 0.0, 1.0, _hw[c] + 3.0)
					break
			sl["levels"] = levels
			if levels[0] != levels[1]:
				_add(p - cd * gate, p + cd * gate, F_POOL, lw, WorldData.NO_WATER, 0.0, 0.0, 1.0, lw + 2.0)
		else:
			var foot2 := _hw[r] + 1.5
			_add(p - rd * half, p + rd * half, F_BRIDGE, foot2, 0.0, 0.0, 0.0, 1.0, half + foot2 + 2.0)
			var br := sites.add("bridge", p, rd)
			# A dike's level is its crest; a road's is its height over the land.
			var dike := _kind[r] == F_DIKE
			br["y"] = _level[r] if dike else land + _level[r]
			# Never under the water it crosses (a canal raised above the
			# land): the deck's ends at least 0.6 m over it.
			var under := sample(p.x, p.y)
			if under.y != WorldData.NO_WATER:
				br["y"] = maxf(br["y"], under.y + 0.6)
			# Where the deck stands over the dry ground beyond an end (a
			# raised canal; a dike crossing the moat into the town), the
			# road ramps up to it, 1 in 12.
			for sgn in [-1.0, 1.0]:
				var a: Vector2 = p + rd * sgn * half
				var beyond: Vector2 = a + rd * sgn * 4.0
				var gr := sample(beyond.x, beyond.y)
				if gr.y != WorldData.NO_WATER and gr.y > gr.x:
					continue
				var lift: float = br["y"] - gr.x
				if lift > 0.05:
					var ramp := 2.0 + lift * 12.0
					_add(a, a + rd * sgn * ramp, F_RAMP, _hw[r], br["y"], gr.x - land_at(beyond.x, beyond.y), ramp, _slope[r], _hw[r] + _slope[r] * lift + 2.0)
			br["scale"] = Vector3(maxf(1.0, foot2 * 2.0 / 5.0), 1.0, half * 2.0 + 3.0)


## A reach of a river: between quays (in town) or banks.
func _river_run(run: PackedVector2Array, quays: bool, p: Array) -> void:
	if run.size() < 2:
		return
	var hw: float = p[0]
	if quays:
		_add_line(run, F_QUAY, hw, p[1], p[2], hw + 6.0, 0.3, hw + 8.0)
	else:
		_add_line(run, F_CHANNEL, hw, p[1], p[2], p[3], p[4], maxf(p[3], hw + float(p[4]) * 3.0) + 2.0)


## Sluices where a channel at its own level runs out into open water at
## another: the Amel's mouth at Zijlmonde, the Spaar's, the Lecht's.
func _mouths() -> void:
	for wt: Dictionary in layout.waters:
		var p: Array = CHANNELS.get(String(wt["id"]), CHANNELS.get(String(wt["kind"]), []))
		if p.is_empty() or wt["kind"] == "moat":
			continue
		var pts: PackedVector2Array = wt["points"]
		for from_end in [false, true]:
			var n := pts.size()
			var e := pts[n - 1 if from_end else 0]
			var open := _big_at(e.x, e.y)
			# Only where the open water stands at another level.
			if open == WorldData.NO_WATER or absf(open - float(p[1])) < 0.05:
				continue
			for k in n - 1:
				var i := n - 1 - k if from_end else k
				var q := pts[i]
				var lv := _big_at(q.x, q.y)
				if lv == WorldData.NO_WATER:
					var near := false
					for st: Dictionary in sites.list:
						if st["kind"] == "sluice" and (st["pos"] as Vector2).distance_to(q) < 120.0:
							near = true
							break
					if not near:
						var j := clampi(i + (-1 if from_end else 1), 0, n - 1)
						var dir := (pts[j] - q).normalized()
						var sl := sites.add("sluice", q, dir)
						var hw: float = p[0]
						sl["y"] = land_at(q.x + dir.y * (hw + 4.0), q.y - dir.x * (hw + 4.0)) + 0.3
						# Over the water either side of it.
						sl["y"] = maxf(sl["y"], maxf(float(p[1]), open) + 0.6)
						# The lock 8 m at most (the mouths here are of streams, no
						# wider; a wider one would need damming beside the lock).
						sl["scale"] = Vector3(minf(hw + 1.5, LOCK_HALF) * 2.0, 1.0, 1.4)
					break


## Whether a point lies inside a town's wall ring (a built settlement, not
## a sketched one).
func _in_town(p: Vector2) -> bool:
	for st: Dictionary in layout.settlements:
		if st["kind"] == "town" and not st.get("sketch", false):
			if Geometry2D.is_point_in_polygon(p, st["poly"] as PackedVector2Array):
				return true
	return false


## A dike's crest: a metre or so above the highest ground and water it
## stands between; the sea dikes higher.
func _dike_crest(pts: PackedVector2Array, dike_name: String) -> float:
	var tops := PackedFloat32Array()
	for i in range(0, pts.size(), 4):
		var p := pts[i]
		var top := -INF
		for o in [Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40), Vector2.ZERO]:
			top = maxf(top, land_at(p.x + o.x, p.y + o.y))
		tops.append(top)
	tops.sort()
	var crest := tops[tops.size() / 2] + 0.8
	if dike_name.contains("Binnenzee"):
		crest = maxf(crest, 2.2)
	# Dikes along the great river stand well above its water.
	var mid := pts[pts.size() / 2]
	if absf(absf(mid.y - layout.breede_y(mid.x)) - 580.0) < 40.0:
		crest = maxf(crest, great_level(mid.x) + 2.6)
	return crest


# -- filling a chunk ------------------------------------------------------------------------

func fill(x0: int, z0: int, n: int, heights: PackedFloat32Array, ground: PackedByteArray, water: PackedFloat32Array) -> bool:
	var cs := TerrainWorld.CELL_SIZE
	var sx := layout.size.x
	var sy := layout.size.y
	var count := n * n
	var ref := PackedFloat32Array()
	ref.resize(count)
	var base_g := PackedByteArray()
	base_g.resize(count)
	var bank := PackedFloat32Array()
	bank.resize(count)
	bank.fill(-INF)
	var dmin := PackedFloat32Array()
	dmin.resize(count)
	dmin.fill(INF)
	var raise := PackedFloat32Array()
	raise.resize(count)
	raise.fill(-INF)
	var carve_big := PackedFloat32Array()
	carve_big.resize(count)
	carve_big.fill(INF)
	var carve_small := PackedFloat32Array()
	carve_small.resize(count)
	carve_small.fill(INF)
	var pool := PackedFloat32Array()
	pool.resize(count)
	pool.fill(INF)
	var dam := PackedFloat32Array()
	dam.resize(count)
	dam.fill(-INF)
	var road_g := PackedByteArray()  # 0 none, else the ground kind
	road_g.resize(count)
	var on_road := PackedByteArray()
	on_road.resize(count)
	var quay := PackedByteArray()
	quay.resize(count)
	water.fill(WorldData.NO_WATER)
	var big := PackedFloat32Array()
	big.resize(count)

	# The land and its cover.
	for j in n:
		var y := minf((z0 + j) * cs, sy)
		for i in n:
			var x := minf((x0 + i) * cs, sx)
			var k := j * n + i
			var land := land_at(x, y)
			ref[k] = land
			var wx := x + 10.0 * _warp.get_noise_2d(x, y)
			var wy := y + 10.0 * _warp.get_noise_2d(y + 500.0, x)
			var cc := layout.cell_of(Vector2(clampf(wx, 0.0, sx - 1.0), clampf(wy, 0.0, sy - 1.0)))
			var c := _cover[layout.idx(cc.x, cc.y)]
			var e := land + 0.05 * _relief.get_noise_2d(x, y)
			if c == Cover.DUNE:
				e += 2.2 * _dune.get_noise_2d(x, y)
			elif c == Cover.DUNE_VALLEY or c == Cover.GEEST or c == Cover.HEATH or c == Cover.WOOD:
				e += 0.35 * _dune.get_noise_2d(x, y)
			heights[k] = e
			base_g[k] = c
			water[k] = _big_at(x, y)
			big[k] = water[k]

	# Features.
	var seen := {}
	var b0 := Vector2i(floori(x0 * cs / BUCKET), floori(z0 * cs / BUCKET))
	var b1 := Vector2i(floori((x0 + n) * cs / BUCKET), floori((z0 + n) * cs / BUCKET))
	for by in range(b0.y, b1.y + 1):
		for bx in range(b0.x, b1.x + 1):
			for s: int in _buckets.get(Vector2i(bx, by), []):
				if seen.has(s):
					continue
				seen[s] = true
				_apply_segment(s, x0, z0, n, ref, big, bank, dmin, raise, carve_big, carve_small, road_g, on_road, quay, water, pool, dam)

	# Combine: ditches down, then river banks up over them (ditches stop at
	# the bank), roads and dikes up, channels down (small channels not under
	# a road: the road crosses on a dam).
	var wet := false
	for k in count:
		var e := heights[k]
		e = minf(e, dmin[k])
		e = maxf(e, bank[k])
		e = maxf(e, raise[k])
		e = minf(e, carve_big[k])
		if on_road[k] != 1:  # no road, or a bridge over the channel
			e = minf(e, carve_small[k])
		# A dike across a channel beside a sluice: its slopes stand in the
		# water (not cut sheer by the channel), outside the lock's cut.
		if on_road[k] & 2 == 0:
			e = maxf(e, dam[k])
		heights[k] = e
		if pool[k] != INF and water[k] != WorldData.NO_WATER:
			water[k] = pool[k]
		var g := base_g[k]
		var lv := water[k]
		if lv != WorldData.NO_WATER:
			wet = true
		if lv != WorldData.NO_WATER and lv - e > 0.3:
			if not (g in [Cover.SEA, Cover.INLAND_SEA, Cover.LAKE]):
				g = BED
		elif lv != WorldData.NO_WATER and lv > e - 0.3 and not (g in [Cover.TOWN, Cover.BEACH, Cover.DUNE, Cover.SEA, Cover.INLAND_SEA]):
			g = REED  # the shallows and the waterline
		elif road_g[k] != 0:
			g = road_g[k]
		elif quay[k] != 0:
			g = QUAY
		elif g == Cover.TOWN:
			g = GARDEN
		ground[k] = g
	return wet


func _apply_segment(s: int, x0: int, z0: int, n: int, ref: PackedFloat32Array, big: PackedFloat32Array,
		bank: PackedFloat32Array, dmin: PackedFloat32Array, raise: PackedFloat32Array,
		carve_big: PackedFloat32Array, carve_small: PackedFloat32Array, road_g: PackedByteArray,
		on_road: PackedByteArray, quay: PackedByteArray, water: PackedFloat32Array, pool: PackedFloat32Array, dam: PackedFloat32Array) -> void:
	var cs := TerrainWorld.CELL_SIZE
	var ax := _ax[s]
	var ay := _ay[s]
	var vx := _bx[s] - ax
	var vy := _by[s] - ay
	var l2 := maxf(vx * vx + vy * vy, 1e-6)
	var rad := _rad[s]
	var kind := _kind[s]
	var hw := _hw[s]
	var level := _level[s]
	var depth := _depth[s]
	var slope := _slope[s]
	var bnk := _bank[s]
	var i0 := maxi(0, ceili((minf(ax, ax + vx) - rad) / cs) - x0)
	var i1 := mini(n - 1, floori((maxf(ax, ax + vx) + rad) / cs) - x0)
	var j0 := maxi(0, ceili((minf(ay, ay + vy) - rad) / cs) - z0)
	var j1 := mini(n - 1, floori((maxf(ay, ay + vy) + rad) / cs) - z0)
	for j in range(j0, j1 + 1):
		var py := (z0 + j) * cs
		for i in range(i0, i1 + 1):
			var px := (x0 + i) * cs
			var t := clampf(((px - ax) * vx + (py - ay) * vy) / l2, 0.0, 1.0)
			var dx := px - (ax + t * vx)
			var dy := py - (ay + t * vy)
			var d := sqrt(dx * dx + dy * dy)
			if d > rad:
				continue
			var k := j * n + i
			# Where a channel runs into open water, the open water's level wins.
			var open := big[k] != WorldData.NO_WATER
			match kind:
				F_CHANNEL, F_QUAY:
					if d < bnk:
						bank[k] = maxf(bank[k], level + 0.35)
					var prof := level - depth + maxf(0.0, d - (hw - slope * depth)) / slope
					if hw > 30.0:
						carve_big[k] = minf(carve_big[k], prof)
					else:
						carve_small[k] = minf(carve_small[k], prof)
					if d <= hw + 1.0 and not open:
						water[k] = maxf(water[k], level)
					if kind == F_QUAY and d < hw + 5.5:
						quay[k] = 1
				F_GREAT:
					var ghw := layout.breede_half(px)
					var glv := great_level(px)
					var gp := glv - depth + maxf(0.0, d - (ghw - slope * depth)) / slope
					carve_big[k] = minf(carve_big[k], gp)
					if d <= ghw + 2.0 and not open:
						water[k] = maxf(water[k], glv)
				F_BASIN:
					# A gang's water on its own level, on kades with sloping
					# flanks (1:2) where it stands above the land round it.
					# No kade out in open water: a molensloot's mouth opens into
					# its mere.
					if not open:
						bank[k] = maxf(bank[k], level + 0.35 - maxf(0.0, d - bnk) * 0.5)
					var bp := level - depth + maxf(0.0, d - (hw - slope * depth)) / slope
					carve_small[k] = minf(carve_small[k], bp)
					if d <= hw + 0.5:
						water[k] = maxf(water[k], level)
				F_SHORE:
					if d < bnk and not open:
						bank[k] = maxf(bank[k], level + 0.35)
				F_DITCH:
					var lv := minf(ref[k] - DITCH_DROP, level)
					var dp := lv - depth + maxf(0.0, d - (hw - slope * depth)) / slope
					dmin[k] = minf(dmin[k], dp)
					if d <= hw + 0.5 and not open:
						water[k] = maxf(water[k], lv)
				F_DIKE:
					var crest := level
					if _town_dike.has(s):
						# Inside a town the sea dike is a paved street, not a
						# grass embankment with a narrow crown (Amsterdam's
						# Zeedijk and Nieuwendijk were streets; my own
						# reading). Lower it to a low, near-flat paved top that
						# sits just above the town's grade and reaches out to
						# the waterfront houses on both sides, so they front a
						# continuous street instead of grassy banks. The sea is
						# still held by the shore and quay beyond the houses,
						# not by this crown.
						var top := ref[k] + TOWN_DIKE_CAMBER
						raise[k] = maxf(raise[k], top - maxf(0.0, d - TOWN_DIKE_HALF) / slope)
						if d < TOWN_DIKE_HALF + 1.0:
							on_road[k] |= 1
						if d < TOWN_DIKE_HALF:
							road_g[k] = Cover.TOWN
					else:
						raise[k] = maxf(raise[k], crest - maxf(0.0, d - hw) / slope)
						if d < hw + 1.0:
							on_road[k] |= 1
						if d < 1.6:
							road_g[k] = ROAD
						elif road_g[k] == 0 and crest - maxf(0.0, d - hw) / slope > ref[k] + 0.08:
							road_g[k] = DIKE
				F_ROAD:
					var top := ref[k] + level
					raise[k] = maxf(raise[k], top - maxf(0.0, d - hw) / slope)
					if d < hw + 0.5:
						on_road[k] |= 1
					if d < hw:
						road_g[k] = TRACK if depth > 0.5 else ROAD
				F_WALL:
					# The rampart: level is its height above the town.
					raise[k] = maxf(raise[k], ref[k] + level - maxf(0.0, d - hw) / slope)
					if road_g[k] == 0 and d < hw + level * slope - 0.5:
						road_g[k] = DIKE
				F_BRIDGE:
					if d < hw:
						on_road[k] |= 2
				F_STREET:
					if d < hw:
						road_g[k] = Cover.TOWN
				F_DAM:
					dam[k] = maxf(dam[k], level - maxf(0.0, d - hw) / slope)
				F_POOL:
					# A lock's chamber (level NO_WATER: the game draws its
					# water, at whatever level it's at) or the channel beyond
					# it, at the level of the open water it runs out to.
					# Square at its ends (at the gates), not rounded past them.
					if d <= hw and t > 0.0 and t < 1.0:
						pool[k] = level
				F_RAMP:
					# level: the deck's height; depth: the road's over the
					# land; bank: the ramp's length, the first 2 m flat.
					var u := clampf((t * bnk - 2.0) / maxf(bnk - 2.0, 0.1), 0.0, 1.0)
					var top := lerpf(level, ref[k] + depth, u)
					raise[k] = maxf(raise[k], top - maxf(0.0, d - hw) / slope)
					if d < hw:
						road_g[k] = ROAD
				F_PAD:
					# depth holds the yard's base: the mean land under it.
					raise[k] = maxf(raise[k], depth + level - maxf(0.0, d - hw) / slope)
					if d < hw:
						dmin[k] = minf(dmin[k], depth + level)  # flat: dune bumps cut down too
					if d < hw + 0.5:
						on_road[k] |= 1
					if d < hw - 2.0 and road_g[k] == 0:
						road_g[k] = YARD


# -- looks ----------------------------------------------------------------------------------

func ground_colour(ground: int, _h: float, x := 0.0, z := 0.0) -> Color:
	var c: Color = COLOURS.get(ground, GRASS)
	# A slow patchwork over the meadows and fields (hay and grazing, wetter
	# and drier ground), so the green isn't one flat colour.
	if ground in [Cover.PEAT, Cover.DRAINED, Cover.CLAY, Cover.BASIN, Cover.FLOODPLAIN, Cover.GEEST, Cover.LEVEE, DIKE, Cover.HEATH, Cover.ES]:
		var t := _tint.get_noise_2d(x, z)
		c = c.lightened(maxf(t, 0.0) * 0.12).darkened(maxf(-t, 0.0) * 0.1)
	if ground in [Cover.PEAT, Cover.DRAINED, Cover.CLAY, Cover.BASIN, Cover.FLOODPLAIN]:
		c = parcel_tint(c, x, z)
	# The alpha tells the ground shader the surface: paved (town streets
	# and quays), bare (roads, tracks, yards) or growing.
	if ground == Cover.TOWN or ground == QUAY:
		c.a = 0.5
	elif ground == ROAD or ground == TRACK or ground == YARD:
		c.a = 0.75
	return c


## Each strip or plot in the meadows has its own state: grazed, hay grown
## long (yellower), lately mown (paler, in swathes along the strip) or wet
## and rushy (darker, bluer). Picked from the parcel's id, so stable.
func parcel_tint(c: Color, x: float, z: float) -> Color:
	var id := parcel_at(x, z)
	if id < 0:
		return c
	var hsh := float((id * 2654435761) & 0xffff) / 65535.0
	if hsh < 0.42:
		return c
	if hsh < 0.66:
		return Color(c.r * 1.1, c.g * 1.05, c.b * 0.82)
	if hsh < 0.84:
		var pc: Dictionary = layout.parcels[id]
		var across := (Vector2(x, z) - (pc["base"] as Vector2)).dot((pc["dir"] as Vector2).orthogonal())
		var swathe := 0.04 if fposmod(across, 4.0) < 2.0 else 0.0
		return c.lightened(0.1 + swathe)
	return Color(c.r * 0.86, c.g * 0.93, c.b * 0.95)


## The parcel a point is in, or -1: from the 16 m raster, and from the
## parcel outlines where it sits next to another parcel's cells, so the
## edges are exact (they're where the ditches are).
func parcel_at(x: float, z: float) -> int:
	var cc := layout.cell_of(Vector2(x, z))
	var id: int = layout.parcel[layout.idx(cc.x, cc.y)]
	var near := {}
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var nx: int = clampi(cc.x + dx, 0, layout.w - 1)
			var ny: int = clampi(cc.y + dy, 0, layout.h - 1)
			var o: int = layout.parcel[layout.idx(nx, ny)]
			if o >= 0:
				near[o] = true
	if near.size() == 1 and id >= 0:
		return id
	var p := Vector2(x, z)
	for o: int in near:
		if Geometry2D.is_point_in_polygon(p, layout.parcels[o]["poly"]):
			return o
	return -1


func steep_colour() -> Color:
	return COLOURS[Cover.DUNE]


func ground_name(ground: int) -> String:
	return NAMES.get(ground, "")


## Grass by ground; no trees from the island's scatter (RegionProps plants
## the region's trees by landscape).
func density(ground: int, kind: int) -> float:
	return DENSITY[ground][kind] if DENSITY.has(ground) else (1.0 if kind == 0 else 0.0)


func has_ground() -> bool:
	return true
