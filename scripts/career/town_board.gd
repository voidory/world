class_name TownBoard
extends ParchmentUI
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

var _root: Control
var _status: Label
var _talk: VBoxContainer
var _jobs: VBoxContainer
var _book: VBoxContainer
var _message: Label


func _ready() -> void:
	name = "TownBoard"
	if career == null:
		career = Career.current if Career.current != null else Career.load_saved()
	Career.current = career
	var bg := ColorRect.new()
	bg.color = Color(0.36, 0.42, 0.44)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var top := card(_root)
	top.position = Vector2(18, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	top.add_child(row)
	label("DE STAD", 13, OXBLOOD, row, true)
	_status = label("", 15, INK, row)
	button("Start again", row).pressed.connect(_start_again)

	var cols := HBoxContainer.new()
	cols.position = Vector2(18, 74)
	cols.add_theme_constant_override("separation", 14)
	_root.add_child(cols)
	_talk = _column(cols, "TALK OF THE TOWN", 330)
	_jobs = _column(cols, "WORK ON OFFER", 420)
	_book = _column(cols, "YOUR BOOK", 300)
	_message = label("", 14, OXBLOOD, _root, false, true, 700)
	_message.position = Vector2(18, 40)
	_message.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_message.offset_top = -40
	refresh()


func _column(parent: Control, title: String, width: float) -> VBoxContainer:
	var c := card(parent, width)
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	label(title, 12, OXBLOOD, v, true)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 6)
	v.add_child(inner)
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
	var wanted: Array[String] = []
	for g in ["gable", "window", "fireplace", "wall"]:
		wanted.append(Taste._name(career.kit, g, t.best(g, y)).to_lower())
	label("In fashion: " + ", ".join(wanted) + ".", 13, INK, _talk, false, false, 300)
	var lines: Array[String] = []
	for x: Dictionary in t.talk(lead, career.year, career.nudge(lead), career.kit):
		if x["standing"] in ["new and coming in", "going out"]:
			lines.append("%s %s" % [String(x["name"]).to_lower(), "coming in" if x["standing"] == "new and coming in" else "going out"])
	if not lines.is_empty():
		lines[0] = lines[0].substr(0, 1).to_upper() + lines[0].substr(1)
		label("; ".join(lines.slice(0, 4)) + ".", 12, Color(INK, 0.8), _talk, false, true, 300)
	var town := ""
	for id in t.district_ids():
		var d := t.district(id)
		if d["town"] != town:
			town = d["town"]
			rule(_talk)
			label(String(t.town(town)["name"]), 17, INK, _talk, true)
		label(String(d["name"]), 14, INK, _talk, true)
		var lag := career.year - roundi(career.district_year(id))
		var when := "Follows the fashion as it comes." if lag <= 0 else "About %d years behind the Herenwal." % lag
		label("%s Buyers want %s." % [when, _cares(d.get("prefs", {}))], 12, Color(INK, 0.8), _talk, false, true, 300)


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


func _fill_jobs() -> void:
	if not career.job.is_empty():
		label("In hand", 15, INK, _jobs, true)
		var what := "A commission" if career.job["kind"] == "commission" else String(career.market.listing(career.job["listing"]).get("title", "A house"))
		label(what, 13, INK, _jobs, false, true, 390)
		button("Back to work", _jobs, true).pressed.connect(_resume)
		return
	label("Commissions", 15, INK, _jobs, true)
	var cs := career.commissions()
	if cs.is_empty():
		label("No one is asking for you just now.", 13, Color(INK, 0.7), _jobs, false, true)
	for c: Dictionary in cs:
		var who: Dictionary = c["client"]
		var row := HBoxContainer.new()
		_jobs.add_child(row)
		var v := VBoxContainer.new()
		row.add_child(v)
		label(String(who.get("name", "")), 14, INK, v, true)
		label("%s. %s" % [c["what"], who.get("address", "")], 12, Color(INK, 0.8), v, false, true, 300)
		_spacer(row)
		var id: String = c["id"]
		var tb := button("Take it", row)
		tb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		tb.pressed.connect(func() -> void: take(id))
	rule(_jobs)
	label("Houses for sale", 15, INK, _jobs, true)
	label("Bought on credit from %s at %d%% a year." % [career.market.lender(), roundi(career.market.interest_rate() * 100.0)], 12, Color(INK, 0.7), _jobs, false, true, 390)
	for l: Dictionary in career.listings():
		var row := HBoxContainer.new()
		_jobs.add_child(row)
		var v := VBoxContainer.new()
		row.add_child(v)
		label(String(l["title"]), 14, INK, v, true, false, 300)
		label(String(l["pitch"]), 12, Color(INK, 0.8), v, false, true, 300)
		_spacer(row)
		var id: String = l["id"]
		var b := button("Buy · %s" % money(l["price"]), row)
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		b.disabled = l["locked"]
		if l["locked"]:
			b.tooltip_text = "Buyers there want a designer of reputation %d" % int(l["need"])
			b.text = "%s · rep. %d" % [money(l["price"]), int(l["need"])]
		b.pressed.connect(func() -> void: buy(id))


func _fill_book() -> void:
	if career.history.is_empty():
		label("Nothing yet. The first job makes the name.", 13, Color(INK, 0.7), _book, false, true, 270)
	for h: Dictionary in career.history:
		label("%d  %s" % [int(h["year"]), h["what"]], 13, INK, _book, false, false, 270)
		label("%s   reputation %+d" % [money(float(h["money"])), int(round(float(h["reputation"])))], 12, Color(INK, 0.7), _book)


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
	if change_scenes:
		get_tree().change_scene_to_file(scene)


func _start_again() -> void:
	var path := career.save_path
	career = Career.new()
	career.save_path = path
	Career.current = career
	career.save()
	_message.text = ""
	refresh()
