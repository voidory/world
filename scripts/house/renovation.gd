extends Node3D
## The renovation build mode (phase 2): a whole house as a diorama, worked
## on storey by storey, or seen whole from the street.
##
## PageUp / PageDown: storey up or down. F: the facade from outside.
##
## Run on its own it is the merchant Mol's commission. Opened from the town
## board (Career.current with a job in hand) it is that job: the commission
## at the career's year, or a spec house bought on credit, renovated within
## the lender's allowance and shown to the district's buyers. Spec houses
## are sold unfurnished.

const KIT := "res://data/building_1660.json"
const START := "res://data/houses/oude_huis_1600.json"
const CLIENTS := "res://data/clients_1660.json"

signal storey_changed(s: int, exterior: bool)
## In the region: the player is done here for now (the work is kept with
## the job) or has handed the house over.
signal closed

## Opened in the region at the house's own address (RegionWorld.open_house):
## the region's sun and sky light it, the house comes from the career, and
## leaving closes this instead of changing scene. Set before adding.
var in_region := false
var address := ""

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
var cat: Catalogue
## Rooms being furnished, by storey and grid bounds: {spec, state, view, placer}.
var furnished := {}
var active_room := ""
var purse := 0.0
var reputation := 0.0
## The career this job belongs to; null when the scene runs on its own.
var career: Career
## A spec house rather than a commission.
var spec := false
## The latest viewing, while it is shown.
var offers: Array = []
var storey := 0
var exterior := false
var _facing: Array = []
var _rebuild_at := -1.0
var _rebake_at := -1.0


func _ready() -> void:
	mats.style = "region" if in_region else "toy"
	if not in_region:
		LookRig.setup_viewport(get_viewport())
	kit = JSON.parse_string(FileAccess.get_file_as_string(KIT))
	career = Career.current
	var budget := 0.0
	if career != null and career.job.get("kind", "") == "spec":
		spec = true
		client = {}
		var l := career.market.listing(career.job["listing"])
		var saved: Dictionary = career.job.get("house", {})
		house = HouseData.from_dict(saved, kit) if not saved.is_empty() else career.market.house_of(l)
		budget = career.works_allowance()
	else:
		var who := career.client_at(address) if in_region and career != null else "koopman_mol"
		client = JSON.parse_string(FileAccess.get_file_as_string(CLIENTS))[who]
		if career != null:
			client["year"] = career.year
		house = career.house_at(address) if in_region and career != null else null
		if house == null:
			house = HouseData.load_file(client.get("house", START), kit)
		budget = float(client["budget"])
	state = RenovationState.new(house, budget)
	if spec or in_region:
		state.spent = float(career.job.get("building", career.job.get("works", 0.0))) if career != null else 0.0
	view = HouseView.new(house, mats)
	view.street = not in_region
	add_child(view)

	rig = LookRig.new(mats)
	add_child(rig)
	var p := HouseData.PARTY_T + 0.1
	var gi_box := AABB(Vector3(-p, -0.4, -HouseData.FRONT_T - 0.1),
		Vector3(house.width + 2 * p, house.ridge_y() + 1.5, house.depth + HouseData.FRONT_T + HouseData.BACK_T + 0.2))
	if in_region:
		rig.build_gi(gi_box)
	else:
		rig.build(Vector3(0.3, -0.52, 0.8), gi_box)
		_diorama_light()

	cam = DioramaCamera.new()
	cam.bounds = AABB(Vector3(-3, 0, -4), Vector3(house.width + 6, house.ridge_y(), house.depth + 8))
	cam.max_distance = 40.0
	add_child(cam)
	cam.make_current()
	if not in_region:
		rig.ink(cam)
	cam.moved.connect(_on_camera_moved)

	tools = RenovationTools.new(state, cam)
	add_child(tools)
	cat = Catalogue.load_file("res://data/catalogue_1660.json")
	ui = RenovationUI.new(state, client)
	ui.cat = cat
	if spec:
		ui.spec = _spec_info()
	if career != null:
		ui.judge_taste = career.taste
		ui.judge_year = float(career.year)
		ui.to_town = true
		ui.standing = _standing
	if in_region:
		ui.town_label = "Out onto the street"
	add_child(ui)
	state.changed.connect(_on_changed)
	tools.hint.connect(ui.set_hint)
	tools.verdict.connect(ui.set_verdict)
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
	ui.buyers_pressed.connect(show_buyers)
	ui.sell_pressed.connect(sell)
	ui.wait_pressed.connect(wait_season)
	ui.town_pressed.connect(back_to_town)
	set_storey(0)
	_restore_furniture()


func set_mode(m: String) -> void:
	ui.set_mode(m)
	tools.set_mode(m)
	tools.enabled = m != "furnish" and not ui.visit_shown()
	if m != "furnish":
		_activate("")
	if m == "facade" and not exterior:
		set_exterior(true)
	elif m != "facade" and exterior:
		set_storey(storey)


