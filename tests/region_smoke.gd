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
	# Kept cheap: kit buildings near are split into cells under their
	# block's stand-ins and cast shadows from the stand-ins; trees cast
	# their own. The HUD's door prompt costs next to nothing.
	var cells_ok := 0
	var cells_bad := 0
	for m in props.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := m as MultiMeshInstance3D
		if not mm.has_meta("kit"):
			continue
		var kit: String = mm.get_meta("kit")
		var proxy: Node = mm.get_meta("shadow", null)
		if kit in RegionProps.TREE_KITS:
			cells_ok += 1 if proxy == null and mm.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF else 0
		elif proxy != null and mm.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (proxy as GeometryInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			cells_ok += 1
		else:
			cells_bad += 1
	var tp := Time.get_ticks_usec()
	for i in 20:
		main.door_prompt(player.global_position)
	var prompt_ms := (Time.get_ticks_usec() - tp) / 20000.0
	expect(cells_ok > 50 and cells_bad == 0 and prompt_ms < 1.0,
		"kit models near are drawn in %d cells under their stand-ins, buildings shadowed by the stand-ins (%d wrong); the door prompt takes %.3f ms" % [cells_ok, cells_bad, prompt_ms])
	var perf: PerfOverlay = main.perf
	perf.toggle()
	var report := perf._compose(1)
	perf.toggle()
	expect(report.contains("FPS") and report.contains("streaming:"), "F3 shows where the frame goes")
	# The far view in tiles at three levels of detail; trees' shadows from
	# their stand-ins below high quality.
	var tiles: int = main.far.find_children("Tile_*", "", false, false).size()
	main.set_quality("medium")
	var proxies := 0
	for n in props.find_children("*_shadow", "MultiMeshInstance3D", true, false):
		if (n as Node3D).visible and String(n.name).contains("tree"):
			proxies += 1
	var full_off := not props.tree_shadows_full
	main.set_quality(PerfOverlay.quality())
	expect(tiles >= 64 * 3 and full_off and proxies > 0 and props.tree_shadows_full == (PerfOverlay.quality() == "high"),
		"the far view is %d tiles; on medium %d tree groups cast their stand-ins' shadows" % [tiles, proxies])
	# Near the player, woods are trees, not their far masses, even where
	# a wood's cell has no buildings in it.
	var wood_at := Vector3.ZERO
	for st: Dictionary in main.ground.sites.list:
		if st["kind"] == "hallehuis":
			wood_at = Vector3(st["pos"].x, 0.0, st["pos"].y)
			break
	props.load_now(wood_at)
	var masses := props.canopy_shown_near(wood_at, 300.0)
	props.load_now(player.global_position)
	expect(masses == 0, "on the wooded sand, no far wood masses within 300 m once the cells are loaded (%d)" % masses)
	# Country houses have their formal gardens, but not where a client
	# wants the player to lay one out.
	var bp_site: int = (main.work as RegionWork).jobs["buiten_lecht"]["site"]
	var gardens := 0
	for i in main.ground.sites.list.size():
		if props.has_garden(i):
			gardens += 1
	expect(gardens >= 5 and not props.has_garden(bp_site),
		"%d country houses with their gardens; none at the house where the player lays one out" % gardens)
	# The garden's gate is a garden gate, not the town's.
	expect(RegionModels.mesh("gate").get_aabb().size.y < 4.0 and RegionModels.mesh("town_gate").get_aabb().size.y > 15.0,
		"a garden gate and a town gate are different models")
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
	# The Binnenzee barge works through the sea dike's lock: it waits, goes
	# in, the water falls or rises to the far side's, and it goes on.
	var trv: RegionTravel = main.travel
	var bz: Dictionary = trv.routes.filter(func(x): return x["id"] == "binnenzee")[0]
	var locks_on: Array = bz["locks"]
	var L0: Dictionary = locks_on[0] if not locks_on.is_empty() else {}
	var passed := false
	var ys := []
	var phases := {}
	if not L0.is_empty():
		var lk0: Dictionary = L0["lk"]
		Engine.time_scale = 6.0
		for way in [1, -1]:
			bz["s"] = float(L0["s"]) - way * (float(lk0["gate"]) + 60.0)
			bz["dir"] = way
			bz["speed"] = 0.0
			passed = false
			var t_lock := Time.get_ticks_msec()
			while Time.get_ticks_msec() - t_lock < 30000:
				await process_frame
				var cur: Dictionary = bz["lock"]
				if not cur.is_empty():
					phases[cur["phase"]] = true
				ys.append((bz["vehicle"] as Node3D).global_position.y)
				if (float(bz["s"]) - float(L0["s"])) * way > float(lk0["gate"]) + 20.0:
					passed = true
					break
			if not passed:
				break
		# The drawbridge won't lift with someone on it; it does once they're off.
		var me: Node3D = main.props.focus
		var keep_at := me.global_position
		main.props.set_lock(lk0, {"a": 0.0, "b": 0.0, "deck": 0.0})
		var rig: Transform3D = lk0["rigid"]
		player.teleport(rig * Vector3(0.0, 1.0, 0.0))
		for i in 10:
			await physics_frame
		main.props.work_lock(lk0, {"deck": 1.0})
		var t_deck := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_deck < 1500:
			await process_frame
		var held: float = lk0["now"]["deck"]
		# Off the deck for sure: where you stood before may be a barge in
		# this very lock, on the deck again.
		player.teleport(rig * Vector3(0.0, 1.0, RegionProps.DECK_W + 12.0))
		for i in 3:
			await physics_frame
		var off: bool = not main.props.on_deck(lk0, me)
		t_deck = Time.get_ticks_msec()
		while float(lk0["now"]["deck"]) < 1.0 and Time.get_ticks_msec() - t_deck < 6000:
			await process_frame
		expect(held == 0.0 and off and float(lk0["now"]["deck"]) == 1.0,
			"the drawbridge waits while you stand on it (%.2f), and lifts once you're off (%.2f)" % [held, float(lk0["now"]["deck"])])
		player.teleport(keep_at + Vector3.UP)
		main.props.set_lock(lk0, {"a": 0.0, "b": 0.0, "deck": 0.0})
		# While another barge works the lock, it waits short of the gates.
		lk0["by"] = "other"
		bz["s"] = float(L0["s"]) - (float(lk0["gate"]) + 60.0)
		bz["dir"] = 1
		bz["speed"] = 0.0
		bz["lock"] = {}
		var t_wait := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t_wait < 4000:
			await process_frame
		var waited: float = float(L0["s"]) - float(bz["s"])
		lk0["by"] = ""
		expect(waited > float(lk0["gate"]) + 5.0 and (bz["lock"] as Dictionary).is_empty(),
			"a barge waits short of a lock another is working (%.0f m off)" % waited)
		Engine.time_scale = 1.0
		# Back where it was docked.
		bz["dir"] = 0
		bz["s"] = 0.0
		bz["at"] = 0
		bz["lock"] = {}
		props_settle(main.props, lk0)
	var jump := 0.0
	for k in range(1, ys.size()):
		jump = maxf(jump, absf(float(ys[k]) - float(ys[k - 1])))
	expect(passed and phases.size() == 7 and absf(float(ys[0]) - float(ys[ys.size() - 1])) < 0.05 and jump < 0.15,
		"the Binnenzee barge locks through the sea dike and back (%s, never jumping more than %.2f m; water %.1f to %.1f and back; through all of %s)" % [
			"passed" if passed else "stuck", jump, float(ys[0]) if ys.size() else 0.0, float(ys.max()) if ys.size() else 0.0, phases.keys()])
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
		"set down at Spaarnhem after %.1f km in %.0f s (riding %s, %.1f m off the stop, near %s)" % [travel.route_length(trek) / 1000.0,
		(Time.get_ticks_msec() - t0r) / 1000.0, travel.is_riding(), off, main.where(player.global_position)["near"]])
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
	await process_frame
	var board: TownBoard = main.board
	var open_ok: bool = board != null and board.overlay and board.career == main.career
	if board != null:
		board.out()
	await process_frame
	var back := Vector2(player.global_position.x - door.x, player.global_position.z - door.y).length()
	expect(not th.is_empty() and th.get("town", "") == "zijlmonde" and went == "Into the town hall" and open_ok and main.board == null and back < 3.0,
		"Zijlmonde's town hall opens the board over the region, and you come back out at its door (%.1f m off)" % back)
	# A save there puts you back at the door too.
	player.teleport(spot + Vector3.UP)
	main.load_region()
	back = Vector2(player.global_position.x - door.x, player.global_position.z - door.y).length()
	expect(back < 3.0, "the region's save keeps where you were (%.1f m off the door)" % back)
	player.teleport(spot + Vector3.UP)
	await _garden_job(main)
	await _house_job(main)
	_street(main)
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


