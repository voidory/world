class_name DioramaCamera
extends Camera3D
## The build-mode camera: a long lens looking down into the cut-open house
## like a diorama on a table. Orbit (right mouse or Q/E), tilt (right mouse
## up/down), pan (middle mouse or WASD), zoom (wheel). Depth of field
## follows the focus point so the room is sharp and the town beyond soft.

signal moved

var target := Vector3(2.9, 0.4, 4.2)
var yaw := deg_to_rad(-24.5)    # 0 looks from the street (-z) straight at the house
var pitch := deg_to_rad(36.8)
var distance := 20.2
var bounds := AABB(Vector3(-2.0, 0.0, -2.0), Vector3(9.6, 2.0, 15.4))
var min_distance := 7.0
var max_distance := 32.0
var dof := true
## Mouse panning moves the view the way the mouse goes, so the house slides
## the other way (like scrolling a map from its edge). Set true to grab the
## house and drag it with the mouse instead.
var grab_pan := false

var _orbiting := false
var _panning := false


func _ready() -> void:
	fov = 26.0
	near = 0.1
	far = 300.0
	apply()


## Direction from the target to the camera, flattened: what the house uses
## to decide which walls to lower.
func view_dir() -> Vector3:
	return Vector3(sin(yaw), 0.0, -cos(yaw))


func apply() -> void:
	pitch = clampf(pitch, deg_to_rad(18.0), deg_to_rad(72.0))
	distance = clampf(distance, min_distance, max_distance)
	target = target.clamp(bounds.position, bounds.end)
	var off := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch)) * distance
	# In the parent's frame (the house's), so the house can stand anywhere
	# in a bigger world, turned to its street.
	var at := target + off
	transform = Transform3D(Basis.looking_at(target - at, Vector3.UP), at)
	if dof:
		var a := attributes as CameraAttributesPractical
		if a == null:
			a = CameraAttributesPractical.new()
			attributes = a
		# Sharp a few metres either side of the focus, soft beyond.
		a.dof_blur_near_enabled = true
		a.dof_blur_near_distance = maxf(distance - 8.0, 1.0)
		a.dof_blur_near_transition = 4.0
		a.dof_blur_far_enabled = true
		a.dof_blur_far_distance = distance + 1.0
		a.dof_blur_far_transition = 8.0
		a.dof_blur_amount = 0.1
	moved.emit()


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		match b.button_index:
			MOUSE_BUTTON_RIGHT:
				_orbiting = b.pressed
			MOUSE_BUTTON_MIDDLE:
				_panning = b.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if b.pressed:
					distance *= 0.9
					apply()
			MOUSE_BUTTON_WHEEL_DOWN:
				if b.pressed:
					distance /= 0.9
					apply()
	elif e is InputEventMouseMotion:
		var m := e as InputEventMouseMotion
		if _orbiting:
			yaw -= m.relative.x * 0.006
			pitch += m.relative.y * 0.004
			apply()
		elif _panning:
			var sgn := -1.0 if grab_pan else 1.0
			_pan(m.relative * sgn * distance * 0.0012)
	elif e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_Q:
				yaw -= PI * 0.25
				apply()
			KEY_E:
				yaw += PI * 0.25
				apply()


func _process(dt: float) -> void:
	var v := Vector2.ZERO
	if Input.is_key_pressed(KEY_A):
		v.x -= 1
	if Input.is_key_pressed(KEY_D):
		v.x += 1
	if Input.is_key_pressed(KEY_W):
		v.y -= 1
	if Input.is_key_pressed(KEY_S):
		v.y += 1
	if v != Vector2.ZERO:
		_pan(v * dt * distance * 0.35)


## Move the focus across the ground plane in screen directions.
func _pan(d: Vector2) -> void:
	var right := Vector3(-cos(yaw), 0.0, -sin(yaw))
	var fwd := -view_dir()
	target += right * d.x - fwd * d.y
	apply()
