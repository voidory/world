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
	main.autoload = false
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
	# The buildings near the start, the mills turning.
	var props: RegionProps = main.props
	expect(props.loaded_cells() > 2 and props.sail_count() > 0, "farms and mills stand round the start (%d cells, %d mills)" % [props.loaded_cells(), props.sail_count()])
	# Land: plots for sale near the start; no digging before you own one.
	var plots: RegionPlots = main.plots
	plots.save_path = "user://test_region.save"
	main.career.save_path = "user://test_career.json"
	main.career.purse = 150.0
	expect(plots.plots.size() == 6, "six farmyards for sale near the start (%d)" % plots.plots.size())
	var pl: Dictionary = plots.plots[0]
	var c: Vector2 = pl["centre"] - (pl["dir"] as Vector2) * 20.0
	var spot := Vector3(c.x, terrain.get_height(c.x, c.y), c.y)
	player.teleport(spot + Vector3.UP)
	for i in 20:
		await physics_frame
	var tools: ToolController = main.tools
	tools.target_point = spot
	tools.set_mode(ToolController.Mode.DIG)
	var h0 := terrain.get_height(spot.x, spot.z)
	tools.use_brush(0.5)
	expect(is_equal_approx(terrain.get_height(spot.x, spot.z), h0) and main.career.purse == 150.0, "can't dig land you don't own")
	expect(plots.buy(plots.plot_at(player.global_position)) == "" and main.career.purse == 150.0 - pl["price"],
		"buying the yard you stand on (%s)" % GameUI.money(pl["price"]))
	var before: float = main.career.purse
	for i in 10:
		tools.use_brush(0.1)
	var dug := h0 - terrain.get_height(spot.x, spot.z)
	expect(dug > 0.1 and main.career.purse < before and plots.soil > 0.0,
		"digging your own land: %.2f m down, %.1f m³ on the heap, %s paid" % [dug, plots.soil, GameUI.money(before - main.career.purse)])
	tools.set_mode(ToolController.Mode.RAISE)
	var heap := plots.soil
	before = main.career.purse
	for i in 40:
		tools.use_brush(0.1)
	expect(plots.soil < heap and main.career.purse < before, "raising uses the heap, then soil bought in (%s)" % GameUI.money(before - main.career.purse))
	var site: Dictionary = main.ground.sites.list[pl["site"]]
	var house := Vector3((site["pos"] as Vector2).x, 0, (site["pos"] as Vector2).y)
	expect(not plots.can_edit_at(house), "but not under the farmhouse")
	plots.save()
	var dug_h := terrain.get_height(spot.x, spot.z)
	pl["owned"] = false
	plots.load_saved()
	expect(pl["owned"] and is_equal_approx(terrain.get_height(spot.x, spot.z), dug_h), "the land and the digging save and load")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_region.save"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_career.json"))
	# Go 1.5 km east, into the Wijde: the ground there streams in.
	p = spot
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
