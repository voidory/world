class_name WorldGenerator
extends RefCounted
## Generates the base island as WorldData. Deterministic for a given seed and
## settings. Run it with tools/generate_world.gd; treat the result as a first
## draft to sculpt over, not the finished world.
##
## Steps:
##   1. Shape: an island mask with a warped, noisy coastline; rolling hills
##      everywhere; a ridged mountain range where a mask noise allows it.
##   2. Hydrology at 4 m resolution: fill hollows so every slope drains to the
##      sea, then carve valleys with stream-power erosion (Braun & Willett 2013,
##      implicit), then let over-steep slopes slump. Only the carving is added
##      back onto the 1 m map (so fine detail survives); hollows keep their
##      original beds and become lakes, with their surface at the spill level.
##   3. Biomes from height, slope, moisture (noise + drainage), and lakes.
##   4. A spawn point on flat meadow near the south coast, and landmark
##      suggestions: the most prominent peaks, spread apart.

var size := 1025  ## vertices per side; (size - 1) must be divisible by HYDRO_STEP
var seed_value := 2027
var sea_depth := 22.0
var hill_height := 16.0
var mountain_height := 75.0
var erosion_iterations := 10
var erosion_k := 0.005
var talus_degrees := 38.0
var river_area := 6000.0  ## upstream m² at which a channel counts as a river
var landmark_count := 5

const HYDRO_STEP := 4  ## metres per hydrology cell

var _log: Callable = func(_s: String) -> void: pass


func set_logger(f: Callable) -> void:
	_log = f


func generate() -> WorldData:
	var t0 := Time.get_ticks_msec()
	var n := size
	var h := _shape(n)
	_log.call("shape %d ms" % (Time.get_ticks_msec() - t0))

	var hydro := _hydrology(h, n)
	_log.call("hydrology %d ms" % (Time.get_ticks_msec() - t0))

	var data := WorldData.new()
	data.size = n
	data.heights = h
	data.flow = hydro.flow
	data.water = hydro.water
	data.biomes = _biomes(h, n, hydro.flow, hydro.water)
	_log.call("biomes %d ms" % (Time.get_ticks_msec() - t0))
	data.spawn = _pick_spawn(data)
	data.landmarks = _pick_landmarks(data)
	data.settings = {
		"size": size, "seed": seed_value, "sea_depth": sea_depth, "hill_height": hill_height,
		"mountain_height": mountain_height, "erosion_iterations": erosion_iterations,
		"erosion_k": erosion_k, "talus_degrees": talus_degrees, "river_area": river_area,
	}
	_log.call("done %d ms" % (Time.get_ticks_msec() - t0))
	return data


# --- 1. Shape ----------------------------------------------------------------

func _noise(freq: float, octaves: int, kind := FastNoiseLite.FRACTAL_FBM, offset := 0) -> FastNoiseLite:
	var f := FastNoiseLite.new()
	f.seed = seed_value + offset
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.fractal_type = kind
	f.fractal_octaves = octaves
	f.frequency = freq
	return f


