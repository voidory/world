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
	test_slope_limit()
	await test_player_walks_out_of_a_pit()
	test_protected_zone_blocks_edits()
	test_chunk_border_edits_stay_seamless()
	test_export_import_roundtrip()
	await test_collision_follows_edits()
	test_vegetation_follows_edits()
	test_world_generator()
	await test_streaming()
	await test_navmesh_joins_chunks()
	await test_navmesh_follows_edits()
	await test_building_and_save_roundtrip()
	test_catalogue()
	test_placement_rules()
	test_judge()
	test_placer()
	var ht = load("res://tests/house_tests.gd").new(self)
	ht.run()
	ht.run_view(self)
	ht.run_renovation()
	ht.run_judge()
	ht.run_furnish()
	var ct = load("res://tests/career_tests.gd").new(self)
	ct.run_taste()
	ct.run_market()
	ct.run_advice()
	test_ui_scripts_load()
	load("res://tests/study_tests.gd").new(self).run()
	load("res://tests/day_tests.gd").new(self).run()
	# A test file that fails to parse must fail the run, not stall it.
	var region_tests: GDScript = load("res://tests/region_tests.gd")
	if region_tests and region_tests.can_instantiate():
		region_tests.new(self).run()
	else:
		check(false, "the region tests load")
	print("\n%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


## Every interface script compiles: the smoke runs build the screens, but
## the island HUD has no smoke run, and a parse error in the shared base
## would otherwise surface only as "class not found" further on.
func test_ui_scripts_load() -> void:
	for p in ["res://scripts/ui/game_ui.gd", "res://scripts/proto/build_ui.gd", "res://scripts/house/renovation_ui.gd",
			"res://scripts/career/town_board.gd", "res://scripts/ui/hud.gd",
			"res://scripts/region/region_hud.gd", "res://scripts/region/region_book.gd", "res://scripts/region/region_map_view.gd"]:
		var s: Script = load(p)
		check(s != null and s.can_instantiate(), "interface script loads: %s" % p.get_file())
	check(TownBoard.initials("Pieter Mol") == "PM" and TownBoard.initials("the widow Corsten") == "C"
		and TownBoard.initials("Jacob van Ruysdonck") == "JR", "client initials skip lowercase words")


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
	# A wide brush, so the slope limit doesn't stop the hole first.
	for i in 200:
		t.apply_brush(TerrainWorld.Op.DIG, Vector3(16, 0, 16), 13.0, 0.5, 0.0)
	check(is_equal_approx(t.vertex_delta(16, 16), -t.max_dig_depth), "dig depth is capped at max_dig_depth")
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
	# Gentle strokes, below the slope limit, so dig and fill mirror each other.
	for i in 5:
		gained += t.apply_brush(TerrainWorld.Op.DIG, p, 4.0, 0.1, 0.0)
	var spent := 0.0
	for i in 5:
		spent -= t.apply_brush(TerrainWorld.Op.RAISE, p, 4.0, 0.1, gained - spent)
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


## Steepest angle (degrees) between any two neighbouring vertices in a rect
## that's steeper than it was in `before` (a snapshot of heights).
func _new_steepness(t: TerrainWorld, before: PackedFloat32Array, r: Rect2i) -> float:
	var worst := 0.0
	for iz in range(r.position.y, r.end.y):
		for ix in range(r.position.x, r.end.x):
			for n in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var jx: int = ix + n.x
				var jz: int = iz + n.y
				if jx < 0 or jz < 0 or jx >= t.verts_x or jz >= t.verts_z:
					continue
				var dist := Vector2(n).length() * TerrainWorld.CELL_SIZE
				var now := rad_to_deg(atan(absf(t.vertex_height(ix, iz) - t.vertex_height(jx, jz)) / dist))
				var was := rad_to_deg(atan(absf(before[t._idx(ix, iz)] - before[t._idx(jx, jz)]) / dist))
				if now > was + 0.01:
					worst = maxf(worst, now)
	return worst


func _snapshot(t: TerrainWorld) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(t.verts_x * t.verts_z)
	for iz in t.verts_z:
		for ix in t.verts_x:
			out[t._idx(ix, iz)] = t.vertex_height(ix, iz)
	return out


func test_slope_limit() -> void:
	print("slope limit")
	var t := make_terrain()
	var before := _snapshot(t)
	for i in 200:
		t.apply_brush(TerrainWorld.Op.DIG, Vector3(10, 0, 10), 3.0, 0.5, 0.0)
	var steep := _new_steepness(t, before, Rect2i(0, 0, t.verts_x, t.verts_z))
	check(steep <= 42.5, "dug walls stay within the limit (steepest %.1f°, limit 40° + diagonal rounding)" % steep)
	check(t.last_edit_slope_limited, "the terrain reports when the limit stopped a dig (drives the HUD hint)")
	t.apply_brush(TerrainWorld.Op.DIG, Vector3(26, 0, 6), 4.0, 0.05, 0.0)
	check(not t.last_edit_slope_limited, "a gentle dig isn't reported as limited")
	var small := -t.vertex_delta(10, 10)
	check(small < 3.0, "a narrow hole tops out early (%.2f m deep with a 3 m brush)" % small)
	for i in 200:
		t.apply_brush(TerrainWorld.Op.DIG, Vector3(22, 0, 22), 7.0, 0.5, 0.0)
	check(-t.vertex_delta(22, 22) > small + 1.5, "a wider hole goes deeper (%.2f m with a 7 m brush)" % -t.vertex_delta(22, 22))
	t.free()

	t = make_terrain()
	before = _snapshot(t)
	for i in 200:
		t.apply_brush(TerrainWorld.Op.RAISE, Vector3(16, 0, 16), 3.0, 0.5, 1000.0)
	steep = _new_steepness(t, before, Rect2i(0, 0, t.verts_x, t.verts_z))
	check(steep <= 42.5, "raised mounds stay within the limit too (steepest %.1f°)" % steep)
	t.free()

	# Ground already steeper than the limit is never made steeper, so cutting
	# into it is refused. (Under 0.5% of the island today; revisit for cliffs.)
	t = make_terrain()
	t.max_edit_slope = 2.0
	before = _snapshot(t)
	var cut := t.apply_brush(TerrainWorld.Op.DIG, Vector3(10, 0, 10), 3.0, 0.05, 0.0)
	check(_new_steepness(t, before, Rect2i(0, 0, t.verts_x, t.verts_z)) <= 2.0 * 1.4142136 + 0.01, "ground steeper than the limit isn't made steeper (cut %.3f m³)" % cut)
	t.free()


func test_player_walks_out_of_a_pit() -> void:
	print("walk out of a pit")
	var t := make_terrain(true)
	t.chunks_x = 3
	t.chunks_z = 3
	t.noise_height = 1.0
	t.generate()
	var player: Player = load("res://scenes/player.tscn").instantiate()
	root.add_child(player)
	var c := Vector3(24, 0, 24)
	for i in 300:
		t.apply_brush(TerrainWorld.Op.DIG, c, 4.0, 0.5, 0.0)
	var depth := -t.vertex_delta(24, 24)
	var rim := t.get_height(24, 24 - 6)
	player.teleport(Vector3(c.x, t.get_height(c.x, c.z) + 1.0, c.z))
	for i in 20:
		await physics_frame
	Input.action_press("move_forward")  # camera faces -z
	for i in 240:
		await physics_frame
	Input.action_release("move_forward")
	var p := player.global_position
	check(depth > 2.0 and c.z - p.z > 6.0 and p.y > rim - 0.5, "the player walks out of a %.1f m pit (now %.1f m from its centre)" % [depth, c.z - p.z])
	player.free()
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


func test_vegetation_follows_edits() -> void:
	print("vegetation")
	var t := make_terrain(true)
	var v := Vegetation.new()
	v.terrain = t
	t.add_child(v)
	var grass := v.count("grass")
	var trees := v.count("trunk")
	check(grass > 100 and trees > 0, "plants are scattered (%d grass, %d trees)" % [grass, trees])
	var v2 := Vegetation.new()
	v2.terrain = t
	t.add_child(v2)
	check(v2.count("grass") == grass and v2.count("trunk") == trees, "the same seed scatters the same plants")
	v2.free()
	check(_plants_inside(v, Rect2(13, 13, 6, 6)) > 0, "there are plants in the middle of the area before digging")
	for i in 6:
		t.apply_brush(TerrainWorld.Op.DIG, Vector3(16, 0, 16), 6.0, 0.5, 0.0)
	check(v.count("grass") < grass, "digging removes plants (%d -> %d grass)" % [grass, v.count("grass")])
	check(_plants_inside(v, Rect2(13, 13, 6, 6)) == 0, "no plants left in the middle of the dug area")
	var after_dig := v.count("grass")
	check(_plants_inside(v, Rect2(2, 2, 10, 10)) > 0, "there are plants where the building will go")
	t.lock_rect(Rect2(2, 2, 10, 10))
	check(v.count("grass") < after_dig and _plants_inside(v, Rect2(2, 2, 10, 10)) == 0, "a building footprint clears its plants")
	t.unlock_all_rects()
	t.import_edits({})
	check(v.count("grass") == grass and v.count("trunk") == trees, "restoring the ground brings the same plants back")
	var body_shapes := 0
	for b in get_nodes_in_group("vegetation"):
		if t.is_ancestor_of(b):
			body_shapes += b.get_child_count()
	check(body_shapes == trees, "every tree has a trunk collider")
	t.free()


func _plants_inside(v: Vegetation, r: Rect2) -> int:
	var n := 0
	for kind in ["grass", "trees"]:
		for tr: Transform3D in v.placed(kind):
			if r.has_point(Vector2(tr.origin.x, tr.origin.z)):
				n += 1
	return n


var _small_world: WorldData


## A 257 m world from the real generator (fast: about 0.3 s).
func small_world() -> WorldData:
	if _small_world == null:
		var g := WorldGenerator.new()
		g.size = 257
		g.river_area = 1500.0  # a small island has small catchments
		_small_world = g.generate()
	return _small_world


func test_world_generator() -> void:
	print("world generator")
	var a := small_world()
	var g := WorldGenerator.new()
	g.size = 257
	g.river_area = 1500.0
	var b := g.generate()
	check(a.heights == b.heights and a.biomes == b.biomes and a.water == b.water, "the same seed generates the same world")
	g.seed_value = 7
	check(g.generate().heights != a.heights, "a different seed generates a different world")
	var n := a.size
	var edge_sea := true
	for i in n:
		edge_sea = edge_sea and a.heights[i] < 0.0 and a.heights[(n - 1) * n + i] < 0.0 and a.heights[i * n] < 0.0
	check(edge_sea, "the map's edges are sea: it's an island")
	var land := 0
	var max_flow := 0.0
	var bad_lake := 0
	var bad_biome := 0
	for i in n * n:
		if a.heights[i] >= 0.0:
			land += 1
			max_flow = maxf(max_flow, a.flow[i])
		if a.water[i] != WorldData.NO_WATER and a.water[i] <= a.heights[i]:
			bad_lake += 1
		if a.biomes[i] >= WorldData.BIOME_NAMES.size() or (a.heights[i] < 0.0) != (a.biomes[i] == WorldData.Biome.SEA):
			bad_biome += 1
	check(land > n * n * 0.3 and land < n * n * 0.8, "land covers a sensible share of the map (%d%%)" % (100 * land / (n * n)))
	check(max_flow > land * 0.02, "drainage gathers into rivers (largest catchment %.0f m²)" % max_flow)
	check(bad_lake == 0, "lake and river surfaces sit above their beds")
	check(bad_biome == 0, "every vertex has a valid biome, and sea exactly where it's below 0")
	# Rivers: channels with water that don't make the ground any harder to
	# walk (compared with the same world without channels).
	g.seed_value = 2027
	g.carve_rivers = false
	var plain := g.generate()
	var river := 0
	var edges := 0
	var new_steep := 0
	var lake_pairs := 0
	var flat_pairs := 0
	var limit := tan(deg_to_rad(40.0))
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			for j in [i + 1, i + n]:
				var bi := a.biomes[i]
				var bj := a.biomes[j]
				if bi == WorldData.Biome.RIVER or bj == WorldData.Biome.RIVER:
					edges += 1
					if absf(a.heights[i] - a.heights[j]) > limit and absf(plain.heights[i] - plain.heights[j]) <= limit:
						new_steep += 1
				if bi == WorldData.Biome.LAKE and bj == WorldData.Biome.LAKE:
					lake_pairs += 1
					if absf(a.water[i] - a.water[j]) < 0.05:  # priority-flood adds 1 mm a cell
						flat_pairs += 1
			if a.biomes[i] == WorldData.Biome.RIVER:
				river += 1
	check(river > 200, "rivers get channels with water (%d vertices)" % river)
	check(new_steep <= edges / 100, "cutting channels leaves the banks walkable: %d of %d river edges newly steeper than 40°" % [new_steep, edges])
	check(lake_pairs > 0 and flat_pairs >= lake_pairs * 0.98, "lakes are flat (%d of %d neighbours level)" % [flat_pairs, lake_pairs])
	var si := int(a.spawn.z) * n + int(a.spawn.x)
	check(a.biomes[si] == WorldData.Biome.MEADOW and a.heights[si] > 0.0, "the spawn is on dry meadow")
	var apart := true
	for i in a.landmarks.size():
		for j in i:
			apart = apart and Vector2(a.landmarks[i].position.x, a.landmarks[i].position.z).distance_to(Vector2(a.landmarks[j].position.x, a.landmarks[j].position.z)) >= (n - 1) / 5.0
	check(a.landmarks.size() >= 3 and apart, "landmark sites are suggested and spread apart (%d)" % a.landmarks.size())
	var img := WorldGenerator.preview(a, 128)
	check(img.get_width() == 128, "the preview map renders")


func test_streaming() -> void:
	print("streaming")
	var t := TerrainWorld.new()
	t.world_data = small_world()
	t.water_material = StandardMaterial3D.new()
	var target := Node3D.new()
	root.add_child(target)
	t.stream_target = target
	t.view_distance = 40.0
	t.builds_per_frame = 64
	root.add_child(t)
	var v := Vegetation.new()
	v.terrain = t
	t.add_child(v)
	var nav := TerrainNavigation.new()
	nav.terrain = t
	nav.vegetation = v
	nav.active_radius = 20.0
	nav.rebake_delay = 0.0
	root.add_child(nav)
	check(t.loaded_chunks().is_empty(), "nothing is built until the target is placed")
	target.position = Vector3(64, 0, 64)
	t.load_around(target.position)
	var first := t.loaded_chunks()
	check(first.size() > 4 and first.size() < 40, "only chunks near the target load (%d of %d)" % [first.size(), t.all_chunks().size()])
	check(v.get_child_count() == first.size(), "plants are built for exactly the loaded chunks")
	await _nav_settled(nav)
	check(nav._regions.size() > 0 and nav._regions.size() < first.size(), "navmesh covers only chunks within its active radius (%d)" % nav._regions.size())

	# Dig near the start, walk away so that chunk unloads, then come back.
	var dig := Vector3(64, 0, 64)
	for i in 6:
		t.apply_brush(TerrainWorld.Op.DIG, dig, 3.0, 0.4, 0.0)
	var dug := t.get_height(dig.x, dig.z)
	target.position = Vector3(200, 0, 200)
	for i in 5:
		await process_frame
	check(not t.is_loaded(Vector2i(2, 2)), "chunks behind the target unload")
	check(t.is_loaded(Vector2i(6, 6)), "chunks ahead of the target load")
	check(v.get_child_count() == t.loaded_chunks().size(), "plants follow: freed and built with their chunks")
	await _nav_settled(nav)
	await _nav_settled(nav)
	var far := true
	for coord: Vector2i in nav._regions:
		far = far and t.chunk_distance(coord, target.position) <= nav.active_radius
	check(far, "navmesh regions follow the target too")
	target.position = Vector3(64, 0, 64)
	for i in 5:
		await process_frame
	check(is_equal_approx(t.get_height(dig.x, dig.z), dug), "edits survive their chunk unloading and loading again")
	var near := _plants_inside(v, Rect2(dig.x - 1.0, dig.z - 1.0, 2.0, 2.0))
	var nearby := _plants_inside(v, Rect2(dig.x - 16.0, dig.z - 16.0, 32.0, 32.0))
	check(near == 0 and nearby > 0, "and the dug spot stays bare, with plants around it (%d nearby)" % nearby)

	# A teleport far away gets ground under it on the next frame, even with no budget.
	t.builds_per_frame = 0
	target.position = Vector3(232, 0, 40)
	await process_frame
	check(t.is_loaded(Vector2i(7, 1)), "the chunk under a teleported target builds at once")
	check(not t.is_loaded(Vector2i(5, 1)), "and only that one while the budget is spent")
	t.builds_per_frame = 64

	# Biomes: no plants where nothing should grow; water meshes over lakes.
	t.view_distance = 400.0
	t.load_around(Vector3(128, 0, 128))
	v.update_all()
	var wrong := 0
	var forest := 0
	var meadow := 0
	var total := 0
	for kind in ["grass", "trees"]:
		for tr: Transform3D in v.placed(kind):
			var o := tr.origin
			var b := t.biome_at(o.x, o.z)
			total += 1
			if b in [WorldData.Biome.SEA, WorldData.Biome.ROCK, WorldData.Biome.LAKE] or t.is_underwater(o.x, o.z):
				wrong += 1
			if kind == "trees":
				if b == WorldData.Biome.FOREST:
					forest += 1
				elif b == WorldData.Biome.MEADOW:
					meadow += 1
	check(total > 500 and wrong == 0, "no plants on sea, rock, lakes or underwater (%d plants checked)" % total)
	var data := t.world_data
	var area := {}
	for i in data.size * data.size:
		area[data.biomes[i]] = area.get(data.biomes[i], 0) + 1
	var f_density := float(forest) / maxi(area.get(WorldData.Biome.FOREST, 1), 1)
	var m_density := float(meadow) / maxi(area.get(WorldData.Biome.MEADOW, 1), 1)
	check(f_density > m_density * 4.0, "forest has far more trees per m² than meadow (%.4f vs %.4f)" % [f_density, m_density])
	var lakes := 0
	for i in data.size * data.size:
		if data.water[i] != WorldData.NO_WATER:
			lakes += 1
	var water_meshes := 0
	for c in t.get_children():
		if c is TerrainChunk and c._water != null:
			water_meshes += 1
	check(lakes == 0 or water_meshes > 0, "lakes get water surfaces (%d lake vertices, %d chunks with water)" % [lakes, water_meshes])
	nav.free()
	t.free()
	target.free()


func make_nav_world() -> Array:
	var t := TerrainWorld.new()
	t.chunks_x = 3
	t.chunks_z = 2
	t.chunk_cells = 32
	t.island_falloff = false
	t.noise_height = 1.5
	t.base_offset = 5.0
	t.build_visuals = false
	root.add_child(t)
	var nav := TerrainNavigation.new()
	nav.terrain = t
	nav.rebake_delay = 0.0
	root.add_child(nav)
	await _nav_settled(nav)
	return [t, nav]


## Waits for every bake to finish, then for the navigation map to stop
## updating: the map syncs region changes over the following frames, and on a
## slow machine a path asked for straight away can miss the newest chunks.
func _nav_settled(nav: TerrainNavigation) -> void:
	for i in 600:
		await physics_frame
		if nav.pending() == 0:
			break
	var map := nav.get_world_3d().navigation_map
	var last := NavigationServer3D.map_get_iteration_id(map)
	var quiet := 0
	for i in 600:
		await physics_frame
		var now := NavigationServer3D.map_get_iteration_id(map)
		quiet = quiet + 1 if now == last else 0
		last = now
		if quiet >= 10:
			break


func _path(nav: Node3D, from: Vector3, to: Vector3) -> PackedVector3Array:
	return NavigationServer3D.map_get_path(nav.get_world_3d().navigation_map, from, to, true)


func _ground(t: TerrainWorld, x: float, z: float) -> Vector3:
	return Vector3(x, t.get_height(x, z), z)


func test_navmesh_joins_chunks() -> void:
	print("navmesh")
	var pair := await make_nav_world()
	var t: TerrainWorld = pair[0]
	var nav: TerrainNavigation = pair[1]
	check(nav.pending() == 0, "all chunk bakes finish")
	var r: NavigationRegion3D = nav._regions[Vector2i(1, 0)]
	var verts := r.navigation_mesh.get_vertices()
	var lo := INF
	var hi := -INF
	for p in verts:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	check(verts.size() > 0 and absf(lo - 32.0) < 0.3 and absf(hi - 64.0) < 0.3, "a chunk's navmesh reaches its own edges (x %.2f..%.2f)" % [lo, hi])
	var map := nav.get_world_3d().navigation_map
	var live := 0
	for coord: Vector2i in nav._regions:
		var centre := _ground(t, coord.x * 32 + 16, coord.y * 32 + 16)
		var near := NavigationServer3D.region_get_closest_point(nav._regions[coord].get_rid(), centre)
		if near.distance_to(centre) < 1.0:
			live += 1
	check(live == nav._regions.size(), "every chunk's navmesh is live on the navigation server (%d of %d)" % [live, nav._regions.size()])
	var from := _ground(t, 6, 6)
	var to := _ground(t, 88, 56)
	var start := NavigationServer3D.map_get_closest_point(map, from)
	check(start.distance_to(from) < 1.0, "the path's start is on the navmesh, not snapped elsewhere")
	var path := _path(nav, from, to)
	check(path.size() > 1 and path[0].distance_to(from) < 1.0 and path[-1].distance_to(to) < 1.0, "a path crosses chunk borders to the far corner")
	nav.free()
	t.free()


func test_navmesh_follows_edits() -> void:
	print("navmesh edits")
	var pair := await make_nav_world()
	var t: TerrainWorld = pair[0]
	var nav: TerrainNavigation = pair[1]
	var map := nav.get_world_3d().navigation_map
	# A building footprint is carved out.
	var hut := Rect2(70, 20, 6, 6)
	t.lock_rect(hut)
	check(nav.pending() > 0, "a change queues a re-bake")
	await _nav_settled(nav)
	var c := NavigationServer3D.map_get_closest_point(map, _ground(t, 73, 23))
	var gap := Vector2(c.x - clampf(c.x, hut.position.x, hut.end.x), c.z - clampf(c.z, hut.position.y, hut.end.y)).length()
	check(gap > 0.4, "walkable ground stays an agent radius clear of a building (%.2f m)" % gap)
	# A deep trench right across the map cuts it in two.
	for z in range(0, 65, 2):
		for i in 12:
			t.apply_brush(TerrainWorld.Op.DIG, Vector3(48, 0, z), 3.0, 0.5, 0.0)
	await _nav_settled(nav)
	var to := _ground(t, 88, 32)
	var from := _ground(t, 8, 32)
	check(NavigationServer3D.map_get_closest_point(map, from).distance_to(from) < 1.0, "the start point is on the navmesh before testing the trench")
	var path := _path(nav, from, to)
	check(path.size() > 0 and path[-1].distance_to(to) > 5.0, "a trench across the map blocks the path (stops %.1f m short)" % (path[-1].distance_to(to) if path.size() else -1.0))
	# A shallow ditch across the map doesn't.
	t.import_edits({})
	for z in range(0, 65, 2):
		t.apply_brush(TerrainWorld.Op.DIG, Vector3(48, 0, z), 3.0, 0.4, 0.0)
	await _nav_settled(nav)
	path = _path(nav, from, to)
	check(path.size() > 1 and path[-1].distance_to(to) < 1.0, "a shallow ditch doesn't block the path")
	t.import_edits({})
	await _nav_settled(nav)
	path = _path(nav, from, to)
	check(path.size() > 1 and path[0].distance_to(from) < 1.0 and path[-1].distance_to(to) < 1.0, "filling it back in reopens the path")
	nav.free()
	t.free()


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
	var around: Vector3 = main.get_node("Player").spawn_point
	for dz in range(-60, 61, 6):
		for dx in range(-60, 61, 6):
			var x := around.x + dx
			var z := around.z + dz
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
	var veg: Vegetation = main.get_node("Vegetation")
	var grass := veg.count("grass")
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
	check(veg.count("grass") == grass, "plants match the saved world after loading")

	# Run the live scene a few frames with tools active to catch runtime errors.
	var tools: ToolController = main.get_node("Tools")
	for m in [ToolController.Mode.DIG, ToolController.Mode.RAISE, ToolController.Mode.FLATTEN, ToolController.Mode.BUILD]:
		tools.set_mode(m)
		for i in 5:
			await physics_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_save.dat"))
	main.free()


# -- core loop: catalogue, placement, judging --------------------------------

func proto_room(budget := 400.0) -> RoomState:
	var cat := Catalogue.load_file("res://data/catalogue_1660.json")
	return RoomState.new(RoomSpec.voorhuis(), cat, budget)


func widow() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))["weduwe_corsten"]


