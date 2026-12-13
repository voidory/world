extends SceneTree
## Renders the renovation scene: the house from outside and each storey cut
## open, for review.
## godot --path . -s tools/house_shot.gd -- <out_dir> [yaw_deg] [ui]
## With "ui", one shot of the ground floor mid-renovation with the interface.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(3600.0).timeout.connect(func() -> void:
		push_error("house_shot: timed out")
		quit(1))
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "."
	var yaw := float(args[1]) if args.size() > 1 else -24.5
	DirAccess.make_dir_recursive_absolute(out)
	var reno: Node3D = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	if args.size() > 2 and args[2] == "ui":
		await _ui_shot(reno, out, yaw)
		quit()
		return
	reno.ui.visible = false
	if args.size() > 2 and args[2] == "facade":
		load("res://tests/house_tests.gd").period_renovation(reno.state)
		for i in reno.house.openings.size():
			if reno.house.openings[i]["type"] == "voordeur_oud":
				print("door: ", reno.state.swap_opening(i, "voordeur_klassiek"))
		for y: float in [yaw, 0.0]:
			reno.cam.yaw = deg_to_rad(y)
			reno.set_exterior(true)
			await _shoot(reno, "%s/facade_%d.png" % [out, int(y)])
		quit()
		return
	if args.size() > 2 and args[2] == "furnish":
		await _furnish_shot(reno, out, yaw)
		quit()
		return
	if args.size() > 2 and args[2] == "period":
		await _closeups(reno, out)
		var errs: Array = load("res://tests/house_tests.gd").period_renovation(reno.state)
		print("period renovation: ", errs)
		await _closeups(reno, out)
	reno.cam.yaw = deg_to_rad(yaw)
	reno.set_exterior(true)
	await _shoot(reno, "%s/house_outside.png" % out)
	for s in reno.house.storey_count():
		reno.cam.yaw = deg_to_rad(yaw)
		reno.set_storey(s)
		await _shoot(reno, "%s/house_storey_%d.png" % [out, s])
	quit()


## The renovated side room furnished, with the interface, mid-placement.
func _furnish_shot(reno: Node3D, out: String, yaw: float) -> void:
	load("res://tests/house_tests.gd").period_renovation(reno.state)
	reno.set_storey(0)
	reno.set_mode("furnish")
	print("furnish: ", reno.furnish_at(Vector3(1.5, 0, 2.0)))
	var room: RoomState = reno.furnished[reno.active_room]["state"]
	var w := room.spec.width
	var d := room.spec.depth
	var back := RoomSpec.facing_from_wall("back")
	var street := RoomSpec.facing_from_wall("street")
	var put := func(id: String, pos: Vector3, rot: float, host := -1, wall := "") -> int:
		var why := room.can_place(id, pos, rot, host, wall)
		if why != "":
			print("  %s: %s" % [id, why])
			return -1
		return room.add(id, pos, rot, host, wall)
	var table: int = put.call("tafel_bolpoten", Vector3(1.55, 0, 3.3), 0.0)
	put.call("turks_tapijt", Vector3(1.55, 0.76, 3.3), 0.0, table)
	put.call("spaanse_stoel", Vector3(2.65, 0, 3.3), RoomSpec.facing_from_wall("right"))
	put.call("spaanse_stoel", Vector3(1.55, 0, 2.45), street)
	put.call("schilderij_landschap", Vector3(1.55, 1.55, d), 0.0, -1, "back")
	print("furniture: ", room.pieces.size(), " pieces, ", RenovationState.money(room.spent()))
	reno.ui.set_mode("furnish")
	reno.cam.yaw = deg_to_rad(yaw)
	reno.cam.target = room.spec.origin + Vector3(w * 0.5, 0.6, d * 0.5)
	reno.cam.distance = 13.0
	reno.cam.apply()
	reno.rebuild()
	reno.ui.show_note({"kind": "piece", "id": "wandkaart"})
	await _shoot(reno, "%s/reno_furnish.png" % out)


## Each kind of fixture up close, seen from the room it faces.
func _closeups(reno: Node3D, out: String) -> void:
	var seen := {}
	for f: Dictionary in reno.house.fixtures:
		if seen.has(f["type"]) or not HouseView.MODELS.has(f["type"]):
			continue
		seen[f["type"]] = true
		reno.set_storey(int(f["s"]))
		var t: Dictionary = reno.house.fixture_type(f)
		var w := float(t["cells"][0]) * HouseData.CELL
		var d := float(t["cells"][1]) * HouseData.CELL
		var c: Vector3 = reno.view.fixture_point(f, w * 0.5, 1.0, d * 0.5)
		var front: Vector3 = reno.view.fixture_point(f, w * 0.5, 1.0, d + 1.0) - c
		reno.cam.target = c
		reno.cam.min_distance = 5.0
		reno.cam.distance = 6.0
		# The camera looks from the room towards the fixture, a little to one side.
		reno.cam.yaw = atan2(front.x, -front.z) + 0.35
		reno.cam.apply()
		reno.rebuild()
		await _shoot(reno, "%s/fixture_%s.png" % [out, f["type"]])


## The ground floor part-way through: a side room partitioned off the
## voorhuis with marble and a chimneypiece, a window being placed.
func _ui_shot(reno: Node3D, out: String, yaw: float) -> void:
	var t: RenovationTools = reno.tools
	reno.cam.yaw = deg_to_rad(yaw)
	reno.set_storey(0)
	reno.set_mode("walls")
	t.press(Vector3(3.0, 0, 0.1))
	t.release(Vector3(3.0, 0, 5.4))
	reno.set_mode("openings")
	t.set_pick("binnendeur")
	t.click(Vector3(3.15, 0, 4.0))
	reno.set_mode("finishes")
	t.set_pick("marmer", "floor")
	t.click(Vector3(1.5, 0, 2.0))
	reno.set_mode("rooms")
	t.set_pick("zijkamer")
	t.click(Vector3(1.5, 0, 2.0))
	reno.set_mode("fixtures")
	t.set_pick("schoorsteen_klassiek")
	t.click(Vector3(0.6, 0, 2.0))
	reno.set_mode("openings")
	t.set_pick("kruisvenster_draairaam")
	reno.ui.show_note({"kind": "opening", "id": "kruisvenster_draairaam"})
	t._last_floor = Vector3(3.6, 0, 10.85)
	t.refresh()
	await _shoot(reno, "%s/reno_ui.png" % out)
	reno.invite()
	await _shoot(reno, "%s/reno_visit.png" % out)


func _shoot(reno: Node3D, path: String) -> void:
	for i in 3:
		await process_frame
	reno.rig.bake()
	for i in 20:
		await process_frame
	var err := root.get_viewport().get_texture().get_image().save_png(path)
	print("saved " if err == OK else "FAILED ", path)
