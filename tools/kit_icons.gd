extends SceneTree
## Render an icon for every choice in the renovation catalogue, built by the
## game's own house builder in the merchant's house: each window and door set
## into a wall, each fixture in its room, each gable and decoration on the
## front, each floor and wall finish laid in a room. (Partitions get none:
## brick and timber look alike once plastered.)
## Saved as assets/icons/kit/<kind>_<id>.png for the renovation strip.
## xvfb-run -a godot --path . --resolution 480x480 -s tools/kit_icons.gd [-- kind_id,kind_id]

const OUT := "res://assets/icons/kit/"
const SIZE := 160

var reno: Node3D
var only: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(7200.0).timeout.connect(func() -> void:
		push_error("kit_icons: timed out")
		quit(1))
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		only = Array(args[0].split(","))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	Career.current = null
	reno = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	reno.ui.visible = false
	reno.tools.show_plan = false
	reno.tools.refresh()
	reno.tools.visible = false
	reno.cam.min_distance = 1.5
	reno.cam.dof = false
	var ca := reno.cam.attributes as CameraAttributesPractical
	if ca:
		ca.dof_blur_near_enabled = false
		ca.dof_blur_far_enabled = false
	var kit: Dictionary = reno.kit
	var h: HouseData = reno.house
	var snap: Dictionary = h.to_dict().duplicate(true)

	# Windows and doors, each in an opening of its kind.
	for id in kit["openings"]:
		var t: Dictionary = kit["openings"][id]
		var i := _opening_for(h, id, t)
		if i < 0:
			continue
		var o: Dictionary = h.openings[i]
		o["type"] = id
		var sp := h.opening_span(o)
		var y := h.base_y(int(o["s"])) + (sp.x + sp.y) * 0.5
		var outside: bool = o["wall"] in ["front", "back"]
		if outside:
			var z := 0.0 if o["wall"] == "front" else h.depth
			await _shot("opening", id, Vector3(float(o["at"]), y, z), 0.0 if o["wall"] == "front" else PI, 12.0, 5.5, true, 0)
		else:
			# Seen square to its wall, from the street side or the left.
			var at := float(o["at"])
			var line := float(o["line"])
			if o["axis"] == "x":
				await _shot("opening", id, Vector3(at, y - 0.5, line), 0.2, 38.0, 5.0, false, int(o["s"]))
			else:
				await _shot("opening", id, Vector3(line, y - 0.3, at), -PI * 0.5 + 0.25, 22.0, 6.0, false, int(o["s"]))
		_restore(h, snap)

	# Fixtures, each where the house has one like it.
	for id in kit["fixtures"]:
		var t: Dictionary = kit["fixtures"][id]
		var f := _fixture_for(h, id, t)
		if f.is_empty():
			continue
		f["type"] = id
		var w := float(t["cells"][0]) * HouseData.CELL
		var d := float(t["cells"][1]) * HouseData.CELL
		var c: Vector3 = reno.view.fixture_point(f, w * 0.5, 1.0, d * 0.5)
		var front: Vector3 = reno.view.fixture_point(f, w * 0.5, 1.0, d + 1.0) - c
		if id == "spiltrap":
			# The spiral in its corner: from the room, across the diagonal.
			await _shot("fixture", id, c + Vector3(0, -0.3, 0), 0.75, 40.0, 4.5, false, int(f["s"]))
		elif t.get("stair", false):
			# Stairs from above, where their shape shows.
			await _shot("fixture", id, c, atan2(front.x, -front.z) + 0.35, 58.0, 5.5, false, int(f["s"]))
		else:
			await _shot("fixture", id, c, atan2(front.x, -front.z) + 0.35, 34.0, 5.5, false, int(f["s"]))
		_restore(h, snap)

	# Gables and decoration on the street front.
	for id in kit["gables"]:
		h.facade["gable"] = id
		await _shot("gable", id, Vector3(h.width * 0.5, h.ridge_y() * 0.55, 0.0), -0.25, 14.0, 21.0, true, 0)
		_restore(h, snap)
	for id in kit["decor"]:
		h.facade["gable"] = "halsgevel"
		h.facade["decor"] = id
		await _shot("decor", id, Vector3(h.width * 0.5, h.base_y(1), 0.0), -0.3, 12.0, 11.0, true, 0)
		_restore(h, snap)

	# Floors and wall finishes in the front room.
	for key in ["floor", "wall"]:
		for id in kit["finishes"][key]:
			for i in h.nx():
				for j in h.nz():
					h.set_cell(0, Vector2i(i, j), key, id)
			if key == "floor":
				await _shot("floor", id, Vector3(2.0, 0.0, 3.0), -0.4, 62.0, 4.0, false, 0)
			else:
				# The brick partition behind the front room, which faces the light.
				await _shot("wall_finish", id, Vector3(2.0, 1.1, 5.5), 0.25, 24.0, 4.5, false, 0)
			_restore(h, snap)

	quit()


func _restore(h: HouseData, snap: Dictionary) -> void:
	h.apply_dict(snap)


## An opening in the house that the given kind can stand in for.
func _opening_for(h: HouseData, id: String, t: Dictionary) -> int:
	var want_wall := "front"
	var want_s := 0
	var want_kind: String = t.get("kind", "window")
	if t.get("attic_only", false):
		want_s = h.attic()
	elif id == "achterdeur":
		want_wall = "back"
	elif not t.get("outer", true):
		want_wall = "p"
	for i in h.openings.size():
		var o: Dictionary = h.openings[i]
		var ot := h.opening_type(o)
		if o["wall"] != want_wall or int(o["s"]) != want_s:
			continue
		if want_wall == "p" or want_s == h.attic() or ot.get("kind", "") == want_kind:
			return i
	return -1


## A fixture in the house whose place suits the given kind: a fire's place
## for fires and the box bed, a stair's for stairs.
func _fixture_for(h: HouseData, id: String, t: Dictionary) -> Dictionary:
	for f in h.fixtures:
		if f["type"] == id:
			return f
	for f in h.fixtures:
		var ft := h.fixture_type(f)
		if t.get("stair", false) == ft.get("stair", false) and (t.get("stair", false) or ft.get("needs", "") != ""):
			return f
	return {}


func _shot(kind: String, id: String, target: Vector3, yaw: float, pitch_deg: float, dist: float, outside: bool, s: int) -> void:
	var name := "%s_%s" % [kind, id]
	if not only.is_empty() and not name in only:
		return
	if outside:
		reno.set_exterior(true)
	else:
		reno.set_storey(s)
	reno.cam.target = target
	reno.cam.yaw = yaw
	reno.cam.pitch = deg_to_rad(pitch_deg)
	reno.cam.distance = dist
	reno.cam.apply()
	reno.rebuild()
	for i in 3:
		await process_frame
	reno.rig.bake()
	for i in 16:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var side := mini(img.get_width(), img.get_height())
	var crop := img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
	crop.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	crop.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
	print("icon ", name)
