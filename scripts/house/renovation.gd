extends Node3D
## The renovation build mode (phase 2): a whole house as a diorama, worked
## on storey by storey, or seen whole from the street.
##
## PageUp / PageDown: storey up or down. F: the facade from outside.

const KIT := "res://data/building_1660.json"
const START := "res://data/houses/oude_huis_1600.json"

signal storey_changed(s: int, exterior: bool)

var mats := LookMaterials.new()
var kit: Dictionary
var house: HouseData
var view: HouseView
var rig: LookRig
var cam: DioramaCamera
var storey := 0
var exterior := false
var _facing: Array = []
var _rebuild_at := -1.0
var _rebake_at := -1.0


func _ready() -> void:
	mats.style = "toy"
	LookRig.setup_viewport(get_viewport())
	kit = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	house = HouseData.load_file(START, kit)
	view = HouseView.new(house, mats)
	add_child(view)

	rig = LookRig.new(mats)
	add_child(rig)
	var p := HouseData.PARTY_T + 0.1
	rig.build(Vector3(0.3, -0.52, 0.8), AABB(Vector3(-p, -0.4, -HouseData.FRONT_T - 0.1),
		Vector3(house.width + 2 * p, house.ridge_y() + 1.5, house.depth + HouseData.FRONT_T + HouseData.BACK_T + 0.2)))
	_diorama_light()

	cam = DioramaCamera.new()
	cam.bounds = AABB(Vector3(-3, 0, -4), Vector3(house.width + 6, house.ridge_y(), house.depth + 8))
	cam.max_distance = 40.0
	add_child(cam)
	cam.make_current()
	rig.ink(cam)
	cam.moved.connect(_on_camera_moved)
	set_storey(0)


func _diorama_light() -> void:
	rig.sun.light_energy = 1.9
	rig.env.tonemap_exposure = 0.72
	rig.env.fog_enabled = false
	rig.env.glow_enabled = false
	rig.env.ambient_light_energy = 0.08


## Work on storey s: storeys above are taken off and its walls are cut.
func set_storey(s: int) -> void:
	storey = clampi(s, 0, house.attic())
	exterior = false
	cam.target = Vector3(house.width * 0.5, house.base_y(storey) + 0.4, house.depth * 0.5)
	cam.distance = 26.0
	cam.apply()
	rebuild()
	storey_changed.emit(storey, exterior)


## See the whole house from the street, roof and gable on.
func set_exterior(on: bool) -> void:
	exterior = on
	if on:
		cam.target = Vector3(house.width * 0.5, house.eaves_y() * 0.55, 0.0)
		cam.distance = 30.0
		cam.apply()
	rebuild()
	storey_changed.emit(storey, exterior)


func rebuild() -> void:
	_facing = facing_walls(cam.view_dir())
	view.storey = storey
	view.exterior = exterior
	view.low_walls = _facing
	view.build()
	_rebake_at = Time.get_ticks_msec() / 1000.0 + 0.25


## Outer walls between the camera and the house, given the direction from
## the house to the camera.
static func facing_walls(v3: Vector3) -> Array:
	var v := Vector2(v3.x, v3.z).normalized()
	var out := []
	var normals := {"front": Vector2(0, -1), "back": Vector2(0, 1), "left": Vector2(-1, 0), "right": Vector2(1, 0)}
	for w in normals:
		if v.dot(normals[w]) > 0.3:
			out.append(w)
	return out


func _on_camera_moved() -> void:
	if facing_walls(cam.view_dir()) != _facing:
		_rebuild_at = Time.get_ticks_msec() / 1000.0 + 0.1


func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _rebuild_at > 0.0 and now >= _rebuild_at:
		_rebuild_at = -1.0
		rebuild()
	if _rebake_at > 0.0 and now >= _rebake_at:
		_rebake_at = -1.0
		rig.bake()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_PAGEUP:
			set_storey(storey + 1)
		KEY_PAGEDOWN:
			set_storey(storey - 1)
		KEY_F:
			set_exterior(not exterior)
