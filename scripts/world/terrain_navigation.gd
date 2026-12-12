class_name TerrainNavigation
extends Node3D
## A navigation mesh per terrain chunk, re-baked in the background when the
## chunk changes. Ready for NPCs and creatures: query paths with
## NavigationServer3D.map_get_path(get_world_3d().navigation_map, from, to, true)
## or put a NavigationAgent3D on them.
##
## How chunks join up: each chunk bakes from its own terrain plus a margin of
## the neighbours' terrain, then keeps only the polygons inside the chunk
## (filter_baking_aabb + border_size). The agent radius isn't eroded at chunk
## edges, so neighbouring navmeshes meet edge to edge and the map connects them.
##
## Buildings (the terrain's locked footprints) and tree trunks are carved out
## as projected obstructions, with the agent radius kept clear around them.
##
## With terrain streaming, only loaded chunks within active_radius of the
## stream target get a navmesh: NPCs are only simulated near the player.
##
## To see it: in the editor, Debug > Visible Navigation, then run the game.

signal chunk_baked(coord: Vector2i)

@export var terrain: TerrainWorld
## Optional: trees become obstacles if set.
@export var vegetation: Vegetation
## Seconds of quiet after the last change before a chunk re-bakes, so a held
## brush doesn't queue a bake every frame.
@export var rebake_delay := 0.4
## With streaming: chunks within this distance of the stream target get a navmesh.
@export var active_radius := 96.0
@export var agent_radius := 0.5
## Height and climb snap to the map's 0.25 m cell height, so keep them multiples of it.
@export var agent_height := 1.75
@export var agent_max_climb := 0.5
## Below TerrainWorld.max_edit_slope (40°), so trenches dug to the slope limit
## stop NPCs while the player (45°) can still walk out.
@export var agent_max_slope := 35.0

## Must be a whole number of navmesh cells and at least the agent radius.
const BORDER := 1.0

var _regions := {}  # Vector2i -> NavigationRegion3D
var _due := {}  # Vector2i -> seconds until bake
var _baking := {}  # Vector2i -> true while a bake runs
var _dirty_while_baking := {}  # Vector2i -> true: bake again when the current one ends
var _refresh_in := 0.0


func _ready() -> void:
	terrain.chunk_changed.connect(mark_dirty)
	terrain.chunk_unloaded.connect(_drop)
	if terrain.is_generated():
		bake_all()
	else:
		terrain.generated.connect(bake_all)


## Bakes every chunk now (in the background). Used at start and after loading.
func bake_all() -> void:
	for coord in _active():
		_start_bake(coord)


func is_active(coord: Vector2i) -> bool:
	if not terrain.is_loaded(coord):
		return false
	return terrain.stream_target == null or terrain.chunk_distance(coord, terrain.stream_target.global_position) <= active_radius


func _active() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for coord in terrain.loaded_chunks():
		if is_active(coord):
			out.append(coord)
	return out


func mark_dirty(coord: Vector2i) -> void:
	if is_active(coord):
		_due[coord] = rebake_delay


func _drop(coord: Vector2i) -> void:
	_due.erase(coord)
	_dirty_while_baking.erase(coord)
	var region: NavigationRegion3D = _regions.get(coord)
	if region:
		region.queue_free()
		_regions.erase(coord)


## Bakes still to run or running. 0 means the navmesh is up to date.
func pending() -> int:
	return _due.size() + _baking.size()


func _process(delta: float) -> void:
	if terrain.stream_target:
		_refresh_in -= delta
		if _refresh_in <= 0.0:
			_refresh_in = 0.5
			for coord: Vector2i in _regions.keys():
				if not is_active(coord):
					_drop(coord)
			for coord in _active():
				if not _regions.has(coord) and not _due.has(coord) and not _baking.has(coord):
					_due[coord] = 0.0
	for coord in _due.keys():
		_due[coord] -= delta
		if _due[coord] <= 0.0:
			_due.erase(coord)
			_start_bake(coord)


