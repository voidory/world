class_name RegionIce
extends StaticBody3D
## In a frost the water bears you (RegionSeason "frozen"): a slab of ice
## follows under you at the water's level wherever you're over water that
## freezes, so you walk, and skate, on ditches, canals and lakes. Off the
## water, or in a thaw, it goes. Caught on the bottom when the frost
## comes, you're lifted onto the ice.

var day: RegionDay
var terrain: TerrainWorld
var player: Player
## Whether you're standing on the ice now.
var under := false
var _shape: CollisionShape3D


func setup(p_day: RegionDay, p_terrain: TerrainWorld, p_player: Player) -> void:
	day = p_day
	terrain = p_terrain
	player = p_player
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 0.4, 10.0)
	_shape.shape = box
	add_child(_shape)
	_shape.disabled = true


## The ice's level under a point, or NAN where there's none: over water
## that freezes, in a frost.
func level_at(x: float, z: float) -> float:
	if day == null or not day.frozen():
		return NAN
	var ix := roundi(x / TerrainWorld.CELL_SIZE)
	var iz := roundi(z / TerrainWorld.CELL_SIZE)
	var g := terrain.vertex_biome(ix, iz)
	if g == RegionLayout.Cover.SEA or g == RegionLayout.Cover.INLAND_SEA:
		return NAN
	var lv := terrain.vertex_water(ix, iz)
	if lv == WorldData.NO_WATER or lv < terrain.get_height(x, z) + 0.05:
		return NAN
	return lv


func _physics_process(_delta: float) -> void:
	if player == null or not player.is_physics_processing():
		return
	var p := player.global_position
	var lv := level_at(p.x, p.z)
	if is_nan(lv):
		_shape.disabled = true
		under = false
		player.on_ice = false
		return
	if p.y < lv - 0.3:
		player.global_position.y = lv + 0.05
		player.velocity.y = 0.0
	global_position = Vector3(p.x, lv - 0.2, p.z)
	_shape.disabled = false
	under = player.is_on_floor() and absf(player.global_position.y - lv) < 0.25
	player.on_ice = under