## The old canals: every quay house without an address drawn as a shell,
## and twenty years on their owners have changed some fronts.
func _street(main: Node3D) -> void:
	var st: RegionStreet = main.street
	st.build_all_now()
	var n := 0
	for b in st.get_children():
		n += b.get_child_count()
	expect(st.street.houses.size() > 200 and st.block_count() > 20 and n > 0 and st.pending() == 0,
		"the old canals are lined with %d houses in %d blocks (%d draws)" % [st.street.houses.size(), st.block_count(), n])
	var career: Career = main.career
	var before := {}
	for h: Dictionary in st.street.houses:
		before[h["id"]] = (h["front"] as Dictionary).duplicate()
	career.year += 20
	main._process(0.0)
	var changed := 0
	for h: Dictionary in st.street.houses:
		if before[h["id"]] != h["front"]:
			changed += 1
	var queued := st.pending()
	st.build_all_now()
	expect(career.street_year == career.year and changed > 0 and queued > 0 and st.pending() == 0,
		"twenty years on, %d fronts changed and %d blocks were redrawn" % [changed, queued])


## The Amel farmer's yard, start to finish: take it at his door, dig the
## ditch round and raise the yard on his money, plant the orchard and the
## hay barrack, hand it in.
func _garden_job(main: Node3D) -> void:
	var work: RegionWork = main.work
	var garden: RegionGarden = main.garden
	var tools: ToolController = main.tools
	var career: Career = main.career
	var terrain: TerrainWorld = main.terrain
	var player: Player = main.player
	var j: Dictionary = work.jobs.get("erf_amel", {})
	expect(work.jobs.size() == 7 and not j.is_empty() and work.zone_of(j) == main.layout.zone_index("zijlmonde"),
		"seven clients in the region want yards and gardens; the Amel farmer's is in the start zone")
	career.job = {}
	career.reputation = 0.0
	var door: Vector2 = j["door"]
	player.teleport(Vector3(door.x, terrain.get_height(door.x, door.y) + 1.0, door.y))
	for i in 5:
		await physics_frame
	var hud = main.get_node("HUD")
	hud.full = false
	for i in 4:
		await process_frame
	var floating: bool = hud._float.visible and String(hud._float.text).contains("Dirck")
	var said: String = main.interact()
	expect(work.active().get("id", "") == "erf_amel" and said.contains("Dirck") and floating,
		"at his door, his name hangs by the door, and he asks: %s" % said.left(90))
	# Walking, the hands are empty; on his ground Q takes the tools out,
	# and walking off puts them away.
	var mid := work.to_world(j, Vector2.ZERO)
	player.teleport(Vector3(mid.x, terrain.get_height(mid.x, mid.y) + 1.0, mid.y))
	for i in 5:
		await physics_frame
	var was_empty := not tools.working and not tools._cursor.visible
	var q_ev := InputEventAction.new()
	q_ev.action = "work"
	q_ev.pressed = true
	Input.parse_input_event(q_ev)
	for i in 5:
		await physics_frame
	var out := tools.working
	for i in 3:
		await process_frame
	var card_out: bool = hud._land_card.visible and not hud._region_card.visible
	player.teleport(Vector3(mid.x + 400.0, terrain.get_height(mid.x + 400.0, mid.y) + 1.0, mid.y))
	for i in 45:
		await physics_frame
	var away := not tools.working
	Input.parse_input_event(q_ev)
	for i in 5:
		await physics_frame
	expect(was_empty and out and card_out and away and not tools.working,
		"no tools while you walk; Q on his ground takes them out (and the land card), off it they go away and Q won't bring them back (%s %s %s %s %s; may work %s)" % [
			was_empty, out, card_out, away, tools.working, tools.ledger.can_edit_at(Vector3(mid.x, 0, mid.y))])
	expect(String(hud._place_shown) != "", "a place's name came up as you arrived (%s)" % hud._place_shown)
	player.teleport(Vector3(door.x, terrain.get_height(door.x, door.y) + 1.0, door.y))
	for i in 5:
		await physics_frame
	var purse0 := career.purse
	var before := work.judge(j)
	expect(before["satisfaction"] < 0.3, "nothing done yet: %s" % ", ".join(before["lines"].map(func(l): return "%s %.2f" % [l["goal"], l["progress"]])))
	# The ditch: round the edge, 2 m in.
	tools.set_mode(ToolController.Mode.DIG)
	tools.brush_radius = 2.0
	var h: Vector2 = j["half"]
	var ring: Array[Vector2] = []
	var x := -h.x + 2.0
	while x <= h.x - 2.0:
		ring.append(Vector2(x, -h.y + 2.0))
		ring.append(Vector2(x, h.y - 2.0))
		x += 2.0
	var y := -h.y + 2.0
	while y <= h.y - 2.0:
		ring.append(Vector2(-h.x + 2.0, y))
		ring.append(Vector2(h.x - 2.0, y))
		y += 2.0
	for l in ring:
		var q := work.to_world(j, l)
		tools.target_point = Vector3(q.x, terrain.get_height(q.x, q.y), q.y)
		tools.has_target = true
		if tools.ledger.can_edit_at(tools.target_point):
			for k in 2:
				tools.use_brush(0.6)
	# The yard: raised round the house, 3 to 9 m out.
	tools.set_mode(ToolController.Mode.RAISE)
	tools.brush_radius = 2.5
	var hl := work.house_local(j)
	var hs: Vector3 = j["house"]
	var gx := -hs.z * 0.5 - 9.0
	while gx <= hs.z * 0.5 + 9.0:
		var gy := -hs.x * 0.5 - 9.0
		while gy <= hs.x * 0.5 + 9.0:
			if maxf(absf(gx) - hs.z * 0.5, absf(gy) - hs.x * 0.5) >= 2.5:
				var q2 := work.to_world(j, hl + Vector2(gx, gy))
				tools.target_point = Vector3(q2.x, terrain.get_height(q2.x, q2.y), q2.y)
				if tools.ledger.can_edit_at(tools.target_point):
					tools.use_brush(0.7)
			gy += 3.0
		gx += 3.0
	# The orchard behind, the hay barrack beside.
	var back := hl - Vector2(hs.z * 0.5 + 8.0, 0)
	var said2 := garden.place_line("fruit_tree", work.to_world(j, back + Vector2(0, -15)), work.to_world(j, back + Vector2(0, 15)))
	var said3 := garden.place("hay_barrack", work.to_world(j, hl + Vector2(0, hs.x * 0.5 + 7.0)), 0.0)
	var res := work.judge(j)
	for l: Dictionary in res["lines"]:
		print("    %s %s %.2f" % [l["mark"], l["goal"], l["progress"]])
	expect(career.purse == purse0 and float(career.job.get("spent", 0.0)) > 0.0,
		"the works are paid from his budget (%s spent; %s; %s)" % [GameUI.money(career.job.get("spent", 0.0)), said2, said3])
	expect(terrain.vertex_water(roundi(work.to_world(j, ring[3]).x), roundi(work.to_world(j, ring[3]).y)) != WorldData.NO_WATER,
		"a ditch dug in the peat fills with water")
	var rep0 := career.reputation
	var given: String = main.interact()
	expect(career.job.is_empty() and "erf_amel" in career.done and career.reputation > rep0 and career.purse > purse0,
		"handed in: %s (satisfaction %.2f, reputation %+.1f)" % [given, res["satisfaction"], career.reputation - rep0])