func _shape(n: int) -> PackedFloat32Array:
	# Frequencies are per metre, scaled so the look holds at any map size.
	var s := 1024.0 / (n - 1)
	var warp := _noise(0.0035 * s, 3, FastNoiseLite.FRACTAL_FBM, 1)
	var coast := _noise(0.004 * s, 4, FastNoiseLite.FRACTAL_FBM, 2)
	var hills := _noise(0.0055 * s, 5, FastNoiseLite.FRACTAL_FBM, 3)
	var ridge := _noise(0.0045 * s, 5, FastNoiseLite.FRACTAL_RIDGED, 4)
	var range_mask := _noise(0.0022 * s, 2, FastNoiseLite.FRACTAL_FBM, 5)
	var h := PackedFloat32Array()
	h.resize(n * n)
	var inv := 2.0 / (n - 1)
	for z in n:
		var v := z * inv - 1.0
		for x in n:
			var u := x * inv - 1.0
			var wx := warp.get_noise_2d(x, z) * 0.18
			var wz := warp.get_noise_2d(x + 7919, z - 3571) * 0.18
			var d := Vector2(u + wx, v + wz).length() + coast.get_noise_2d(x, z) * 0.18
			var land := 1.0 - smoothstep(0.5, 0.92, d)
			var hill := hills.get_noise_2d(x, z) * 0.5 + 0.5
			var mtn := smoothstep(-0.15, 0.7, range_mask.get_noise_2d(x, z) + 0.25 - d * 0.55)
			var r := ridge.get_noise_2d(x, z) * 0.5 + 0.5
			var top := 1.0 + hill * hill_height + mtn * mtn * r * r * mountain_height
			# Coastline at land = 0.2: a sloping sea floor below, then a low beach
			# shelf about 1 m high before the hills rise.
			var s_ := land - 0.2
			if s_ < 0.0:
				h[z * n + x] = sea_depth * s_ / 0.2
			else:
				h[z * n + x] = smoothstep(0.0, 0.03, s_) + (top - 1.0) * smoothstep(0.02, 0.5, s_)
	return h


# --- 2. Hydrology --------------------------------------------------------------

func _hydrology(h: PackedFloat32Array, n: int) -> Dictionary:
	var step := HYDRO_STEP
	var c := (n - 1) / step + 1
	var orig := PackedFloat32Array()
	orig.resize(c * c)
	for z in c:
		for x in c:
			orig[z * c + x] = h[(z * step) * n + x * step]
	# Erode a filled copy, so water is routed across hollows to the sea.
	var filled := orig.duplicate()
	_priority_flood(filled, c)
	var eroded := filled.duplicate()
	for it in erosion_iterations:
		_erode(eroded, c, float(step))
	_thermal(eroded, c, float(step), 6)
	# Keep only the carving: hollows keep their beds and hold lakes.
	var delta := PackedFloat32Array()
	delta.resize(c * c)
	var ground := PackedFloat32Array()
	ground.resize(c * c)
	for i in c * c:
		delta[i] = eroded[i] - filled[i]
		ground[i] = orig[i] + delta[i]
	var surface := ground.duplicate()
	_priority_flood(surface, c)  # lake levels after erosion lowered the outlets
	var area := _erode(surface.duplicate(), c, float(step), 0.0)  # drainage only
	var lake := PackedFloat32Array()
	lake.resize(c * c)
	for i in c * c:
		lake[i] = surface[i] - ground[i]

	# Add the carving back onto the fine map, bilinearly.
	var fine_flow := PackedFloat32Array()
	fine_flow.resize(n * n)
	var fine_water := PackedFloat32Array()
	fine_water.resize(n * n)
	for z in n:
		var fz := float(z) / step
		var z0 := mini(int(fz), c - 2)
		var tz := fz - z0
		for x in n:
			var fx := float(x) / step
			var x0 := mini(int(fx), c - 2)
			var tx := fx - x0
			var i00 := z0 * c + x0
			var i := z * n + x
			h[i] += _bilerp(delta, i00, c, tx, tz)
			fine_flow[i] = _bilerp(area, i00, c, tx, tz)
			var level := _bilerp(surface, i00, c, tx, tz)
			var deep := _bilerp(lake, i00, c, tx, tz)
			fine_water[i] = level if deep > 0.3 and level > 0.0 and level > h[i] else WorldData.NO_WATER
	return {"flow": fine_flow, "water": fine_water}


func _bilerp(a: PackedFloat32Array, i00: int, c: int, tx: float, tz: float) -> float:
	return lerpf(lerpf(a[i00], a[i00 + 1], tx), lerpf(a[i00 + c], a[i00 + c + 1], tx), tz)


const _N8: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


