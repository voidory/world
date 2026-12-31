extends GameUI
## The region's screen, kept for the landscape. Walking, it shows almost
## nothing: the name of a place as you come into it, the ground and its
## height against the sea when that changes (a polder below the sea, a dike
## above it), a prompt by the door, person or stop at hand, and the purse
## when it changes. The land card and the job come out with the tools
## (ToolController.working); the keys with H. F2 turns the fuller screen
## on (every card, always), remembered in user://settings.cfg.

@export var world: Node3D
@export var player: Node3D

var _where: Label
var _detail: Label
var _purse: Label
var _plot: Label
var _tool: Label
var _msg: Label
var _msg_time := 0.0
var _prompt: Label
var _job_card: Control
var _job_title: Label
var _job_lines: Label
var _job_tick := 0.0
var _region_card: Control
var _land_card: Control
var _keys_card: Control
var _caption: Label
var _caption_sub: Label
var _caption_box: Control
var _caption_time := 0.0
var _place := ""
var _place_since := 0.0
var _place_shown := ""
var _ground := ""
var _ground_since := 0.0
var _ground_shown_at := -100.0
var _clock := 0.0
var _purse_seen := -1.0
var _purse_at := 0.0
var _job_id := ""
var _job_flash := 0.0
var _float: Label3D
## The fuller screen (F2): every card, always.
var full := false
var keys_open := false
## The study card (F) and the sketchbook (Tab).
var book: RegionBook
var _study_card: Control
var _study_box: VBoxContainer
var _study_from := Vector3.INF
var _frame: Control
## The pin (Vector3.INF for none), set from the sketchbook, and its name.
var pin := Vector3.INF
var pin_name := ""
var _compass: Control
var _compass_label: Label
const SETTINGS := "user://settings.cfg"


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
	_region_card = c
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	c.add_child(v)
	label("REGION", 11, ACCENT, v, true)
	_where = label("", 15, TEXT, v, true)
	_detail = label("", 13, Color(TEXT, 0.75), v, false, false, 250)
	var w := card(col, 280)
	_land_card = w
	var wv := VBoxContainer.new()
	wv.add_theme_constant_override("separation", 3)
	w.add_child(wv)
	label("LAND & WORKS", 11, ACCENT, wv, true)
	_purse = label("", 15, TEXT, wv, true)
	_plot = label("", 13, Color(TEXT, 0.75), wv, false, false, 250)
	_tool = label("", 12, Color(TEXT, 0.6), wv, false, false, 250)
	_job_card = card(col, 280)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 3)
	_job_card.add_child(jv)
	label("THE JOB IN HAND", 11, ACCENT, jv, true)
	_job_title = label("", 14, TEXT, jv, true, false, 250)
	_job_lines = label("", 12, Color(TEXT, 0.8), jv, false, false, 250)
	_job_card.visible = false
	var keys := fold_card(col, "Keys", 280, "region_keys")
	_keys_card = keys.get_parent().get_parent()
	for k in [["WASD", "walk"], ["Shift · Space", "sprint, jump"], ["E", "talk, knock, board, go in"], ["Q", "tools out or away (your land, a garden job)"],
			["1 · 2 · 3", "dig, raise, level"], ["4 · T · R", "plant and lay out, next piece, turn"],
			["Click · Wheel", "work or place, brush size"], ["X", "take up a piece"], ["B", "buy the plot you're on"], ["F5 · F9", "save, load"],
			["F · Tab", "study what's in view, the sketchbook"], ["F6 · F7", "let an hour pass; hold a season"], ["H · F2", "these keys, the fuller screen"], ["Esc", "free the mouse"]]:
		var row := HBoxContainer.new()
		keys.add_child(row)
		label(k[0], 12, TEXT, row, true).custom_minimum_size = Vector2(104, 0)
		label(k[1], 12, Color(TEXT, 0.75), row)
	# Prompt and message, stacked at the bottom middle.
	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.5
	bottom.anchor_right = 0.5
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = -230
	bottom.offset_right = 230
	bottom.offset_top = -190
	bottom.offset_bottom = -36
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.add_theme_constant_override("separation", 8)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(bottom)
	var pc := card(bottom, 460)
	_prompt = label("", 13, TEXT, pc, false, false, 430)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc.visible = false
	var mc := card(bottom, 460)
	_msg = label("", 14, TEXT, mc, true, false, 430)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mc.visible = false
	if world.has_signal("message"):
		world.message.connect(say)
	# The place's name, top middle, as on a painting's label: no panel.
	_caption_box = VBoxContainer.new()
	_caption_box.anchor_left = 0.5
	_caption_box.anchor_right = 0.5
	_caption_box.offset_left = -360
	_caption_box.offset_right = 360
	_caption_box.offset_top = 58
	_caption_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_caption_box)
	_caption = _caption_label(30, true)
	_caption_sub = _caption_label(16, false)
	_caption_box.modulate.a = 0.0
	# The prompt by the thing it's about.
	_float = Label3D.new()
	_float.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_float.no_depth_test = true
	_float.fixed_size = true
	_float.pixel_size = 0.0011
	_float.font = font(16, true)
	_float.font_size = 30
	_float.outline_size = 10
	_float.modulate = Color(1, 1, 1)
	_float.outline_modulate = Color(0.08, 0.09, 0.1, 0.85)
	_float.visible = false
	world.add_child.call_deferred(_float)
	_build_study(ui)
	_build_compass(ui)
	book = RegionBook.new(self, world, ui)
	book.pin_to = set_pin
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	full = cfg.get_value("ui", "hud", "minimal") == "full"
	if not cfg.get_value("hints", "walk", false):
		say("WASD to walk, Shift to run  ·  E to talk, knock or go in  ·  F to study what you see, Tab for your sketchbook  ·  H for the keys", 8.0)
		_hint_seen("walk")


