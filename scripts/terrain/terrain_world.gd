class_name TerrainWorld
extends Node3D
## Chunked, editable heightmap terrain.
##
## Heights live on one global vertex grid (1 m), split into two layers:
##   - base:  from the `source` (a TerrainSource), made per chunk when first
##            needed and dropped again when far away; read-only at runtime.
##   - delta: the player's edits on top of it, kept per chunk only where
##            something was edited. Saves store only those chunks.
## So the grid can be far bigger than memory: the 16 km region is fine.
##
## Every edit goes through _commit(), which does the soil accounting: cutting
## ground yields soil, filling ground costs soil (1 m of height on one cell = 1 m³).
## Fill is scaled down when the player cannot afford it, so soil is conserved.

## The base heights exist (and chunk meshes, if build_visuals). Listeners that
## derive data from the terrain (vegetation, navigation) build everything then.
signal generated
## Something about a chunk changed: its heights, or a building lock over it.
## Vegetation and navigation listen to this to update only what was touched.
signal chunk_changed(coord: Vector2i)
## Streaming: a chunk's mesh and collision were built / freed.
signal chunk_loaded(coord: Vector2i)
signal chunk_unloaded(coord: Vector2i)

enum Op { DIG, RAISE, FLATTEN }

## Metres between height samples. Collision (HeightMapShape3D) assumes 1.0.
const CELL_SIZE := 1.0

@export_group("Size")
@export var chunks_x := 8
@export var chunks_z := 8
@export var chunk_cells := 32

@export_group("Base terrain")
## The authored world (tools/generate_world.gd makes one). If set, it decides
## the map size, heights, biomes and lakes; the noise settings below are only
## a fallback for tests.
@export var world_data: WorldData
@export var noise_seed := 1337
@export var noise_height := 12.0
@export var base_offset := 2.0
## Raises the middle and sinks the edges below sea level: an island.
@export var island_falloff := true
@export var island_dome := 14.0
## Set in code before the node enters the tree (or before generate()) to use
## another source, e.g. RegionGround. Without one, world_data or noise is used.
var source: TerrainSource
var _auto_source := false
## Base chunks kept in memory while streaming; the farthest go first.
@export var max_cached_bases := 3000

@export_group("Editing limits")
@export var max_dig_depth := 6.0
@export var max_raise_height := 6.0
## Steepest wall a player edit can make. Keep it below the player's floor angle
## (45°) so you can always walk out of what you dig, and above the NPC navmesh
## slope (35°) so deep trenches still stop NPCs. Slopes already in the authored
## terrain are never made steeper, but aren't forced shallower either.
## Building pads (flatten_rect) are exempt: foundations act as retaining walls.
@export_range(10.0, 89.0) var max_edit_slope := 40.0

@export_group("Look")
@export var material: Material
@export var water_material: Material
@export var build_visuals := true
## Whether the ground chunks cast sun shadows (they always receive them).
@export var ground_shadows := true

@export_group("Streaming")
## When set, only chunks within view_distance of this node are built, and
## chunks are loaded and freed as it moves. When empty, every chunk is built.
@export var stream_target: Node3D
@export var view_distance := 220.0
## Chunks built per frame while streaming, nearest first. With threaded
## builds: finished chunks put in the scene per frame.
@export var builds_per_frame := 1
## Build streamed chunks (mesh, water, and what add_chunk_builder adds, such
## as plants) on worker threads from a TerrainSnapshot, so walking doesn't
## stall the frame. The chunk under the target, load_around and edits stay
## immediate. The source must then be safe to read from several threads.
@export var threaded := false
## Chunks being built on workers at once.
@export var max_jobs := 3

var verts_x := 0
var verts_z := 0
## Storage chunk -> its own chunk_cells² vertices (vertex (ix, iz) lives in
## chunk (ix / n, iz / n); the last row and column of the map get a chunk of
## their own past the edge).
var _bases := {}  # Vector2i -> _Base
var _deltas := {}  # Vector2i -> _Delta


class _Base:
	var h := PackedFloat32Array()
	var g := PackedByteArray()
	var w := PackedFloat32Array()  # empty when the chunk has no water


class _Delta:
	var d := PackedFloat32Array()

