extends GameUI
## The island readout: where you are, the tool in hand, what you carry, the
## keys; and short messages, in the game's panels (which follow the
## brightness of the island behind them).

@export var tools: ToolController
@export var inventory: Inventory
@export var placer: BuildingPlacer
@export var save_system: SaveSystem
@export var terrain: TerrainWorld
@export var player: Node3D

var _where: Label
var _tool: Label
var _stock: Label
var _toast: PanelContainer
var _message: Label
var _message_time := 0.0


func _ready() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)

	var crosshair := Label.new()
	crosshair.text = "+"
	crosshair.add_theme_font_override("font", font(18))
	crosshair.add_theme_font_size_override("font_size", 18)
	crosshair.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	crosshair.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	crosshair.add_theme_constant_override("outline_size", 4)
	crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	crosshair.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	crosshair.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ui.add_child(crosshair)

	var col := VBoxContainer.new()
	col.position = Vector2(18, 14)
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(col)
	var c := card(col, 260)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	c.add_child(v)
	label("ISLAND", 11, ACCENT, v, true)
	_where = label("", 15, TEXT, v, true)
	_tool = label("", 13, TEXT, v, false, false, 228)
	_stock = label("", 13, Color(TEXT, 0.75), v)
	var keys := fold_card(col, "Keys", 260, "hud_keys")
	for k in [["1 · 2 · 3", "dig, raise, flatten"], ["4", "build"], ["Left mouse", "use"], ["WASD", "move"],
			["Shift · Space", "sprint, jump"], ["F5 · F9", "save, load"], ["Esc", "free the mouse"]]:
		var row := HBoxContainer.new()
		keys.add_child(row)
		label(k[0], 12, TEXT, row, true).custom_minimum_size = Vector2(104, 0)
		label(k[1], 12, Color(TEXT, 0.75), row)

	_toast = card(ui)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 1.0
	_toast.anchor_bottom = 1.0
	_toast.offset_top = -84
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_message = label("", 14, TEXT, _toast)
	_toast.visible = false

	placer.message.connect(show_message)
	tools.message.connect(show_message)
	save_system.message.connect(show_message)


func show_message(text: String) -> void:
	_message.text = text
	_message_time = 3.0
	# Re-centre on the new width.
	_toast.reset_size()
	_toast.offset_left = -_toast.size.x * 0.5
	_toast.offset_right = _toast.size.x * 0.5


func _process(delta: float) -> void:
	super._process(delta)
	_message_time -= delta
	_toast.visible = _message_time > 0.0
	var tool_line := tools.mode_name()
	if tools.mode == ToolController.Mode.BUILD:
		tool_line += "  ·  %s  ·  T change, R rotate" % placer.current_type
	else:
		tool_line += "  ·  brush %.1f m (wheel)" % tools.brush_radius
	_tool.text = tool_line
	if terrain and player and terrain.world_data:
		var p := player.global_position
		_where.text = "%s  ·  %.0f m" % [terrain.world_data.biome_name(terrain.biome_at(p.x, p.z)), terrain.get_height(p.x, p.z)]
	else:
		_where.text = "The island"
	_stock.text = "Soil %.1f m³   Stone %d" % [inventory.get_amount("soil"), inventory.get_amount("stone")]
