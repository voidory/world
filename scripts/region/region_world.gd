extends Node3D
## The region, walkable: builds the layout, hands its ground to the terrain,
## raises the far view, and puts the player on the Amel dike south of
## Zijlmonde, looking north at the town (the start zone).

@onready var terrain: TerrainWorld = $Terrain
@onready var player: Player = $Player
@onready var far: RegionFar = $Far
@onready var props: RegionProps = $Props
@onready var plots: RegionPlots = $Plots
@onready var travel: RegionTravel = $Travel
@onready var tools: ToolController = $Tools

## The career, for its purse (saved with it).
## The look (RegionLook.STYLES); the LOOK environment variable overrides it.
@export var look := "painterly"
var career: Career
## Whether to pick up the last region save on start.
@export var autoload := true
## Whether E at the town hall changes to the board's scene (tests turn it off).
var change_scenes := true
## The town hall on Zijlmonde's Dam, where the town board is.
var town_hall: Dictionary = {}

signal message(text: String)

var layout: RegionLayout
var ground: RegionGround
var zones: RegionZones
## What you plant and lay out; the region's commissions.
var garden: RegionGarden
var work: RegionWork
## The houses at an address, drawn from their data; and the build mode open
## over the region at one of them, if any.
var houses: RegionHouses
## The old cores' canal houses from their data, their fronts moving with
## the years.
var street: RegionStreet
## What there is to study (F) and the sketchbook's entries.
var study_lib: Study
## The hour, the light with it, the mist.
var day: RegionDay
## In a frost, the ice under you.
var ice: RegionIce
## People on the ice in a frost.
var skaters: RegionSkaters
var _street_by_site := {}
var perf: PerfOverlay
var house_open: Node3D
var _hidden_props: Array = []
## Where you stood when you set to work from inside the house (INF: at the door).
var _return_to := Vector3.INF
## The region's save: owned land, the soil heap, the digging, the zones
## opened (the purse is saved with the career).
var save_path := "user://region.save"


## Milliseconds spent on each part of building the scene, for the smoke run.
var timings := {}