var _chunks := {}  # Vector2i -> TerrainChunk
var _edited_chunks := {}  # Vector2i -> true
var _protected_zones: Array[Vector3] = []  # (x, z, radius)
var _locked_rects: Array[Rect2] = []  # structure footprints, in x/z
var _generated := false
## True when the last brush step was cut short by max_edit_slope.
var last_edit_slope_limited := false
## Cubic metres the last edit moved, cut plus fill (for paying for it).
var last_edit_moved := 0.0
## Optional: (x, z) -> bool, where the player may dig and raise. Unset
## means anywhere not locked. Only brushes ask it, not buildings or plants.
var edit_mask: Callable
## Whether the source has a water table that dug ground fills to.
var _has_table := false


func _ready() -> void:
	chunk_changed.connect(func(c: Vector2i): _serial[c] = int(_serial.get(c, 0)) + 1)
	_ensure_generated()


func _exit_tree() -> void:
	_finish_jobs()


# --- Threaded builds ---------------------------------------------------------

var _serial := {}  # Vector2i -> int, bumped whenever the chunk's ground changes
var _jobs := {}  # Vector2i -> [task id, TerrainSnapshot]
var _builders: Array = []
var _generation := 0


## How many times a chunk's ground has changed (a snapshot built at an older
## count is stale).
func chunk_serial(coord: Vector2i) -> int:
	return int(_serial.get(coord, 0))


## Adds something built per chunk along with the ground (on the worker with
## threaded builds): an object with compute_chunk(q, coord) -> Variant, where
## q answers TerrainWorld's height and water queries, and
## apply_chunk(coord, data) on the main thread. It is applied before
## chunk_loaded is emitted.
func add_chunk_builder(b: Object) -> void:
	_builders.append(b)


func jobs_running() -> int:
	return _jobs.size()


func _start_job(coord: Vector2i) -> void:
	var snap := TerrainSnapshot.new(self, coord)
	var builders := _builders.duplicate()
	var id := WorkerThreadPool.add_task(_run_job.bind(snap, builders), false, "terrain chunk")
	_jobs[coord] = [id, snap]


var _settled := false
var _planned_at := Vector3.INF


## Chunks being built on workers, and chunks standing (for the F3 overlay).
func jobs_pending() -> int:
	return _jobs.size()


func chunks_loaded() -> int:
	return _chunks.size()


## On a worker: everything but the scene tree.
static func _run_job(snap: TerrainSnapshot, builders: Array) -> void:
	var t0 := Time.get_ticks_usec()
	snap.make_bases()
	var out := {"chunk": TerrainChunk.compute(snap, snap.coord)}
	for i in builders.size():
		out[i] = builders[i].compute_chunk(snap, snap.coord)
	snap.result = out
	Perf.note_worker("terrain chunk", (Time.get_ticks_usec() - t0) / 1000.0)


## Puts finished jobs in the scene, up to budget of them; drops those that
## are no longer wanted or were built from ground that has since changed.
func _collect_jobs(pos: Vector3, budget: int) -> void:
	for coord: Vector2i in _jobs.keys():
		var job: Array = _jobs[coord]
		if not WorkerThreadPool.is_task_completed(job[0]):
			continue
		WorkerThreadPool.wait_for_task_completion(job[0])
		_jobs.erase(coord)
		var snap: TerrainSnapshot = job[1]
		if snap.generation != _generation:
			continue
		for sc: Vector2i in snap.new_bases:
			if not _bases.has(sc):
				_bases[sc] = snap.new_bases[sc]
		if snap.result.is_empty() or snap.serial != chunk_serial(coord) or _chunks.has(coord) \
				or chunk_distance(coord, pos) > view_distance:
			continue  # stale or unwanted: streaming asks again if need be
		var chunk := TerrainChunk.new()
		chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
		add_child(chunk)
		chunk.setup_from(self, coord, snap.result["chunk"])
		_chunks[coord] = chunk
		for i in _builders.size():
			if snap.result.has(i):
				_builders[i].apply_chunk(coord, snap.result[i])
		chunk_loaded.emit(coord)
		budget -= 1
		if budget <= 0:
			return


## Waits for every job and drops their results.
func _finish_jobs() -> void:
	for coord: Vector2i in _jobs:
		WorkerThreadPool.wait_for_task_completion(_jobs[coord][0])
	_jobs.clear()


func _ensure_generated() -> void:
	if not _generated:
		generate()


