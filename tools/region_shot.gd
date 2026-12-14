extends SceneTree
## Renders the walkable region from given viewpoints (needs a display):
## godot --path . -s tools/region_shot.gd -- <out> x z yaw pitch arm [x z yaw pitch arm ...]
## ("spawn" for x and z uses the start point). NOWATER, NOFAR, NOSHADOW hide those, for checks;
## FOV=<degrees> narrows the camera to look at something far off.
func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var main: Node3D = load("res://scenes/region.tscn").instantiate()
	root.add_child(main)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if OS.get_environment("NOSHADOW") != "":
		(main.get_node("Sun") as DirectionalLight3D).shadow_enabled = false
	var player: Player = main.get_node("Player")
	var terrain: TerrainWorld = main.get_node("Terrain")
	if OS.get_environment("NOHUD") != "":
		(main.get_node("HUD") as CanvasLayer).visible = false
	var k := 1
	var shot := 0
	while k + 4 < args.size():
		var x := player.global_position.x if args[k] == "spawn" else float(args[k])
		var z := player.global_position.z if args[k] == "spawn" else float(args[k + 1])
		terrain.load_around(Vector3(x, 0, z))
		player.teleport(Vector3(x, terrain.get_height(x, z) + 0.2, z))
		player.set_physics_process(false)
		player.camera_pivot.rotation.y = deg_to_rad(float(args[k + 2]))
		player.spring_arm.rotation.x = deg_to_rad(float(args[k + 3]))
		player.spring_arm.spring_length = float(args[k + 4])
		if OS.get_environment("FOV") != "":
			root.get_viewport().get_camera_3d().fov = float(OS.get_environment("FOV"))
		for i in 30:
			await process_frame
		var hidden := 0
		for m in main.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if OS.get_environment("NOWATER") != "" and mi.material_override == terrain.water_material:
				mi.visible = false
				hidden += 1
			if OS.get_environment("NOFAR") != "" and mi.get_parent().name == "Far":
				mi.visible = false
				hidden += 1
		for i in 30:
			await process_frame
		root.get_texture().get_image().save_png("%s_%d.png" % [out, shot])
		print("shot ", shot, " hid ", hidden, " ground ", terrain.ground_name(terrain.biome_at(x, z)))
		shot += 1
		k += 5
	quit()
