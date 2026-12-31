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
## On ice (RegionIce): you skate, faster and gliding, slow to turn or stop.
var on_ice := false
var spawn_point := Vector3.ZERO

## Stairs: a Callable(position) -> Array of PackedVector3Array, the lines
## feet follow from the foot of each stair at hand to its head (empty when
## not set). Walk into either end to take it; on the stair, any way but
## back carries you on, back turns you round. 17th-century Dutch stairs are
## steep, nearer ladders than staircases, so they're climbed at a walk
## along the treads rather than with physics on the steps.
var stairs: Callable
@export var climb_speed := 1.6
## How near an end of a stair (m) walking into it takes it.
const STAIR_ENTER := 0.6
var _path := PackedVector3Array()
var _at := 0.0
var _len := 0.0
var _way := 1
var _cool := 0.0
var _back_held := false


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
	_cool = maxf(0.0, _cool - delta)
	if not _path.is_empty():
		_climb(delta)
		return
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var facing := Basis(Vector3.UP, camera_pivot.global_rotation.y)
	var dir := (facing * Vector3(input.x, 0.0, input.y)).normalized()
	var speed := sprint_speed if Input.is_action_pressed("sprint") else walk_speed
	var accel := acceleration
	if on_ice:
		speed *= 1.5
		accel *= 0.15
	var horizontal := Vector2(velocity.x, velocity.z).lerp(Vector2(dir.x, dir.z) * speed, clampf(accel * delta, 0.0, 1.0))
	velocity.x = horizontal.x
	velocity.z = horizontal.y
	if dir.length_squared() > 0.01 and is_on_floor() and _cool <= 0.0 and stairs.is_valid() and _take_stair(dir):
		return
	move_and_slide()

	if dir.length_squared() > 0.01:
		body_mesh.rotation.y = lerp_angle(body_mesh.rotation.y, atan2(-dir.x, -dir.z), clampf(12.0 * delta, 0.0, 1.0))

	if global_position.y < fall_reset_y:
		teleport(spawn_point)


func teleport(pos: Vector3) -> void:
	_path = PackedVector3Array()
	global_position = pos
	velocity = Vector3.ZERO


## Whether you're on a stair.
func climbing() -> bool:
	return not _path.is_empty()


## Steps onto a stair whose end you're at, walking into it.
func _take_stair(dir: Vector3) -> bool:
	var p := global_position
	for path: PackedVector3Array in stairs.call(p):
		if path.size() < 3:
			continue
		for end in [0, path.size() - 1]:
			var e := path[end]
			var n := path[1] if end == 0 else path[path.size() - 2]
			var into := Vector2(n.x - e.x, n.z - e.z).normalized()
			if absf(e.y - p.y) < 0.6 and Vector2(e.x - p.x, e.z - p.z).length() < STAIR_ENTER and into.dot(Vector2(dir.x, dir.z)) > 0.3:
				_path = path
				_len = 0.0
				for i in path.size() - 1:
					_len += path[i].distance_to(path[i + 1])
				_at = 0.0 if end == 0 else _len
				_way = 1 if end == 0 else -1
				velocity = Vector3.ZERO
				_back_held = Input.get_vector("move_left", "move_right", "move_forward", "move_back").y > 0.5
				return true
	return false


## On the stair: on along it while you walk, back the way you came if you
## walk back; off at either end.
func _climb(delta: float) -> void:
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if input.length_squared() < 0.01:
		_back_held = false
		return
	# Turning round is once per press of back, not every frame it's held.
	var back := input.y > 0.5
	if back and not _back_held:
		_way = -_way
	_back_held = back
	var speed := climb_speed * (1.5 if Input.is_action_pressed("sprint") else 1.0)
	_at = clampf(_at + _way * speed * delta, 0.0, _len)
	var q := point_on(_path, _at)
	var ahead := point_on(_path, clampf(_at + _way * 0.2, 0.0, _len)) - q
	global_position = q
	if Vector2(ahead.x, ahead.z).length() > 0.01:
		body_mesh.rotation.y = lerp_angle(body_mesh.rotation.y, atan2(-ahead.x, -ahead.z), clampf(12.0 * delta, 0.0, 1.0))
	if _at <= 0.0 or _at >= _len:
		_path = PackedVector3Array()
		_cool = 0.4
		global_position = q + Vector3.UP * 0.05


## The point at distance d along a polyline.
static func point_on(path: PackedVector3Array, d: float) -> Vector3:
	for i in path.size() - 1:
		var l := path[i].distance_to(path[i + 1])
		if d <= l or i == path.size() - 2:
			return path[i].lerp(path[i + 1], clampf(d / l, 0.0, 1.0) if l > 0.0 else 1.0)
		d -= l
	return path[0]


## Ray from the camera through the screen centre (the crosshair).
func aim_ray() -> Array[Vector3]:
	var from := camera.global_position
	var to := from - camera.global_basis.z * (spring_arm.spring_length + 14.0)
	return [from, to]