## Builds the base heights and (optionally) the chunk meshes and collision.
func generate() -> void:
	_finish_jobs()
	_generation += 1
	_settled = false
	_generated = true
	if _auto_source:
		source = null  # remade from the current settings
	if source == null:
		_auto_source = true
		if world_data:
			source = WorldDataSource.new(world_data)
		else:
			var s := Vector2(chunks_x, chunks_z) * chunk_cells * CELL_SIZE
			source = NoiseSource.new(s, noise_seed, noise_height, base_offset, island_falloff, island_dome)
	_has_table = source.has_method("water_table")
	var size := source.size_m() / CELL_SIZE
	assert(int(size.x) % chunk_cells == 0 and int(size.y) % chunk_cells == 0, "the source's size must be a multiple of chunk_cells")
	chunks_x = int(size.x) / chunk_cells
	chunks_z = int(size.y) / chunk_cells
	verts_x = chunks_x * chunk_cells + 1
	verts_z = chunks_z * chunk_cells + 1
	_bases.clear()
	_deltas.clear()
	_edited_chunks.clear()
	if build_visuals and stream_target == null:
		_build_chunks()
	generated.emit()


func is_generated() -> bool:
	return _generated


func world_size() -> Vector2:
	return Vector2((verts_x - 1) * CELL_SIZE, (verts_z - 1) * CELL_SIZE)


func world_center() -> Vector3:
	var s := world_size()
	return Vector3(s.x * 0.5, 0.0, s.y * 0.5)


# --- Storage --------------------------------------------------------------

func _base_chunk(sc: Vector2i) -> _Base:
	var b: _Base = _bases.get(sc)
	if b == null:
		b = _Base.new()
		var n := chunk_cells
		b.h.resize(n * n)
		b.g.resize(n * n)
		b.w.resize(n * n)
		if not source.fill(sc.x * n, sc.y * n, n, b.h, b.g, b.w):
			b.w = PackedFloat32Array()
		_bases[sc] = b
	return b


## Number of base chunks in memory (streaming drops the far ones).
func cached_bases() -> int:
	return _bases.size()


func _sc(ix: int, iz: int) -> Vector2i:
	return Vector2i(ix / chunk_cells, iz / chunk_cells)


func _local(ix: int, iz: int) -> int:
	return (iz % chunk_cells) * chunk_cells + ix % chunk_cells


func _base_i(i: int) -> float:
	var ix := i % verts_x
	var iz := i / verts_x
	return _base_chunk(_sc(ix, iz)).h[_local(ix, iz)]


func _delta_i(i: int) -> float:
	var ix := i % verts_x
	var iz := i / verts_x
	var d: _Delta = _deltas.get(_sc(ix, iz))
	return d.d[_local(ix, iz)] if d else 0.0


func _height_i(i: int) -> float:
	return _base_i(i) + _delta_i(i)


func _set_delta(ix: int, iz: int, v: float) -> void:
	var sc := _sc(ix, iz)
	var d: _Delta = _deltas.get(sc)
	if d == null:
		if v == 0.0:
			return
		d = _Delta.new()
		d.d.resize(chunk_cells * chunk_cells)
		d.d.fill(0.0)
		_deltas[sc] = d
	d.d[_local(ix, iz)] = v


# --- Queries ----------------------------------------------------------------

## Ground kind at a vertex (the source's own ids: WorldData.Biome on the
## island, RegionGround's kinds in the region), or -1 if the source has none.
func vertex_biome(ix: int, iz: int) -> int:
	ix = clampi(ix, 0, verts_x - 1)
	iz = clampi(iz, 0, verts_z - 1)
	var g := _base_chunk(_sc(ix, iz)).g[_local(ix, iz)]
	return -1 if g == TerrainSource.NO_GROUND else g


func ground_name(id: int) -> String:
	return source.ground_name(id) if source and id >= 0 else ""


func biome_at(x: float, z: float) -> int:
	return vertex_biome(roundi(x / CELL_SIZE), roundi(z / CELL_SIZE))


