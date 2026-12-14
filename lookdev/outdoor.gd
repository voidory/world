extends SceneTree
## Renders the region in one look (RegionLook.STYLES), from three fixed
## views, for comparing looks side by side (needs a display):
## LOOK=<style> [VIEWS=0,3] godot --path . -s lookdev/outdoor.gd -- <out_prefix>
## Views: a long-house farm across its ditches; the polder from higher up;
## the street in Ameldorp; the farm's front and an Ameldorp house close; a
## Zijlmonde street; then the kit's landmarks: the town hall on the Dam, a
## village church, a mill, a stolp; a hall house, a river farm, a
## fisherman's cottage, a country house, a town gate; a bridge, a sluice.
## The HUD is hidden.
func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()


func _look(main: Node3D, cam: Vector2, at: Vector2, pitch: float, arm: float) -> void:
	var player: Player = main.player
	var terrain: TerrainWorld = main.terrain
	terrain.load_around(Vector3(cam.x, 0, cam.y))
	player.teleport(Vector3(cam.x, terrain.get_height(cam.x, cam.y) + 0.2, cam.y))
	var d := at - cam
	player.camera_pivot.rotation.y = atan2(-d.x, -d.y)
	player.spring_arm.rotation.x = deg_to_rad(pitch)
	player.spring_arm.spring_length = arm
	for i in 100:
		await process_frame


## A street in Zijlmonde: standing in front of the town house nearest the
## town hall, looking along its row.
func _town_house(main: Node3D) -> Dictionary:
	var th: Dictionary = main.town_hall
	var best := {}
	var bd := INF
	for st: Dictionary in main.ground.sites.list:
		if st["kind"] == "house" and st.has("town"):
			var d := (st["pos"] as Vector2).distance_to(th["pos"])
			if d > 40.0 and d < bd:
				bd = d
				best = st
	return best


func _town_cam(main: Node3D) -> Vector2:
	var h := _town_house(main)
	return (h["pos"] as Vector2) + (h["dir"] as Vector2) * 9.0


func _town_at(main: Node3D) -> Vector2:
	var h := _town_house(main)
	return (h["pos"] as Vector2) + (h["dir"] as Vector2) * 7.0 + (h["dir"] as Vector2).orthogonal() * 30.0


## A view of the site of a kind nearest to near: from dist off its front
## (turned by turn, then up to 80 degrees either way to stand on dry land), a little to
## one side, looking at its middle raised by lift.
func _site_view(main: Node3D, kind: String, near: Vector2, dist: float, pitch: float, lift := 0.0, turn := 0.5) -> Array:
	var best := {}
	var bd := INF
	for st: Dictionary in main.ground.sites.list:
		if st["kind"] == kind and (st["pos"] as Vector2).distance_to(near) < bd:
			bd = (st["pos"] as Vector2).distance_to(near)
			best = st
	var p: Vector2 = best["pos"]
	var d: Vector2 = best["dir"]
	var terrain: TerrainWorld = main.terrain
	var cam := p + d.rotated(turn) * dist
	for k in 17:
		var a := d.rotated(turn + (k / 2 + 1) * 0.15 * (1 if k % 2 == 0 else -1))
		var q := p + a * dist
		terrain.load_around(Vector3(q.x, 0, q.y))
		if not terrain.is_underwater(q.x, q.y):
			cam = q
			break
	# The pitch is the arm's; lift aims the camera above the ground.
	return [cam, p + (p - cam).normalized() * lift, pitch, 6.0]


