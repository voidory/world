extends SceneTree
## Renders the prototype to a PNG (needs a display; not run in CI).
## godot --path . --rendering-driver opengl3 -s tests/screenshot.gd -- out.png

func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()

func _run() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://shot.png"
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await process_frame
	var terrain: TerrainWorld = main.get_node("Terrain")
	var player: Player = main.get_node("Player")
	var placer: BuildingPlacer = main.get_node("Buildings")
	var inv: Inventory = main.get_node("Inventory")
	# Stage a scene: a trench and a hut near the player, looking at the landmark.
	var p := player.global_position
	for i in 12:
		inv.add("soil", terrain.apply_brush(TerrainWorld.Op.DIG, p + Vector3(-6 + i * 0.8, 0, -9), 1.5, 0.4, 0.0))
	var spot := p + Vector3(5, 0, -10)
	spot.y = terrain.get_height(spot.x, spot.z)
	print(placer.check("hut", spot, 0))
	placer.try_place(spot)
	player.camera_pivot.rotation.y = 0.0
	player.spring_arm.rotation.x = -0.35
	for i in 40:
		await process_frame
	var img := root.get_texture().get_image()
	img.save_png(out)
	print("saved ", out)
	# Second shot: high over the island, looking at the landmark.
	player.spring_arm.spring_length = 60.0
	player.spring_arm.rotation.x = -0.6
	player.camera_pivot.rotation.y = -0.6
	for i in 40:
		await process_frame
	root.get_texture().get_image().save_png(out.get_basename() + "_aerial.png")
	quit()