## Lake or river surface height at a vertex, or WorldData.NO_WATER. Where
## the source has a water table (the region's polders), ground dug below it
## fills to it; otherwise water doesn't react to edits.
func vertex_water(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, verts_x - 1)
	iz = clampi(iz, 0, verts_z - 1)
	var b := _base_chunk(_sc(ix, iz))
	var w := WorldData.NO_WATER if b.w.is_empty() else b.w[_local(ix, iz)]
	if _has_table and vertex_delta(ix, iz) < -0.01:
		w = maxf(w, source.water_table(ix * CELL_SIZE, iz * CELL_SIZE))
	return w


## True below sea level or under a lake.
func is_underwater(x: float, z: float) -> bool:
	var h := get_height(x, z)
	return h < 0.0 or vertex_water(roundi(x / CELL_SIZE), roundi(z / CELL_SIZE)) > h


func _idx(ix: int, iz: int) -> int:
	return iz * verts_x + ix


func vertex_height(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, verts_x - 1)
	iz = clampi(iz, 0, verts_z - 1)
	var sc := _sc(ix, iz)
	var l := _local(ix, iz)
	var h := _base_chunk(sc).h[l]
	var d: _Delta = _deltas.get(sc)
	return h + d.d[l] if d else h


func vertex_delta(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, verts_x - 1)
	iz = clampi(iz, 0, verts_z - 1)
	var d: _Delta = _deltas.get(_sc(ix, iz))
	return d.d[_local(ix, iz)] if d else 0.0


## Heights (with edits) of a w * h block of vertices from (x0, z0), clamped
## at the map edge, row by row. Cheaper than calling vertex_height per vertex.
func height_block(x0: int, z0: int, w: int, h: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * h)
	var n := chunk_cells
	for j in h:
		var iz := clampi(z0 + j, 0, verts_z - 1)
		var row := (iz % n) * n
		var sc_z := iz / n
		var last_sc := Vector2i(-1, -1)
		var b: _Base
		var d: _Delta
		for i in w:
			var ix := clampi(x0 + i, 0, verts_x - 1)
			var sc := Vector2i(ix / n, sc_z)
			if sc != last_sc:
				last_sc = sc
				b = _base_chunk(sc)
				d = _deltas.get(sc)
			var l := row + ix % n
			out[j * w + i] = b.h[l] + (d.d[l] if d else 0.0)
	return out


func base_height(x: float, z: float) -> float:
	_ensure_generated()
	var ix := clampi(roundi(x / CELL_SIZE), 0, verts_x - 1)
	var iz := clampi(roundi(z / CELL_SIZE), 0, verts_z - 1)
	return _base_chunk(_sc(ix, iz)).h[_local(ix, iz)]


## Bilinear height at a world-space x/z position.
func get_height(x: float, z: float) -> float:
	_ensure_generated()
	var fx := clampf(x / CELL_SIZE, 0.0, verts_x - 1.001)
	var fz := clampf(z / CELL_SIZE, 0.0, verts_z - 1.001)
	var ix := int(fx)
	var iz := int(fz)
	var tx := fx - ix
	var tz := fz - iz
	var h00 := vertex_height(ix, iz)
	var h10 := vertex_height(ix + 1, iz)
	var h01 := vertex_height(ix, iz + 1)
	var h11 := vertex_height(ix + 1, iz + 1)
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func vertex_normal(ix: int, iz: int) -> Vector3:
	var dx := vertex_height(ix + 1, iz) - vertex_height(ix - 1, iz)
	var dz := vertex_height(ix, iz + 1) - vertex_height(ix, iz - 1)
	return Vector3(-dx, 2.0 * CELL_SIZE, -dz).normalized()


