class_name RegionSkaters
extends Node3D
## People on the ice in a frost: skaters, push sledges (prikslee) and the
## odd horse sleigh, going up and down the frozen canals and lakes round
## you. The skating scenes of Hendrick Avercamp (about 1608 to 1634) and
## Aert van der Neer (1640s to 1660s) are the evidence: whole towns out on
## the ice, gentlefolk in painted sleighs beside farmers and children. The
## counts, speeds and colours here are the game's.
##
## They keep to the ice by feel: each goes on until there's no ice ahead,
## then turns to where there is, so they follow the waterways' bends and
## turn back at their ends. By day only; they go home at nightfall. They
## come and go out of your way, beyond 60 m, and vanish in a thaw.

## Figures kept round you by day.
@export var crowd := 18
const NEAR := 60.0
const FAR := 150.0
const KINDS := ["skater_0", "skater_1", "skater_2", "skater_3", "skater_4", "push_sledge", "sleigh"]
## Weights for KINDS: mostly skaters.
const WEIGHTS := [5, 4, 4, 3, 2, 3, 1]
const SPEEDS := {"push_sledge": 2.2, "sleigh": 4.5}

var day: RegionDay
var ice: RegionIce
var player: Node3D
## {node, kind, pos, yaw, speed, phase, probe}
var people: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _spawn_at := 0.0


func setup(p_day: RegionDay, p_ice: RegionIce, p_player: Node3D) -> void:
	day = p_day
	ice = p_ice
	player = p_player
	_rng.seed = 1663


func _process(delta: float) -> void:
	if day == null or player == null:
		return
	var t := Perf.begin()
	_tick(delta)
	Perf.note("skaters", t)


func _tick(delta: float) -> void:
	if not day.frozen():
		if not people.is_empty():
			clear()
		return
	var here := player.global_position
	var want := 0 if day.is_night() else crowd
	# Gone: out of reach, or home at night (only once out of your sight-line).
	for i in range(people.size() - 1, -1, -1):
		var f: Dictionary = people[i]
		var d := Vector2(f["pos"].x - here.x, f["pos"].z - here.z).length()
		if d > FAR or (people.size() > want and d > NEAR):
			(f["node"] as Node).queue_free()
			people.remove_at(i)
	_spawn_at -= delta
	if people.size() < want and _spawn_at <= 0.0:
		_spawn_at = 0.25
		_spawn(here)
	for f in people:
		_move(f, delta)


## Removes everyone (a thaw).
func clear() -> void:
	for f in people:
		(f["node"] as Node).queue_free()
	people.clear()


func _pick() -> String:
	var total := 0
	for w: int in WEIGHTS:
		total += w
	var r := _rng.randi_range(1, total)
	for i in KINDS.size():
		r -= int(WEIGHTS[i])
		if r <= 0:
			return KINDS[i]
	return KINDS[0]


## Tries a few spots out of your way for one newcomer.
func _spawn(here: Vector3) -> void:
	for attempt in 12:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(NEAR, FAR - 20.0) if people.size() > 3 else _rng.randf_range(25.0, FAR - 20.0)
		var x := here.x + cos(a) * r
		var z := here.z + sin(a) * r
		var lv := ice.level_at(x, z)
		if is_nan(lv):
			continue
		var kind := _pick()
		var wide := 2.0 if kind == "sleigh" else 0.6
		var yaw := _rng.randf() * TAU
		yaw = _free_way(Vector3(x, lv, z), yaw, wide)
		if is_nan(yaw):
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = RegionModels.mesh(kind)
		mi.material_override = RegionModels.material()
		add_child(mi)
		var f := {"node": mi, "kind": kind, "pos": Vector3(x, lv, z), "yaw": yaw,
			"speed": float(SPEEDS.get(kind, _rng.randf_range(3.0, 5.5))), "phase": _rng.randf() * TAU, "probe": 0.0, "wide": wide}
		people.append(f)
		_place(f)
		return


## Whether a figure of width wide could go on along yaw from p.
func _clear(p: Vector3, yaw: float, wide: float) -> bool:
	var fwd := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var side := Vector3(fwd.z, 0.0, -fwd.x)
	for k: float in [3.0, 7.0]:
		var q := p + fwd * k
		if is_nan(ice.level_at(q.x, q.z)):
			return false
		if wide > 1.0:
			for sgn: float in [-1.0, 1.0]:
				var s := q + side * wide * sgn
				if is_nan(ice.level_at(s.x, s.z)):
					return false
	return true


## The nearest way to yaw that has ice ahead, or NAN.
func _free_way(p: Vector3, yaw: float, wide: float) -> float:
	for turn: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		if _clear(p, yaw + turn, wide):
			return yaw + turn
	return NAN


func _move(f: Dictionary, delta: float) -> void:
	f["probe"] = float(f["probe"]) - delta
	if float(f["probe"]) <= 0.0:
		f["probe"] = 0.3
		var p: Vector3 = f["pos"]
		# Drift a little off a straight line, as people do.
		var yaw := float(f["yaw"]) + _rng.randf_range(-0.08, 0.08)
		var way := _free_way(p, yaw, float(f["wide"]))
		if is_nan(way):
			f["speed"] = 0.0
		else:
			f["yaw"] = way
			if float(f["speed"]) == 0.0:
				f["speed"] = float(SPEEDS.get(f["kind"], 4.0))
		var lv := ice.level_at(p.x, p.z)
		if not is_nan(lv):
			p.y = lv
		f["pos"] = p
	var yaw2 := float(f["yaw"])
	f["pos"] = (f["pos"] as Vector3) + Vector3(-sin(yaw2), 0.0, -cos(yaw2)) * float(f["speed"]) * delta
	f["phase"] = float(f["phase"]) + delta * 4.4
	_place(f)


func _place(f: Dictionary) -> void:
	var mi: MeshInstance3D = f["node"]
	var yaw := float(f["yaw"])
	var b := Basis(Vector3.UP, yaw)
	if String(f["kind"]).begins_with("skater"):
		# The skater's stroke: a lean from one skate to the other.
		b = b * Basis(Vector3.FORWARD, sin(float(f["phase"])) * 0.16)
	mi.global_transform = Transform3D(b, f["pos"])
