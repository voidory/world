class_name TownBoard
extends GameUI
## The town board between jobs: the year, the purse and reputation, what is
## talked of in each district, the commissions on offer, the houses for
## sale, and the book of past work. Choosing a job opens its scene; the
## job scene comes back here when it is done.

## The job chosen: {kind: "commission"|"spec", id}. Emitted before the
## scene changes (tests listen and stop it with change_scenes = false).
signal job_chosen(kind: String, id: String)

var career: Career
## Set false to stay on the board when a job is chosen (tests, renders).
var change_scenes := true
## Opened over the region (in Zijlmonde's town hall) rather than as its own
## scene: going out closes it, and a region job closes it too; only the
## town's own jobs change scene. Emits closed when it goes.
var overlay := false
signal closed

var _root: Control
var _status: Label
var _talk: VBoxContainer
var _jobs: VBoxContainer
var _book: VBoxContainer
var _message: Label


const HOUSE_ICONS := "res://assets/icons/houses/"
## The backdrop's brightness, for the panels' tone (there is no 3D scene here).
const BACKDROP_LUMA := 0.78


func _ready() -> void:
	name = "TownBoard"
	if career == null:
		career = Career.current if Career.current != null else Career.load_saved()
	Career.current = career
	_backdrop()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var top := card(_root)
	top.position = Vector2(18, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	top.add_child(row)
	label("TOWN", 12, ACCENT, row, true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status = label("", 15, TEXT, row, true)
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button("Out into Zijlmonde", row, true).pressed.connect(out)
	if not overlay:
		button("Start again", row).pressed.connect(_start_again)

	var area := Control.new()
	area.set_anchors_preset(Control.PRESET_FULL_RECT)
	area.offset_left = 18
	area.offset_right = -18
	area.offset_top = 74
	area.offset_bottom = -44
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(area)
	var cols := HBoxContainer.new()
	cols.set_anchors_preset(Control.PRESET_FULL_RECT)
	cols.alignment = BoxContainer.ALIGNMENT_CENTER
	cols.add_theme_constant_override("separation", 14)
	cols.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(cols)
	_talk = _column(cols, "Talk of the town", 330)
	_jobs = _column(cols, "Work on offer", 460)
	_book = _column(cols, "Your book", 300)
	_message = label("", 14, WARN, _root, true, false, 900)
	_message.anchor_top = 1.0
	_message.anchor_bottom = 1.0
	_message.offset_left = 22
	_message.offset_top = -36
	refresh()


## A soft, light sky-to-water wash behind the board, so the panels sit on
## something calm until the island map takes its place.
func _backdrop() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([Color(0.83, 0.87, 0.89), Color(0.78, 0.83, 0.82), Color(0.68, 0.75, 0.72)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var bg := TextureRect.new()
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Over the region, the board catches the mouse and lets the town show
	# through a little.
	bg.mouse_filter = Control.MOUSE_FILTER_STOP if overlay else Control.MOUSE_FILTER_IGNORE
	if overlay:
		bg.modulate.a = 0.93
	add_child(bg)


func luma_behind(_rect: Rect2) -> float:
	return BACKDROP_LUMA


func _column(parent: Control, title: String, width: float) -> VBoxContainer:
	var c := card(parent, width)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	c.add_child(v)
	label(title.to_upper(), 11, ACCENT, v, true)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 6)
	sc.add_child(inner)
	return inner


func refresh() -> void:
	_status.text = "%d     Purse  %s     Reputation  %d" % [career.year, money(career.purse), int(round(career.reputation))]
	for box in [_talk, _jobs, _book]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	_fill_talk()
	_fill_jobs()
	_fill_book()


## What is in fashion at the leading edge (the Herenwal), then each
## district: how far behind it is and what its buyers care about.
func _fill_talk() -> void:
	var t := career.taste
	var lead := "herenwal"
	var y := career.district_year(lead)
	label("In fashion on the %s" % t.district(lead)["name"], 14, TEXT, _talk, true)
	for g in ["gable", "window", "fireplace", "wall"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_talk.add_child(row)
		label("·", 13, ACCENT, row, true)
		label(Taste._name(career.kit, g, t.best(g, y)), 13, TEXT, row, false, false, 270)
	var lines: Array[String] = []
	for x: Dictionary in t.talk(lead, career.year, career.nudge(lead), career.kit):
		if x["standing"] in ["new and coming in", "going out"]:
			lines.append("%s %s" % [String(x["name"]).to_lower(), "coming in" if x["standing"] == "new and coming in" else "going out"])
	if not lines.is_empty():
		lines[0] = lines[0].substr(0, 1).to_upper() + lines[0].substr(1)
		label("; ".join(lines.slice(0, 4)) + ".", 12, Color(TEXT, 0.75), _talk, false, true, 290)
	var town := ""
	for id in t.district_ids():
		var d := t.district(id)
		if d["town"] != town:
			town = d["town"]
			rule(_talk)
			label(String(t.town(town)["name"]), 16, TEXT, _talk, true)
		var head := HBoxContainer.new()
		_talk.add_child(head)
		label(String(d["name"]), 14, TEXT, head, true)
		_spacer(head)
		var lag := career.year - roundi(career.district_year(id))
		label("in step" if lag <= 0 else "%d yrs behind" % lag, 12, Color(TEXT, 0.6), head)
		label("Buyers want %s." % _cares(d.get("prefs", {})), 12, Color(TEXT, 0.78), _talk, false, false, 290)


## What a district's buyers care about, from its preferences.
static func _cares(p: Dictionary) -> String:
	var out: Array[String] = []
	if float(p.get("fashion", 0.5)) >= 0.7:
		out.append("the newest fashion")
	if float(p.get("show", 0.3)) >= 0.5:
		out.append("something to show")
	if float(p.get("norm", 0.5)) >= 0.7:
		out.append("a house laid out the usual way")
	if float(p.get("fashion", 0.5)) <= 0.35:
		out.append("comfort before fashion")
	if out.is_empty():
		out.append("a sound house in reasonable taste")
	if out.size() == 1:
		return out[0]
	return ", ".join(out.slice(0, out.size() - 1)) + " and " + out[-1]


## Two initials from a name, skipping lowercase words ("the widow", "van").
static func initials(n: String) -> String:
	var caps: Array[String] = []
	for w in n.split(" ", false):
		if w.substr(0, 1) != w.substr(0, 1).to_lower():
			caps.append(w.substr(0, 1))
	if caps.is_empty():
		return n.substr(0, 1).to_upper()
	return caps[0] + (caps[-1] if caps.size() > 1 else "")


func _badge(text: String, parent: Control) -> void:
	var b := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(ACCENT, 0.2)
	sb.set_corner_radius_all(20)
	b.add_theme_stylebox_override("panel", sb)
	b.custom_minimum_size = Vector2(40, 40)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	parent.add_child(b)
	var l := label(text, 14, ACCENT, b, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _picture(path: String, parent: Control) -> void:
	var p := HOUSE_ICONS + path.get_file().get_basename() + ".png"
	var tr := TextureRect.new()
	tr.custom_minimum_size = Vector2(112, 84)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if ResourceLoader.exists(p):
		tr.texture = load(p)
	parent.add_child(tr)


func _fill_jobs() -> void:
	if not career.job.is_empty():
		label("In hand", 15, TEXT, _jobs, true)
		var what := "A commission" if career.job["kind"] == "commission" else String(career.market.listing(career.job.get("listing", "")).get("title", "A house"))
		if career.job["kind"] == "commission":
			var who: Dictionary = career.clients.get(career.job.get("id", ""), {})
			var cm: Dictionary = who.get("commission", {})
			if not who.is_empty():
				what = "%s, for %s (%s)" % [cm.get("what", "A commission"), who.get("name", ""), who.get("address", "")]
		if career.job["kind"] == "garden":
			var gd: Dictionary = career.gardens.get(career.job["id"], {})
			what = "%s, for %s: out in the country (%s)" % [gd.get("what", "A garden"), gd.get("client", {}).get("name", ""), gd.get("client", {}).get("address", "")]
		label(what, 13, TEXT, _jobs, false, true, 400)
		button("Back to work", _jobs, true).pressed.connect(_resume)
		return
	label("Commissions", 15, TEXT, _jobs, true)
	var cs := career.commissions()
	if cs.is_empty():
		label("No one is asking for you just now.", 13, Color(TEXT, 0.7), _jobs, false, true)
	for c: Dictionary in cs:
		var who: Dictionary = c["client"]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_jobs.add_child(row)
		_badge(initials(String(who.get("name", "?"))), row)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		label(String(who.get("name", "")), 14, TEXT, v, true)
		label(String(c["what"]), 12, Color(TEXT, 0.8), v, false, false, 250)
		label(String(who.get("address", "")), 12, Color(TEXT, 0.6), v)
		var id: String = c["id"]
		var tb := button("Take it", row, true)
		tb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tb.pressed.connect(func() -> void: take(id))
		if c.get("locked", false):
			tb.disabled = true
			tb.text = "Needs rep. %d" % int(c["need"])
			tb.tooltip_text = "They'll send for a designer of reputation %d" % int(c["need"])
	rule(_jobs)
	label("Houses for sale", 15, TEXT, _jobs, true)
	label("Bought on credit from %s at %d%% a year." % [career.market.lender(), roundi(career.market.interest_rate() * 100.0)], 12, Color(TEXT, 0.65), _jobs, false, true, 400)
	for l: Dictionary in career.listings():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		_jobs.add_child(row)
		_picture(String(l["house"]), row)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(v)
		label(String(l["title"]), 14, TEXT, v, true, false, 290)
		label(String(l["pitch"]), 12, Color(TEXT, 0.78), v, false, false, 290)
		var id: String = l["id"]
		var b := button("Buy · %s" % money(l["price"]), v)
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		b.disabled = l["locked"]
		if l["locked"]:
			b.tooltip_text = "Buyers there want a designer of reputation %d" % int(l["need"])
			b.text = "%s · needs rep. %d" % [money(l["price"]), int(l["need"])]
		b.pressed.connect(func() -> void: buy(id))


func _fill_book() -> void:
	if career.history.is_empty():
		label("Nothing yet. The first job makes the name.", 13, Color(TEXT, 0.7), _book, false, true, 260)
	for h: Dictionary in career.history:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_book.add_child(row)
		label(str(int(h["year"])), 13, Color(TEXT, 0.6), row, true).size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0)
		row.add_child(v)
		label(String(h["what"]), 13, TEXT, v, false, false, 220)
		label("%s  ·  reputation %+d" % [money(float(h["money"])), int(round(float(h["reputation"])))], 12, Color(TEXT, 0.6), v)


func take(id: String) -> void:
	var j := career.take_commission(id)
	if j.is_empty():
		return
	career.save()
	_go("commission", id, j["scene"])


func buy(id: String) -> void:
	var why := career.buy(id)
	if why != "":
		_message.text = why
		return
	career.save()
	_go("spec", id, Career.RENOVATION)


func _resume() -> void:
	var j := career.job
	_go(j["kind"], j.get("id", j.get("listing", "")), j.get("scene", Career.RENOVATION))


func _go(kind: String, id: String, scene: String) -> void:
	job_chosen.emit(kind, id)
	if overlay and scene == Career.REGION:
		_close()
	elif change_scenes:
		get_tree().change_scene_to_file(scene)


## Back out into the region, at the town hall's door.
func out() -> void:
	career.save()
	job_chosen.emit("region", "")
	if overlay:
		_close()
	elif change_scenes:
		get_tree().change_scene_to_file(Career.REGION)


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if overlay and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		out()


func _start_again() -> void:
	var path := career.save_path
	career = Career.new()
	career.save_path = path
	Career.current = career
	career.save()
	_message.text = ""
	refresh()