func _caption_label(size: int, bold: bool) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font(size, bold, not bold))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94))
	l.add_theme_color_override("font_outline_color", Color(0.06, 0.07, 0.08, 0.75))
	l.add_theme_constant_override("outline_size", 8 if bold else 6)
	_caption_box.add_child(l)
	return l


## A line at the bottom for a few seconds.
func say(t: String, secs := 3.0) -> void:
	_msg.text = t
	_msg_time = secs
	_msg.get_parent().visible = true


## Shows the caption: a title and a line under it.
func caption(title: String, sub: String) -> void:
	_caption.text = title
	_caption.visible = title != ""
	_caption_sub.text = sub
	_caption_time = 5.0


func _hint_seen(key: String) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	cfg.set_value("hints", key, true)
	cfg.save(SETTINGS)


func _hint_new(key: String) -> bool:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	return not bool(cfg.get_value("hints", key, false))


## The frame of a sketch round the view while you study, and the card of
## what you're looking at.
func _build_study(ui: Control) -> void:
	_frame = Control.new()
	_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.visible = false
	var sh := ColorRect.new()
	sh.set_anchors_preset(Control.PRESET_FULL_RECT)
	sh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	var code := Shader.new()
	code.code = """shader_type canvas_item;
void fragment() {
	vec2 q = UV - 0.5;
	float v = smoothstep(0.4, 0.7, length(q * vec2(1.2, 1.0)));
	COLOR = vec4(0.96, 0.93, 0.86, v * 0.75);
}"""
	mat.shader = code
	sh.material = mat
	_frame.add_child(sh)
	ui.add_child(_frame)
	_study_card = card(ui, 400)
	_study_card.anchor_left = 1.0
	_study_card.anchor_right = 1.0
	_study_card.offset_left = -430
	_study_card.offset_right = -24
	_study_card.offset_top = 60
	_study_box = VBoxContainer.new()
	_study_box.add_theme_constant_override("separation", 5)
	_study_card.add_child(_study_box)
	_study_card.visible = false


func _build_compass(ui: Control) -> void:
	_compass = Control.new()
	_compass.anchor_left = 0.5
	_compass.anchor_right = 0.5
	_compass.offset_left = -170
	_compass.offset_right = 170
	_compass.offset_top = 10
	_compass.offset_bottom = 46
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass.visible = false
	_compass.draw.connect(_draw_compass)
	ui.add_child(_compass)
	_compass_label = Label.new()
	_compass_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_compass_label.offset_top = 18
	_compass_label.add_theme_font_override("font", font(13, true))
	_compass_label.add_theme_font_size_override("font_size", 13)
	_compass_label.add_theme_color_override("font_color", Color(0.98, 0.97, 0.94))
	_compass_label.add_theme_color_override("font_outline_color", Color(0.06, 0.07, 0.08, 0.75))
	_compass_label.add_theme_constant_override("outline_size", 6)
	_compass.add_child(_compass_label)


