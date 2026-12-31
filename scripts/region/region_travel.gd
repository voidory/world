class_name RegionTravel
extends Node3D
## Barges and carts between the region's places: the trekschuit on the
## Trekvaart from Zijlmonde to Spaarnhem, a barge along the Binnenzee to
## Lechtsluis, carts over the Wijde's ring dike, through the dunes and onto
## the sand (data/region_holland.json, "routes"). Each runs between two
## stops. Walk to a stop and the boat or cart is there (or comes); E to
## board, pay the fare and ride; at the far end you're set down. They won't
## take you into a zone that isn't open to you yet; coming back is free of
## that.
##
## Speeds are for play: a real trekschuit went at a horse's walk, some
## 7 km/h; with you aboard these go 2 to 3 times that.

signal arrived(route_name: String)

const STOP_RADIUS := 40.0
const SPEEDS := {"barge": 16.0, "cart": 11.0}
const ACCEL := 2.5
const DECK := {"barge": 0.9, "cart": 1.1}

var ground: RegionGround
var zones: RegionZones
var career: Career
var player: Player

## Routes: {id, kind, name, from, to, fare (stuivers), path: PackedVector3Array,
## cum: PackedFloat32Array (distance along), stops: [{name, s, land: Vector3,
## zone}], vehicle: Node3D, s, dir (+1 or -1 when moving, 0 docked), speed, at (stop index)}
var routes: Array[Dictionary] = []
var riding: Dictionary = {}
## () -> bool: the water frozen (RegionDay.frozen); barges are laid up.
var frozen: Callable


func setup(p_ground: RegionGround, p_zones: RegionZones, p_career: Career, p_player: Player) -> void:
	ground = p_ground
	zones = p_zones
	career = p_career
	player = p_player
	for rd: Dictionary in ground.layout.data.get("routes", []):
		var pts := _route_points(String(rd["id"]))
		if pts.size() < 2:
			push_warning("route %s: no path" % rd["id"])
			continue
		var r := {"id": rd["id"], "kind": rd["kind"], "name": rd["name"], "from": rd["from"], "to": rd["to"],
			"fare": int(rd.get("fare_stuivers", 5))}
		_build_path(r, pts)
		var v := MeshInstance3D.new()
		v.name = String(r["id"])
		v.mesh = RegionModels.mesh(String(r["kind"]))
		v.material_override = RegionModels.material()
		add_child(v)
		r["vehicle"] = v
		r["s"] = 0.0
		r["dir"] = 0
		r["speed"] = 0.0
		r["at"] = 0
		routes.append(r)
		_place(r)


# -- paths ------------------------------------------------------------------------------

func _water(id: String) -> PackedVector2Array:
	for w: Dictionary in ground.layout.waters:
		if w["id"] == id:
			return w["points"]
	return PackedVector2Array()


func _road(kind: String, near_a: Vector2, near_b := Vector2.INF) -> PackedVector2Array:
	var best := PackedVector2Array()
	var bd := INF
	for rd: Dictionary in ground.layout.roads:
		if rd["kind"] != kind:
			continue
		var pts: PackedVector2Array = rd["points"]
		var d := minf(pts[0].distance_to(near_a), pts[pts.size() - 1].distance_to(near_a))
		if near_b != Vector2.INF:
			d = _nearest_i(pts, near_a)[1] + _nearest_i(pts, near_b)[1]
		if d < bd:
			bd = d
			best = pts
	return best


## [index, distance] of the point of pts nearest p.
func _nearest_i(pts: PackedVector2Array, p: Vector2) -> Array:
	var bi := 0
	for i in pts.size():
		if pts[i].distance_squared_to(p) < pts[bi].distance_squared_to(p):
			bi = i
	return [bi, pts[bi].distance_to(p)]


