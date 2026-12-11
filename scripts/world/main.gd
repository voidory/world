extends Node3D
## Wires the prototype together and drops the player onto the terrain.

@onready var terrain: TerrainWorld = $Terrain
@onready var player: Player = $Player


func _enter_tree() -> void:
	InputSetup.ensure()


func _ready() -> void:
	var c := terrain.world_center()
	var spawn := Vector3(c.x, terrain.get_height(c.x, c.z) + 2.0, c.z)
	player.spawn_point = spawn
	player.teleport(spawn)
