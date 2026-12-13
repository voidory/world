extends SceneTree
## Renders the career loop for review: the town board after a sale, and the
## viewing of the craftsman's house in De Tuinen after its hearth is put back.
## godot --path . -s tools/career_shot.gd -- <out_dir> [board]

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(3600.0).timeout.connect(func() -> void:
		push_error("career_shot: timed out")
		quit(1))
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "."
	DirAccess.make_dir_recursive_absolute(out)
	var c := Career.new()
	c.save_path = "user://shot_career.json"
	Career.current = c
	c.buy("huisje_tuinen")
	if args.size() > 1 and args[1] == "board":
		var h := c.market.house_of(c.market.listing("huisje_tuinen"))
		var v := c.viewing(h)
		c.sell(float(v[0]["offer"]), float(v[0]["appeal"]), h)
		await _board(c, out)
		quit()
		return
	var reno: Node3D = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	var st: RenovationState = reno.state
	st.place_fixture({"s": 0, "type": "schouw_kap", "cell": Vector2i(0, 20), "rot": 3})
	st.set_use(0, Vector2i(10, 24), "binnenhaard")
	st.set_use(1, Vector2i(10, 24), "kamer")
	reno.cam.yaw = deg_to_rad(-24.5)
	reno.set_storey(0)
	reno.show_buyers()
	for i in 3:
		await process_frame
	reno.rig.bake()
	for i in 20:
		await process_frame
	_save("%s/spec_viewing.png" % out)
	reno.sell(0)
	reno.queue_free()
	await process_frame
	await _board(c, out)
	quit()


func _board(c: Career, out: String) -> void:
	var board: TownBoard = load("res://scenes/town_board.tscn").instantiate()
	board.career = c
	board.change_scenes = false
	root.add_child(board)
	for i in 6:
		await process_frame
	_save("%s/town_board.png" % out)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(c.save_path))


func _save(path: String) -> void:
	var err := root.get_viewport().get_texture().get_image().save_png(path)
	print("saved " if err == OK else "FAILED ", path)