func props_settle(props: RegionProps, lk: Dictionary) -> void:
	props.set_lock(lk, {"a": 0.0, "b": 0.0, "deck": 0.0, "level": lk["levels"][1]})


## The merchant Mol's house, at its own address on the Oude Kade: build mode
## opens over the region at his door (no scene change), works in the house's
## own frame, keeps the work when you step out, and the street shows the
## house as you left it once it's handed over.
func _house_job(main: Node3D) -> void:
	var career: Career = main.career
	var player: Player = main.player
	var houses: RegionHouses = main.houses
	var site: Dictionary = main.ground.sites.address("koopman_mol")
	var sc: Vector3 = site.get("scale", Vector3.ZERO)
	expect(not site.is_empty() and site.get("town", "") == "zijlmonde" and site.get("street", "") == "Oude Kade"
		and is_equal_approx(sc.x * 6.0, 6.0) and is_equal_approx(sc.z * 9.0, 11.0),
		"Mol's house stands on the Oude Kade in Zijlmonde, 6 by 11 m")
	var door := houses.door("koopman_mol")
	var fr := houses.frame("koopman_mol")
	var inward := fr.basis.z.normalized()
	# A stranger's door stays shut: De Coster has no work for you before 1667.
	var dc := houses.door("de_coster")
	var dfr := houses.frame("de_coster")
	var din := dfr.basis.z.normalized()
	player.teleport(dc + Vector3.UP)
	for i in 5:
		await physics_frame
	var knocked: String = main.interact()
	player.camera_pivot.rotation.y = atan2(-din.x, -din.z)
	await _walk(player, 60)
	expect(main.house_open == null and knocked.contains("Nobody needs you") and houses.inside(player.global_position) == "",
		"a stranger's door stays shut: you don't walk into his house (%s)" % knocked)
	# At Mol's door, knocking takes his commission.
	player.teleport(door + Vector3.UP)
	for i in 5:
		await physics_frame
	career.job = {}
	career.done.erase("koopman_mol")
	var asks: String = main.door_prompt(player.global_position)
	knocked = main.interact()
	expect(career.job.get("address", "") == "koopman_mol" and main.house_open == null and knocked.contains("grandfather"),
		"knocking at Mol's door takes his commission and he says what he wants (%s)" % asks)
	var prompt: String = main.door_prompt(player.global_position)
	var went: String = main.interact()
	for i in 10:
		await process_frame
	var r = main.house_open
	var cam := root.get_viewport().get_camera_3d()
	expect(r != null and not player.visible and cam != player.camera and r.is_ancestor_of(cam) and prompt.contains("E to go in"),
		"at his door E opens build mode over the region (%s; %s)" % [prompt, went])
	# Picking works in the house's frame: the middle of the screen lands on its floor.
	var vp := root.get_viewport().get_visible_rect().size
	var fp = r.tools.floor_point(vp * 0.5)
	var house: HouseData = r.house
	expect(fp != null and (fp as Vector3).x > -1.0 and (fp as Vector3).x < house.width + 1.0 and (fp as Vector3).z > -2.0 and (fp as Vector3).z < house.depth + 2.0,
		"pointing at the house finds its floor in the house's own frame (%s)" % str(fp))
	var said: String = r.state.set_facade("gable", "halsgevel")
	# A chair in the voorhuis, to be found there after.
	var vh := {}
	for rm in house.rooms(0):
		if rm["use"] == "voorhuis":
			vh = rm
	var key: String = r._open_room(vh)
	var rs: RoomState = r.furnished[key]["state"]
	var spec: RoomSpec = r.furnished[key]["spec"]
	rs.add("spaanse_stoel", Vector3(spec.width * 0.35, 0.0, spec.depth * 0.5), 0.0)
	r.back_to_town()
	for i in 5:
		await process_frame
	var kept := career.house_at("koopman_mol")
	expect(main.house_open == null and player.visible and kept != null and kept.facade.get("gable", "") == "halsgevel"
		and float(career.job.get("works", 0.0)) > 0.0,
		"stepping out keeps the work with the job (%s)" % said)
	var hv0 := houses.view("koopman_mol")
	var chairs := hv0.find_children("Furniture_*", "", true, false) if hv0 != null else []
	expect(rs.pieces.size() == 1 and kept.furniture.size() == 1 and chairs.size() == 1,
		"the chair is kept with the house and stands in his voorhuis on the street (%d, %d)" % [rs.pieces.size(), chairs.size()])
	# Walk in at the front door: it swings open for you now.
	player.teleport(door - inward * 0.3 + Vector3.UP * 0.3)
	player.camera_pivot.rotation.y = atan2(-inward.x, -inward.z)
	await _walk(player, 90)
	var l := fr.affine_inverse() * player.global_position
	expect(houses.inside(player.global_position) == "koopman_mol" and l.z > 2.0 and absf(l.y) < 0.3,
		"with the work in hand you walk in at his front door, onto his floor (%s)" % str(l))
	expect(main.door_prompt(player.global_position).contains("E to work"), "and inside, E sets you to work")
	var stairs := houses.stairs("koopman_mol")
	if stairs.size() > 0:
		player.teleport((stairs[0]["foot"] as Vector3) + Vector3.UP * 0.1)
		for i in 10:
			await physics_frame
		var up: String = main.interact()
		for i in 20:
			await physics_frame
		var s1 := houses.storey_at("koopman_mol", player.global_position)
		var l1 := fr.affine_inverse() * player.global_position
		expect(s1 == 1 and player.is_on_floor() and absf(l1.y - house.base_y(1)) < 0.3, "E at the foot of the stair takes you up, onto the floor above (%s)" % up)
		main.interact()
		for i in 20:
			await physics_frame
		expect(houses.storey_at("koopman_mol", player.global_position) == 0, "and E at its head brings you down")
		# On foot: walk into the foot of each stair and up it, then down the first.
		var ups := []
		for st: Dictionary in stairs:
			var ok := await _walk_stair(player, st["path"], true)
			var at := houses.storey_at("koopman_mol", player.global_position)
			ups.append("%s %d->%d %s" % [st["type"], st["s"], at, ok])
			if not ok or at != int(st["s"]) + 1:
				ups.append("FAILED")
		expect(not "FAILED" in ups and stairs.size() >= 2, "walking into a stair takes you up it on foot, spiral and straight (%s)" % ", ".join(ups))
		var down := await _walk_stair(player, stairs[0]["path"], false)
		expect(down and houses.storey_at("koopman_mol", player.global_position) == int(stairs[0]["s"]) and player.is_on_floor(),
			"and walking into its head takes you down again")
	else:
		expect(false, "his house has a stair to climb")
	# Back in, hand it over: the street keeps the new gable.
	player.teleport(door + Vector3.UP)
	main.interact()
	for i in 5:
		await process_frame
	r = main.house_open
	expect(r != null and r.house.facade.get("gable", "") == "halsgevel" and r.furnished.size() == 1, "going back in finds the work as left, chair and all")
	r.finish()
	r.back_to_town()
	for i in 5:
		await process_frame
	var hv := houses.view("koopman_mol")
	expect("koopman_mol" in career.done and career.houses.has("koopman_mol") and hv != null and hv.house.facade.get("gable", "") == "halsgevel"
		and main.house_open == null,
		"handed over: paid, done, and his house stands on the Oude Kade with its new neck gable")
	await _canal_client(main)
	await _study_and_book(main)