## Height statistics over the vertices inside a rect (x/z): {min, max, mean}.
func rect_stats(rect: Rect2) -> Dictionary:
	var lo := INF
	var hi := -INF
	var total := 0.0
	var n := 0
	for v in _rect_vertices(rect):
		var h := vertex_height(v.x, v.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
		total += h
		n += 1
	if n == 0:
		return {"min": 0.0, "max": 0.0, "mean": 0.0}
	return {"min": lo, "max": hi, "mean": total / n}


# --- Protection -------------------------------------------------------------

func add_protected_zone(center: Vector3, radius: float) -> void:
	_protected_zones.append(Vector3(center.x, center.z, radius))


func lock_rect(rect: Rect2) -> void:
	_locked_rects.append(rect)
	for coord in chunks_overlapping(rect):
		chunk_changed.emit(coord)


func unlock_all_rects() -> void:
	var touched := {}
	for r in _locked_rects:
		for coord in chunks_overlapping(r):
			touched[coord] = true
	_locked_rects.clear()
	for coord in touched:
		chunk_changed.emit(coord)


func locked_rects() -> Array[Rect2]:
	return _locked_rects


func is_locked(x: float, z: float) -> bool:
	for zone in _protected_zones:
		if Vector2(x - zone.x, z - zone.y).length() <= zone.z:
			return true
	var p := Vector2(x, z)
	for r in _locked_rects:
		if r.has_point(p):
			return true
	return false


## True if the rect overlaps a protected zone or a locked footprint.
func rect_blocked(rect: Rect2) -> bool:
	for zone in _protected_zones:
		var closest := Vector2(clampf(zone.x, rect.position.x, rect.end.x), clampf(zone.y, rect.position.y, rect.end.y))
		if closest.distance_to(Vector2(zone.x, zone.y)) <= zone.z:
			return true
	for r in _locked_rects:
		if r.intersects(rect):
			return true
	return false


# --- Editing ----------------------------------------------------------------

## Applies one brush step. `amount` is metres of height change at the brush
## centre for this step (callers pass rate * delta). Returns the soil change:
## positive when ground was cut, negative when it was filled.
func apply_brush(op: Op, center: Vector3, radius: float, amount: float, soil_available: float, target_height := 0.0) -> float:
	_ensure_generated()
	var changes := {}
	var r := ceili(radius / CELL_SIZE)
	var cx := roundi(center.x / CELL_SIZE)
	var cz := roundi(center.z / CELL_SIZE)
	for iz in range(maxi(0, cz - r), mini(verts_z - 1, cz + r) + 1):
		for ix in range(maxi(0, cx - r), mini(verts_x - 1, cx + r) + 1):
			var wx := ix * CELL_SIZE
			var wz := iz * CELL_SIZE
			var dist := Vector2(wx - center.x, wz - center.z).length()
			if dist > radius or is_locked(wx, wz):
				continue
			if edit_mask.is_valid() and not edit_mask.call(wx, wz):
				continue
			var w := 1.0 - smoothstep(radius * 0.4, radius, dist)
			var i := _idx(ix, iz)
			var change := 0.0
			match op:
				Op.DIG:
					change = -amount * w
				Op.RAISE:
					change = amount * w
				Op.FLATTEN:
					var step := amount * w
					change = clampf(target_height - _height_i(i), -step, step)
			changes[i] = change
	return _commit(changes, soil_available, true)


## Sets every vertex in the rect to `target` (used for building pads).
## Ignores locks: the caller checks rect_blocked() first.
func flatten_rect(rect: Rect2, target: float, soil_available: float) -> float:
	_ensure_generated()
	var changes := {}
	for v in _rect_vertices(rect):
		var i := _idx(v.x, v.y)
		changes[i] = target - _height_i(i)
	return _commit(changes, soil_available, false)


## Net soil a flatten_rect() would consume (negative means it would yield soil).
func flatten_rect_cost(rect: Rect2, target: float) -> float:
	var net := 0.0
	for v in _rect_vertices(rect):
		var i := _idx(v.x, v.y)
		var nd := clampf(target - _base_i(i), -max_dig_depth, max_raise_height)
		net += nd - _delta_i(i)
	return net * CELL_SIZE * CELL_SIZE


func _rect_vertices(rect: Rect2) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var x0 := maxi(0, ceili(rect.position.x / CELL_SIZE))
	var z0 := maxi(0, ceili(rect.position.y / CELL_SIZE))
	var x1 := mini(verts_x - 1, floori(rect.end.x / CELL_SIZE))
	var z1 := mini(verts_z - 1, floori(rect.end.y / CELL_SIZE))
	for iz in range(z0, z1 + 1):
		for ix in range(x0, x1 + 1):
			out.append(Vector2i(ix, iz))
	return out


## Clamps changes to the dig/raise limits, scales fill to what the player can
## afford (soil cut in the same step counts), writes deltas, rebuilds chunks.
func _commit(changes: Dictionary, soil_available: float, limit_slope: bool) -> float:
	var area := CELL_SIZE * CELL_SIZE
	var cut := 0.0
	var fill := 0.0
	for i in changes:
		var d: float = _delta_i(i)
		var nd := clampf(d + changes[i], -max_dig_depth, max_raise_height)
		changes[i] = nd - d
	last_edit_slope_limited = false
	if limit_slope:
		_limit_slopes(changes)
	for i in changes:
		if changes[i] > 0.0:
			fill += changes[i]
		else:
			cut -= changes[i]
	var budget := maxf(0.0, soil_available) + cut * area
	var fill_scale := 1.0
	if fill * area > budget and fill > 0.0:
		fill_scale = budget / (fill * area)
	var dirty := {}
	for i: int in changes:
		var c: float = changes[i]
		if c > 0.0:
			c *= fill_scale
		if absf(c) < 1e-6:
			continue
		var iz := i / verts_x
		var ix := i % verts_x
		_set_delta(ix, iz, _delta_i(i) + c)
		for coord in _chunks_touching(ix, iz):
			dirty[coord] = true
	for coord in dirty:
		_edited_chunks[coord] = true
		_rebuild_chunk(coord)
	last_edit_moved = (cut + fill * fill_scale) * area
	return (cut - fill * fill_scale) * area


const _NEIGHBOURS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


## Shrinks changes so no edited vertex ends up steeper than max_edit_slope
## against any of its 8 neighbours (diagonals allow sqrt(2) times the step).
## Changes only ever shrink toward zero: digging stops early, never fills.
## Repeats until stable, because neighbours in the same stroke move too.
func _limit_slopes(changes: Dictionary) -> void:
	var step := tan(deg_to_rad(max_edit_slope)) * CELL_SIZE
	var now := {}  # vertex -> proposed height
	for i: int in changes:
		now[i] = _height_i(i) + changes[i]
	for _iteration in 12:
		var moved := false
		for i: int in changes:
			var c: float = changes[i]
			if c == 0.0:
				continue
			var orig := _height_i(i)
			var h: float = now[i]
			var ix := i % verts_x
			var iz := i / verts_x
			for n in _NEIGHBOURS:
				var jx := ix + n.x
				var jz := iz + n.y
				if jx < 0 or jz < 0 or jx >= verts_x or jz >= verts_z:
					continue
				var j := _idx(jx, jz)
				var orig_j := _height_i(j)
				var hj: float = now.get(j, orig_j)
				var lim := step * (1.4142136 if n.x != 0 and n.y != 0 else 1.0)
				lim = maxf(lim, absf(orig - orig_j))  # never forbid a slope that was already there
				if c < 0.0:
					h = maxf(h, hj - lim)
				else:
					h = minf(h, hj + lim)
			h = minf(h, orig) if c < 0.0 else maxf(h, orig)
			if absf(h - now[i]) > 1e-6:
				now[i] = h
				moved = true
		if not moved:
			break
	for i: int in changes:
		var limited: float = now[i] - _height_i(i)
		if absf(limited) < absf(changes[i]) * 0.5:
			last_edit_slope_limited = true
		changes[i] = limited


## A vertex on a chunk border belongs to up to four chunks.
func _chunks_touching(ix: int, iz: int) -> Array[Vector2i]:
	var xs := [mini(ix / chunk_cells, chunks_x - 1)]
	if ix % chunk_cells == 0 and ix > 0 and ix / chunk_cells - 1 != xs[0]:
		xs.append(ix / chunk_cells - 1)
	var zs := [mini(iz / chunk_cells, chunks_z - 1)]
	if iz % chunk_cells == 0 and iz > 0 and iz / chunk_cells - 1 != zs[0]:
		zs.append(iz / chunk_cells - 1)
	var out: Array[Vector2i] = []
	for cx in xs:
		for cz in zs:
			out.append(Vector2i(cx, cz))
	return out


# --- Chunks -----------------------------------------------------------------

func _build_chunks() -> void:
	for c in _chunks.values():
		c.queue_free()
	_chunks.clear()
	_settled = false
	for coord in all_chunks():
		_load_chunk(coord)


func _load_chunk(coord: Vector2i) -> void:
	if _chunks.has(coord):
		return
	var chunk := TerrainChunk.new()
	chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
	add_child(chunk)
	chunk.setup(self, coord)
	_chunks[coord] = chunk
	chunk_loaded.emit(coord)


func _unload_chunk(coord: Vector2i) -> void:
	var chunk: TerrainChunk = _chunks.get(coord)
	if chunk == null:
		return
	_chunks.erase(coord)
	_settled = false
	chunk.queue_free()
	chunk_unloaded.emit(coord)


## Whether a chunk is built. Without streaming, every chunk counts as loaded
## (even with build_visuals off), so listeners treat the whole map as live.
func is_loaded(coord: Vector2i) -> bool:
	return _chunks.has(coord) if stream_target else true


func loaded_chunks() -> Array[Vector2i]:
	if stream_target == null:
		return all_chunks()
	var out: Array[Vector2i] = []
	out.assign(_chunks.keys())
	return out


## Distance in x/z from a point to the nearest edge of a chunk (0 inside it).
func chunk_distance(coord: Vector2i, pos: Vector3) -> float:
	var r := chunk_rect(coord)
	var p := Vector2(pos.x, pos.z)
	return p.distance_to(Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y)))