## Barnes et al. (2014) priority-flood with epsilon: raises every land hollow
## just enough that it drains, so rivers run unbroken to the sea.
func _priority_flood(h: PackedFloat32Array, c: int) -> void:
	var heap := _Heap.new()
	var closed := PackedByteArray()
	closed.resize(c * c)
	for z in c:
		for x in c:
			var i := z * c + x
			if h[i] < 0.0 or x == 0 or z == 0 or x == c - 1 or z == c - 1:
				closed[i] = 1
				heap.push(h[i], i)
	var eps := 0.001
	while heap.size() > 0:
		var i := heap.pop()
		var x := i % c
		var z := i / c
		for d in _N8:
			var nx := x + d.x
			var nz := z + d.y
			if nx < 0 or nz < 0 or nx >= c or nz >= c:
				continue
			var j := nz * c + nx
			if closed[j]:
				continue
			closed[j] = 1
			if h[j] <= h[i] + eps:
				h[j] = h[i] + eps
			heap.push(h[j], j)


## One implicit stream-power step: each cell drains to its steepest lower
## neighbour, upstream area accumulates downhill, and each cell is pulled
## toward its receiver by F = K·sqrt(area)/distance. Sea cells are base level.
## Returns upstream area per cell in m².
func _erode(h: PackedFloat32Array, c: int, cell: float, k := -1.0) -> PackedFloat32Array:
	if k < 0.0:
		k = erosion_k
	var count := c * c
	var rcv := PackedInt32Array()
	rcv.resize(count)
	var dist := PackedFloat32Array()
	dist.resize(count)
	for z in c:
		for x in c:
			var i := z * c + x
			rcv[i] = i
			if h[i] < 0.0:
				continue
			var best := 0.0
			for d in _N8:
				var nx := x + d.x
				var nz := z + d.y
				if nx < 0 or nz < 0 or nx >= c or nz >= c:
					continue
				var j := nz * c + nx
				var dd := cell * (1.4142136 if d.x != 0 and d.y != 0 else 1.0)
				var s := (h[i] - h[j]) / dd
				if s > best:
					best = s
					rcv[i] = j
					dist[i] = dd
	var order := _argsort(h)
	var area := PackedFloat32Array()
	area.resize(count)
	area.fill(cell * cell)
	for k_i in range(count - 1, -1, -1):
		var i := order[k_i]
		if rcv[i] != i:
			area[rcv[i]] += area[i]
	if k > 0.0:
		for k_i in count:
			var i := order[k_i]
			var r := rcv[i]
			if r != i:
				var f := k * sqrt(area[i]) / dist[i]
				h[i] = (h[i] + f * h[r]) / (1.0 + f)
	return area


## Indices of `h` sorted by value, ascending (via packed keys and a native sort).
func _argsort(h: PackedFloat32Array) -> PackedInt32Array:
	var count := h.size()
	var bits := 1
	while (1 << bits) < count:
		bits += 1
	var keys := PackedFloat64Array()
	keys.resize(count)
	var scale := float(1 << bits)
	for i in count:
		keys[i] = floorf((h[i] + 1000.0) * 1000.0) * scale + i
	keys.sort()
	var mask := (1 << bits) - 1
	var out := PackedInt32Array()
	out.resize(count)
	for k in count:
		out[k] = int(keys[k]) & mask
	return out


## Slopes steeper than the talus angle shed material downhill.
func _thermal(h: PackedFloat32Array, c: int, cell: float, passes: int) -> void:
	var talus := tan(deg_to_rad(talus_degrees)) * cell
	for p in passes:
		for z in range(1, c - 1):
			for x in range(1, c - 1):
				var i := z * c + x
				if h[i] < 0.0:
					continue
				for d in [1, -1, c, -c]:
					var j: int = i + d
					var diff := h[i] - h[j]
					if diff > talus:
						var m := (diff - talus) * 0.25
						h[i] -= m
						h[j] += m


# --- 3. Biomes -------------------------------------------------------------------