func _enter_tree() -> void:
	InputSetup.ensure()
	var t := Time.get_ticks_msec()
	# Before the children are ready: the terrain reads its source then.
	layout = RegionLayout.load_file()
	layout.generate()
	timings["layout"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	ground = RegionGround.new(layout)
	timings["ground"] = Time.get_ticks_msec() - t
	$Terrain.source = ground


func _ready() -> void:
	var lk := OS.get_environment("LOOK")
	RegionLook.apply(($WorldEnvironment as WorldEnvironment).environment, $Sun, lk if lk != "" else look)
	day = RegionDay.new()
	day.name = "Day"
	add_child(day)
	day.setup(($WorldEnvironment as WorldEnvironment).environment, $Sun, player)
	var t := Time.get_ticks_msec()
	# The far view's hole sits a little inside the near terrain's reach.
	far.hole_radius = $Terrain.view_distance - 20.0
	far.build(ground)
	timings["far"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	# The board lives at Zijlmonde's town hall, the open start town. Match on
	# the town, not just the kind: Spaarnhem has a town hall too, and it is
	# appended after Zijlmonde's, so an unscoped "last townhall wins" would
	# move the board to a town that starts closed.
	for s: Dictionary in ground.sites.list:
		if s["kind"] == "townhall" and s.get("town", "") == "zijlmonde":
			town_hall = s
	# Back where you left off (at the town hall, after the board), or at
	# the start.
	var saved := _read_save() if autoload else {}
	var spawn := start_point()
	var at: Array = saved.get("player", [])
	if at.size() == 4:
		spawn = Vector3(at[0], at[1], at[2])
	# The ground near the player now; streaming builds the rest (the far
	# view stands in meanwhile).
	terrain.load_around(spawn, 100.0)
	timings["near"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	props.setup(ground, terrain)
	props.load_now(spawn)
	timings["props"] = Time.get_ticks_msec() - t
	career = Career.load_saved()
	Career.current = career
	zones = RegionZones.new(layout, ground.sites)
	plots.setup(ground, terrain, career, spawn, zones)
	travel.setup(ground, zones, career, player)
	travel.use_locks(props)
	garden = RegionGarden.new()
	garden.name = "Garden"
	garden.terrain = terrain
	add_child(garden)
	work = RegionWork.new()
	work.name = "Work"
	add_child(work)
	work.setup(ground, terrain, garden, career, plots.plots.map(func(p): return p["site"]), zones.contacts.map(func(c): return c["pos"]))
	plots.work = work
	for j: Dictionary in work.jobs.values():
		props.clear_garden(j["site"])
	garden.can_place = plots.can_place_at
	garden.pay = plots.pay_for
	garden.message.connect(func(t2: String): message.emit(t2))
	tools.placer = garden
	houses = RegionHouses.new()
	houses.name = "Houses"
	add_child(houses)
	# The clients' canal houses before any work: generated as their
	# neighbours are, kept by the career for build mode and the street.
	career.base_houses = StreetHouses.new(career.taste, career.kit).address_houses(ground.sites)
	houses.setup(ground.sites, props, career, terrain)
	houses.player = player
	player.stairs = houses.stair_paths
	_place_clients()
	street = RegionStreet.new()
	street.name = "Street"
	add_child(street)
	street.player = player
	t = Time.get_ticks_msec()
	street.setup(ground.sites, props, career, houses.mats)
	study_lib = Study.new(career.taste, career.kit)
	timings["street"] = Time.get_ticks_msec() - t
	travel.arrived.connect(func(n: String): message.emit("Off the %s" % n.to_lower()))
	_place_contacts()
	if not saved.is_empty():
		_apply_save(saved)
	tools.ledger = plots
	plots.frost = day.frozen
	garden.frozen = day.frozen
	travel.frozen = day.frozen
	ice = RegionIce.new()
	ice.name = "Ice"
	add_child(ice)
	ice.setup(day, terrain, player)
	skaters = RegionSkaters.new()
	skaters.name = "Skaters"
	add_child(skaters)
	skaters.setup(day, ice, player)
	_load_season_pin()
	tools.message.connect(func(t2: String): message.emit(t2))
	spawn.y = terrain.get_height(spawn.x, spawn.z) + 1.0
	player.spawn_point = spawn
	player.teleport(spawn)
	if at.size() == 4:
		player.camera_pivot.rotation.y = float(at[3])
	else:
		# A fresh spawn: face north up the dike at Zijlmonde's towers.
		player.camera_pivot.rotation.y = start_yaw(spawn)
	var cam: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")
	cam.far = 30000.0
	set_quality(PerfOverlay.quality())
	perf = PerfOverlay.new()
	perf.name = "Perf"
	perf.on_quality = func(q: String):
		set_quality(q)
		message.emit("Graphics quality: %s" % q)
	perf.extra = _perf_lines
	add_child(perf)


## The look's screen effects, then cut back for the quality (F4 in F3).
func set_quality(q: String) -> void:
	var env := ($WorldEnvironment as WorldEnvironment).environment
	var lk := OS.get_environment("LOOK")
	RegionLook.apply(env, $Sun, lk if lk != "" else look)
	PerfOverlay.apply_quality(q, env, $Sun, get_viewport())
	if day != null:
		day.relook()
	# Below high, trees cast their stand-ins' shadows, not their leaves'.
	props.set_tree_shadows(q == "high")


## What is still streaming in, and what the region took to set up.
func _perf_lines() -> String:
	var tm := PackedStringArray()
	for k: String in timings:
		tm.append("%s %d" % [k, timings[k]])
	return "streaming: terrain %d building, %d up  ·  street %d blocks waiting\nset-up ms: %s" % [
		terrain.jobs_pending(), terrain.chunks_loaded(), street.pending(), ", ".join(tm)]


## When a job moves the year on, the old canals' owners catch up with it.
func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("world", t)


func _tick(_delta: float) -> void:
	if street != null and career != null and career.year != career.street_year:
		var n := street.catch_up(career)
		if n > 0:
			message.emit("The years have passed: %d fronts on the old canals brought up to date" % n)


func _unhandled_input(event: InputEvent) -> void:
	if house_open != null:
		return
	if event.is_action_pressed("buy_plot"):
		var pl := plots.plot_at(player.global_position)
		var why := plots.buy(pl)
		message.emit(why if why != "" else "Bought: %s, %.1f ha" % [pl["name"], pl["area_ha"]])
	elif event.is_action_pressed("interact"):
		message.emit(interact())
	elif event.is_action_pressed("time_on"):
		day.set_hour(day.hour + 1.0)
		message.emit("An hour on: %s, %d:%02d" % [day.say(), int(day.hour), int(fmod(day.hour, 1.0) * 60.0)])
	elif event.is_action_pressed("season"):
		day.pin_season(day.season_pin + 1 if day.season_pin < 3 else -1)
		var cf := ConfigFile.new()
		cf.load(SETTINGS)
		cf.set_value("world", "season", day.season_pin)
		cf.save(SETTINGS)
		message.emit(("Seasons: as they come (%s)" % RegionSeason.words(day.year())) if day.season_pin < 0 else "Always %s" % RegionSeason.NAMES[day.season_pin])
	elif event.is_action_pressed("save_game"):
		save_region()
		message.emit("Saved")
	elif event.is_action_pressed("load_game"):
		message.emit("Loaded" if load_region() else "No save yet")


## F: studies what's nearest the middle of the view, writes what's new in
## the sketchbook (Career.notes), and returns what to show: {title, sub,
## lines: [{id, text, new}], reading, notes: the notes of what's new,
## at: Vector3}, or {} if there's nothing in view to study.
func study() -> Dictionary:
	var cam := player.camera
	if houses != null and houses.inside(player.global_position) != "":
		return {"indoors": true}
	var pk := study_lib.pick(cam.global_position, -cam.global_basis.z, ground.sites, terrain.get_height, _in_sight)
	if pk.is_empty():
		return {}
	var s: Dictionary = pk["s"]
	var i: int = pk["i"]
	var pos: Vector2 = s["pos"]
	var out := {"at": Vector3(pos.x, terrain.get_height(pos.x, pos.y), pos.y), "reading": ""}
	var town: String = _town_name(String(s.get("town", "")))
	if s["kind"] == "house":
		var r := _read_house(s, i)
		if r.is_empty():
			return {}
		out.merge(r, true)
		out["title"] = String(r.get("title", "A house on the canal"))
		out["sub"] = "%s%s · %d" % [r.get("street", ""), (", " + town) if town != "" else "", career.year]
	else:
		var id := study_lib.site_id(s)
		var e := study_lib.entry(id)
		out["ids"] = [id]
		out["lines"] = [{"id": id, "text": "%s%s" % [study_lib.names(id), "  ·  " + e["date"] if e["date"] != "" else ""]}]
		out["title"] = e["en"]
		out["sub"] = "%s%s · %d" % [e["name"], (", " + town) if town != "" else "", career.year]
		if s["kind"] == "mill" and s.get("polder", "") == "wijde":
			out["reading"] = "One of a gang: each mill lifts the water one step, to the next."
	var place := town if town != "" else String(where(Vector3(pos.x, 0, pos.y))["zone"])
	var notes: Array = []
	var ids: Array = []
	for l: Dictionary in out["lines"]:
		var id: String = l["id"]
		l["new"] = not career.notes.has(id)
		ids.append(id)
		if l["new"]:
			var e := study_lib.entry(id)
			notes.append("%s. %s" % [e["en"], e["note"]])
	# A client's house or yard, read before the work: they notice.
	var cid := _client_of(s, i)
	out["client"] = ""
	if cid != "" and not cid in career.done:
		var who: Dictionary = career.clients.get(cid, {})
		out["client"] = "%s, if you take the work on, will notice you looked first" % who.get("name", "The owner") if not career.read_the_place(cid) else ""
		ids.append("client:" + cid)
	out["known"] = career.learn(ids, place, study_lib)
	out["notes"] = notes
	return out


## The client whose house (an address) or yard (a garden job's farm) a
## site is, or "".
func _client_of(s: Dictionary, i: int) -> String:
	if s.has("address"):
		return career.client_at(String(s["address"]))
	if work != null:
		for id: String in work.jobs:
			if int(work.jobs[id]["site"]) == i:
				return id
	return ""


## Whether a point is in sight from the eye: nothing solid short of the
## thing's own size round it (the thing itself may be solid).
func _in_sight(eye: Vector3, at: Vector3, r: float) -> bool:
	var q := PhysicsRayQueryParameters3D.create(eye, at)
	q.exclude = [player.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or (hit["position"] as Vector3).distance_to(at) < r


func _read_house(s: Dictionary, i: int) -> Dictionary:
	if _street_by_site.is_empty() and street != null and street.street != null:
		for h: Dictionary in street.street.houses:
			_street_by_site[int(h["site"])] = h
	if s.has("address"):
		var addr: String = s["address"]
		var hd := career.house_at(addr)
		if hd == null:
			return {}
		var win := ""
		for o: Dictionary in hd.openings:
			if o["wall"] == "front" and String(hd.kit["openings"].get(o["type"], {}).get("kind", "")) == "window":
				win = o["type"]
				break
		var front := {"gable": hd.facade.get("gable", ""), "decor": hd.facade.get("decor", ""), "window": win,
			"door": "voordeur_klassiek" if hd.facade.get("door_surround", "none") != "none" else "voordeur_oud"}
		var spec: Dictionary = ground.sites.address(addr)
		var who: Dictionary = career.clients.get(career.client_at(addr), {})
		var r := study_lib.read_front(street.street.type_for(hd.width), front, String(street.street.data["districts"].get(spec.get("town", ""), "")), career.year, int(spec.get("built", 0)))
		r["title"] = "%s house" % _whose(String(who.get("name", "Someone")))
		r["street"] = "On the %s" % spec.get("street", "canal")
		return r
	var h: Dictionary = _street_by_site.get(i, {})
	if h.is_empty():
		return {}
	var r := study_lib.read_front(h["type"], h["front"], h["district"], career.year, int(h["built"]), int(h.get("since", h["built"])))
	r["title"] = "A %s on the canal" % String(study_lib.types[h["type"]]["en"]).to_lower()
	r["street"] = "On the water"
	return r


func _town_name(id: String) -> String:
	for st: Dictionary in layout.settlements:
		if st.get("id", "") == id:
			return st["name"]
	return ""


## Reading the sketchbook: the walker stops and the mouse is free.
func set_reading(on: bool) -> void:
	player.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	tools.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED


## E: talk to the contact at hand, go into the town hall, or board the
## barge or cart at the stop.
func interact() -> String:
	if travel.is_riding():
		return "Sit back: you're under way"
	if at_town_hall(player.global_position):
		open_board()
		return "Into the town hall"
	var indoors := _indoors(player.global_position)
	if indoors != "":
		return indoors
	var addr := houses.door_near(player.global_position) if houses != null else ""
	if addr != "":
		return knock(addr)
	var cl := work.client_near(player.global_position)
	if not cl.is_empty():
		var said := work.talk(cl)
		_place_clients()
		return said
	var c := zones.contact_near(player.global_position)
	if not c.is_empty():
		var res := zones.talk(c, career.reputation)
		if res["opened"]:
			plots.redraw()
		return res["text"]
	var st := travel.stop_near(player.global_position)
	if not st.is_empty():
		var why := travel.board(st)
		return why if why != "" else "Aboard the %s for %s (%d stuivers)" % [String(st["route"]["name"]).to_lower(), st["other"]["name"], st["route"]["fare"]]
	return "Nobody to talk to here, and no stop"


## The region's clients, at their doors, while their work is to be done.
func _place_clients() -> void:
	for n in get_children():
		if String(n.name).begins_with("Client_"):
			remove_child(n)
			n.queue_free()
	for id: String in work.jobs:
		if id in career.done:
			continue
		var j: Dictionary = work.jobs[id]
		var p: Vector2 = j["door"]
		var mi := MeshInstance3D.new()
		mi.name = "Client_" + id
		mi.mesh = RegionModels.mesh("person")
		mi.material_override = RegionModels.material()
		var d: Vector2 = j["dir"]
		mi.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP), Vector3(p.x, ground.sample(p.x, p.y).x, p.y))
		add_child(mi)
	# Canal-house clients asking for a designer wait on their stoops.
	if houses == null:
		return
	for c: Dictionary in career.commissions():
		var addr: String = c.get("address", "")
		if addr == "" or c.get("locked", false) or career.job.get("address", "") == addr or not ground.sites.addresses.has(addr):
			continue
		var fr := houses.frame(addr)
		var door := houses.door(addr)
		var side := fr.basis.x.normalized() * (1.1 if (fr.affine_inverse() * door).x < houses.view(addr).house.width * 0.5 else -1.1)
		var at := door + side
		var mi := MeshInstance3D.new()
		mi.name = "Client_" + addr
		mi.mesh = RegionModels.mesh("person")
		mi.material_override = RegionModels.material()
		var out := -fr.basis.z.normalized()
		mi.transform = Transform3D(Basis.looking_at(out, Vector3.UP), Vector3(at.x, ground.sample(at.x, at.z).x, at.z))
		add_child(mi)


## The contacts, standing at their doors.
func _place_contacts() -> void:
	for c in zones.contacts:
		var p: Vector2 = c["pos"]
		var mi := MeshInstance3D.new()
		mi.name = "Contact_" + String(c["id"])
		mi.mesh = RegionModels.mesh("person")
		mi.material_override = RegionModels.material()
		var d: Vector2 = c["dir"]
		mi.transform = Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP), Vector3(p.x, ground.sample(p.x, p.y).x, p.y))
		add_child(mi)


