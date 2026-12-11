class_name ProtectedZone
extends Node3D
## Terrain inside `radius` cannot be dug, raised or built on. Use it around
## landmarks, quest sites and key routes so player edits never break them.

@export var terrain: TerrainWorld
@export var radius := 10.0
@export var snap_to_ground := true


func _ready() -> void:
	if terrain == null:
		push_warning("%s has no terrain assigned" % name)
		return
	if snap_to_ground:
		position.y = terrain.get_height(global_position.x, global_position.z)
	terrain.add_protected_zone(global_position, radius)