## Where the pin lies from the way you face: -1 (hard left) .. 1 (hard
## right), past 1 behind.
func pin_bearing() -> float:
	if pin == Vector3.INF:
		return 0.0
	var fwd := -(player as Player).camera.global_basis.z
	var to := pin - player.global_position
	var a := Vector2(fwd.x, fwd.z).angle_to(Vector2(to.x, to.z))
	return a / (PI * 0.5)


func _draw_compass() -> void:
	var w := _compass.size.x
	var mid := w * 0.5
	var ink := Color(0.98, 0.97, 0.94, 0.85)
	_compass.draw_line(Vector2(12, 8), Vector2(w - 12, 8), Color(ink, 0.5), 1.5)
	for k in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		_compass.draw_line(Vector2(mid + k * (mid - 12), 4), Vector2(mid + k * (mid - 12), 12), Color(ink, 0.5), 1.5)
	var b := pin_bearing()
	var x := mid + clampf(b, -1.0, 1.0) * (mid - 12)
	var col := Color(0.97, 0.55, 0.45)
	if absf(b) > 1.0:
		var sgn := signf(b)
		_compass.draw_colored_polygon(PackedVector2Array([Vector2(x + sgn * 8, 8), Vector2(x, 2), Vector2(x, 14)]), col)
	else:
		_compass.draw_colored_polygon(PackedVector2Array([Vector2(x, 14), Vector2(x - 6, 2), Vector2(x + 6, 2)]), col)


## Pins a place (INF clears it): the compass shows the way.
func set_pin(at: Vector3, n: String) -> void:
	pin = at
	pin_name = n
	if at != Vector3.INF:
		say("Pinned: %s. The compass at the top shows the way" % n)


func toggle_book(p := "") -> void:
	if book.is_open():
		book.close()
		world.call("set_reading", false)
	else:
		close_study()
		book.open(p)
		world.call("set_reading", true)


func close_study() -> void:
	_study_card.visible = false
	_frame.visible = false
	_study_from = Vector3.INF