func _biomes(h: PackedFloat32Array, n: int, flow: PackedFloat32Array, water: PackedFloat32Array) -> PackedByteArray:
	var s := 1024.0 / (n - 1)
	var wet_noise := _noise(0.006 * s, 3, FastNoiseLite.FRACTAL_FBM, 6)
	var out := PackedByteArray()
	out.resize(n * n)
	var rock_slope := tan(deg_to_rad(36.0))
	var log_river := log(river_area)
	for z in n:
		for x in n:
			var i := z * n + x
			var y := h[i]
			var b := WorldData.Biome.MEADOW
			if y < 0.0:
				b = WorldData.Biome.SEA
			elif water[i] > y:
				b = WorldData.Biome.LAKE
			else:
				var gx := h[z * n + mini(x + 1, n - 1)] - h[z * n + maxi(x - 1, 0)]
				var gz := h[mini(z + 1, n - 1) * n + x] - h[maxi(z - 1, 0) * n + x]
				var slope := Vector2(gx, gz).length() * 0.5
				var moist := wet_noise.get_noise_2d(x, z) * 0.5 + 0.5
				moist += clampf((log(maxf(flow[i], 1.0)) - log_river + 3.0) / 6.0, 0.0, 0.4)
				moist -= y * 0.004
				if slope > rock_slope:
					b = WorldData.Biome.ROCK
				elif y < 1.8 and slope < 0.25:
					b = WorldData.Biome.BEACH
				elif flow[i] > river_area or _near_lake(water, n, x, z):
					b = WorldData.Biome.WETLAND
				elif y > 62.0:
					b = WorldData.Biome.ALPINE
				elif moist > 0.56 and y < 48.0:
					b = WorldData.Biome.FOREST
				elif moist < 0.36 or y > 40.0:
					b = WorldData.Biome.HEATH
			out[i] = b
	return out


func _near_lake(water: PackedFloat32Array, n: int, x: int, z: int) -> bool:
	for d in [Vector2i(3, 0), Vector2i(-3, 0), Vector2i(0, 3), Vector2i(0, -3)]:
		var px: int = clampi(x + d.x, 0, n - 1)
		var pz: int = clampi(z + d.y, 0, n - 1)
		if water[pz * n + px] != WorldData.NO_WATER:
			return true
	return false


# --- 4. Spawn and landmarks ----------------------------------------------------

func _pick_spawn(data: WorldData) -> Vector3:
	var n := data.size
	var target := Vector2((n - 1) * 0.5, (n - 1) * 0.78)
	var best := INF
	var spot := Vector3((n - 1) * 0.5, 0.0, (n - 1) * 0.5)
	for z in range(4, n - 4, 4):
		for x in range(4, n - 4, 4):
			var i := z * n + x
			if data.biomes[i] != WorldData.Biome.MEADOW:
				continue
			var y := data.heights[i]
			var flat := absf(data.heights[i + 4] - data.heights[i - 4]) + absf(data.heights[i + 4 * n] - data.heights[i - 4 * n])
			var score := Vector2(x, z).distance_to(target) / 40.0 + absf(y - 6.0) * 0.5 + flat * 2.0
			if score < best:
				best = score
				spot = Vector3(x, y, z)
	return spot


## Peaks ranked by prominence over their surroundings (a proxy for being seen
## from far off), kept at least a fifth of the map apart.
func _pick_landmarks(data: WorldData) -> Array[Dictionary]:
	var n := data.size
	var h := data.heights
	var stride := 8
	var radius := maxi(16, (n - 1) / 16)
	var cands: Array[Dictionary] = []
	for z in range(stride, n - stride, stride):
		for x in range(stride, n - stride, stride):
			var y := h[z * n + x]
			if y < 8.0:
				continue
			var top := true
			for d in _N8:
				if h[(z + d.y * stride) * n + x + d.x * stride] > y:
					top = false
					break
			if not top:
				continue
			var lo := y
			for a in 16:
				var ang := a * TAU / 16.0
				var px := clampi(x + roundi(cos(ang) * radius), 0, n - 1)
				var pz := clampi(z + roundi(sin(ang) * radius), 0, n - 1)
				lo = minf(lo, h[pz * n + px])
			cands.append({"position": Vector3(x, y, z), "score": (y - lo) + y * 0.25, "kind": "peak"})
	cands.sort_custom(func(a, b): return a.score > b.score)
	var out: Array[Dictionary] = []
	var apart := (n - 1) / 5.0
	for cand in cands:
		var ok := true
		for o in out:
			if Vector2(cand.position.x, cand.position.z).distance_to(Vector2(o.position.x, o.position.z)) < apart:
				ok = false
				break
		if ok:
			out.append(cand)
		if out.size() >= landmark_count:
			break
	return out