func _start_bake(coord: Vector2i) -> void:
	if not is_active(coord):
		return
	if _baking.has(coord):
		_dirty_while_baking[coord] = true
		return
	_baking[coord] = true
	var region := _region(coord)
	var navmesh := _new_navmesh(coord)
	var source := _source_geometry(coord)
	NavigationServer3D.bake_from_source_geometry_data_async(navmesh, source, _on_baked.bind(coord, region, navmesh))


func _on_baked(coord: Vector2i, region: NavigationRegion3D, navmesh: NavigationMesh) -> void:
	_baking.erase(coord)
	if not is_instance_valid(region) or region.is_queued_for_deletion():
		return
	region.navigation_mesh = navmesh
	chunk_baked.emit(coord)
	if _dirty_while_baking.has(coord):
		_dirty_while_baking.erase(coord)
		_start_bake(coord)


func _region(coord: Vector2i) -> NavigationRegion3D:
	var region: NavigationRegion3D = _regions.get(coord)
	if region == null:
		region = NavigationRegion3D.new()
		region.name = "Nav_%d_%d" % [coord.x, coord.y]
		add_child(region)
		# Godot 4.6's async region updates left most chunk regions empty on the
		# server when several navmeshes were assigned close together (seen in
		# 3-5 of 6 regions per run; tests/run_tests.gd checks for it). Chunk
		# navmeshes are small, so updating them synchronously costs little.
		NavigationServer3D.region_set_use_async_iterations(region.get_rid(), false)
		_regions[coord] = region
	return region


func _new_navmesh(coord: Vector2i) -> NavigationMesh:
	var nm := NavigationMesh.new()
	var map := get_world_3d().navigation_map
	nm.cell_size = NavigationServer3D.map_get_cell_size(map)
	nm.cell_height = NavigationServer3D.map_get_cell_height(map)
	nm.agent_radius = agent_radius
	nm.agent_height = agent_height
	nm.agent_max_climb = agent_max_climb
	nm.agent_max_slope = agent_max_slope
	nm.border_size = BORDER
	var r := terrain.chunk_rect(coord).grow(BORDER)
	nm.filter_baking_aabb = AABB(Vector3(r.position.x, -100.0, r.position.y), Vector3(r.size.x, 300.0, r.size.y))
	return nm


func _source_geometry(coord: Vector2i) -> NavigationMeshSourceGeometryData3D:
	var src := NavigationMeshSourceGeometryData3D.new()
	# Terrain under the chunk and a margin around it, so edges aren't treated as cliffs.
	var area := terrain.chunk_rect(coord).grow(BORDER + agent_radius + 1.0)
	src.add_faces(terrain.surface_faces(area), Transform3D.IDENTITY)
	for rect in terrain.locked_rects():
		if rect.intersects(area):
			var stats := terrain.rect_stats(rect)
			_obstruct(src, rect, stats.min - 1.0, 12.0)
	if vegetation:
		for c in [coord, coord + Vector2i(1, 0), coord + Vector2i(-1, 0), coord + Vector2i(0, 1), coord + Vector2i(0, -1)]:
			for base: Vector3 in vegetation.trees_in(c):
				if area.has_point(Vector2(base.x, base.z)):
					var s := vegetation.trunk_radius
					_obstruct(src, Rect2(base.x - s, base.z - s, s * 2.0, s * 2.0), base.y - 0.5, 4.0)
	return src


func _obstruct(src: NavigationMeshSourceGeometryData3D, rect: Rect2, bottom: float, height: float) -> void:
	var outline := PackedVector3Array([
		Vector3(rect.position.x, 0, rect.position.y),
		Vector3(rect.end.x, 0, rect.position.y),
		Vector3(rect.end.x, 0, rect.end.y),
		Vector3(rect.position.x, 0, rect.end.y),
	])
	# carve = false: the agent radius is kept clear around the obstacle.
	src.add_projected_obstruction(outline, bottom, height, false)