func test_catalogue() -> void:
	print("catalogue")
	var cat := Catalogue.load_file("res://data/catalogue_1660.json")
	var errs := cat.validate()
	check(errs.is_empty(), "catalogue data is complete (%s)" % ", ".join(errs))
	check(cat.items.size() >= 20, "catalogue has at least 20 pieces (%d)" % cat.items.size())
	var ids := {}
	for it in cat.items:
		ids[it["id"]] = true
	check(ids.size() == cat.items.size(), "catalogue ids are unique")


func test_placement_rules() -> void:
	print("placement rules")
	var room := proto_room()
	var face_in := RoomSpec.facing_from_wall("back")
	var c1 := room.add("spaanse_stoel", Vector3(2.9, 0, 6.7), face_in)
	check(c1 > 0, "a chair stands against the back wall")
	check(room.add("spaanse_stoel", Vector3(3.0, 0, 6.7), face_in) < 0, "two chairs can't overlap")
	check(room.add("spaanse_stoel", Vector3(5.5, 0, 3.0), 0.0) < 0, "a chair can't go into the wall")
	# Unconventional but possible: allowed, with the period's advice against it.
	check(room.advice("tafel_bolpoten", Vector3(4.8, 0, 0.8), 0.0).contains("door"), "a table in the street door's way is advised against")
	var blocker := room.add("tafel_bolpoten", Vector3(4.8, 0, 0.8), 0.0)
	check(blocker > 0, "but allowed")
	room.remove(blocker)
	check(room.can_place("kussenkast", Vector3(1.25, 0, 0.4), 0.0) == "" and room.advice("kussenkast", Vector3(1.25, 0, 0.4), 0.0).contains("window"), "a tall cupboard may stand in front of a window, with a word against it")
	check(room.can_place("turks_tapijt", Vector3(3, 0, 3), 0.0) == "" and room.advice("turks_tapijt", Vector3(3, 0, 3), 0.0).contains("tables"), "a Turkish carpet may lie on the floor, but the period says why it didn't")
	var t := room.add("tafel_bolpoten", Vector3(2.2, 0, 1.4), 0.0)
	check(t > 0, "a table stands by the window")
	check(room.add("turks_tapijt", Vector3(2.2, 0.76, 1.4), 0.0, t) > 0, "the carpet goes on the table")
	check(room.add("turks_tapijt", Vector3(2.2, 0.76, 1.4), 0.0, t) < 0, "only one carpet per table")
	var small := room.add("tafeltje", Vector3(3.0, 0, 4.0), 0.0)
	check(room.can_place("turks_tapijt", Vector3(3.0, 0.72, 4.0), 0.0, small) == "" and room.advice("turks_tapijt", Vector3(3.0, 0.72, 4.0), 0.0, small).contains("small"), "the big carpet on a little table: allowed, but it trails")
	room.remove(small)
	var k := room.add("kussenkast", Vector3(1.6, 0, 6.6), PI)
	check(k > 0, "the cupboard stands against the back wall")
	check(room.advice("kussenkast", Vector3(4.2, 0, 6.6), PI).contains("door"), "a cupboard in the back doorway is advised against")
	check(room.add("kastgarnituur", Vector3(1.6, 2.0, 6.6), PI, k) > 0, "porcelain goes on top of the cupboard")
	check(room.add("schilderij_landschap", Vector3(1.25, 2.0, 0.0), 0.0, -1, "street") < 0, "no picture over a window")
	check(room.add("schilderij_landschap", Vector3(0.0, 1.9, 3.0), 0.0, -1, "left") > 0, "a picture hangs on the side wall")
	check(room.add("wandkaart", Vector3(5.6, 1.9, 3.5), 0.0, -1, "right") < 0, "nothing hangs behind the chimney breast")
	check(room.add("schilderij_zeegezicht", Vector3(5.1, 2.7, 3.5), 0.0, -1, "hood") > 0, "a seascape hangs on the chimney breast")
	check(room.add("spaanse_stoel", Vector3(5.0, 0, 3.5), 0.0) < 0, "nothing stands in the hearth")
	var before := room.spent()
	var refund := room.remove(k)
	check(is_equal_approx(refund, 90 + 35) and is_equal_approx(room.spent(), before - 125), "removing the cupboard refunds it and its porcelain")
	var poor := proto_room(10.0)
	check(poor.add("kussenkast", Vector3(3, 0, 3.5), 0.0) < 0 and poor.last_error.contains("budget"), "the budget limits purchases")