## Looking closely (F) and the sketchbook (Tab): Grietje's front, now a neck
## gable over the old sandstone bands, gives itself away; a canal house of
## the street; a mill; then each page of the book, and a pin.
func _study_and_book(main: Node3D) -> void:
	var career: Career = main.career
	var player: Player = main.player
	var hud = main.get_node("HUD")
	var sites: RegionSites = main.ground.sites
	career.notes = {}
	# Grietje's.
	var houses: RegionHouses = main.houses
	var fr := houses.frame("weduwe_pieters")
	var out := -fr.basis.z.normalized()
	await _look_at(main, houses.door("weduwe_pieters"), out, 9.0)
	var r: Dictionary = main.study()
	var ids: Array = r.get("ids", [])
	expect(String(r.get("title", "")).contains("Pieters") and "gable:halsgevel" in ids and String(r.get("reading", "")) != ""
		and career.notes.has("gable:halsgevel") and (r["lines"] as Array).all(func(l): return l["new"]),
		"studying Grietje's front: %s; %s" % [", ".join(ids), r.get("reading", "")])
	var again: Dictionary = main.study()
	expect(not again.is_empty() and (again["lines"] as Array).all(func(l): return not l["new"]), "studied twice, nothing new the second time")
	# A house of the street, not anyone's address.
	var h: Dictionary = {}
	for x: Dictionary in main.street.street.houses:
		if not sites.list[int(x["site"])].has("address") and x["district"] == "oude_kade":
			h = x
			break
	var hs: Dictionary = sites.list[int(h["site"])]
	var hp: Vector2 = hs["pos"]
	await _look_at(main, Vector3(hp.x, 0, hp.y), Vector3((hs["dir"] as Vector2).x, 0, (hs["dir"] as Vector2).y), 14.0)
	r = main.study()
	expect(String(r.get("title", "")).contains("on the canal") and ("gable:" + String(h["front"]["gable"])) in r.get("ids", []) and String(r.get("reading", "")).contains(str(h["built"])),
		"a canal house read by eye: %s  %s" % [r.get("title", "-"), r.get("reading", "")])
	# The nearest mill.
	var mill := {}
	var best := INF
	for s: Dictionary in sites.list:
		if s["kind"] == "mill" and (s["pos"] as Vector2).distance_to(Vector2(player.global_position.x, player.global_position.z)) < best:
			best = (s["pos"] as Vector2).distance_to(Vector2(player.global_position.x, player.global_position.z))
			mill = s
	var mp: Vector2 = mill["pos"]
	await _look_at(main, Vector3(mp.x, 0, mp.y), Vector3(0, 0, 1), 30.0)
	r = main.study()
	expect("water:mill" in r.get("ids", []) and career.notes.has("water:mill"), "a polder mill studied from 30 m: %s" % r.get("title", "-"))
	# The book: every page opens; notes list what was studied.
	hud.toggle_book("Notes")
	await process_frame
	var open_ok: bool = hud.book.is_open() and player.process_mode == Node.PROCESS_MODE_DISABLED
	var pages_ok := true
	for pg in ["Work", "Ledger", "Map", "Notes"]:
		hud.book.show_page(pg)
		await process_frame
		await process_frame
		pages_ok = pages_ok and hud.book._body.get_child_count() > 0
	hud.toggle_book()
	await process_frame
	expect(open_ok and pages_ok and not hud.book.is_open() and player.process_mode != Node.PROCESS_MODE_DISABLED,
		"the sketchbook opens over the region (the walker waits), its four pages fill, and it closes")
	# A pin: the compass shows it, and it clears when you get there.
	var town_hall: Dictionary = main.town_hall
	hud.set_pin(Vector3((town_hall["pos"] as Vector2).x, 0, (town_hall["pos"] as Vector2).y), "Town hall")
	for i in 3:
		await process_frame
	var shown: bool = hud._compass.visible and String(hud._compass_label.text).contains("Town hall")
	var tp: Vector2 = town_hall["pos"]
	player.teleport(Vector3(tp.x + 5.0, main.terrain.get_height(tp.x + 5.0, tp.y) + 1.0, tp.y))
	for i in 5:
		await process_frame
	expect(shown and hud.pin == Vector3.INF, "a pin puts the compass up (%s) and clears when you get there" % hud._compass_label.text)
	# The day: dawn lays mist in the low ground; the hour is saved.
	var day: RegionDay = main.day
	day.set_hour(6.0)
	var env: Environment = (main.get_node("WorldEnvironment") as WorldEnvironment).environment
	var misty := env.fog_height_density > 0.2 and env.fog_density > 0.001
	main.save_path = "user://test_region.save"
	main.save_region()
	day.set_hour(15.0)
	var clear := env.fog_height_density < 0.01
	main.load_region()
	expect(misty and clear and absf(day.hour - 6.0) < 0.05, "mist at dawn (height fog %.2f), none in the afternoon, and the hour comes back with the save (%.1f)" % [env.fog_height_density, day.hour])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_region.save"))
	# Winter: the water bears you, barges are laid up, the ground won't dig.
	day.pin_season(3)
	day.set_hour(12.0)
	var ice: RegionIce = main.ice
	var keep_at := player.global_position
	var wet := Vector3.INF
	for k in 400:
		var q := keep_at + Vector3(cos(k * 0.7), 0.0, sin(k * 0.7)) * (2.0 + k * 0.5)
		if not is_nan(ice.level_at(q.x, q.z)):
			wet = Vector3(q.x, ice.level_at(q.x, q.z), q.z)
			break
	var barge := {}
	for rt: Dictionary in main.travel.routes:
		if String(rt["kind"]) == "barge":
			barge = {"route": rt, "stop": 0, "other": rt["stops"][1]}
	var laid_up: String = main.travel.refusal(barge) if not barge.is_empty() else ""
	var stood := false
	if wet != Vector3.INF:
		main.terrain.load_around(wet, 40.0)
		player.teleport(wet + Vector3.UP * 0.8)
		for i in 60:
			await physics_frame
		stood = absf(player.global_position.y - wet.y) < 0.3 and player.on_ice
	for i in 90:
		await process_frame
	var crowd: RegionSkaters = main.skaters
	var on_ice := crowd.people.size() > 0
	for f in crowd.people:
		var fp: Vector3 = f["pos"]
		on_ice = on_ice and not is_nan(ice.level_at(fp.x, fp.z)) and absf(fp.y - ice.level_at(fp.x, fp.z)) < 0.3
	expect(on_ice, "people come out on the ice round you, and keep to it (%d)" % crowd.people.size())
	var no_plant: String = main.garden.place("fruit_tree", Vector2(keep_at.x, keep_at.z), 0.0)
	expect(stood and "frozen" in laid_up and main.plots.frozen() and "frozen" in no_plant,
		"in a held winter you stand on the ice (%s), the barge is laid up, and nothing is dug or planted" % ("at %.1f" % player.global_position.y if wet != Vector3.INF else "no water near"))
	day.pin_season(1)
	for i in 30:
		await physics_frame
	expect(main.skaters.people.is_empty() and not player.on_ice and not main.plots.frozen() and not "frozen" in String(main.travel.refusal(barge)),
		"in summer the ice is gone, and the skaters: down to the ditch bed (%.1f), barges run, the spade goes in" % player.global_position.y)
	day.pin_season(-1)
	player.teleport(keep_at + Vector3.UP * 0.5)


