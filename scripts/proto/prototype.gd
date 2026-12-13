extends Node3D
## The standalone build-mode prototype (phase 1): the widow Corsten's
## voorhuis, cut open as a diorama, to be furnished from the 1660 catalogue
## and shown to her. Run scenes/prototype.tscn.



var mats := LookMaterials.new()
var house: HouseBuilder
var rig: LookRig
var cam: DioramaCamera
var lib: PropLibrary
var cat: Catalogue
var client: Dictionary
var room: RoomState
var furniture: FurnitureView
var placer: Placer
var ui: BuildUI
## What the player has earned across commissions (session only for now).
var purse := 0.0
var reputation := 0.0
## The career this commission belongs to; null when the scene runs on its own.
var career: Career
var _rebake_at := -1.0


func _ready() -> void:
	mats.style = "toy"
	LookRig.setup_viewport(get_viewport())
	cat = Catalogue.load_file("res://data/catalogue_1660.json")
	client = JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))["weduwe_corsten"]
	room = RoomState.new(RoomSpec.voorhuis(), cat, float(client["budget"]))
	lib = PropLibrary.new(mats)

	house = HouseBuilder.new(mats)
	add_child(house)
	house.build()
	furniture = FurnitureView.new(room, mats, lib)
	add_child(furniture)

	rig = LookRig.new(mats)
	add_child(rig)
	var be := HouseBuilder.BZ + HouseBuilder.BD
	rig.build(Vector3(0.3, -0.52, 0.8), AABB(Vector3(-HouseBuilder.T - 0.1, -0.3, -HouseBuilder.T - 0.1), Vector3(HouseBuilder.W + 2 * HouseBuilder.T + 0.2, HouseBuilder.H + 0.6, be + 2 * HouseBuilder.T + 0.2)))
	_diorama_light()

	cam = DioramaCamera.new()
	add_child(cam)
	cam.make_current()
	rig.ink(cam)
	cam.moved.connect(_on_camera_moved)
	cam.apply()
	room.changed.connect(_queue_rebake)
	_queue_rebake()

	placer = Placer.new(room, furniture, mats, cam)
	add_child(placer)
	career = Career.current
	ui = BuildUI.new(room, placer, client)
	ui.to_town = career != null
	add_child(ui)
	ui.town_pressed.connect(func() -> void: get_tree().change_scene_to_file(Career.BOARD))
	ui.invite_pressed.connect(invite)
	ui.finish_pressed.connect(finish)
	ui.keep_working.connect(keep_working)


## The client comes to see the room and says what she thinks.
func invite() -> Dictionary:
	placer.cancel()
	placer.enabled = false
	var j := Judge.judge(room, client)
	ui.show_visit(j)
	return j


## Hand the house over: take the fee, carry the reputation.
func finish() -> void:
	var j := Judge.judge(room, client)
	if career != null:
		career.finish_commission(float(j["fee"]), float(j["reputation"]))
		purse = career.purse
		reputation = career.reputation
	else:
		purse += float(j["fee"])
		reputation += float(j["reputation"])
	ui.show_done(float(j["fee"]), float(j["reputation"]), purse, reputation)


func keep_working() -> void:
	placer.enabled = true


## Seen from above with the roof off, the rooms take the whole sky: lower
## exposure, a gentler sun, no haze (settings from the approved mockup).
func _diorama_light() -> void:
	rig.sun.light_energy = 1.9
	rig.env.tonemap_exposure = 0.72
	rig.env.fog_enabled = false
	rig.env.glow_enabled = false
	rig.env.ambient_light_energy = 0.08


func _on_camera_moved() -> void:
	if house.section(cam.view_dir()):
		_queue_rebake()


## Bounced light is re-baked a moment after the last change, not on every one.
func _queue_rebake() -> void:
	_rebake_at = Time.get_ticks_msec() / 1000.0 + 0.25


func _process(_dt: float) -> void:
	if _rebake_at > 0.0 and Time.get_ticks_msec() / 1000.0 >= _rebake_at:
		_rebake_at = -1.0
		rig.bake()


## Furnish the room the way the tests' "good room" does, for screenshots.
func furnish_demo() -> void:
	var t := room.add("tafel_bolpoten", Vector3(2.2, 0, 1.6), 0.0)
	room.add("turks_tapijt", Vector3(2.2, 0.76, 1.6), 0.0, t)
	for x in [1.7, 2.7]:
		var c := room.add("spaanse_stoel", Vector3(x, 0, 2.45), 0.0)
		room.add("kussen", Vector3(x, 0.46, 2.45), 0.0, c)
	room.add("kandelaar", Vector3(2.6, 0.775, 1.45), 0.0, t)
	room.add("tinnen_kan", Vector3(1.75, 0.775, 1.4), 0.0, t)
	room.add("roemer", Vector3(1.95, 0.775, 1.7), 0.0, t)
	for z in [4.2, 5.0]:
		room.add("spaanse_stoel", Vector3(0.25, 0, z), RoomSpec.facing_from_wall("left"))
	room.add("spaanse_stoel", Vector3(4.25, 0, 3.6), RoomSpec.facing_from_wall("right"))
	room.add("stoof", Vector3(4.1, 0, 3.0), 0.0)
	var back := RoomSpec.facing_from_wall("back")
	var k := room.add("kussenkast", Vector3(1.6, 0, 6.6), back)
	room.add("kastgarnituur", Vector3(1.6, 2.0, 6.6), back, k)
	room.add("schilderij_landschap", Vector3(5.6, 1.9, 1.4), 0.0, -1, "right")
	room.add("schilderij_portret", Vector3(5.6, 1.8, 5.6), 0.0, -1, "right")
	room.add("wandkaart", Vector3(0.0, 2.0, 2.4), 0.0, -1, "left")
	room.add("schilderij_zeegezicht", Vector3(5.1, 2.7, 3.5), 0.0, -1, "hood")
	room.add("koperen_kroon", Vector3(2.4, 0, 3.4), 0.0)
