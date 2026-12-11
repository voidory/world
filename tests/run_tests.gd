extends SceneTree
## Headless test suite for the editing pipeline.
## Run:  godot --headless --path . -s tests/run_tests.gd
## Exits with code 1 if any check fails.

var _failures := 0
var _checks := 0


func _initialize() -> void:
	InputSetup.ensure()
	_run.call_deferred()


func _run() -> void:
	test_dig_yields_soil_and_respects_depth()
	test_raise_is_limited_by_soil()
	test_dig_then_fill_conserves_soil()
	test_flatten_levels_ground()
	test_protected_zone_blocks_edits()
	test_chunk_border_edits_stay_seamless()
	test_export_import_roundtrip()
	await test_collision_follows_edits()
	await test_building_and_save_roundtrip()
	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func check(cond: bool, what: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", what)
	else:
		_failures += 1
		printerr("  FAIL ", what)


func make_terrain(visuals := false) -> TerrainWorld:
	var t := TerrainWorld.new()
	t.chunks_x = 2
	t.chunks_z = 2
	t.chunk_cells = 16
	t.island_falloff = false
	t.build_visuals = visuals
	root.add_child(t)
	return t


func test_dig_yields_soil_and_respects_depth() -> void:
	print("dig")
	var t := make_terrain()
	var p := Vector3(10, 0, 10)
	var before := t.get_height(10, 10)
	var soil := t.apply_brush(TerrainWorld.Op.DIG, p, 3.0, 0.5, 0.0)
	check(soil > 0.0, "digging yields soil (%.2f m³)" % soil)
	check(t.get_height(10, 10) < before, "digging lowers the ground")
	for i in 100:
		t.apply_brush(TerrainWorld.Op.DIG, p, 3.0, 0.5, 0.0)
	check(is_equal_approx(t.vertex_delta(10, 10), -t.max_dig_depth), "dig depth is capped at max_dig_depth")
	t.free()


func test_raise_is_limited_by_soil() -> void:
	print("raise")
	var t := make_terrain()
	var before := t.get_height(10, 10)
	var soil := t.apply_brush(TerrainWorld.Op.RAISE, Vector3(10, 0, 10), 3.0, 0.5, 0.0)
	check(is_zero_approx(soil) and is_equal_approx(t.get_height(10, 10), before), "raising with no soil does nothing")
	soil = t.apply_brush(TerrainWorld.Op.RAISE, Vector3(10, 0, 10), 3.0, 0.5, 1.0)
	check(is_equal_approx(soil, -1.0), "raising with 1 m³ spends exactly 1 m³ (spent %.3f)" % -soil)
	t.free()


func test_dig_then_fill_conserves_soil() -> void:
	print("conservation")
	var t := make_terrain()
	var p := Vector3(16, 0, 16)
	var gained := 0.0
	for i in 5:
		gained += t.apply_brush(TerrainWorld.Op.DIG, p, 2.5, 0.3, 0.0)
	var spent := 0.0
	for i in 5:
		spent -= t.apply_brush(TerrainWorld.Op.RAISE, p, 2.5, 0.3, gained - spent)
	check(absf(gained - spent) < 1e-3, "soil dug then refilled balances (%.3f vs %.3f)" % [gained, spent])
	check(absf(t.vertex_delta(16, 16)) < 1e-4, "ground returns to its original height")
	t.free()


func test_flatten_levels_ground() -> void:
	print("flatten")
	var t := make_terrain()
	var p := Vector3(16, 0, 16)
	var target := t.get_height(16, 16)
	var soil := 1000.0
	for i in 200:
		soil += t.apply_brush(TerrainWorld.Op.FLATTEN, p, 3.0, 0.2, soil, target)
	var worst := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			worst = maxf(worst, absf(t.vertex_height(16 + dx, 16 + dz) - target))
	check(worst < 0.05, "brush centre is level with the target (worst %.3f m)" % worst)
	t.free()


func test_protected_zone_blocks_edits() -> void:
	print("protection")
	var t := make_terrain()
	t.add_protected_zone(Vector3(10, 0, 10), 4.0)
	var before := t.get_height(10, 10)
	var soil := t.apply_brush(TerrainWorld.Op.DIG, Vector3(10, 0, 10), 3.0, 1.0, 0.0)
	check(is_zero_approx(soil) and is_equal_approx(t.get_height(10, 10), before), "no edits inside a protected zone")
	check(t.rect_blocked(Rect2(12, 12, 4, 4)), "a footprint overlapping the zone is blocked")
	check(not t.rect_blocked(Rect2(20, 20, 4, 4)), "a footprint away from the zone is free")
	t.free()


func test_chunk_border_edits_stay_seamless() -> void:
	print("chunk borders")
	var t := make_terrain(true)
	t.apply_brush(TerrainWorld.Op.DIG, Vector3(16, 0, 16), 3.0, 1.0, 0.0)
	check(t.export_edits().size() == 4, "an edit on the corner of four chunks marks all four")
	# The shared corner vertex must have the same height in every chunk's mesh.
	var heights := []
	for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
		var chunk: TerrainChunk = t._chunks[c]
		var mesh: ArrayMesh = chunk._mesh_instance.mesh
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lx := 16 - c.x * 16
		var lz := 16 - c.y * 16
		heights.append(verts[lz * 17 + lx].y)
	check(heights.all(func(h): return is_equal_approx(h, heights[0])), "shared corner height matches in all four meshes")
	t.free()


func test_export_import_roundtrip() -> void:
	print("terrain save data")
	var a := make_terrain()
	a.apply_brush(TerrainWorld.Op.DIG, Vector3(8, 0, 8), 3.0, 1.0, 0.0)
	a.apply_brush(TerrainWorld.Op.RAISE, Vector3(24, 0, 20), 2.0, 0.5, 100.0)
	var data := a.export_edits()
	var b := make_terrain()
	b.import_edits(data)
	var same := true
	for iz in b.verts_z:
		for ix in b.verts_x:
			same = same and is_equal_approx(a.vertex_height(ix, iz), b.vertex_height(ix, iz))
	check(same, "imported edits reproduce every vertex")
	check(data.size() < 4, "only edited chunks are stored (%d of 4)" % data.size())
	a.free()
	b.free()


func test_collision_follows_edits() -> void:
	print("collision")
	var t := make_terrain(true)
	await physics_frame
	var p := Vector3(10, 0, 10)
	var before := _ray_height(t, p)
	check(absf(before - t.get_height(p.x, p.z)) < 0.05, "collision matches the mesh height")
	for i in 4:
		t.apply_brush(TerrainWorld.Op.DIG, p, 3.0, 0.5, 0.0)
	await physics_frame
	await physics_frame
	var after := _ray_height(t, p)
	check(absf(after - t.get_height(p.x, p.z)) < 0.05, "collision follows a dig (%.2f -> %.2f)" % [before, after])
	t.free()


func _ray_height(t: TerrainWorld, p: Vector3) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.z), Vector3(p.x, -200, p.z))
	var hit := t.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else NAN