## pts from the point nearest a to the point nearest b, in that order.
func _between(pts: PackedVector2Array, a: Vector2, b: Vector2) -> PackedVector2Array:
	var i: int = _nearest_i(pts, a)[0]
	var j: int = _nearest_i(pts, b)[0]
	var out := PackedVector2Array()
	var step := 1 if j >= i else -1
	var k := i
	while true:
		out.append(pts[k])
		if k == j:
			break
		k += step
	return out


func _route_points(id: String) -> PackedVector2Array:
	var L := ground.layout
	var pos := func(sid: String) -> Vector2: return L.settlement(sid).get("pos", Vector2.ZERO)
	match id:
		"trekvaart":
			# The canal from the edge of Zijlmonde west to Spaarnhem.
			var w := _water("trekvaart")
			return _between(w, pos.call("zijlmonde"), pos.call("spaarnhem"))
		"binnenzee":
			# Out of Zijlmonde's harbour, east along the inland sea a little
			# off the dike, in at the Lecht's mouth and up to Lechtsluis.
			var out := PackedVector2Array()
			var x0: float = pos.call("zijlmonde").x - 150.0
			var lecht := _water("lecht")
			var mouth := lecht[lecht.size() - 1]
			var x := x0
			while x < mouth.x - 60.0:
				out.append(Vector2(x, L.shore_y(x) - RegionLayout.BARGE_OFF))
				x += 40.0
			out.append(Vector2(mouth.x, L.shore_y(mouth.x) - 60.0))
			out.append_array(_between(lecht, mouth, pos.call("lechtsluis")))
			return out
		"wijde":
			# Ameldorp's road east to the ring dike, then the polder road in.
			var a: Vector2 = pos.call("ameldorp")
			var road := _road("road", a)
			var first := _between(road, a, road[road.size() - 1] if road[0].distance_to(a) < road[road.size() - 1].distance_to(a) else road[0])
			var grid := _road("grid", first[first.size() - 1], pos.call("wijdemeer"))
			first.append_array(_between(grid, first[first.size() - 1], pos.call("wijdemeer")))
			return first
		"dunes":
			var t := _road("track", pos.call("spaarnhem"), pos.call("duinmonde"))
			return _between(t, pos.call("spaarnhem"), pos.call("duinmonde"))
		"sand":
			var t2 := _road("track", pos.call("lechtsluis"), pos.call("brinkhoven"))
			return _between(t2, pos.call("lechtsluis"), pos.call("brinkhoven"))
	return PackedVector2Array()


## Densifies the line, finds the water or road level along it, and the
## stops at its ends with the dry ground to step off on.
func _build_path(r: Dictionary, pts: PackedVector2Array) -> void:
	var dense := PackedVector2Array()
	for i in pts.size() - 1:
		var n := maxi(1, ceili(pts[i].distance_to(pts[i + 1]) / 6.0))
		for k in n:
			dense.append(pts[i].lerp(pts[i + 1], float(k) / n))
	dense.append(pts[pts.size() - 1])
	var barge: bool = r["kind"] == "barge"
	var path := PackedVector3Array()
	var cum := PackedFloat32Array()
	var last_y := 0.0
	for i in dense.size():
		var q := ground.sample(dense[i].x, dense[i].y)
		var y := q.x
		if barge:
			y = q.y if q.y != WorldData.NO_WATER else last_y
		last_y = y
		path.append(Vector3(dense[i].x, y, dense[i].y))
		cum.append(0.0 if i == 0 else cum[i - 1] + dense[i].distance_to(dense[i - 1]))
	# Smooth the heights a little: a cart doesn't jump at every ditch dam.
	if not barge:
		var sm := path.duplicate()
		for i in range(2, path.size() - 2):
			sm[i].y = maxf(path[i].y, (path[i - 2].y + path[i - 1].y + path[i].y + path[i + 1].y + path[i + 2].y) / 5.0)
		path = sm
	r["path"] = path
	r["cum"] = cum
	var stops: Array = []
	for end in [0, path.size() - 1]:
		var p := path[end]
		var land := Vector3(p.x, p.y, p.z)
		if barge:
			land = _dry_near(p, 1 if end == 0 else -1, path)
		var sid: String = r["from"] if end == 0 else r["to"]
		stops.append({"name": String(ground.layout.settlement(sid).get("name", sid)), "s": cum[end], "land": land,
			"zone": zones.zone_at(Vector2(land.x, land.z))})
	r["stops"] = stops