## Whether p is at the town hall's door (on the square in front).
func at_town_hall(p: Vector3) -> bool:
	if town_hall.is_empty():
		return false
	var door: Vector2 = town_hall["pos"] + (town_hall["dir"] as Vector2) * (RegionModels.SIZES["townhall"].z * 0.5 + 3.0)
	return door.distance_to(Vector2(p.x, p.z)) < 9.0


## E at a house's door: the job in hand there opens build mode over the
## region; otherwise who lives there and what's been done.
func knock(addr: String) -> String:
	var cid := career.client_at(addr)
	var who: Dictionary = career.clients.get(cid, {})
	var street: String = ground.sites.address(addr).get("street", "street")
	if career.job.get("address", "") == addr:
		open_house(addr)
		return "In at %s" % _whose(who.get("short", "the client"))
	if cid in career.done:
		return "%s house on the %s: your work" % [_whose(who.get("name", "Someone")), street]
	var offer := _offer(cid)
	if offer.is_empty():
		return "%s house on the %s. Nobody needs you here just now" % [_whose(who.get("name", "Someone")), street]
	if offer.get("locked", false):
		return "%s: \"I'd want a designer with more of a name.\" (reputation %d)" % [who.get("name", "Someone"), int(offer["need"])]
	if not career.job.is_empty():
		return "%s: \"Come back when your hands are free.\"" % who.get("name", "Someone")
	if career.take_commission(cid).is_empty():
		return "%s isn't taking anyone on" % who.get("name", "Someone")
	career.save()
	houses.rebuild(addr)
	_place_clients()
	return "%s: \"%s\"  ·  E at the door to go in and work" % [who.get("name", "Someone"), who.get("quote", "")]