func _run() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var main: Node3D = load("res://scenes/region.tscn").instantiate()
	main.autoload = false
	root.add_child(main)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for c in main.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var work: RegionWork = main.work
	var farm: Dictionary = work.jobs["erf_amel"]
	var inn: Dictionary = work.jobs["linden_herberg"]
	var fp: Vector2 = farm["pos"]
	var fd: Vector2 = farm["dir"]
	var terrain: TerrainWorld = main.terrain
	var near_cam := fp + fd * 30.0 + fd.orthogonal() * 22.0
	for k in 24:
		var a := fd.rotated(k * TAU / 24.0)
		var q := fp + a * 34.0
		terrain.load_around(Vector3(q.x, 0, q.y))
		if not terrain.is_underwater(q.x, q.y) and not terrain.is_underwater(q.x + 2.0, q.y) and not terrain.is_underwater(q.x, q.y + 2.0) and absf(a.angle_to(fd)) < PI * 0.6:
			near_cam = q
			break
	var views := [
		[near_cam, fp, -7.0, 6.0],
		[fp + fd * 70.0 - fd.orthogonal() * 60.0, fp, -24.0, 40.0],
		[(inn["pos"] as Vector2) + (inn["dir"] as Vector2) * 9.0 + (inn["dir"] as Vector2).orthogonal() * 30.0, (inn["pos"] as Vector2) + (inn["dir"] as Vector2) * 6.0 - (inn["dir"] as Vector2).orthogonal() * 20.0, -6.0, 5.0],
		[fp + fd * 19.0 + fd.orthogonal() * 7.0, fp + fd * 10.0, -4.0, 4.0],
		[(inn["pos"] as Vector2) + (inn["dir"] as Vector2) * 12.0 + (inn["dir"] as Vector2).orthogonal() * 4.0, inn["pos"], -3.0, 4.0],
		[_town_cam(main), _town_at(main), -5.0, 5.0],
		_site_view(main, "townhall", fp, 70.0, -2.0),
		_site_view(main, "church", inn["pos"], 55.0, -3.0),
		_site_view(main, "mill", fp, 50.0, -2.0),
		_site_view(main, "stolp", fp, 50.0, -6.0),
		_site_view(main, "hallehuis", fp, 45.0, -5.0),
		_site_view(main, "riverfarm", fp, 45.0, -5.0),
		_site_view(main, "cottage", fp, 22.0, -4.0),
		_site_view(main, "buitenplaats", fp, 55.0, -10.0),
		_site_view(main, "gate", fp, 40.0, -3.0),
		_site_view(main, "bridge", fp, 18.0, -4.0, 0.0, 1.3),
		_site_view(main, "sluice", fp, 22.0, -5.0),
		_site_view(main, "bridge", Vector2(6707, 1187), 45.0, -6.0, 0.0, PI - 0.45),
		_site_view(main, "sluice", Vector2(12147, 1190), 30.0, -6.0, 0.0, 0.9),
		[Vector2(12147.56, 1189.91) + Vector2(0.986, -0.166) * 11.0, Vector2(12147.56, 1189.91), -55.0, 13.0],
		_site_view(main, "sluice", Vector2(8442, 1074), 45.0, -14.0, 0.0, 1.2)]
	# OPEN_LOCKS=1: every sluice open, as for a barge.
	if OS.get_environment("OPEN_LOCKS") != "":
		for lk: Dictionary in main.props.locks:
			main.props.set_lock(lk, {"a": 1.0, "b": 1.0, "deck": 1.0})
	# LOCK_STAGE=1: the Binnenzee barge in the sea dike's lock, the water
	# down at the sea's level, the inner gates still shut.
	if OS.get_environment("LOCK_STAGE") != "":
		var bz: Dictionary = main.travel.routes.filter(func(x): return x["id"] == "binnenzee")[0]
		var L: Dictionary = bz["locks"][0]
		var lv: Array = L["lk"]["levels"]
		main.props.set_lock(L["lk"], {"a": 0.0, "b": 0.0, "deck": 1.0, "level": minf(lv[0], lv[1])})
		bz["lock"] = {"L": L, "phase": "level", "in": 0}
		bz["s"] = L["s"]
		main.travel._place(bz)
	var only := OS.get_environment("VIEWS")
	for i in views.size():
		if only != "" and not str(i) in only.split(","):
			continue
		var v: Array = views[i]
		await _look(main, v[0], v[1], v[2], v[3])
		root.get_texture().get_image().save_png("%s_%d.png" % [out, i])
		print("view ", i)
	quit()