## The nearest dry ground to a barge stop, searching outward: dry for
## 3 m all round, so you're set down clear of the edge (a quay drops
## sheer into the water).
func _dry_near(p: Vector3, _inward: int, _path: PackedVector3Array) -> Vector3:
	for ring in range(1, 30):
		for k in 16:
			var q := Vector2(p.x, p.z) + Vector2.from_angle(TAU * k / 16.0) * ring * 4.0
			if not _dry(q):
				continue
			var clear := true
			for m in 8:
				if not _dry(q + Vector2.from_angle(TAU * m / 8.0) * 3.0):
					clear = false
					break
			if clear:
				return Vector3(q.x, ground.sample(q.x, q.y).x, q.y)
	return p


func _dry(q: Vector2) -> bool:
	var g := ground.sample(q.x, q.y)
	return g.y == WorldData.NO_WATER or g.y < g.x - 0.05


# -- moving -----------------------------------------------------------------------------

func _at(r: Dictionary, s: float) -> Transform3D:
	var cum: PackedFloat32Array = r["cum"]
	var path: PackedVector3Array = r["path"]
	s = clampf(s, 0.0, cum[cum.size() - 1])
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var t := (s - cum[lo]) / maxf(cum[hi] - cum[lo], 0.001)
	var p := path[lo].lerp(path[hi], t)
	# Face along the way it's going, smoothed over a few points.
	var a := path[maxi(lo - 3, 0)]
	var b := path[mini(hi + 3, path.size() - 1)]
	var fwd := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
	if int(r["dir"]) < 0 or (int(r["dir"]) == 0 and int(r["at"]) == 1):
		fwd = -fwd
	if fwd.length_squared() < 0.5:
		fwd = Vector3.FORWARD
	return Transform3D(Basis.looking_at(fwd, Vector3.UP), p)


func _place(r: Dictionary) -> void:
	var xf := _at(r, r["s"])
	var ly := _lock_y(r)
	if not is_nan(ly):
		xf.origin.y = ly
	(r["vehicle"] as Node3D).transform = xf


# -- locks ------------------------------------------------------------------------------------

## A barge waits this far (past the gates, for its own length) from a
## lock's chamber, and starts working it from this far off.
const LOCK_WAIT := 9.0
const LOCK_CALL := 120.0

var props: RegionProps


## Finds the sluices on each barge route (RegionProps.locks), which the
## barge works through: it waits, the gates on its side open, it goes
## into the chamber, they shut, the water rises or falls to the far
## side's, those gates open and it goes on.
func use_locks(p_props: RegionProps) -> void:
	props = p_props
	for r in routes:
		r["locks"] = []
		r["lock"] = {}
		if r["kind"] != "barge":
			continue
		var path: PackedVector3Array = r["path"]
		var cum: PackedFloat32Array = r["cum"]
		var seen := {}
		for i in path.size():
			var q := Vector2(path[i].x, path[i].z)
			var lk := props.lock_near(q, 10.0)
			if lk.is_empty() or seen.has(lk["pos"]):
				continue
			seen[lk["pos"]] = true
			# The nearest path point, and which side of the lock comes first.
			var best := i
			for j in range(i, mini(i + 6, path.size())):
				if Vector2(path[j].x, path[j].z).distance_to(lk["pos"]) < Vector2(path[best].x, path[best].z).distance_to(lk["pos"]):
					best = j
			var before := Vector2(path[maxi(best - 3, 0)].x, path[maxi(best - 3, 0)].z)
			var low := 0 if (before - (lk["pos"] as Vector2)).dot(lk["dir"]) < 0.0 else 1
			r["locks"].append({"lk": lk, "s": cum[best], "low": low})


