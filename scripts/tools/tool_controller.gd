class_name ToolController
extends Node3D
## The player's hands: aims from the camera and applies the active tool.
## 1 Dig · 2 Raise · 3 Flatten · 4 Build. Mouse wheel resizes the brush.

signal mode_changed(mode: Mode)
signal message(text: String)

enum Mode { DIG, RAISE, FLATTEN, BUILD }

const MODE_NAMES := ["Dig", "Raise", "Flatten", "Build"]

@export var terrain: TerrainWorld
@export var player: Player
@export var inventory: Inventory
@export var placer: BuildingPlacer
## Metres per second of height change at the brush centre.
@export var edit_rate := 1.5
@export var brush_radius := 2.5
@export var min_radius := 1.0
@export var max_radius := 6.0

var mode := Mode.DIG
var has_target := false
var target_point := Vector3.ZERO

var _flatten_target := 0.0
var _hint_cooldown := 0.0
var _cursor: MeshInstance3D


func _ready() -> void:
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
	add_child(_cursor)


func set_mode(m: Mode) -> void:
	mode = m
	if mode != Mode.BUILD:
		placer.hide_preview()
	mode_changed.emit(mode)


func mode_name() -> String:
	return MODE_NAMES[mode]


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("tool_dig"):
		set_mode(Mode.DIG)
	elif event.is_action_pressed("tool_raise"):
		set_mode(Mode.RAISE)
	elif event.is_action_pressed("tool_flatten"):
		set_mode(Mode.FLATTEN)
	elif event.is_action_pressed("tool_build"):
		set_mode(Mode.BUILD)
	elif event.is_action_pressed("rotate_building"):
		placer.rotate_ghost()
	elif event.is_action_pressed("cycle_building"):
		placer.cycle_type()
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			brush_radius = minf(brush_radius + 0.5, max_radius)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			brush_radius = maxf(brush_radius - 0.5, min_radius)
	if event.is_action_pressed("use_tool") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and has_target:
		# Flatten levels everything to the height where the stroke started.
		_flatten_target = target_point.y
		if mode == Mode.BUILD:
			placer.try_place(target_point)


func _physics_process(delta: float) -> void:
	_update_target()
	_cursor.visible = has_target and mode != Mode.BUILD
	if _cursor.visible:
		_cursor.global_position = target_point + Vector3.UP * 0.05
		_cursor.scale = Vector3.ONE * brush_radius

	if mode == Mode.BUILD:
		placer.update_preview(has_target, target_point)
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
	var gained := terrain.apply_brush(op, target_point, brush_radius, edit_rate * delta, inventory.get_amount("soil"), _flatten_target)
	inventory.add("soil", gained)
	_hint_cooldown -= delta
	if terrain.last_edit_slope_limited and _hint_cooldown <= 0.0:
		_hint_cooldown = 2.5
		message.emit("Too steep: widen it (mouse wheel) to go deeper" if mode == Mode.DIG else "Too steep: widen the brush to build higher")


func _update_target() -> void:
	var ray := player.aim_ray()
	var query := PhysicsRayQueryParameters3D.create(ray[0], ray[1])
	query.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	has_target = not hit.is_empty() and hit.collider.is_in_group("terrain")
	if has_target:
		target_point = hit.position
