extends SceneTree
## Headless smoke run of the walkable region: the scene builds, the player
## stands on the Amel dike in the start zone, walking works, and the terrain
## streams in around the player as it moves.
## godot --headless --path . -s tests/region_smoke.gd

var ok := true


func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()


func expect(cond: bool, what: String) -> void:
	if not cond:
		ok = false
		push_error("region smoke: " + what)
	print("  %s %s" % ["ok  " if cond else "FAIL", what])


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var main: Node3D = load("res://scenes/region.tscn").instantiate()
	root.add_child(main)
	var ms := Time.get_ticks_msec() - t0
	var terrain: TerrainWorld = main.get_node("Terrain")
	var player: Player = main.get_node("Player")
	for i in 30:
		await physics_frame
	var p := player.global_position
	var w: Dictionary = main.where(p)
	expect(main.layout.zone[main.layout.idx(int(p.x / 16), int(p.z / 16))] == main.layout.zone_index("zijlmonde"),
		"the player starts in the start zone (%s; scene built in %d ms)" % [w["zone"], ms])
	expect(absf(p.y - terrain.get_height(p.x, p.z)) < 0.3 and w["ground"] in ["Road", "Dike"],
		"standing on the dike road (%s, %+.2f m)" % [w["ground"], w["height"]])
	expect(w["near"] == "Zijlmonde", "near Zijlmonde (%s)" % w["near"])
	print("  build times (ms): ", main.timings)
	# Walk a little.
	Input.action_press("move_forward")
	for i in 90:
		await physics_frame
	Input.action_release("move_forward")
	var moved := Vector2(player.global_position.x - p.x, player.global_position.z - p.z).length()
	expect(moved > 4.0 and player.global_position.y > -5.0, "walking moves the player (%.1f m)" % moved)
	# Go 1.5 km east, into the Wijde: the ground there streams in.
	var far := Vector3(p.x + 1500.0, 0.0, p.z + 600.0)
	far.y = terrain.get_height(far.x, far.z) + 1.0
	player.teleport(far)
	for i in 60:
		await process_frame
	var here := Vector2i(floori(far.x / 32.0), floori(far.z / 32.0))
	expect(terrain.is_loaded(here), "the terrain under the player streams in")
	expect(not terrain.is_loaded(Vector2i(floori(p.x / 32.0), floori(p.z / 32.0))), "and the ground left behind is freed")
	print("region smoke: %s" % ("ok" if ok else "FAILED"))
	quit(0 if ok else 1)
