extends SceneTree
## Screenshots of the build-mode prototype, for review.
## godot --path . -s tools/proto_shot.gd -- <out_dir> [demo|ui] [yaw_deg,...]
## "ui" furnishes most of the room, holds a chair over the floor and also
## shoots the client's visit.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# Never hang a headless run on a script error.
	create_timer(900.0).timeout.connect(func() -> void:
		push_error("proto_shot: timed out")
		quit(1))
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "."
	DirAccess.make_dir_recursive_absolute(out)
	var mode := args[1] if args.size() > 1 else ""
	var demo := mode in ["demo", "ui"]
	var yaws: PackedStringArray = (args[2] if args.size() > 2 else "-24.5").split(",")
	var proto: Node3D = load("res://scenes/prototype.tscn").instantiate()
	if not proto.has_method("furnish_demo"):
		quit(1)
		return
	root.add_child(proto)
	await process_frame
	if demo:
		proto.furnish_demo()
	if mode == "ui":
		proto.placer.grid = false
		proto.placer.pick("spaanse_stoel")
		proto.placer.target = proto.placer.target_for("spaanse_stoel", Vector3(0.6, 10, 2.9), Vector3.DOWN)
		proto.placer.show_target()
	for y in yaws:
		proto.cam.yaw = deg_to_rad(float(y))
		proto.cam.apply()
		for i in 3:
			await process_frame
		proto.rig.bake()
		for i in 30:
			await process_frame
		_save("%s/proto_%s.png" % [out, y])
	if mode == "ui":
		proto.invite()
		for i in 10:
			await process_frame
		_save("%s/proto_visit.png" % out)
	quit()


func _save(path: String) -> void:
	var err := root.get_viewport().get_texture().get_image().save_png(path)
	if err == OK:
		print("saved ", path)
	else:
		push_error("proto_shot: could not save %s (error %d)" % [path, err])
