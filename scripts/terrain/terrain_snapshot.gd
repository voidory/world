class_name TerrainSnapshot
extends RefCounted
## A self-contained copy of the ground around one chunk, for building that
## chunk on a worker thread: the 3 x 3 storage chunks centred on it (base
## heights, ground and water, with the edits as they stood), plus the locked
## footprints. It answers the same queries as TerrainWorld that a chunk's
## mesh and its plants ask (vertex_height, get_height, is_underwater ...),
## so the same build code runs on either. Base chunks the world didn't have
## yet are made here, from the source, and handed back in new_bases.
##
## Nothing here touches the world or the scene tree, so a worker may use it
## while the main thread goes on; the source is only read.

const CELL_SIZE := TerrainWorld.CELL_SIZE

var source: TerrainSource
var coord: Vector2i
var n := 32
var verts_x := 0
var verts_z := 0
var has_table := false
## Bumped by the world when the chunk's ground changes; a result built from
## an older serial is thrown away.
var serial := 0
## The world's generation (generate() starts a new one; its bases differ).
var generation := 0
var _sc0 := Vector2i.ZERO
var _bases: Array = []  # 9 of TerrainWorld._Base (null until made)
var _deltas: Array = []  # 9 PackedFloat32Array (empty: no edits)
var _zones: Array[Vector3] = []
var _rects: Array[Rect2] = []
## Storage chunk -> TerrainWorld._Base made on the worker.
var new_bases := {}
## What the build made (set by the job).
var result: Dictionary = {}


## Called on the main thread: copies what the build needs from the world.
func _init(world: TerrainWorld, p_coord: Vector2i) -> void:
	source = world.source
	coord = p_coord
	n = world.chunk_cells
	verts_x = world.verts_x
	verts_z = world.verts_z
	has_table = world._has_table
	serial = world.chunk_serial(p_coord)
	generation = world._generation
	_sc0 = p_coord - Vector2i.ONE
	_zones = world._protected_zones.duplicate()
	_rects = world._locked_rects.duplicate()
	for j in 3:
		for i in 3:
			var sc := _sc0 + Vector2i(i, j)
			_bases.append(world._bases.get(sc))
			var d = world._deltas.get(sc)
			_deltas.append(d.d if d else PackedFloat32Array())


## Called on the worker before any query: makes the missing base chunks.
func make_bases() -> void:
	var max_sc := Vector2i((verts_x - 1) / n, (verts_z - 1) / n)
	for k in 9:
		if _bases[k] != null:
			continue
		var sc := _sc0 + Vector2i(k % 3, k / 3)
		if sc.x < 0 or sc.y < 0 or sc.x > max_sc.x or sc.y > max_sc.y:
			continue
		var b := TerrainWorld._Base.new()
		b.h.resize(n * n)
		b.g.resize(n * n)
		b.w.resize(n * n)
		if not source.fill(sc.x * n, sc.y * n, n, b.h, b.g, b.w):
			b.w = PackedFloat32Array()
		_bases[k] = b
		new_bases[sc] = b


# Which of the nine storage chunks a vertex is in, and where in it. Vertices
# are clamped to the map, then to the snapshot (a query past the margin
# reads the nearest vertex held).
func _slot(ix: int, iz: int) -> Vector2i:
	ix = clampi(ix, maxi(0, _sc0.x * n), mini(verts_x - 1, (_sc0.x + 3) * n - 1))
	iz = clampi(iz, maxi(0, _sc0.y * n), mini(verts_z - 1, (_sc0.y + 3) * n - 1))
	var k := (iz / n - _sc0.y) * 3 + (ix / n - _sc0.x)
	return Vector2i(k, (iz % n) * n + ix % n)


func vertex_height(ix: int, iz: int) -> float:
	var s := _slot(ix, iz)
	var d: PackedFloat32Array = _deltas[s.x]
	return (_bases[s.x] as TerrainWorld._Base).h[s.y] + (d[s.y] if not d.is_empty() else 0.0)


func vertex_delta(ix: int, iz: int) -> float:
	var s := _slot(ix, iz)
	var d: PackedFloat32Array = _deltas[s.x]
	return d[s.y] if not d.is_empty() else 0.0


func vertex_biome(ix: int, iz: int) -> int:
	var s := _slot(ix, iz)
	var g := (_bases[s.x] as TerrainWorld._Base).g[s.y]
	return -1 if g == TerrainSource.NO_GROUND else g


func vertex_water(ix: int, iz: int) -> float:
	var s := _slot(ix, iz)
	var b: TerrainWorld._Base = _bases[s.x]
	var w := WorldData.NO_WATER if b.w.is_empty() else b.w[s.y]
	if has_table and vertex_delta(ix, iz) < -0.01:
		var cx := clampi(ix, 0, verts_x - 1)
		var cz := clampi(iz, 0, verts_z - 1)
		w = maxf(w, source.water_table(cx * CELL_SIZE, cz * CELL_SIZE))
	return w


func height_block(x0: int, z0: int, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	for j in h:
		for i in w:
			out[j * w + i] = vertex_height(x0 + i, z0 + j)
	return out


func get_height(x: float, z: float) -> float:
	var fx := clampf(x / CELL_SIZE, 0.0, verts_x - 1.001)
	var fz := clampf(z / CELL_SIZE, 0.0, verts_z - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	return lerpf(lerpf(vertex_height(ix, iz), vertex_height(ix + 1, iz), tx),
		lerpf(vertex_height(ix, iz + 1), vertex_height(ix + 1, iz + 1), tx), tz)


func vertex_normal(ix: int, iz: int) -> Vector3:
	var dx := vertex_height(ix + 1, iz) - vertex_height(ix - 1, iz)
	var dz := vertex_height(ix, iz + 1) - vertex_height(ix, iz - 1)
	return Vector3(-dx, 2.0 * CELL_SIZE, -dz).normalized()


func biome_at(x: float, z: float) -> int:
	return vertex_biome(roundi(x / CELL_SIZE), roundi(z / CELL_SIZE))


func is_underwater(x: float, z: float) -> bool:
	var h := get_height(x, z)
	return h < 0.0 or vertex_water(roundi(x / CELL_SIZE), roundi(z / CELL_SIZE)) > h


func edit_depth_at(x: float, z: float) -> float:
	var ix := clampi(floori(x / CELL_SIZE), 0, verts_x - 2)
	var iz := clampi(floori(z / CELL_SIZE), 0, verts_z - 2)
	return maxf(maxf(absf(vertex_delta(ix, iz)), absf(vertex_delta(ix + 1, iz))),
		maxf(absf(vertex_delta(ix, iz + 1)), absf(vertex_delta(ix + 1, iz + 1))))


func is_locked(x: float, z: float) -> bool:
	for zone in _zones:
		if Vector2(x - zone.x, z - zone.y).length() <= zone.z:
			return true
	var p := Vector2(x, z)
	for r in _rects:
		if r.has_point(p):
			return true
	return false


func chunk_rect(c: Vector2i) -> Rect2:
	var s := n * CELL_SIZE
	return Rect2(c.x * s, c.y * s, s, s)
