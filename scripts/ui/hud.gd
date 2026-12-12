extends CanvasLayer
## Minimal readout: tool, brush, resources, controls, and short messages.

@export var tools: ToolController
@export var inventory: Inventory
@export var placer: BuildingPlacer
@export var save_system: SaveSystem
@export var terrain: TerrainWorld
@export var player: Node3D

var _status: Label
var _message: Label
var _message_time := 0.0


func _ready() -> void:
	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(crosshair)

	_status = Label.new()
	_status.position = Vector2(16, 12)
	_status.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(_status)

	_message = Label.new()
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_message.position.y -= 60
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.add_theme_color_override("font_shadow_color", Color.BLACK)
	add_child(_message)

	placer.message.connect(show_message)
	tools.message.connect(show_message)
	save_system.message.connect(show_message)


func show_message(text: String) -> void:
	_message.text = text
	_message_time = 3.0


func _process(delta: float) -> void:
	_message_time -= delta
	_message.visible = _message_time > 0.0
	var tool_line := "Tool: %s" % tools.mode_name()
	if tools.mode == ToolController.Mode.BUILD:
		tool_line += "  [%s]  T: change  R: rotate" % placer.current_type
	else:
		tool_line += "  brush %.1f m (wheel)" % tools.brush_radius
	var where := ""
	if terrain and player and terrain.world_data:
		var p := player.global_position
		where = "%s · %.0f m\n" % [terrain.world_data.biome_name(terrain.biome_at(p.x, p.z)), terrain.get_height(p.x, p.z)]
	_status.text = where + "%s\nSoil: %.1f m³   Stone: %d\n\n1 Dig · 2 Raise · 3 Flatten · 4 Build · LMB use\nWASD move · Shift sprint · Space jump · F5 save · F9 load · Esc mouse" % [
		tool_line, inventory.get_amount("soil"), inventory.get_amount("stone")]
