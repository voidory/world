extends GameUI
## The region readout: where you are (the place, the zone, the ground and
## its height above sea level) and the keys.

@export var world: Node3D
@export var player: Node3D

var _where: Label
var _detail: Label
var _purse: Label
var _plot: Label
var _tool: Label
var _msg: Label
var _msg_time := 0.0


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
	var w := card(col, 280)
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 3)
	w.add_child(wv)
	label("LAND & WORKS", 11, ACCENT, wv, true)
	_purse = label("", 15, TEXT, wv, true)
	_plot = label("", 13, Color(TEXT, 0.75), wv, false, false, 250)
	_tool = label("", 12, Color(TEXT, 0.6), wv, false, false, 250)
	var keys := fold_card(col, "Keys", 280, "region_keys")
	for k in [["WASD", "walk"], ["Shift · Space", "sprint, jump"], ["1 · 2 · 3", "dig, raise, level"],
			["Click · Wheel", "work, brush size"], ["B", "buy the plot you're on"], ["F5 · F9", "save, load"], ["Esc", "free the mouse"]]:
		var row := HBoxContainer.new()
		keys.add_child(row)
		label(k[0], 12, TEXT, row, true).custom_minimum_size = Vector2(104, 0)
		label(k[1], 12, Color(TEXT, 0.75), row)
	var mc := card(ui, 0)
	mc.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	mc.position = Vector2(-160, -90)
	mc.custom_minimum_size = Vector2(320, 0)
	_msg = label("", 14, TEXT, mc, true)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mc.visible = false
	if world.has_signal("message"):
		world.message.connect(func(t: String):
			_msg.text = t
			_msg_time = 3.0
			mc.visible = true)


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
	_msg_time -= delta
	if _msg_time <= 0.0 and _msg.get_parent().visible:
		_msg.get_parent().visible = false
	var plots: RegionPlots = world.get("plots")
	if plots == null or plots.career == null:
		return
	_purse.text = "%s in the purse" % money(plots.career.purse)
	var pl := plots.plot_at(player.global_position)
	if pl.is_empty():
		_plot.text = "%d of %d plots yours" % [plots.owned_count(), plots.plots.size()] if plots.owned_count() > 0 else "Farmyards for sale nearby: look for the ochre ribbons"
	elif pl["owned"]:
		_plot.text = "Your land: %s, %.1f ha" % [pl["name"], pl["area_ha"]]
	else:
		_plot.text = "For sale: %s, %.1f ha, %s  ·  B to buy" % [pl["name"], pl["area_ha"], money(pl["price"])]
	var tools: ToolController = world.get("tools")
	_tool.text = "%s, brush %.1f m  ·  soil heap %.0f m³  ·  works so far %s" % [tools.mode_name(), tools.brush_radius, plots.soil, money(plots.spent)]