## Stands the player off from a point along a direction, looking back at it.
func _look_at(main: Node3D, at: Vector3, out: Vector3, dist: float) -> void:
	var player: Player = main.player
	var p := at + out.normalized() * dist
	player.teleport(Vector3(p.x, main.terrain.get_height(p.x, p.z) + 1.0, p.z))
	player.camera_pivot.rotation.y = atan2(out.x, out.z)
	player.spring_arm.rotation.x = -0.12
	for i in 4:
		await physics_frame


## Grietje Pieters, waiting at her door with work: knock, take it, work on
## her front in place, hand it over.
func _canal_client(main: Node3D) -> void:
	var career: Career = main.career
	var houses: RegionHouses = main.houses
	var player: Player = main.player
	var id := "weduwe_pieters"
	var waiting := main.get_node_or_null("Client_" + id) != null
	var door := houses.door(id)
	# Study her front first: she'll notice.
	career.notes = {}
	await _look_at(main, door, -houses.frame(id).basis.z.normalized(), 9.0)
	var looked: Dictionary = main.study()
	expect(String(looked.get("client", "")).contains("Grietje") and career.read_the_place(id),
		"studying her house before knocking: %s" % looked.get("client", "-"))
	player.teleport(door + Vector3.UP)
	for i in 5:
		await physics_frame
	var prompt: String = main.door_prompt(player.global_position)
	var said: String = main.interact()
	expect(waiting and houses.view(id) != null and prompt.contains("new front") and career.job.get("address", "") == id and said.contains("customers"),
		"Grietje waits at her door on the Oude Kade; a knock takes her job (%s)" % prompt)
	main.interact()
	for i in 5:
		await process_frame
	var r = main.house_open
	var gable_was: String = r.house.facade.get("gable", "") if r != null else ""
	var opened: bool = r != null
	var rep0 := career.reputation
	if r != null:
		var seen_live: String = r.ui.standing.call("gable", "trapgevel")
		var unseen: String = r.ui.standing.call("gable", "klokgevel")
		expect(seen_live.begins_with("here in %d" % career.year) and unseen == "?" and r.ui.standing.call("fixture", "bedstee") == "",
			"in build mode, the stepped gable you studied says where it stands on her street (%s); the bell gable you haven't, doesn't" % seen_live)
		r.state.set_facade("gable", "halsgevel")
		r.finish()
		var got := float(career.history[-1]["reputation"])
		expect(r.ui.read_first == (got > 0.0) and (got <= 0.0 or career.reputation - rep0 >= Career.READ_THE_PLACE),
			"handed over having studied it first: reputation %+.1f, of which +%d for reading the house" % [got, int(Career.READ_THE_PLACE) if r.ui.read_first else 0])
		r.back_to_town()
	for i in 5:
		await process_frame
	var hv := houses.view(id)
	expect(opened and gable_was == "trapgevel" and id in career.done and hv != null and hv.house.facade.get("gable", "") == "halsgevel"
		and main.get_node_or_null("Client_" + id) == null,
		"her stepped gable becomes a neck gable, she pays, and no longer waits at the door (open %s, gable was %s, done %s, now %s, waiting %s)" % [
			opened, gable_was, id in career.done, hv.house.facade.get("gable", "") if hv != null else "-", main.get_node_or_null("Client_" + id) != null])


## Stands the player at the foot (up) or head of a stair, facing into it,
## and walks forward until off the other end. Whether they got there.
func _walk_stair(player: Player, path: PackedVector3Array, up: bool) -> bool:
	var e := path[0] if up else path[path.size() - 1]
	var n := path[1] if up else path[path.size() - 2]
	player.teleport(e + Vector3.UP * 0.05)
	for i in 6:
		await physics_frame
	var d := n - e
	player.camera_pivot.rotation.y = atan2(-d.x, -d.z)
	Input.action_press("move_forward")
	var on := false
	for i in 600:
		await physics_frame
		if player.climbing():
			on = true
		elif on:
			break
	Input.action_release("move_forward")
	for i in 10:
		await physics_frame
	var goal := path[path.size() - 1] if up else path[0]
	return on and not player.climbing() and absf(player.global_position.y - goal.y) < 0.3


## Walks the player forward (camera-relative) for n physics frames.
func _walk(player: Player, n: int) -> void:
	Input.action_press("move_forward")
	for i in n:
		await physics_frame
	Input.action_release("move_forward")
	for i in 5:
		await physics_frame