## Where the barge may go to now (its goal, or a hold short of a lock),
## working the lock it is at a step on.
func _lock_goal(r: Dictionary, goal: float) -> float:
	if props == null or (r.get("locks", []) as Array).is_empty():
		return goal
	var d := float(r["dir"])
	var s := float(r["s"])
	var cur: Dictionary = r["lock"]
	if cur.is_empty():
		var near := {}
		for L: Dictionary in r["locks"]:
			var ahead := (float(L["s"]) - s) * d
			var g: float = L["lk"]["gate"]
			if ahead > g + LOCK_WAIT - 0.5 and ahead < g + LOCK_WAIT + LOCK_CALL and (near.is_empty() or ahead < (float(near["s"]) - s) * d):
				near = L
		if near.is_empty():
			return goal
		# Another barge working it: wait short of it until it's through.
		var by: String = near["lk"].get("by", "")
		if by != "" and by != String(r["id"]):
			return float(near["s"]) - d * (float(near["lk"]["gate"]) + LOCK_WAIT)
		near["lk"]["by"] = r["id"]
		var into: int = near["low"] if d > 0.0 else 1 - int(near["low"])
		cur = {"L": near, "phase": "ready", "in": into}
		r["lock"] = cur
		props.work_lock(near["lk"], {"a": 0.0, "b": 0.0, "deck": 1.0, "level": near["lk"]["levels"][into]})
	var L: Dictionary = cur["L"]
	var lk: Dictionary = L["lk"]
	var g2: float = lk["gate"]
	var wait := float(L["s"]) - d * (g2 + LOCK_WAIT)
	var key_in := "a" if int(cur["in"]) == 0 else "b"
	var key_out := "b" if int(cur["in"]) == 0 else "a"
	var done := props.lock_done(lk)
	match cur["phase"]:
		"ready":
			if done:
				props.work_lock(lk, {key_in: 1.0})
				cur["phase"] = "open_in"
			return wait
		"open_in":
			if done:
				cur["phase"] = "enter"
			return wait
		"enter":
			if absf(s - float(L["s"])) < 0.05:
				props.work_lock(lk, {key_in: 0.0})
				cur["phase"] = "close_in"
			return L["s"]
		"close_in":
			if done:
				props.work_lock(lk, {"level": lk["levels"][1 - int(cur["in"])]})
				cur["phase"] = "level"
			return L["s"]
		"level":
			if done:
				props.work_lock(lk, {key_out: 1.0})
				cur["phase"] = "open_out"
			return L["s"]
		"open_out":
			if done:
				cur["phase"] = "leave"
			return L["s"]
		"leave":
			if (s - float(L["s"])) * d > g2 + LOCK_WAIT:
				props.work_lock(lk, {key_out: 0.0, "deck": 0.0})
				lk["by"] = ""
				r["lock"] = {}
	return goal


## The barge's height while it's in or at a lock: the chamber's water.
func _lock_y(r: Dictionary) -> float:
	var cur: Dictionary = r.get("lock", {})
	if cur.is_empty() or cur["phase"] in ["ready", "open_in"]:
		return NAN
	var L: Dictionary = cur["L"]
	# Out to where it waits: the route's heights in the chamber (no water
	# of the ground's there) are only the near side's.
	if absf(float(r["s"]) - float(L["s"])) > float(L["lk"]["gate"]) + LOCK_WAIT:
		return NAN
	return L["lk"]["now"]["level"]


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("travel", t)


