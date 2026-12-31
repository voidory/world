class_name ToolController
extends Node3D
## The player's hands: aims from the camera and applies the active tool.
## 1 Dig · 2 Raise · 3 Flatten · 4 Build. Mouse wheel resizes the brush.

signal mode_changed(mode: Mode)
signal message(text: String)
## The spade taken out or put away (needs_work_mode).
signal work_changed(on: bool)

enum Mode { DIG, RAISE, FLATTEN, BUILD }

const MODE_NAMES := ["Dig", "Raise", "Flatten", "Build"]

@export var terrain: TerrainWorld
@export var player: Player
@export var inventory: Inventory
## The build mode's placer: the island's BuildingPlacer or the region's
## RegionGarden (hide_preview, rotate_ghost, cycle_type, try_place, update_preview).
@export var placer: Node
## Optional: who pays for the work. With one, soil comes from and goes to
## the ledger and each stroke is charged: soil_available() -> float,
## can_work() -> bool, can_edit_at(Vector3) -> bool, settle(moved, soil).
var ledger: Object
## Metres per second of height change at the brush centre.
@export var edit_rate := 1.5
@export var brush_radius := 2.5
@export var min_radius := 1.0
@export var max_radius := 6.0

var mode := Mode.DIG
## In the region the hands are empty while you walk: the tools, their ring
## and their aiming only come out on ground you may work (your land, a
## garden job's), with Q or a tool's key, and go away when you leave it.
## (The game is about looking and designing; digging is one job among
## others, not the walk.) The island keeps them out all the time.
@export var needs_work_mode := false
var working := true
var _check_at := 0.0
var has_target := false
var target_point := Vector3.ZERO

var _flatten_target := 0.0
var _hint_cooldown := 0.0
var _cursor: MeshInstance3D


func _ready() -> void:
	working = not needs_work_mode
	_cursor = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 0.92
	ring.outer_radius = 1.0
	_cursor.mesh = ring
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	_cursor.material_override = mat
	_cursor.visible = false
	add_child(_cursor)


func set_mode(m: Mode) -> void:
	if m == Mode.BUILD and placer == null:
		return
	mode = m
	if mode != Mode.BUILD and placer != null:
		placer.call("hide_preview")
	mode_changed.emit(mode)


func mode_name() -> String:
	return MODE_NAMES[mode]


## Whether you may take the tools out where you stand.
func may_work_here() -> bool:
	return ledger == null or bool(ledger.can_edit_at(player.global_position))


## Takes the tools out (true) or puts them away.
func set_working(on: bool) -> void:
	if on == working:
		return
	working = on
	if not on:
		has_target = false
		_cursor.visible = false
		if placer != null:
			placer.call("hide_preview")
	work_changed.emit(on)


func _unhandled_input(event: InputEvent) -> void:
	if needs_work_mode and not working:
		var picks := {"tool_dig": Mode.DIG, "tool_raise": Mode.RAISE, "tool_flatten": Mode.FLATTEN, "tool_build": Mode.BUILD}
		var want := -1
		for a: String in picks:
			if event.is_action_pressed(a):
				want = picks[a]
		if event.is_action_pressed("work"):
			want = mode
		if want < 0:
			return
		if not may_work_here():
			message.emit("Nothing to work here: your own land, or a garden you've taken on")
			return
		set_working(true)
		set_mode(want as Mode)
		return
	if needs_work_mode and event.is_action_pressed("work"):
		set_working(false)
		return
	if event.is_action_pressed("tool_dig"):
		set_mode(Mode.DIG)
	elif event.is_action_pressed("tool_raise"):
		set_mode(Mode.RAISE)
	elif event.is_action_pressed("tool_flatten"):
		set_mode(Mode.FLATTEN)
	elif event.is_action_pressed("tool_build"):
		set_mode(Mode.BUILD)
	elif event.is_action_pressed("rotate_building") and placer != null:
		placer.call("rotate_ghost")
	elif event.is_action_pressed("cycle_building") and placer != null:
		placer.call("cycle_type")
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			brush_radius = minf(brush_radius + 0.5, max_radius)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			brush_radius = maxf(brush_radius - 0.5, min_radius)
	if event.is_action_pressed("use_tool") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and has_target:
		# Flatten levels everything to the height where the stroke started.
		_flatten_target = target_point.y
		if mode == Mode.BUILD and placer != null:
			placer.call("try_place", target_point)


func _physics_process(delta: float) -> void:
	if not working:
		return
	if needs_work_mode:
		_check_at -= delta
		if _check_at <= 0.0:
			_check_at = 0.5
			if not may_work_here():
				set_working(false)
				message.emit("Tools away")
				return
	_update_target()
	_cursor.visible = has_target and mode != Mode.BUILD
	if _cursor.visible:
		_cursor.global_position = target_point + Vector3.UP * 0.05
		_cursor.scale = Vector3.ONE * brush_radius
		if ledger != null:
			var ok: bool = ledger.can_edit_at(target_point)
			(_cursor.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.8) if ok else Color(0.95, 0.45, 0.35, 0.8)

	if mode == Mode.BUILD and placer != null:
		placer.call("update_preview", has_target, target_point)
		return

	if has_target and Input.is_action_pressed("use_tool") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		use_brush(delta)


## One frame of the current terrain tool at the current target.
func use_brush(delta: float) -> void:
	var op: TerrainWorld.Op
	match mode:
		Mode.DIG:
			op = TerrainWorld.Op.DIG
		Mode.RAISE:
			op = TerrainWorld.Op.RAISE
		Mode.FLATTEN:
			op = TerrainWorld.Op.FLATTEN
		_:
			return
	if ledger != null:
		if not ledger.can_edit_at(target_point):
			_hint(delta, "Not your land: buy the plot first (B)")
			return
		if ledger.has_method("frozen") and bool(ledger.frozen()):
			_hint(delta, "The ground's frozen hard: digging waits for the thaw")
			return
		if not ledger.can_work():
			_hint(delta, "Out of money for the work")
			return
		var got := terrain.apply_brush(op, target_point, brush_radius, edit_rate * delta, ledger.soil_available(), _flatten_target)
		ledger.settle(terrain.last_edit_moved, got)
	else:
		var gained := terrain.apply_brush(op, target_point, brush_radius, edit_rate * delta, inventory.get_amount("soil"), _flatten_target)
		inventory.add("soil", gained)
	_hint_cooldown -= delta
	if terrain.last_edit_slope_limited and _hint_cooldown <= 0.0:
		_hint_cooldown = 2.5
		message.emit("Too steep: widen it (mouse wheel) to go deeper" if mode == Mode.DIG else "Too steep: widen the brush to build higher")


func _hint(delta: float, text: String) -> void:
	_hint_cooldown -= delta
	if _hint_cooldown <= 0.0:
		_hint_cooldown = 2.5
		message.emit(text)


func _update_target() -> void:
	var ray := player.aim_ray()
	var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1])
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	has_target = not hit.is_empty() and hit.collider.is_in_group("terrain")
	if has_target:
		target_point = hit.position