func test_building_and_save_roundtrip() -> void:
	print("building + full save")
	var main: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var terrain: TerrainWorld = main.get_node("Terrain")
	var inv: Inventory = main.get_node("Inventory")
	var placer: BuildingPlacer = main.get_node("Buildings")
	var saver: SaveSystem = main.get_node("SaveSystem")
	saver.save_path = "user://test_save.dat"

	# Find flat-ish ground away from the landmark.
	var spot := Vector3.ZERO
	var found := false
	for z in range(40, 220, 6):
		for x in range(40, 220, 6):
			var cand := Vector3(x, terrain.get_height(x, z), z)
			if cand.y > 2.0 and placer.check("hut", cand, 0).ok:
				spot = cand
				found = true
				break
		if found:
			break
	check(found, "found a valid building spot at %s" % spot)

	inv.add("soil", 50.0)
	var stone_before := inv.get_amount("stone")
	check(placer.try_place(spot), "placing a hut succeeds")
	check(inv.get_amount("stone") == stone_before - 10.0, "hut costs 10 stone")
	var pad := placer.footprint("hut", spot, 0)
	var stats := terrain.rect_stats(pad)
	check(stats.max - stats.min < 1e-3, "ground under the hut is level")
	var soil_before := terrain.get_height(spot.x, spot.z)
	terrain.apply_brush(TerrainWorld.Op.DIG, spot, 2.0, 1.0, 0.0)
	check(is_equal_approx(terrain.get_height(spot.x, spot.z), soil_before), "can't dig out the ground under a building")
	check(not placer.check("hut", spot, 0).ok, "can't build on top of an existing building")

	var dig_at := spot + Vector3(15, 0, 15)
	terrain.apply_brush(TerrainWorld.Op.DIG, dig_at, 3.0, 1.0, 0.0)
	var dug_height := terrain.get_height(dig_at.x, dig_at.z)
	var soil := inv.get_amount("soil")
	check(saver.save_game() == OK, "save succeeds")

	# Change everything, then load.
	placer.clear_all()
	terrain.import_edits({})
	inv.add("soil", 99.0)
	check(saver.load_game() == OK, "load succeeds")
	check(placer.structures.size() == 1, "the hut comes back")
	check(is_equal_approx(terrain.get_height(dig_at.x, dig_at.z), dug_height), "the dug hole comes back")
	check(is_equal_approx(inv.get_amount("soil"), soil), "inventory comes back")
	check(terrain.rect_blocked(pad), "the hut's footprint is locked again after loading")

	# Run the live scene a few frames with tools active to catch runtime errors.
	var tools: ToolController = main.get_node("Tools")
	for m in [ToolController.Mode.DIG, ToolController.Mode.RAISE, ToolController.Mode.FLATTEN, ToolController.Mode.BUILD]:
		tools.set_mode(m)
		for i in 5:
			await physics_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.dat"))
	main.free()