## "Mol's", "Pieters'".
static func _whose(name: String) -> String:
	return name + ("'" if name.ends_with("s") else "'s")


## The board's offer for a client, or {} when they aren't asking now.
func _offer(cid: String) -> Dictionary:
	for c: Dictionary in career.commissions():
		if c["id"] == cid:
			return c
	return {}


## E inside a house: up or down the stair at hand, or to work on the
## house when it's the job in hand. "" outside.
func _indoors(p: Vector3) -> String:
	if houses == null:
		return ""
	var st := houses.stair_near(p)
	if not st.is_empty():
		var to: Vector3 = st["to"]
		player.teleport(to + Vector3(0, 0.1, 0))
		var hv := houses.view(st["id"])
		var name: String = hv.house.storeys[houses.storey_at(st["id"], to)]["name"]
		return "Up to the %s" % name.to_lower() if st["up"] else "Down to the %s" % name.to_lower()
	var addr := houses.inside(p)
	if addr == "":
		return ""
	if career.job.get("address", "") == addr:
		_return_to = p
		open_house(addr)
		return "To work"
	return "Your work, as you left it"


## What the door says (the HUD shows it), or "".
func door_prompt(p: Vector3) -> String:
	if houses != null and houses.inside(p) != "":
		var id := houses.inside(p)
		var st := houses.stair_near(p)
		if not st.is_empty():
			return "The stair  ·  walk on, or E to go %s" % ("up" if st["up"] else "down")
		var hv := houses.view(id)
		var room: String = hv.house.storeys[houses.storey_at(id, p)]["name"]
		if career.job.get("address", "") == id:
			return "%s  ·  E to work on the house" % room
		return room
	var addr := houses.door_near(p) if houses != null else ""
	if addr == "":
		return ""
	var who: Dictionary = career.clients.get(career.client_at(addr), {})
	var street: String = ground.sites.address(addr).get("street", "")
	if career.job.get("address", "") == addr:
		return "%s house on the %s  ·  E to go in and work" % [_whose(who.get("name", "Someone")), street]
	var cid := career.client_at(addr)
	var offer := _offer(cid) if not cid in career.done else {}
	if not offer.is_empty() and career.job.is_empty() and not offer.get("locked", false):
		return "%s house on the %s: %s  ·  E to knock" % [_whose(who.get("name", "Someone")), street, String(offer["what"]).to_lower()]
	return "%s house on the %s  ·  E to knock" % [_whose(who.get("name", "Someone")), street]


