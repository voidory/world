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
var _prompt: Label
var _job_card: Control
var _job_title: Label
var _job_lines: Label
var _job_tick := 0.0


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
	_job_card = card(col, 280)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 3)
	_job_card.add_child(jv)
	label("THE JOB IN HAND", 11, ACCENT, jv, true)
	_job_title = label("", 14, TEXT, jv, true, false, 250)
	_job_lines = label("", 12, Color(TEXT, 0.8), jv, false, false, 250)
	_job_card.visible = false
	var keys := fold_card(col, "Keys", 280, "region_keys")
	for k in [["WASD", "walk"], ["Shift · Space", "sprint, jump"], ["1 · 2 · 3", "dig, raise, level"], ["4 · T · R", "plant and lay out, next piece, turn"],
			["Click · Wheel", "work or place, brush size"], ["X", "take up a piece"], ["B", "buy the plot you're on"], ["E", "talk, board, go in"], ["F5 · F9", "save, load"], ["Esc", "free the mouse"]]:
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
		world.message.connect(func(t: String):
			_msg.text = t
			_msg_time = 3.0
			mc.visible = true)


func _process(delta: float) -> void:
	var t := Perf.begin()
	_tick(delta)
	Perf.note("hud", t)


func _tick(delta: float) -> void:
	super._process(delta)
	if world == null or player == null or not world.has_method("where"):
		return
	var w: Dictionary = world.where(player.global_position)
	if w["in"]:
		_where.text = w["near"]
	else:
		_where.text = ("Near %s" % w["near"]) if w["near"] != "" else "Open country"
	_detail.text = "%s%s  ·  %s  ·  %+.1f m" % [w["zone"], "" if w.get("open", true) else " (not open to you)", w["ground"], w["height"]]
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
	_prompt.text = _prompt_text()
	_prompt.get_parent().visible = _prompt.text != ""
	var tools: ToolController = world.get("tools")
	if tools.mode == ToolController.Mode.BUILD:
		var g: RegionGarden = world.get("garden")
		var pc: Dictionary = g.piece(g.type)
		_tool.text = "Planting: %s, %s%s  ·  T next, R turn" % [pc.get("name", g.type), money(float(pc.get("price", 0))), " a metre" if pc.get("per_m", false) else ""]
	else:
		_tool.text = "%s, brush %.1f m  ·  soil heap %.0f m³  ·  works so far %s" % [tools.mode_name(), tools.brush_radius, plots.soil, money(plots.spent)]
	_job_tick -= delta
	if _job_tick <= 0.0:
		_job_tick = 1.0
		_fill_job()


## The job in hand: who for, the budget left, and how each thing asked
## for stands (✓ done, ! partly, · not yet).
func _fill_job() -> void:
	var work: RegionWork = world.get("work")
	var j := work.active() if work != null else {}
	_job_card.visible = not j.is_empty()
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


## What E would do here: a contact to talk to, a barge or cart to take, or
## where the one you're on is going.
func _prompt_text() -> String:
	var travel: RegionTravel = world.get("travel")
	var zones: RegionZones = world.get("zones")
	if travel == null or zones == null:
		return ""
	if travel.is_riding():
		var r := travel.riding
		var dest: Dictionary = r["stops"][1 if int(r["dir"]) > 0 else 0]
		return "%s to %s  ·  %.1f km to go" % [r["name"], dest["name"], travel.to_go() / 1000.0]
	var work: RegionWork = world.get("work")
	if work != null:
		var cl := work.client_near(player.global_position)
		if not cl.is_empty():
			var def: Dictionary = cl["def"]
			var who: Dictionary = def["client"]
			if work.active().get("id", "") == cl["id"]:
				return "%s, %s  ·  E to hand the work in" % [who["name"], who["short"]]
			if not work.can_take(cl["id"]):
				return "%s, %s: wants %s  ·  needs reputation %d" % [who["name"], who["short"], String(def["what"]).to_lower(), int(def.get("reputation_needed", 0))]
			return "%s, %s: wants %s  ·  E to talk" % [who["name"], who["short"], String(def["what"]).to_lower()]
	var dp: String = world.call("door_prompt", player.global_position) if world.has_method("door_prompt") else ""
	if dp != "":
		return dp
	if world.call("at_town_hall", player.global_position):
		return "Zijlmonde's town hall: the town board, commissions and houses for sale  ·  E to go in"
	var c := zones.contact_near(player.global_position)
	if not c.is_empty():
		return "%s, %s  ·  E to talk" % [c["name"], c["who"]]
	var st := travel.stop_near(player.global_position)
	if not st.is_empty():
		var why := travel.refusal(st)
		var head := "%s to %s, %d stuivers" % [st["route"]["name"], st["other"]["name"], st["route"]["fare"]]
		return head + ("  ·  E to board" if why == "" else "\n" + why)
	return ""