# --- Preview ------------------------------------------------------------------

## A shaded-relief map: biome colours lit from the north-west, 10 m contours,
## rivers, the spawn (white) and landmark suggestions (red, numbered by rank).
static func preview(data: WorldData, px: int = 512) -> Image:
	var n := data.size
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var light := Vector3(-1, 1.6, -1).normalized()
	var k := float(n - 1) / px
	for pz in px:
		for pxx in px:
			var x := mini(int(pxx * k), n - 2)
			var z := mini(int(pz * k), n - 2)
			var i := z * n + x
			var y := data.heights[i]
			var c: Color = WorldData.BIOME_COLOURS[data.biomes[i]]
			if y < 0.0:
				c = c.lerp(Color(0.06, 0.16, 0.28), clampf(-y / 22.0, 0.0, 1.0))
			elif data.water[i] > y:
				c = c.lerp(Color(0.1, 0.28, 0.45), clampf((data.water[i] - y) / 4.0, 0.2, 1.0))
			else:
				var nrm := Vector3(data.heights[i] - data.heights[i + 1], 1.0, data.heights[i] - data.heights[i + n]).normalized()
				c = c * (0.55 + 0.6 * maxf(0.0, nrm.dot(light)))
				var step := maxi(1, int(k))
				if floori(y / 10.0) != floori(data.heights[mini(i + step, n * n - 1)] / 10.0):
					c = c.darkened(0.25)
				if data.flow[i] > 6000.0:
					c = c.lerp(Color(0.2, 0.45, 0.75), 0.8)
			img.set_pixel(pxx, pz, Color(minf(c.r, 1), minf(c.g, 1), minf(c.b, 1)))
	_dot(img, data.spawn / k, 5, Color.WHITE)
	for r in data.landmarks.size():
		var p: Vector3 = data.landmarks[r].position / k
		_dot(img, p, 7 - mini(r, 3), Color(0.9, 0.15, 0.1))
	return img


static func _dot(img: Image, p: Vector3, r: int, col: Color) -> void:
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dz * dz <= r * r:
				var x := int(p.x) + dx
				var z := int(p.z) + dz
				if x >= 0 and z >= 0 and x < img.get_width() and z < img.get_height():
					img.set_pixel(x, z, col if dx * dx + dz * dz <= (r - 2) * (r - 2) else Color.BLACK)


## Binary min-heap of (key, value) for the priority flood.
class _Heap:
	var keys := PackedFloat32Array()
	var vals := PackedInt32Array()
	var n := 0

	func size() -> int:
		return n

	func push(k: float, v: int) -> void:
		if n == keys.size():
			keys.resize(maxi(16, n * 2))
			vals.resize(maxi(16, n * 2))
		var i := n
		n += 1
		while i > 0:
			var p := (i - 1) >> 1
			if keys[p] <= k:
				break
			keys[i] = keys[p]
			vals[i] = vals[p]
			i = p
		keys[i] = k
		vals[i] = v

	func pop() -> int:
		var top := vals[0]
		n -= 1
		var k := keys[n]
		var v := vals[n]
		var i := 0
		while true:
			var l := i * 2 + 1
			if l >= n:
				break
			var r := l + 1
			var m := r if r < n and keys[r] < keys[l] else l
			if keys[m] >= k:
				break
			keys[i] = keys[m]
			vals[i] = vals[m]
			i = m
		keys[i] = k
		vals[i] = v
		return top