func _tick(dt: float) -> void:
	for r in routes:
		if int(r["dir"]) == 0:
			continue
		var end: float = r["cum"][r["cum"].size() - 1]
		var goal := end if int(r["dir"]) > 0 else 0.0
		var hold := _lock_goal(r, goal)
		var left := absf(hold - float(r["s"]))
		var top: float = SPEEDS[r["kind"]]
		# Speed up, and slow for the stop.
		var want := minf(top, sqrt(2.0 * ACCEL * left) + 0.6)
		r["speed"] = move_toward(r["speed"], want, ACCEL * dt)
		r["s"] = move_toward(r["s"], hold, float(r["speed"]) * dt)
		_place(r)
		if not riding.is_empty() and riding == r:
			var v: Node3D = r["vehicle"]
			player.global_position = v.global_position + v.global_basis * Vector3(0, DECK[r["kind"]], 2.0)
		if is_equal_approx(float(r["s"]), goal):
			r["dir"] = 0
			r["speed"] = 0.0
			r["at"] = 1 if goal > 0.0 else 0
			_place(r)
			if not riding.is_empty() and riding == r:
				_alight(r)


func _alight(r: Dictionary) -> void:
	riding = {}
	var land: Vector3 = r["stops"][r["at"]]["land"]
	# Build the ground and its buildings' collision there first: streaming
	# lags behind a fast ride on a slow machine, and with nothing under
	# them the player would fall through and be sent back to the start.
	if props != null:
		if props.terrain != null:
			props.terrain.load_around(land, 100.0)
		props.load_now(land)
	player.teleport(land + Vector3.UP * 1.0)
	player.set_physics_process(true)
	arrived.emit(String(r["name"]))


# -- the player ---------------------------------------------------------------------------

## The stop the player is standing at: {route, stop (index), other (the
## far stop)} or {}.
func stop_near(p: Vector3) -> Dictionary:
	if not riding.is_empty():
		return {}
	for r in routes:
		for i in 2:
			var land: Vector3 = r["stops"][i]["land"]
			if Vector2(land.x, land.z).distance_to(Vector2(p.x, p.z)) < STOP_RADIUS:
				return {"route": r, "stop": i, "other": r["stops"][1 - i]}
	return {}


## Why you can't go, or "".
func refusal(st: Dictionary) -> String:
	if st.is_empty():
		return "No barge or cart stops here"
	if String(st["route"]["kind"]) == "barge" and frozen.is_valid() and bool(frozen.call()):
		return "The water's frozen: the barge is laid up till the thaw. The ice will carry you, or take a cart"
	var dest: Dictionary = st["other"]
	var why := zones.why_closed(dest["zone"], career.reputation)
	if why != "":
		return "They won't take you to %s yet. %s." % [dest["name"], why]
	var fare: int = st["route"]["fare"]
	if career.purse < fare / 20.0:
		return "You can't pay the fare (%d stuivers)" % fare
	return ""


## Boards at the stop and sets off; "" if under way, else why not.
func board(st: Dictionary) -> String:
	var why := refusal(st)
	if why != "":
		return why
	var r: Dictionary = st["route"]
	if int(r["dir"]) != 0:
		return "It's on its way; wait for it"
	# Not here? It comes (the far end is kilometres off: no one sees it go).
	if int(r["at"]) != int(st["stop"]):
		r["at"] = st["stop"]
		r["s"] = r["stops"][st["stop"]]["s"]
		_place(r)
	career.purse -= int(r["fare"]) / 20.0
	riding = r
	player.set_physics_process(false)
	player.velocity = Vector3.ZERO
	r["dir"] = 1 if int(st["stop"]) == 0 else -1
	return ""


func is_riding() -> bool:
	return not riding.is_empty()


## Metres to go on the ride.
func to_go() -> float:
	if riding.is_empty():
		return 0.0
	var end: float = riding["cum"][riding["cum"].size() - 1]
	return end - float(riding["s"]) if int(riding["dir"]) > 0 else float(riding["s"])


func route_length(r: Dictionary) -> float:
	return r["cum"][r["cum"].size() - 1]