func _on_picked(id: String, key: String) -> void:
	if key == "piece":
		if active_room == "":
			ui.set_hint("Click a room to furnish it first.")
		elif id != "":
			(furnished[active_room]["placer"] as Placer).pick(id)
		else:
			(furnished[active_room]["placer"] as Placer).cancel()
		return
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


## Where a gable, window or ornament stands in fashion in the client's
## district this year, if you've studied one (F, in the region); "?" if
## not; "" for anything fashion doesn't touch (RenovationUI.standing).
func _standing(kind: String, id: String) -> String:
	var group := kind
	if kind == "opening":
		group = "window"
	if not group in ["gable", "window", "decor"] or not career.taste.data.get("features", {}).get(group, {}).has(id):
		return ""
	if not career.notes.has("%s:%s" % [group, id]):
		return "?"
	var d: String = client.get("district", "")
	var y := career.taste.district_year(d, float(career.year), career.nudge(d)) if d != "" else float(career.year)
	return "here in %d, %s" % [career.year, career.taste.standing(group, id, y)]


func _judge() -> Dictionary:
	if career != null:
		return RenovationJudge.judge(house, client, state.spent, career.taste, float(career.year), career.nudge(client.get("district", "")))
	return RenovationJudge.judge(house, client, state.spent)


## The merchant comes to see the house and says what he thinks.
func invite() -> Dictionary:
	tools.enabled = false
	var j := _judge()
	ui.show_visit(j)
	return j


## Hand the house over: take the fee, carry the reputation.
func finish() -> void:
	var j := _judge()
	if career != null:
		if in_region:
			# The house stands as you left it, on its street.
			_store_furniture()
			career.houses[address] = house.to_dict()
		var extra := career.finish_commission(float(j["fee"]), float(j["reputation"]), house)
		j["reputation"] = float(j["reputation"]) + extra
		ui.read_first = extra > 0.0
		purse = career.purse
		reputation = career.reputation
	else:
		purse += float(j["fee"])
		reputation += float(j["reputation"])
	ui.show_done(float(j["fee"]), float(j["reputation"]), purse, reputation)


# -- the spec house ---------------------------------------------------------------------

func _spec_info() -> Dictionary:
	var l := career.market.listing(career.job["listing"])
	var d := career.taste.district(career.job["district"])
	return {"title": l.get("title", "A house"), "street": l.get("street", ""), "year": career.year, "pitch": l.get("pitch", ""), "price": float(career.job["price"]),
		"district": d.get("name", ""), "lender": career.market.lender(), "rate": career.market.interest_rate()}


## Keep the work so far with the job, so the board can send the player back to it.
func _keep_job() -> void:
	# The furniture stays in the house's data and is counted again from it,
	# so "building" keeps the works alone; a spec house's debt counts both.
	_store_furniture()
	career.job["works"] = state.spent + (state.furniture_spent if spec else 0.0)
	career.job["building"] = state.spent
	career.job["house"] = house.to_dict()
	career.save()


## Open the house to the district's buyers: each walks through, says what
## they think and makes an offer.
func show_buyers() -> Array:
	tools.enabled = false
	_keep_job()
	offers = career.viewing(house)
	ui.show_viewing(offers, career.debt(), career.viewing_year(), career.job.get("seasons", 0))
	return offers


## Hold out a season for other buyers; the debt runs on.
func wait_season() -> Array:
	career.wait_season()
	return show_buyers()


## Sell to the i-th buyer of the viewing.
func sell(i: int) -> Dictionary:
	var o: Dictionary = offers[i]
	var res := career.sell(float(o["offer"]), float(o["appeal"]), house)
	res["buyer"] = o["buyer"]["name"]
	purse = career.purse
	reputation = career.reputation
	ui.show_sold(res, purse, reputation)
	return res


func back_to_town() -> void:
	if career != null and not career.job.is_empty():
		_keep_job()
	if in_region:
		closed.emit()
		return
	get_tree().change_scene_to_file(Career.BOARD)


func keep_working() -> void:
	ui.hide_visit()
	tools.enabled = tools.mode != "furnish"


func _on_changed() -> void:
	rebuild()
	tools.refresh()
	_refit_rooms()


# -- furnishing ---------------------------------------------------------------------------

## Start furnishing the room under a floor point of the current storey.
## Returns why not, or "".
func furnish_at(p: Vector3) -> String:
	var rooms := house.rooms(storey)
	var i := HouseData.room_of(rooms, tools.cell_of(p))
	if i < 0:
		return ""
	var rm: Dictionary = rooms[i]
	var key := _open_room(rm)
	if key == "":
		ui.set_hint("Only rectangular rooms can be furnished for now.")
		return "not rectangular"
	_activate(key)
	var use: String = kit.get("uses", {}).get(rm["use"], {}).get("en", "room")
	ui.set_hint("Furnishing the %s. Pick a piece below." % use.to_lower())
	return ""