## Builds every chunk within `radius` of pos right away (view_distance if not
## given). Use at spawn, so there is ground under the player before the first
## physics frame; streaming builds the rest.
func load_around(pos: Vector3, radius := -1.0) -> void:
	_ensure_generated()
	if not build_visuals:
		return
	if radius < 0.0:
		radius = view_distance
	var s := chunk_cells * CELL_SIZE
	var r := ceili(radius / s) + 1
	var c := Vector2i(floori(pos.x / s), floori(pos.z / s))
	for cz in range(maxi(0, c.y - r), mini(chunks_z - 1, c.y + r) + 1):
		for cx in range(maxi(0, c.x - r), mini(chunks_x - 1, c.x + r) + 1):
			var coord := Vector2i(cx, cz)
			if chunk_distance(coord, pos) <= radius:
				_load_chunk(coord)


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("terrain", t)


func _tick(_delta: float) -> void:
	if stream_target == null or not build_visuals or not _generated:
		return
	var pos := stream_target.global_position
	# Nothing to do until the target has moved a few metres, unless chunks
	# are still being built or were missing last time.
	if _settled and _jobs.is_empty() and pos.distance_to(_planned_at) < 4.0:
		return
	_planned_at = pos
	if _bases.size() > max_cached_bases:
		_evict_bases(pos)
	# Free chunks well outside the view (a chunk of slack avoids churn at the edge).
	for coord: Vector2i in _chunks.keys():
		if chunk_distance(coord, pos) > view_distance + chunk_cells * CELL_SIZE:
			_unload_chunk(coord)
	# Build the nearest missing chunks, a few per frame.
	var r := ceili(view_distance / (chunk_cells * CELL_SIZE))
	var centre := Vector2i(floori(pos.x / (chunk_cells * CELL_SIZE)), floori(pos.z / (chunk_cells * CELL_SIZE)))
	var missing: Array[Vector2i] = []
	for cz in range(maxi(0, centre.y - r), mini(chunks_z - 1, centre.y + r) + 1):
		for cx in range(maxi(0, centre.x - r), mini(chunks_x - 1, centre.x + r) + 1):
			var coord := Vector2i(cx, cz)
			if not _chunks.has(coord) and chunk_distance(coord, pos) <= view_distance:
				missing.append(coord)
	missing.sort_custom(func(a, b): return chunk_distance(a, pos) < chunk_distance(b, pos))
	_settled = missing.is_empty()
	# The ground under the target is built at once whatever the budget, so a
	# teleport (save load, fall reset) never leaves the player over a hole.
	if threaded:
		_collect_jobs(pos, builds_per_frame)
		for coord in missing:
			if _chunks.has(coord):
				continue
			if chunk_distance(coord, pos) <= 1.0:
				_load_chunk(coord)  # the ground underfoot can't wait
			elif not _jobs.has(coord) and _jobs.size() < max_jobs:
				_start_job(coord)
		return
	var budget := builds_per_frame
	for coord in missing:
		if chunk_distance(coord, pos) > 1.0 and budget <= 0:
			break
		_load_chunk(coord)
		budget -= 1


