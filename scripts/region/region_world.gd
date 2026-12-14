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
var career: Career
## Whether to pick up the last region save on start.
@export var autoload := true

signal message(text: String)

var layout: RegionLayout
var ground: RegionGround
var zones: RegionZones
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
	var t := Time.get_ticks_msec()
	far.build(ground)
	timings["far"] = Time.get_ticks_msec() - t
	t = Time.get_ticks_msec()
	var spawn := start_point()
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
	travel.arrived.connect(func(n: String): message.emit("Off the %s" % n.to_lower()))
	_place_contacts()
	if autoload:
		load_region()
	tools.ledger = plots
	tools.message.connect(func(t2: String): message.emit(t2))
	spawn.y = terrain.get_height(spawn.x, spawn.z) + 1.0
	player.spawn_point = spawn
	player.teleport(spawn)
	var cam: Camera3D = player.get_node("CameraPivot/SpringArm3D/Camera3D")
	cam.far = 30000.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("buy_plot"):
		var pl := plots.plot_at(player.global_position)
		var why := plots.buy(pl)
		message.emit(why if why != "" else "Bought: %s, %.1f ha" % [pl["name"], pl["area_ha"]])
	elif event.is_action_pressed("interact"):
		message.emit(interact())
	elif event.is_action_pressed("save_game"):
		save_region()
		message.emit("Saved")
	elif event.is_action_pressed("load_game"):
		message.emit("Loaded" if load_region() else "No save yet")


## E: talk to the contact at hand, or board the barge or cart at the stop.
func interact() -> String:
	if travel.is_riding():
		return "Sit back: you're under way"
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


func save_region() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return
	f.store_var({"version": 2, "plots": plots.to_dict(), "zones": zones.to_dict(), "edits": terrain.export_edits()})
	career.save()


func load_region() -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var d: Variant = FileAccess.open(save_path, FileAccess.READ).get_var()
	if not d is Dictionary:
		return false
	zones.apply_dict(d.get("zones", {}))
	terrain.import_edits(d.get("edits", {}))
	plots.apply_dict(d.get("plots", {}))
	return true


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