## A room's furniture, its view and placer, made the first time it's asked
## for. Returns its key, or "" for a room that can't be furnished.
func _open_room(rm: Dictionary) -> String:
	var key := _room_key(rm)
	if not furnished.has(key):
		var spec := RoomSpec.from_house(house, rm)
		if spec == null:
			return ""
		var rs := RoomState.new(spec, cat, maxf(state.remaining(), 0.0))
		var fv := FurnitureView.new(rs, mats, HouseView.props)
		fv.position = spec.origin
		add_child(fv)
		var pl := Placer.new(rs, fv, mats, cam)
		pl.origin = spec.origin
		pl.position = spec.origin
		pl.enabled = false
		pl.pass_empty_clicks = true
		add_child(pl)
		pl.hint.connect(ui.set_hint)
		pl.verdict.connect(ui.set_verdict)
		rs.changed.connect(_on_furniture_changed)
		furnished[key] = {"spec": spec, "state": rs, "view": fv, "placer": pl, "s": int(rm["s"])}
		_share_purse()
	return key


## The furniture kept with the house, back in its rooms (a room whose walls
## have moved since has lost it).
func _restore_furniture() -> void:
	for key: String in house.furniture:
		var f: Dictionary = house.furniture[key]
		for rm in house.rooms(int(f["s"])):
			if rm["rect"] and _room_key(rm) == key:
				var k := _open_room(rm)
				if k != "":
					(furnished[k]["state"] as RoomState).load_array(f["pieces"])
				break
	_on_furniture_changed()
	_show_furniture()


## The furniture into the house's data, to keep with the job or the street.
func _store_furniture() -> void:
	house.furniture = {}
	for k: String in furnished:
		var rs: RoomState = furnished[k]["state"]
		if not rs.pieces.is_empty():
			house.furniture[k] = {"s": int(furnished[k]["s"]), "pieces": rs.to_array()}


func _room_key(rm: Dictionary) -> String:
	return HouseData.room_key(rm)


func _activate(key: String) -> void:
	for k in furnished:
		var pl: Placer = furnished[k]["placer"]
		if k != key:
			pl.cancel()
			pl.select(-1)
		pl.enabled = k == key
	active_room = key


## After building works: rooms whose walls moved lose their furniture
## (it goes back unsold, for now); the rest take the new openings.
func _refit_rooms() -> void:
	var live := {}
	for s in house.storey_count():
		for rm in house.rooms(s):
			if rm["rect"]:
				live[_room_key(rm)] = rm
	for k in furnished.keys():
		var f: Dictionary = furnished[k]
		if not live.has(k):
			(f["view"] as Node).queue_free()
			(f["placer"] as Node).queue_free()
			furnished.erase(k)
			if active_room == k:
				active_room = ""
			continue
		var spec := RoomSpec.from_house(house, live[k])
		(f["state"] as RoomState).spec = spec
		f["spec"] = spec
	_on_furniture_changed()


func furnishing_spent() -> float:
	var total := 0.0
	for k in furnished:
		total += (furnished[k]["state"] as RoomState).spent()
	return total


## One purse for building and furniture: each room may spend what the
## works and the other rooms leave.
func _share_purse() -> void:
	var total := furnishing_spent()
	state.furniture_spent = total
	for k in furnished:
		var rs: RoomState = furnished[k]["state"]
		rs.budget = state.budget - state.spent - (total - rs.spent()) if state.budget > 0.0 else INF


func _on_furniture_changed() -> void:
	_share_purse()
	ui.furnishing_spent = state.furniture_spent
	ui.refresh()
	_rebake_at = Time.get_ticks_msec() / 1000.0 + 0.25


func _show_furniture() -> void:
	for k in furnished:
		var vis: bool = exterior or int(furnished[k]["s"]) <= storey
		(furnished[k]["view"] as Node3D).visible = vis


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
		cam.target = Vector3(house.width * 0.5, house.ridge_y() * 0.5, 0.0)
		cam.distance = 30.0
		cam.apply()
	rebuild()
	if tools:
		tools.visible = not on
		ui.set_storey(storey, on)
	storey_changed.emit(storey, exterior)


func rebuild() -> void:
	_show_furniture()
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


func _unhandled_input(e: InputEvent) -> void:
	# In the furnish tab a click that no piece took chooses the room.
	var b := e as InputEventMouseButton
	if b and b.pressed and b.button_index == MOUSE_BUTTON_LEFT and tools.mode == "furnish" and not exterior and not ui.visit_shown():
		var p = tools.floor_point(b.position)
		if p != null:
			furnish_at(p)
			get_viewport().set_input_as_handled()


func _unhandled_key_input(e: InputEvent) -> void:
	var k := e as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_ESCAPE:
			# In the region, Esc steps back out of the door; the work keeps.
			if in_region:
				get_viewport().set_input_as_handled()
				back_to_town()
		KEY_PAGEUP:
			set_storey(storey + 1)
		KEY_PAGEDOWN:
			set_storey(storey - 1)
		KEY_F:
			set_exterior(not exterior)
