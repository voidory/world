extends Node3D
## Wires the prototype together: puts the landmark on the world's top
## suggested site, centres the sea, and drops the player at the spawn point.

@onready var terrain: TerrainWorld = $Terrain
@onready var player: Player = $Player


func _enter_tree() -> void:
	InputSetup.ensure()
	# Before children are ready, so the landmark's protected zone registers in place.
	var data: WorldData = $Terrain.world_data
	if data and not data.landmarks.is_empty():
		$Landmark.position = data.landmarks[0].position


func _ready() -> void:
	var spawn := terrain.world_center()
	if terrain.world_data:
		spawn = terrain.world_data.spawn
	spawn.y = terrain.get_height(spawn.x, spawn.z) + 2.0
	$Water.position = Vector3(terrain.world_center().x, 0.0, terrain.world_center().z)
	terrain.load_around(spawn)
	player.spawn_point = spawn
	player.teleport(spawn)
