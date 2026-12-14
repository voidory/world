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
	# Distant views: lone trees and woods across the map, each drawn
	# only out to its range; woods are one canopy far off.
	# (Towers, churches and mills have no range: they show from anywhere.)
	var ranged := 0
	for m in props.find_children("*", "MultiMeshInstance3D", true, false):
		if (m as MultiMeshInstance3D).visibility_range_end > 0.0:
			ranged += 1
	expect(props.counts.get("lone_tree", 0) > 5000 and props.counts.get("canopy", 0) > 1000 and ranged > 100,
		"trees and woods out to the horizon (%d lone trees, %d canopy masses; %d batches drawn to a range)" % [props.counts.get("lone_tree", 0), props.counts.get("canopy", 0), ranged])
	# Land: plots for sale near the start; no digging before you own one.
	var plots: RegionPlots = main.plots
	main.save_path = "user://test_region.save"
	main.career.save_path = "user://test_career.json"
	main.career.purse = 150.0
	var start_zone: int = main.layout.zone_index("zijlmonde")
	var here_plots := plots.plots.filter(func(x): return x["zone"] == start_zone)
	var sale := plots.plots.filter(func(x): return plots.for_sale(x))
	expect(here_plots.size() == 6 and sale.size() == 6, "six farmyards for sale near the start, %d more in the closed zones" % (plots.plots.size() - 6))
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
	main.save_region()
	var dug_h := terrain.get_height(spot.x, spot.z)
	pl["owned"] = false
	main.load_region()
	expect(pl["owned"] and is_equal_approx(terrain.get_height(spot.x, spot.z), dug_h), "the land and the digging save and load")
	# Zones: Spaarnhem is closed until you're known and introduced.
	var zones: RegionZones = main.zones
	var travel: RegionTravel = main.travel
	var sp: int = main.layout.zone_index("spaarnhem")
	expect(not zones.is_open(sp) and travel.routes.size() == 5, "Spaarnhem starts closed; five routes run (%d)" % travel.routes.size())
	var trek: Dictionary = travel.routes.filter(func(x): return x["id"] == "trekvaart")[0]
	var stop0: Vector3 = trek["stops"][0]["land"]
	player.teleport(stop0 + Vector3.UP)
	for i in 5:
		await physics_frame
	var st := travel.stop_near(player.global_position)
	expect(not st.is_empty() and travel.board(st) != "" and not travel.is_riding(),
		"the trekschuit won't take you to Spaarnhem yet (%s)" % travel.refusal(st))
	var who := zones.contact_for(sp)
	var cp: Vector2 = who["pos"]
	player.teleport(Vector3(cp.x, terrain.get_height(cp.x, cp.y) + 1.0, cp.y))
	for i in 5:
		await physics_frame
	main.career.reputation = 0.0
	var t1: String = main.interact()
	expect(not zones.is_open(sp), "%s: not yet (%s)" % [who["name"], t1])
	main.career.reputation = 12.0
	var t2: String = main.interact()
	expect(zones.is_open(sp) and plots.plots.any(func(x): return x["zone"] == sp and plots.for_sale(x)),
		"with reputation, an introduction: Spaarnhem opens and its farmyards are for sale (%s)" % t2)
	# Ride the trekschuit.
	player.teleport(stop0 + Vector3.UP)
	for i in 5:
		await physics_frame
	var purse0: float = main.career.purse
	var said: String = main.interact()
	expect(travel.is_riding() and main.career.purse < purse0, "aboard: %s" % said)
	var t0r := Time.get_ticks_msec()
	Engine.time_scale = 30.0  # a four-minute ride in seconds
	while travel.is_riding() and Time.get_ticks_msec() - t0r < 120000:
		await process_frame
	Engine.time_scale = 1.0
	var end_land: Vector3 = trek["stops"][1]["land"]
	var off := Vector2(player.global_position.x - end_land.x, player.global_position.z - end_land.z).length()
	expect(not travel.is_riding() and off < 5.0 and main.where(player.global_position)["near"] == "Spaarnhem",
		"set down at Spaarnhem after %.1f km in %.0f s" % [travel.route_length(trek) / 1000.0, (Time.get_ticks_msec() - t0r) / 1000.0])
	main.save_region()
	zones.apply_dict({})
	main.load_region()
	expect(zones.is_open(sp), "the opened zone saves and loads")
	spot = player.global_position
	# The town hall on Zijlmonde's Dam: E there saves where you stand and
	# goes in to the board; the region picks you up there again.
	var th: Dictionary = main.town_hall
	var door: Vector2 = th["pos"] + (th["dir"] as Vector2) * 13.0
	player.teleport(Vector3(door.x, terrain.get_height(door.x, door.y) + 1.0, door.y))
	for i in 5:
		await physics_frame
	main.change_scenes = false
	var went: String = main.interact()
	player.teleport(spot + Vector3.UP)
	main.load_region()
	var back := Vector2(player.global_position.x - door.x, player.global_position.z - door.y).length()
	expect(not th.is_empty() and went == "Into the town hall" and back < 3.0,
		"Zijlmonde's town hall opens the board, and you come back out at its door (%.1f m off)" % back)
	player.teleport(spot + Vector3.UP)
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