func test_judge() -> void:
	print("judging")
	var client := widow()
	var empty := Judge.judge(proto_room(), client)
	check(empty["satisfaction"] < 0.25, "an empty room satisfies no one (%.2f)" % empty["satisfaction"])

	var good := proto_room()
	var t := good.add("tafel_bolpoten", Vector3(2.2, 0, 1.6), 0.0)
	good.add("turks_tapijt", Vector3(2.2, 0.76, 1.6), 0.0, t)
	for x in [1.7, 2.7]:
		good.add("spaanse_stoel", Vector3(x, 0, 2.45), 0.0)  # drawn up to the table, facing it
	for z in [4.2, 5.0]:
		good.add("spaanse_stoel", Vector3(0.25, 0, z), RoomSpec.facing_from_wall("left"))
	good.add("spaanse_stoel", Vector3(4.25, 0, 3.6), RoomSpec.facing_from_wall("right"))
	good.add("stoof", Vector3(4.1, 0, 3.0), 0.0)
	var back := RoomSpec.facing_from_wall("back")
	var k := good.add("kussenkast", Vector3(1.6, 0, 6.6), back)
	good.add("kastgarnituur", Vector3(1.6, 2.0, 6.6), back, k)
	good.add("schilderij_landschap", Vector3(5.6, 1.9, 1.4), 0.0, -1, "right")
	good.add("schilderij_portret", Vector3(5.6, 1.8, 5.6), 0.0, -1, "right")
	good.add("schilderij_zeegezicht", Vector3(5.1, 2.7, 3.5), 0.0, -1, "hood")
	good.add("wandkaart", Vector3(0.0, 2.0, 2.4), 0.0, -1, "left")
	check(good.pieces.size() == 14, "every piece of the good room was placed (%d)" % good.pieces.size())
	var g := Judge.judge(good, client)
	var ids := []
	for x in g["reactions"]:
		ids.append(x["id"])
	check("carpet_on_table" in ids and "garniture" in ids and "table_light" in ids, "the widow notices carpet, porcelain and window light (%s)" % str(ids))
	check("chairs_orderly" in ids and "passage" in ids, "orderly chairs and a clear way through are noticed")
	check(g["satisfaction"] > 0.7, "a well-furnished voorhuis pleases her (%.2f)" % g["satisfaction"])
	check(_said(g, "learning").contains("map") and not _said(g, "learning").contains("music"), "the learning remark names the map and nothing that isn't there (%s)" % _said(g, "learning"))

	# Reactions name what is really in the room.
	good.add("luit", Vector3(2.0, 0.775, 1.6), 0.0, t)
	good.add("spiegel", Vector3(0.0, 1.9, 1.2), 0.0, -1, "left")
	good.add("koperen_kroon", Vector3(2.4, 0, 3.4), 0.0)
	var showy := Judge.judge(good, client)
	check(_said(showy, "learning").contains("music"), "a lute counts as music (%s)" % _said(showy, "learning"))
	var complaint := _said(showy, "too_showy").to_lower()
	check(complaint.contains("mirror") and complaint.contains("chandelier"), "too much display names the mirror and the crown (%s)" % complaint)
	check(not complaint.contains("cupboard") and not complaint.contains("carpet"), "she doesn't call showy what she asked for")
	for x in showy["reactions"]:
		check(not String(x["text"]).contains("{"), "no reaction is left with a placeholder (%s)" % x["id"])

	var adrift := proto_room()
	for x in [0.7, 1.75, 2.8, 3.85, 4.9]:
		adrift.add("spaanse_stoel", Vector3(x, 0, 1.8), 0.7)
	var a := Judge.judge(adrift, client)
	var aids := []
	for x in a["reactions"]:
		aids.append(x["id"])
	check("chairs_adrift" in aids, "chairs left in mid-room are noticed")
	check("passage_blocked" in aids, "a row of chairs across the room blocks the way through")
	check(a["satisfaction"] < g["satisfaction"] - 0.2, "a careless room earns less than a careful one")
	check(g["fee"] > a["fee"], "a better room earns a bigger fee (%d > %d)" % [g["fee"], a["fee"]])