## Drops base chunks far from pos (they are remade from the source when
## needed again; edits are kept apart and never dropped).
func _evict_bases(pos: Vector3) -> void:
	var keep := view_distance + 4.0 * chunk_cells * CELL_SIZE
	for sc: Vector2i in _bases.keys():
		if chunk_distance(sc, pos) > keep:
			_bases.erase(sc)


func _rebuild_chunk(coord: Vector2i) -> void:
	var chunk: TerrainChunk = _chunks.get(coord)
	if chunk:
		chunk.rebuild()
	chunk_changed.emit(coord)


func rebuild_all() -> void:
	for coord in all_chunks():
		_rebuild_chunk(coord)


func all_chunks() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for cz in chunks_z:
		for cx in chunks_x:
			out.append(Vector2i(cx, cz))
	return out


## The chunk's square in world x/z.
func chunk_rect(coord: Vector2i) -> Rect2:
	var s := chunk_cells * CELL_SIZE
	return Rect2(coord.x * s, coord.y * s, s, s)


func chunks_overlapping(rect: Rect2) -> Array[Vector2i]:
	var s := chunk_cells * CELL_SIZE
	var out: Array[Vector2i] = []
	for cz in range(maxi(0, floori(rect.position.y / s)), mini(chunks_z - 1, floori(rect.end.y / s)) + 1):
		for cx in range(maxi(0, floori(rect.position.x / s)), mini(chunks_x - 1, floori(rect.end.x / s)) + 1):
			out.append(Vector2i(cx, cz))
	return out


