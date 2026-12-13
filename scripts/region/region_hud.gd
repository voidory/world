extends GameUI
## The region readout: where you are (the place, the zone, the ground and
## its height above sea level) and the keys.

@export var world: Node3D
@export var player: Node3D

var _where: Label
var _detail: Label


func _ready() -> void:
	var ui := Control.new()
	ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui)
	var col := VBoxContainer.new()
	col.position = Vector2(18, 14)
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(col)
	var c := card(col, 280)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	c.add_child(v)
	label("REGION", 11, ACCENT, v, true)
	_where = label("", 15, TEXT, v, true)
	_detail = label("", 13, Color(TEXT, 0.75), v, false, false, 250)
	var keys := fold_card(col, "Keys", 280, "region_keys")
	for k in [["WASD", "walk"], ["Shift · Space", "sprint, jump"], ["Esc", "free the mouse"]]:
		var row := HBoxContainer.new()
		keys.add_child(row)
		label(k[0], 12, TEXT, row, true).custom_minimum_size = Vector2(104, 0)
		label(k[1], 12, Color(TEXT, 0.75), row)


func _process(delta: float) -> void:
	super._process(delta)
	if world == null or player == null or not world.has_method("where"):
		return
	var w: Dictionary = world.where(player.global_position)
	if w["in"]:
		_where.text = w["near"]
	else:
		_where.text = ("Near %s" % w["near"]) if w["near"] != "" else "Open country"
	_detail.text = "%s  ·  %s  ·  %+.1f m" % [w["zone"], w["ground"], w["height"]]
