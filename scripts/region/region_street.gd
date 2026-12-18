class_name RegionStreet
extends Node3D
## The old cores' canal houses as their data has them (StreetHouses), seen
## from the street: each house's shell (outer walls, windows, doors, gable,
## roof, no rooms) written into one batch per 64 m block, so a block is a
## mesh per material however many houses it holds. Within KIT_RANGE; past it
## RegionProps draws the kit's stand-ins. Blocks are built on worker threads
## (a house's data and shell are pure: LookMaterials and PropLibrary lock
## their caches), nearest first; the main thread only turns the arrays into
## meshes. They are built again when the years move the fronts on.

const BLOCK := 64.0
## Blocks building at once on worker threads.
const MAX_JOBS := 2

var street: StreetHouses
var sites: RegionSites
var props: RegionProps
var mats: LookMaterials
## Who to build nearest (unset: in list order).
var player: Node3D
var _blocks := {}  # Vector2i -> Array of house dicts
var _nodes := {}  # Vector2i -> Node3D
var _queue: Array[Vector2i] = []
var built_ms := 0.0
## The longest the main thread has spent placing a finished block (ms).
var place_ms_max := 0.0
## Worker threads (false: build on the main thread, as tests may).
var threaded := true
var _jobs := {}  # Vector2i -> {"task": id, "result": Array}
var _mutex := Mutex.new()


func setup(p_sites: RegionSites, p_props: RegionProps, career: Career, p_mats: LookMaterials) -> void:
	sites = p_sites
	props = p_props
	mats = p_mats
	HouseView.warm_shell(mats)
	street = StreetHouses.new(career.taste, career.kit)
	street.setup(sites)
	street.bring_to(career)
	for h in street.houses:
		var p: Vector2 = sites.list[h["site"]]["pos"]
		var b := Vector2i(floori(p.x / BLOCK), floori(p.y / BLOCK))
		if not _blocks.has(b):
			_blocks[b] = []
		_blocks[b].append(h)
	rebuild_all()


## After the years have moved: brings the fronts to the career's year and
## builds again the blocks with a changed house. Returns how many changed.
func catch_up(career: Career) -> int:
	var before := {}
	for h in street.houses:
		before[h["id"]] = (h["front"] as Dictionary).duplicate()
	var n := street.bring_to(career)
	if n == 0:
		return 0
	for b: Vector2i in _blocks:
		for h: Dictionary in _blocks[b]:
			if h["front"] != before[h["id"]]:
				if not b in _queue:
					_queue.append(b)
				break
	return n


func rebuild_all() -> void:
	_queue.clear()
	for b: Vector2i in _blocks:
		_queue.append(b)


## Where a street house stands: HouseView's frame (front left corner, the
## house running back along +z) on its plot, the front where the plot's is.
func frame(h: Dictionary) -> Transform3D:
	var s: Dictionary = sites.list[h["site"]]
	var d: Vector2 = s["dir"]
	var sc: Vector3 = s["scale"]
	var p: Vector2 = s["pos"]
	var y := props.site_transform(s).origin.y + 0.05
	var b := Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP)
	return Transform3D(b, Vector3(p.x, y, p.y)) * Transform3D(Basis.IDENTITY, Vector3(-float(h["width"]) * 0.5, 0.0, -sc.z * 9.0 * 0.5))


func pending() -> int:
	return _queue.size() + _jobs.size()


func block_count() -> int:
	return _nodes.size()


## Builds every waiting block now (tests, and a first view).
func build_all_now() -> void:
	_finish_jobs()
	while not _queue.is_empty():
		var b: Vector2i = _queue.pop_back()
		var job := _job_input(b)
		_place(b, job["origin"], _shells(street, mats, job["houses"], job["frames"]))


func _exit_tree() -> void:
	_finish_jobs()


func _finish_jobs() -> void:
	for b: Vector2i in _jobs.keys():
		WorkerThreadPool.wait_for_task_completion(_jobs[b]["task"])
		_jobs.erase(b)


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("street", t)


func _tick(_delta: float) -> void:
	if not threaded:
		if not _queue.is_empty():
			build_all_now()
		return
	# Hand back what the workers have finished.
	for b: Vector2i in _jobs.keys():
		var j: Dictionary = _jobs[b]
		if WorkerThreadPool.is_task_completed(j["task"]):
			WorkerThreadPool.wait_for_task_completion(j["task"])
			_jobs.erase(b)
			_mutex.lock()
			var res: Array = j["out"]
			_mutex.unlock()
			if not b in _queue:  # (not asked for again meanwhile)
				_place(b, j["origin"], res)
	if _queue.is_empty() or _jobs.size() >= MAX_JOBS:
		return
	if player != null:
		var at := Vector2(player.global_position.x, player.global_position.z) / BLOCK
		_queue.sort_custom(func(a: Vector2i, c: Vector2i) -> bool:
			return (Vector2(a) + Vector2(0.5, 0.5)).distance_squared_to(at) > (Vector2(c) + Vector2(0.5, 0.5)).distance_squared_to(at))
	while not _queue.is_empty() and _jobs.size() < MAX_JOBS:
		var b: Vector2i = _queue.pop_back()
		if _jobs.has(b):
			_queue.push_front(b)
			break
		var job := _job_input(b)
		job["out"] = []
		job["task"] = WorkerThreadPool.add_task(_run_job.bind(job))
		_jobs[b] = job


## What a worker needs, copied on the main thread: the houses (their dicts
## duplicated, so the years can move on meanwhile) and where they stand.
func _job_input(b: Vector2i) -> Dictionary:
	var list: Array = _blocks[b]
	var origin := frame(list[0]).origin
	var to_local := Transform3D(Basis.IDENTITY, -origin)
	var hs := []
	var frames := []
	for h: Dictionary in list:
		hs.append(h.duplicate(true))
		frames.append(to_local * frame(h))
	return {"origin": origin, "houses": hs, "frames": frames}


func _run_job(job: Dictionary) -> void:
	var t0 := Time.get_ticks_usec()
	var res := _shells(street, mats, job["houses"], job["frames"])
	_mutex.lock()
	job["out"] = res
	built_ms += (Time.get_ticks_usec() - t0) / 1000.0
	_mutex.unlock()
	Perf.note_worker("street block", (Time.get_ticks_usec() - t0) / 1000.0)


## The block's houses' shells, as arrays per material. Pure: runs on a worker.
static func _shells(st: StreetHouses, materials: LookMaterials, hs: Array, frames: Array) -> Array:
	var sink := {}
	for i in hs.size():
		var hv := HouseView.new(st.house_data(hs[i]), materials)
		hv.build_into(sink, frames[i])
		hv.free()
	return HouseView.batch_arrays(sink)


func _place(b: Vector2i, origin: Vector3, res: Array) -> void:
	var t0 := Time.get_ticks_usec()
	if _nodes.has(b):
		(_nodes[b] as Node).queue_free()
	var node := Node3D.new()
	node.name = "Block_%d_%d" % [b.x, b.y]
	node.position = origin
	for pair: Array in res:
		var key = pair[0]
		var arrays: Array = pair[1]
		if (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			continue
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var mat = key[0] if key is Array else key
		mi.material_override = mat if mat is Material else mats.get_mat(mat)
		mi.visibility_range_end = RegionProps.KIT_RANGE
		node.add_child(mi)
	add_child(node)
	_nodes[b] = node
	place_ms_max = maxf(place_ms_max, (Time.get_ticks_usec() - t0) / 1000.0)