## Largest edit (|delta|) on the four vertices around a point: 0 means untouched ground.
func edit_depth_at(x: float, z: float) -> float:
	var ix := clampi(floori(x / CELL_SIZE), 0, verts_x - 2)
	var iz := clampi(floori(z / CELL_SIZE), 0, verts_z - 2)
	return maxf(maxf(absf(vertex_delta(ix, iz)), absf(vertex_delta(ix + 1, iz))),
		maxf(absf(vertex_delta(ix, iz + 1)), absf(vertex_delta(ix + 1, iz + 1))))


## Triangles of the terrain surface over a rect (clipped to the map), two per cell,
## wound clockwise from above. Used as navigation source geometry.
func surface_faces(rect: Rect2) -> PackedVector3Array:
	var faces := PackedVector3Array()
	var x0 := clampi(floori(rect.position.x / CELL_SIZE), 0, verts_x - 1)
	var z0 := clampi(floori(rect.position.y / CELL_SIZE), 0, verts_z - 1)
	var x1 := clampi(ceili(rect.end.x / CELL_SIZE), 0, verts_x - 1)
	var z1 := clampi(ceili(rect.end.y / CELL_SIZE), 0, verts_z - 1)
	for iz in range(z0, z1):
		for ix in range(x0, x1):
			var a := Vector3(ix, vertex_height(ix, iz), iz) * Vector3(CELL_SIZE, 1, CELL_SIZE)
			var b := Vector3(ix + 1, vertex_height(ix + 1, iz), iz) * Vector3(CELL_SIZE, 1, CELL_SIZE)
			var c := Vector3(ix, vertex_height(ix, iz + 1), iz + 1) * Vector3(CELL_SIZE, 1, CELL_SIZE)
			var d := Vector3(ix + 1, vertex_height(ix + 1, iz + 1), iz + 1) * Vector3(CELL_SIZE, 1, CELL_SIZE)
			faces.append_array([a, b, c, b, d, c])
	return faces


# --- Save data --------------------------------------------------------------

## Returns {"cx,cz": PackedFloat32Array of that chunk's vertex deltas}.
func export_edits() -> Dictionary:
	var out := {}
	var n := chunk_cells + 1
	for coord: Vector2i in _edited_chunks:
		var arr := PackedFloat32Array()
		arr.resize(n * n)
		var any := false
		for z in n:
			for x in n:
				var d := vertex_delta(coord.x * chunk_cells + x, coord.y * chunk_cells + z)
				arr[z * n + x] = d
				any = any or d != 0.0
		if any:
			out["%d,%d" % [coord.x, coord.y]] = arr
	return out


func import_edits(data: Dictionary) -> void:
	_ensure_generated()
	_deltas.clear()
	_edited_chunks.clear()
	var n := chunk_cells + 1
	for key: String in data:
		var parts := key.split(",")
		var coord := Vector2i(int(parts[0]), int(parts[1]))
		var arr: PackedFloat32Array = data[key]
		for z in n:
			for x in n:
				_set_delta(coord.x * chunk_cells + x, coord.y * chunk_cells + z, arr[z * n + x])
		_edited_chunks[coord] = true
	rebuild_all()
