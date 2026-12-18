class_name Player
extends CharacterBody3D
## Third-person explorer: camera-relative movement, sprint, jump.
## Traversal is the heart of an exploration game, so expect this to grow
## (climbing, gliding, swimming) once milestone 1 settles which verbs matter.

@export var walk_speed := 5.0
@export var sprint_speed := 9.0
@export var acceleration := 10.0
@export var jump_velocity := 5.5
@export var mouse_sensitivity := 0.0025
@export var fall_reset_y := -40.0

@onready var camera_pivot: Node3D = $CameraPivot
@onready var spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var body_mesh: Node3D = $Body

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var spawn_point := Vector3.ZERO


func _ready() -> void:
	spring_arm.add_excluded_object(get_rid())
	if not OS.has_feature("headless"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera_pivot.rotation.y -= event.relative.x * mouse_sensitivity
		spring_arm.rotation.x = clampf(spring_arm.rotation.x - event.relative.y * mouse_sensitivity, -1.3, 0.5)
	elif event.is_action_pressed("ui_cancel"):
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if captured else Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	var t := Perf.begin()
	_move(delta)
	Perf.note("player", t)


func _move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var facing := Basis(Vector3.UP, camera_pivot.global_rotation.y)
	var dir := (facing * Vector3(input.x, 0.0, input.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var horizontal := Vector2(velocity.x, velocity.z).lerp(Vector2(dir.x, dir.z) * speed, clampf(acceleration * delta, 0.0, 1.0))
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	move_and_slide()

	if dir.length_squared() > 0.01:
		body_mesh.rotation.y = lerp_angle(body_mesh.rotation.y, atan2(-dir.x, -dir.z), clampf(12.0 * delta, 0.0, 1.0))

	if global_position.y < fall_reset_y:
		teleport(spawn_point)


func teleport(pos: Vector3) -> void:
	global_position = pos
	velocity = Vector3.ZERO


## Ray from the camera through the screen centre (the crosshair).
func aim_ray() -> Array[Vector3]:
	var from := camera.global_position
	var to := from - camera.global_basis.z * (spring_arm.spring_length + 14.0)
	return [from, to]