## Opens build mode at the house over the region: the house's own camera,
## the region's sun and sky; the walker, the region's tools and HUD wait.
func open_house(addr: String) -> void:
	if house_open != null:
		return
	save_region()
	var r: Node3D = load(Career.RENOVATION).instantiate()
	r.set("in_region", true)
	r.set("address", addr)
	r.set("mats", houses.mats)
	r.transform = houses.frame(addr)
	r.connect("closed", close_house)
	house_open = r
	houses.set_shown(addr, false)
	# Lift the house out of its row for the cutaway: the quay trees and the
	# two neighbours step aside until you come out.
	var mid := houses.frame(addr) * Vector3(3.0, 0.0, 5.5)
	_hidden_props = props.hide_near(mid, 25.0, 11.0)
	_walker(false)
	add_child(r)


## Back out at the door: the street house redrawn as the work left it.
func close_house() -> void:
	if house_open == null:
		return
	var addr: String = house_open.get("address")
	house_open.queue_free()
	house_open = null
	houses.rebuild(addr)
	props.show_again(_hidden_props)
	_hidden_props = []
	_walker(true)
	# A job handed in may have brought the next client to their door.
	_place_clients()
	var where := "Out on the %s" % ground.sites.address(addr).get("street", "street")
	if _return_to != Vector3.INF:
		player.teleport(_return_to + Vector3(0, 0.1, 0))
		_return_to = Vector3.INF
		where = "Back in the house"
	else:
		var d := houses.door(addr)
		player.teleport(Vector3(d.x, terrain.get_height(d.x, d.z) + 1.0, d.z))
	save_region()
	message.emit(where)


