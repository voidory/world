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
## To see it: in the editor, Debug > Visible Navigation, then run the game.

signal chunk_baked(coord: Vector2i)

@export var terrain: TerrainWorld
## Optional: trees become obstacles if set.
@export var vegetation: Vegetation
## Seconds of quiet after the last change before a chunk re-bakes, so a held
## brush doesn't queue a bake every frame.
@export var rebake_delay := 0.4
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


func _ready() -> void:
	terrain.chunk_changed.connect(mark_dirty)
	if terrain.is_generated():
		bake_all()
	else:
		terrain.generated.connect(bake_all)


## Bakes every chunk now (in the background). Used at start and after loading.
func bake_all() -> void:
	for coord in terrain.all_chunks():
		_start_bake(coord)


func mark_dirty(coord: Vector2i) -> void:
	_due[coord] = rebake_delay


## Bakes still to run or running. 0 means the navmesh is up to date.
func pending() -> int:
	return _due.size() + _baking.size()


func _process(delta: float) -> void:
	for coord in _due.keys():
		_due[coord] -= delta
		if _due[coord] <= 0.0:
			_due.erase(coord)
			_start_bake(coord)


func _start_bake(coord: Vector2i) -> void:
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
	if not is_instance_valid(region):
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
