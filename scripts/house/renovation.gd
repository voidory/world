extends Node3D
## The renovation build mode (phase 2): a whole house as a diorama, worked
## on storey by storey, or seen whole from the street.
##
## PageUp / PageDown: storey up or down. F: the facade from outside.

const KIT := "res://data/building_1660.json"
const START := "res://data/houses/oude_huis_1600.json"
const CLIENTS := "res://data/clients_1660.json"

signal storey_changed(s: int, exterior: bool)

var mats := LookMaterials.new()
var kit: Dictionary
var house: HouseData
var view: HouseView
var rig: LookRig
var cam: DioramaCamera
var state: RenovationState
var tools: RenovationTools
var ui: RenovationUI
var client: Dictionary
var purse := 0.0
var reputation := 0.0
var storey := 0
var exterior := false
var _facing: Array = []
var _rebuild_at := -1.0
var _rebake_at := -1.0


func _ready() -> void:
	mats.style = "toy"
	LookRig.setup_viewport(get_viewport())
	kit = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	client = JSON.parse_string(FileAccess.get_file_as_string(CLIENTS))["koopman_mol"]
	house = HouseData.load_file(client.get("house", START), kit)
	state = RenovationState.new(house, float(client["budget"]))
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

	tools = RenovationTools.new(state, cam)
	add_child(tools)
	ui = RenovationUI.new(state, client)
	add_child(ui)
	state.changed.connect(_on_changed)
	tools.hint.connect(ui.set_hint)
	tools.focus.connect(ui.show_note)
	tools.selected.connect(ui.show_selection)
	ui.storey_step.connect(func(d: int): set_storey(storey + d))
	ui.outside_toggled.connect(func(): set_exterior(not exterior))
	ui.mode_changed.connect(set_mode)
	ui.picked.connect(_on_picked)
	ui.undo_pressed.connect(state.undo)
	ui.plan_toggled.connect(toggle_plan)
	tools.plan_shown.connect(ui.set_plan_shown)
	ui.invite_pressed.connect(invite)
	ui.finish_pressed.connect(finish)
	ui.keep_working.connect(keep_working)
	set_storey(0)


func set_mode(m: String) -> void:
	ui.set_mode(m)
	tools.set_mode(m)
	if m == "facade" and not exterior:
		set_exterior(true)
	elif m != "facade" and exterior:
		set_storey(storey)


func _on_picked(id: String, key: String) -> void:
	if key == "gable" or key == "decor":
		if id != "":
			ui.set_hint(state.set_facade(key, id))
		return
	tools.set_pick(id, key if key in ["floor", "wall"] else "")
	if tools.mode == "walls" and id != "":
		tools.wall_kind = id


func toggle_plan() -> void:
	tools.show_plan = not tools.show_plan
	tools.refresh()
	ui.set_plan_shown(tools.show_plan)


## The merchant comes to see the house and says what he thinks.
func invite() -> Dictionary:
	tools.enabled = false
	var j := RenovationJudge.judge(house, client, state.spent)
	ui.show_visit(j)
	return j


## Hand the house over: take the fee, carry the reputation.
func finish() -> void:
	var j := RenovationJudge.judge(house, client, state.spent)
	purse += float(j["fee"])
	reputation += float(j["reputation"])
	ui.show_done(float(j["fee"]), float(j["reputation"]), purse, reputation)


func keep_working() -> void:
	tools.enabled = true


func _on_changed() -> void:
	rebuild()
	tools.refresh()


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
	if tools:
		tools.set_storey(storey)
		tools.visible = true
		ui.set_storey(storey, false)
	storey_changed.emit(storey, exterior)


## See the whole house from the street, roof and gable on.
func set_exterior(on: bool) -> void:
	exterior = on
	if on:
		cam.target = Vector3(house.width * 0.5, house.eaves_y() * 0.55, 0.0)
		cam.distance = 30.0
		cam.apply()
	rebuild()
	if tools:
		tools.visible = not on
		ui.set_storey(storey, on)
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