func _walker(on: bool) -> void:
	player.visible = on
	player.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	tools.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED
	var hud := get_node_or_null("HUD") as CanvasLayer
	if hud:
		hud.visible = on
	if on:
		player.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE


## The board, while it's open over the region.
var board: TownBoard


## Goes in to the town board: a panel over the region, which waits
## (paused) until you come out. A town job taken there saves the region and
## changes scene; it comes back to the board's own scene, whose way out
## brings you back here.
func open_board() -> void:
	if board != null:
		return
	save_region()
	board = load(Career.BOARD).instantiate()
	board.career = career
	board.overlay = true
	board.change_scenes = change_scenes
	board.process_mode = Node.PROCESS_MODE_ALWAYS
	board.job_chosen.connect(func(kind: String, _id: String) -> void:
		if kind != "region" and kind != "garden":
			save_region()
			get_tree().paused = false)
	board.closed.connect(_board_closed)
	add_child(board)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if change_scenes:
		get_tree().paused = true


func _board_closed() -> void:
	board = null
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	work.redraw()
	_place_clients()
	message.emit("Out on the Dam")


const SETTINGS := "user://settings.cfg"


## The season held, if one is (F7), from the settings.
func _load_season_pin() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS) == OK:
		day.pin_season(int(cf.get_value("world", "season", -1)))