## F: study what's in view and show it, framed.
func study() -> void:
	var r: Dictionary = world.call("study")
	if r.get("indoors", false):
		say("Studying is for outdoors: the fronts, the farms, the water works")
		return
	if r.is_empty():
		say("Nothing to study there: look at a house, a farm, a mill, a sluice")
		return
	for ch in _study_box.get_children():
		ch.queue_free()
	label("STUDYING", 11, ACCENT, _study_box, true)
	label(String(r["title"]), 17, TEXT, _study_box, true, false, 360)
	label(String(r["sub"]), 12, Color(TEXT, 0.6), _study_box, false, true, 360)
	rule(_study_box)
	var fresh := 0
	for l: Dictionary in r["lines"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_study_box.add_child(row)
		label("✎" if l["new"] else "·", 13, GOOD if l["new"] else Color(TEXT, 0.4), row, true).custom_minimum_size.x = 14
		label(String(l["text"]), 13, TEXT, row, l["new"], false, 340)
		if l["new"]:
			fresh += 1
	if String(r.get("reading", "")) != "":
		rule(_study_box)
		label(String(r["reading"]), 13, Color(TEXT, 0.85), _study_box, false, true, 360)
	if String(r.get("client", "")) != "":
		label("✎ " + String(r["client"]) + " (reputation +%d on a good hand-in)" % int(Career.READ_THE_PLACE), 12, GOOD, _study_box, true, false, 360)
	for g: Dictionary in r.get("known", []):
		label("You know the %s now, every one: word gets round (reputation +%d)" % [String(g["name"]).to_lower(), int(Career.KNOW_A_KIND)], 12, GOOD, _study_box, true, false, 360)
	for n: String in (r["notes"] as Array).slice(0, 2):
		label(n, 12, Color(TEXT, 0.75), _study_box, false, false, 360)
	label(("%d new in your sketchbook  ·  Tab to read it  ·  F to put it away" % fresh) if fresh > 0 else "All in your sketchbook already  ·  F to put it away", 11, Color(TEXT, 0.5), _study_box, false, true, 360)
	_study_card.visible = true
	_frame.visible = true
	_study_from = player.global_position
	if _hint_new("study_first"):
		_hint_seen("study_first")


func _unhandled_input(event: InputEvent) -> void:
	if world.get("house_open") != null or world.get("board") != null:
		return
	if event.is_action_pressed("sketchbook"):
		toggle_book()
		get_viewport().set_input_as_handled()
		return
	if book.is_open():
		if event.is_action_pressed("ui_cancel"):
			toggle_book()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("study"):
		var tools: ToolController = world.get("tools")
		if _study_card.visible:
			close_study()
		elif tools == null or not tools.working:
			study()
		return
	if event.is_action_pressed("show_keys"):
		keys_open = not keys_open
	elif event.is_action_pressed("hud_mode"):
		full = not full
		var cfg := ConfigFile.new()
		cfg.load(SETTINGS)
		cfg.set_value("ui", "hud", "full" if full else "minimal")
		cfg.save(SETTINGS)
		say("The fuller screen" if full else "The landscape, mostly")


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("hud", t)


func _tick(delta: float) -> void:
	super._process(delta)
	if world == null or player == null or not world.has_method("where"):
		return
	_clock += delta
	var w: Dictionary = world.where(player.global_position)
	if w["in"]:
		_where.text = w["near"]
	else:
		_where.text = ("Near %s" % w["near"]) if w["near"] != "" else "Open country"
	_detail.text = "%s%s  ·  %s  ·  %s" % [w["zone"], "" if w.get("open", true) else " (not open to you)", w["ground"], sea(float(w["height"]))]
	_captions(w, delta)
	if _study_from != Vector3.INF and player.global_position.distance_to(_study_from) > 4.0:
		close_study()
	_compass.visible = pin != Vector3.INF and not book.is_open()
	if _compass.visible:
		var d := Vector2(pin.x - player.global_position.x, pin.z - player.global_position.z).length()
		if d < 25.0:
			say("You're there: %s" % pin_name)
			set_pin(Vector3.INF, "")
		else:
			_compass_label.text = "%s  ·  %s" % [pin_name, ("%.1f km" % (d / 1000.0)) if d >= 1000.0 else ("%d m" % (roundi(d / 10.0) * 10))]
			_compass.queue_redraw()
	_msg_time -= delta
	if _msg_time <= 0.0 and _msg.get_parent().visible:
		_msg.get_parent().visible = false
	var tools: ToolController = world.get("tools")
	var working := tools != null and tools.working
	_region_card.visible = full
	_keys_card.visible = full or keys_open
	_land_card.visible = full or working
	var plots: RegionPlots = world.get("plots")
	if plots == null or plots.career == null:
		return
	_purse.text = "%s in the purse" % money(plots.career.purse)
	_purse_toast(plots.career.purse, working, delta)
	var pl := plots.plot_at(player.global_position)
	if pl.is_empty():
		_plot.text = "%d of %d plots yours" % [plots.owned_count(), plots.plots.size()] if plots.owned_count() > 0 else "Farmyards for sale nearby: look for the ochre ribbons"
	elif pl["owned"]:
		_plot.text = "Your land: %s, %.1f ha" % [pl["name"], pl["area_ha"]]
	else:
		_plot.text = "For sale: %s, %.1f ha, %s  ·  B to buy" % [pl["name"], pl["area_ha"], money(pl["price"])]
	var pr := prompt_here()
	if pr[0] == "" and not working and not full:
		# Walking over land: say what it is when that's worth knowing.
		if not pl.is_empty() and not pl["owned"]:
			pr = ["For sale: %s, %.1f ha, %s  ·  B to buy" % [pl["name"], pl["area_ha"], money(pl["price"])], Vector3.INF]
		elif tools != null and tools.may_work_here():
			pr = ["%s  ·  Q to take out your tools" % ("Your land: %s" % pl["name"] if not pl.is_empty() else "The garden you've taken on"), Vector3.INF]
			if _hint_new("work"):
				say("Your own ground: Q takes out the spade and the planting tools; leave it and they go away", 6.0)
				_hint_seen("work")
	_show_prompt(pr[0], pr[1])
	if tools.mode == ToolController.Mode.BUILD:
		var g: RegionGarden = world.get("garden")
		var pc: Dictionary = g.piece(g.type)
		_tool.text = "Planting: %s, %s%s  ·  T next, R turn  ·  Q away" % [pc.get("name", g.type), money(float(pc.get("price", 0))), " a metre" if pc.get("per_m", false) else ""]
	else:
		_tool.text = "%s, brush %.1f m  ·  soil heap %.0f m³  ·  works so far %s  ·  Q away" % [tools.mode_name(), tools.brush_radius, plots.soil, money(plots.spent)]
	_job_tick -= delta
	_job_flash -= delta
	if _job_tick <= 0.0:
		_job_tick = 1.0
		_fill_job()
	if _job_card.visible and not (full or working or _job_flash > 0.0):
		_job_card.visible = false


## Height against the sea, in words.
static func sea(h: float) -> String:
	if absf(h) < 0.25:
		return "at sea level"
	return "%.1f m %s sea level" % [absf(h), "above" if h > 0.0 else "below"]


## The place's name as you come into it, and the ground under you when it
## changes kind (not more than every 20 s): a polder below the sea, the
## dunes above it.
func _captions(w: Dictionary, delta: float) -> void:
	var place: String = w["near"] if w["in"] else String(w["zone"])
	if place != _place:
		_place = place
		_place_since = _clock
	if _place != _place_shown and _clock - _place_since > 1.5 and _place != "":
		_place_shown = _place
		var career: Career = world.get("career")
		var yr := " · %d" % career.year if career != null else ""
		var day: RegionDay = world.get("day")
		if day != null:
			yr += ", " + day.say()
		if w["in"]:
			caption(_place, "%s%s" % [w["zone"], yr])
		else:
			caption(_place, ("near %s" % w["near"] if w["near"] != "" else "open country") + yr)
		_ground_shown_at = _clock
	var ground: String = w["ground"]
	if ground != _ground:
		_ground = ground
		_ground_since = _clock
	if ground != "" and _clock - _ground_since > 2.0 and _clock - _ground_shown_at > 20.0 and _caption_time <= 0.0 \
			and not ground in ["Town", "Village", "Canal", "River", "Sea", "Lake", "Binnenzee"]:
		_ground_shown_at = _clock
		caption("", "%s, %s" % [ground, sea(float(w["height"]))])
	_caption_time -= delta
	var a := clampf(minf(_caption_time, 5.0 - _caption_time) / 0.8, 0.0, 1.0) if _caption_time > 0.0 else 0.0
	_caption_box.modulate.a = 0.0 if _frame.visible else a


## The purse, said when it changes (not while working: the land card shows
## it then), gathered over a moment so a run of small sums reads as one.
func _purse_toast(purse: float, working: bool, delta: float) -> void:
	if _purse_seen < 0.0 or working or full:
		_purse_seen = purse
		return
	if absf(purse - _purse_seen) < 0.5:
		_purse_at = 0.0
		return
	_purse_at += delta
	if _purse_at > 1.0:
		var d := purse - _purse_seen
		_purse_seen = purse
		_purse_at = 0.0
		if not _msg.get_parent().visible:
			say("%s%s  ·  %s in the purse" % ["+" if d > 0 else "−", money(absf(d)), money(purse)])


## Shows the prompt by its thing (anchor) or, with none, at the bottom.
func _show_prompt(text: String, anchor: Vector3) -> void:
	var floating := text != "" and anchor != Vector3.INF and _float.is_inside_tree()
	_float.visible = floating
	if floating:
		_float.text = text.replace("  ·  ", "\n")
		_float.global_position = anchor + Vector3.UP * 2.3
	_prompt.text = "" if floating else text
	_prompt.get_parent().visible = _prompt.text != ""


## The job in hand: who for, the budget left, and how each thing asked
## for stands (✓ done, ! partly, · not yet).
func _fill_job() -> void:
	var work: RegionWork = world.get("work")
	var j := work.active() if work != null else {}
	var jid: String = j.get("id", "")
	if jid != _job_id:
		_job_id = jid
		_job_flash = 8.0
	var tools: ToolController = world.get("tools")
	_job_card.visible = not j.is_empty() and (full or _job_flash > 0.0 or (tools != null and tools.working))
	if j.is_empty():
		return
	var def: Dictionary = j["def"]
	_job_title.text = "%s, for %s" % [def["what"], def["client"]["name"]]
	var res := work.judge(j)
	var lines := ["Budget left %s of %s" % [money(work.budget_left()), money(float(def["budget"]))]]
	for l: Dictionary in res["lines"]:
		if l["goal"] == "budget" or l["goal"] == "taste":
			continue
		var mark := "✓" if l["mark"] == "ok" else ("!" if l["mark"] == "part" else "·")
		lines.append("%s %s  %d%%" % [mark, _goal_name(String(l["goal"])), roundi(float(l["progress"]) * 100.0)])
	var f: Dictionary = res.get("fashion", {})
	if not f.is_empty():
		lines.append("In fashion, %d: %s" % [roundi(float(f["year"])), ", ".join(work.in_fashion(j))])
		var e := float(f["effect"])
		lines.append("Your garden reads %s" % ("in the latest taste" if e > 0.05 else ("a little behind" if e < -0.02 else "as respectable")) if not (f["features"] as Array).is_empty() else "Nothing yet for the eye of fashion")
	lines.append("Hand it in at %s's door (E)" % String(def["client"]["name"]).split(" ")[0])
	_job_lines.text = "\n".join(lines)


func _goal_name(id: String) -> String:
	return {"raised": "Yard raised", "ditch": "Ditch round", "orchard": "Orchard", "barrack": "Hay barrack",
		"shelter": "Trees round the yard", "kitchen": "Kitchen beds", "bridge": "Footbridge", "moat": "Water round it",
		"avenue": "Avenue to the door", "parterre": "Box-edged beds", "pavilion": "Pavilion by the water",
		"symmetry": "Answers across the middle", "limes": "Limes along the front", "hedge": "Hedge round it",
		"willows": "Pollard willows", "gate": "A gate", "path": "Path to the door", "statue": "Statue"}.get(id, id.capitalize())


## What E would do here, and where: [text, the world point it's about
## (Vector3.INF for none)]: a client, a door, the town hall, a contact, a
## stop; or where the barge you're on is going.
func prompt_here() -> Array:
	var none := Vector3.INF
	var travel: RegionTravel = world.get("travel")
	var zones: RegionZones = world.get("zones")
	if travel == null or zones == null:
		return ["", none]
	if travel.is_riding():
		var r := travel.riding
		var dest: Dictionary = r["stops"][1 if int(r["dir"]) > 0 else 0]
		return ["%s to %s  ·  %.1f km to go" % [r["name"], dest["name"], travel.to_go() / 1000.0], none]
	var work: RegionWork = world.get("work")
	if work != null:
		var cl := work.client_near(player.global_position)
		if not cl.is_empty():
			var def: Dictionary = cl["def"]
			var who: Dictionary = def["client"]
			var at := _ground_at(cl["door"])
			if work.active().get("id", "") == cl["id"]:
				return ["%s, %s  ·  E to hand the work in" % [who["name"], who["short"]], at]
			if not work.can_take(cl["id"]):
				return ["%s, %s: wants %s  ·  needs reputation %d" % [who["name"], who["short"], String(def["what"]).to_lower(), int(def.get("reputation_needed", 0))], at]
			return ["%s, %s: wants %s  ·  E to talk" % [who["name"], who["short"], String(def["what"]).to_lower()], at]
	var dp: String = world.call("door_prompt", player.global_position) if world.has_method("door_prompt") else ""
	if dp != "":
		var houses: RegionHouses = world.get("houses")
		var addr := houses.door_near(player.global_position) if houses != null else ""
		return [dp, houses.door(addr) if addr != "" else none]
	if world.call("at_town_hall", player.global_position):
		var th: Dictionary = world.get("town_hall")
		var door: Vector2 = th["pos"] + (th["dir"] as Vector2) * (RegionModels.SIZES["townhall"].z * 0.5 + 3.0)
		return ["Zijlmonde's town hall: the town board, commissions and houses for sale  ·  E to go in", _ground_at(door)]
	var c := zones.contact_near(player.global_position)
	if not c.is_empty():
		return ["%s, %s  ·  E to talk" % [c["name"], c["who"]], _ground_at(c["pos"])]
	var st := travel.stop_near(player.global_position)
	if not st.is_empty():
		var why := travel.refusal(st)
		var head := "%s to %s, %d stuivers" % [st["route"]["name"], st["other"]["name"], st["route"]["fare"]]
		return [head + ("  ·  E to board" if why == "" else "\n" + why), st["route"]["stops"][st["stop"]]["land"]]
	return ["", none]


func _ground_at(p: Vector2) -> Vector3:
	var t: TerrainWorld = world.get("terrain")
	return Vector3(p.x, t.get_height(p.x, p.y) if t != null else 0.0, p.y)


## What E would do here (the prompt's text alone).
func _prompt_text() -> String:
	return prompt_here()[0]
