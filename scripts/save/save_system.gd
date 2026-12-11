class_name SaveSystem
extends Node
## F5 saves, F9 loads. The save holds only what the player changed:
## edited terrain chunks, placed structures, inventory and position.
## Bump SAVE_VERSION when the format changes and migrate in load_game().

signal message(text: String)

const SAVE_VERSION := 1

@export var terrain: TerrainWorld
@export var placer: BuildingPlacer
@export var inventory: Inventory
@export var player: Player
@export var save_path := "user://savegame.dat"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("save_game"):
		save_game()
	elif event.is_action_pressed("load_game"):
		load_game()


func build_save_data() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"terrain": terrain.export_edits(),
		"structures": placer.to_data(),
		"inventory": inventory.to_data(),
		"player_position": player.global_position,
	}


func apply_save_data(data: Dictionary) -> void:
	terrain.import_edits(data.terrain)
	placer.from_data(data.structures)
	inventory.from_data(data.inventory)
	player.teleport(data.player_position)


func save_game() -> Error:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		message.emit("Save failed: %s" % error_string(FileAccess.get_open_error()))
		return FileAccess.get_open_error()
	var data := build_save_data()
	f.store_var(data)
	message.emit("Saved (%d edited chunks, %d structures)" % [data.terrain.size(), data.structures.size()])
	return OK


func load_game() -> Error:
	if not FileAccess.file_exists(save_path):
		message.emit("No save yet")
		return ERR_FILE_NOT_FOUND
	var f := FileAccess.open(save_path, FileAccess.READ)
	var data = f.get_var()
	if typeof(data) != TYPE_DICTIONARY or data.get("version", 0) != SAVE_VERSION:
		message.emit("Save file is from an incompatible version")
		return ERR_FILE_UNRECOGNIZED
	apply_save_data(data)
	message.emit("Loaded")
	return OK