func save_region() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	var p := player.global_position
	f.store_var({"version": 3, "plots": plots.to_dict(), "zones": zones.to_dict(), "edits": terrain.export_edits(), "garden": garden.to_dict(),
		"player": [p.x, p.y, p.z, player.camera_pivot.rotation.y], "hour": day.hour if day != null else 7.0, "day": day.day if day != null else 0})
	career.save()


func load_region() -> bool:
	var d := _read_save()
	if d.is_empty():
		return false
	_apply_save(d)
	var at: Array = d.get("player", [])
	if at.size() == 4:
		player.teleport(Vector3(at[0], at[1], at[2]))
	return true


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path):
		return {}
	var d: Variant = FileAccess.open(save_path, FileAccess.READ).get_var()
	return d if d is Dictionary else {}


func _apply_save(d: Dictionary) -> void:
	zones.apply_dict(d.get("zones", {}))
	terrain.import_edits(d.get("edits", {}))
	plots.apply_dict(d.get("plots", {}))
	garden.apply_dict(d.get("garden", {}))
	if day != null and d.has("hour"):
		day.day = int(d.get("day", 0))
		day.set_hour(float(d["hour"]))
	work.redraw()


## On the Amel's east dike, about a kilometre south of Zijlmonde.
func start_point() -> Vector3:
	var zs := layout.zijlmonde_site()
	var amel: PackedVector2Array = layout.waters[0]["points"]
	var best := amel[0]
	for p in amel:
		if absf(p.y - (zs.y + 1100.0)) < absf(best.y - (zs.y + 1100.0)):
			best = p
	# The dike crest: the highest ground 20-50 m east of the river.
	var top := Vector2(best.x + 34.0, best.y)
	var hi := -INF
	for dx in range(20, 51, 2):
		var q := Vector2(best.x + dx, best.y)
		var h := terrain.get_height(q.x, q.y)
		if h > hi:
			hi = h
			top = q
	return Vector3(top.x, hi, top.y)


## The opening view: the camera yaw for a fresh spawn, aimed north up the
## Amel at Zijlmonde's skyline. The spawn sits on the river's east dike about
## a kilometre south of the town; its church towers carry no draw range, so
## they stand on the horizon from here. My own knowledge: coming up a river
## dike toward a walled town, what a traveller of the period saw first were
## the church towers rising over the flat polder, so that is what the opening
## view faces. Yaw convention (docs/HANDOFF.md): yaw 0 is south of the point
## looking north, yaw 180 north looking south; a Y rotation by yaw sends the
## camera's forward (0,0,-1) to (-sin yaw, 0, -cos yaw), so the bearing to a
## target at world delta (dx, dz) is atan2(-dx, -dz).
func start_yaw(spawn: Vector3) -> float:
	var zs := layout.zijlmonde_site()
	var dx := zs.x - spawn.x
	var dz := zs.y - spawn.z
	return atan2(-dx, -dz)


## The zone and the nearest place, for the HUD.
func where(p: Vector3) -> Dictionary:
	var c := layout.cell_of(Vector2(clampf(p.x, 0, layout.size.x - 1), clampf(p.z, 0, layout.size.y - 1)))
	var zi := layout.zone[layout.idx(c.x, c.y)]
	var zone_name := ""
	if zi < layout.zones.size():
		zone_name = String(layout.zones[zi].get("name", ""))
	# The nearest place by its edge (towns are big), within 1.5 km.
	var near := ""
	var inside := false
	var best := 1500.0
	var q := Vector2(p.x, p.z)
	for s in layout.settlements:
		var poly: PackedVector2Array = s["poly"]
		if Geometry2D.is_point_in_polygon(q, poly):
			near = s["name"]
			inside = true
			break
		for v in poly:
			if v.distance_to(q) < best:
				best = v.distance_to(q)
				near = s["name"]
	return {"zone": zone_name, "open": zones == null or zones.is_open(zi), "near": near, "in": inside, "ground": terrain.ground_name(terrain.biome_at(p.x, p.z)), "height": terrain.get_height(p.x, p.z)}