## The text of a reaction by id, or "" if the judge didn't make it.
func _said(j: Dictionary, id: String) -> String:
	for x in j["reactions"]:
		if x["id"] == id:
			return x["text"]
	return ""


func test_placer() -> void:
	print("placer")
	var room := proto_room()
	var mats := LookMaterials.new()
	var view := FurnitureView.new(room, mats, PropLibrary.new(mats))
	var pl := Placer.new(room, view, mats, null)
	var down := Vector3.DOWN
	pl.grid = true
	var g := pl.target_for("tafel_bolpoten", Vector3(2.13, 10, 3.07), down)
	check(g["pos"].is_equal_approx(Vector3(2.25, 0, 3.0)), "grid mode snaps to 25 cm (%s)" % g["pos"])
	pl.grid = false
	var f := pl.target_for("tafel_bolpoten", Vector3(2.13, 10, 3.07), down)
	check(f["pos"].is_equal_approx(Vector3(2.13, 0, 3.07)), "free mode follows the mouse")
	var w := pl.target_for("spaanse_stoel", Vector3(2.0, 10, 6.8), down)
	check(is_equal_approx(w["rot"], RoomSpec.facing_from_wall("back")) and absf(w["pos"].z - (7.0 - 0.225 - 0.02)) < 0.001, "near a wall a chair backs up against it and faces the room (%s)" % w["pos"])
	check(room.can_place("spaanse_stoel", w["pos"], w["rot"]) == "", "the snapped chair fits")
	var hang := pl.target_for("schilderij_landschap", Vector3(2.8, 2.0, 3.5), Vector3.LEFT)
	check(hang["wall"] == "left" and is_zero_approx(hang["pos"].x), "a picture finds the wall it is pointed at")
	var hood := pl.target_for("schilderij_zeegezicht", Vector3(2.8, 2.7, 3.5), Vector3.RIGHT)
	check(hood["wall"] == "hood" and hood["pos"].x > 4.9 and hood["pos"].x < 5.4, "over the fireplace it hangs on the chimney breast (%s)" % hood["pos"])
	check(room.can_place("schilderij_zeegezicht", hood["pos"], hood["rot"], -1, "hood") == "", "and fits there")
	var t := room.add("tafel_bolpoten", Vector3(2.2, 0, 1.6), 0.0)
	var top := pl.target_for("tinnen_kan", Vector3(2.4, 5, 1.5), down)
	check(top.get("host", -1) == t and is_equal_approx(top["pos"].y, 0.76), "a jug finds the table top under the mouse")
	var cover := pl.target_for("turks_tapijt", Vector3(2.5, 5, 1.8), down)
	check(cover.get("host", -1) == t and cover["pos"].is_equal_approx(Vector3(2.2, 0.76, 1.6)), "a carpet lies square on its table")
	pl.pick("kist")
	pl.target = {"pos": Vector3(4.0, 0, 5.0), "rot": 0.0, "host": -1, "wall": ""}
	var k := pl.commit()
	check(k > 0 and room.get_piece(k)["id"] == "kist", "committing places the piece")
	check(view.nodes.size() == 2, "the view draws each placed piece (%d)" % view.nodes.size())
	pl.pick_up(k)
	pl.target = {"pos": Vector3(5.7, 0, 5.0), "rot": 0.0, "host": -1, "wall": ""}
	check(pl.commit() < 0 and room.get_piece(k)["pos"].z == 5.0, "a refused move leaves the piece where it was")
	pl.target = {"pos": Vector3(3.0, 0, 5.0), "rot": 0.0, "host": -1, "wall": ""}
	check(pl.commit() == k and room.get_piece(k)["pos"].x == 3.0, "moving a piece")
	var spent := room.spent()
	check(is_equal_approx(pl.sell(k), 8.0) and is_equal_approx(room.spent(), spent - 8.0), "selling refunds the price")
	view.free()
	pl.free()
