class_name RegionBook
extends RefCounted
## The sketchbook (Tab): one book instead of panels. Its pages:
##  Work    the job in hand, who is asking and where (pin any of them)
##  Notes   what you've studied (F), by kind, with dates and sources, and
##          how much of each kind is still to find
##  Ledger  the purse, reputation, your land and what you've done
##  Map     the region drawn from its layout, where you are, and the pins
## Built with the HUD's style (GameUI cards and labels); filled afresh
## each time it opens.

const PAGES := ["Work", "Notes", "Ledger", "Map"]
const WIDTH := 760.0

var hud: GameUI
var world: Node3D
var root: Control
var _body: VBoxContainer
var _tabs := {}
var page := "Work"
## Called with (world point, name) to pin a place.
var pin_to: Callable


func _init(p_hud: GameUI, p_world: Node3D, parent: Control) -> void:
	hud = p_hud
	world = p_world
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.visible = false
	parent.add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.05, 0.06, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var c := hud.card(center, WIDTH)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	c.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	hud.label("SKETCHBOOK", 11, GameUI.ACCENT, head, true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	head.add_child(gap)
	for p: String in PAGES:
		var b := hud.button(p, head)
		b.toggle_mode = true
		b.pressed.connect(func() -> void: show_page(p))
		_tabs[p] = b
	hud._spacer(head)
	hud.label("Tab to close", 12, Color(GameUI.TEXT, 0.5), head).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hud.rule(v)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(WIDTH - 32, 470)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	scroll.add_child(_body)


func is_open() -> bool:
	return root.visible


func open(p := "") -> void:
	root.visible = true
	show_page(p if p != "" else page)


func close() -> void:
	root.visible = false


func show_page(p: String) -> void:
	page = p
	for k: String in _tabs:
		(_tabs[k] as Button).button_pressed = k == p
	for ch in _body.get_children():
		ch.queue_free()
	match p:
		"Work":
			_work()
		"Notes":
			_notes()
		"Ledger":
			_ledger()
		"Map":
			_map()


func _career() -> Career:
	return world.get("career")


func _head(text: String) -> void:
	hud.label(text.to_upper(), 11, GameUI.ACCENT, _body, true)


func _line(text: String, size := 13, alpha := 0.85, bold := false, italic := false) -> Label:
	return hud.label(text, size, Color(GameUI.TEXT, alpha), _body, bold, italic, WIDTH - 60)


## A line with a Pin button at its end.
func _pinned_line(text: String, at: Vector3, pin_name: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_body.add_child(h)
	var l := hud.label(text, 13, Color(GameUI.TEXT, 0.85), h, false, false, WIDTH - 150)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if at != Vector3.INF:
		var b := hud.button("Pin", h)
		b.pressed.connect(func() -> void:
			pin_to.call(at, pin_name)
			close_and_walk())


## Pinning sends you back out, with the compass showing the way.
func close_and_walk() -> void:
	hud.call("toggle_book")


func _work() -> void:
	var career := _career()
	var work: RegionWork = world.get("work")
	var j := work.active() if work != null else {}
	_head("The job in hand")
	if j.is_empty() and career.job.is_empty():
		_line("None. Clients wait at their doors; the town board is in Zijlmonde's town hall.", 13, 0.7, false, true)
	elif not j.is_empty():
		var def: Dictionary = j["def"]
		_pinned_line("%s, for %s: budget left %s of %s" % [def["what"], def["client"]["name"], GameUI.money(work.budget_left()), GameUI.money(float(def["budget"]))],
			_ground(j["door"]), String(def["client"]["name"]))
		var res := work.judge(j)
		for l: Dictionary in res["lines"]:
			if l["goal"] == "budget" or l["goal"] == "taste":
				continue
			var m := "✓" if l["mark"] == "ok" else ("!" if l["mark"] == "part" else "·")
			_line("   %s %s  %d%%" % [m, hud.call("_goal_name", String(l["goal"])), roundi(float(l["progress"]) * 100.0)], 12, 0.75)
	else:
		var addr: String = career.job.get("address", "")
		var who: Dictionary = career.clients.get(career.job.get("id", ""), {})
		_pinned_line("%s's house%s" % [who.get("name", "A client"), "" if addr == "" else ": go in and work (E at the door)"],
			_door(addr), String(who.get("name", "")))
	_head("Asking in the region")
	var any := false
	if work != null:
		var zones: RegionZones = world.get("zones")
		for id: String in work.jobs:
			var x: Dictionary = work.jobs[id]
			if id in career.done or (not j.is_empty() and j["id"] == id):
				continue
			var def: Dictionary = x["def"]
			var zi := work.zone_of(x)
			var open := zones == null or zones.is_open(zi)
			var why := "" if work.can_take(id) else "  ·  needs reputation %d" % int(def.get("reputation_needed", 0))
			_pinned_line("%s: %s%s%s" % [def["client"]["name"], String(def["what"]).to_lower(), why, "" if open else "  ·  not yet open to you"],
				_ground(x["door"]) if open else Vector3.INF, String(def["client"]["name"]))
			any = true
	for o: Dictionary in career.street_offers():
		var c: Dictionary = o["commission"]
		var sh: Dictionary = o.get("street_house", {})
		var need := float(c.get("need", 0))
		_pinned_line("%s, on the %s: %s%s" % [o["name"], sh.get("street", "canal"), String(c["what"]).to_lower(),
			"" if career.reputation >= need else "  ·  needs reputation %d" % int(need)], _door(String(o["id"])), String(o["name"]))
		any = true
	if not any:
		_line("Nobody for now.", 13, 0.7, false, true)
	_head("In town")
	var th: Dictionary = world.get("town_hall")
	var at := Vector3.INF
	if not th.is_empty():
		at = _ground(th["pos"])
	_pinned_line("The town board, in Zijlmonde's town hall: commissions and houses for sale", at, "Town hall")


func _notes() -> void:
	var career := _career()
	var study: Study = world.get("study_lib")
	var total := 0
	var seen := 0
	for g: Dictionary in study.groups():
		var ids := study.ids_in(g["id"])
		total += ids.size()
		for id: String in ids:
			if career.notes.has(id):
				seen += 1
	_line("%d of %d studied. Look at something and press F: a gable, a mill, a farm, a sluice. Knowing every one of a kind earns reputation; so does studying a client's house or yard before you hand the work in; and in build mode, what you've studied shows where it stands in fashion there and then." % [seen, total], 13, 0.7, false, true)
	for g: Dictionary in study.groups():
		var ids := study.ids_in(g["id"])
		var have := ids.filter(func(id): return career.notes.has(id))
		_head("%s  ·  %d of %d%s" % [g["name"], have.size(), ids.size(), "  ·  all known (+%d reputation)" % int(Career.KNOW_A_KIND) if career.notes.has("known:" + String(g["id"])) else ""])
		if have.is_empty():
			_line(String(g["about"]), 12, 0.55, false, true)
			continue
		for id: String in have:
			var e := study.entry(id)
			var n: Dictionary = career.notes[id]
			_line("%s%s" % [study.names(id), "  ·  " + e["date"] if e["date"] != "" else ""], 14, 0.95, true)
			_line(String(e["note"]), 13, 0.85)
			_line("Seen %s, %d.  Source: %s" % [n.get("where", ""), int(n.get("year", 0)), e["source"]], 11, 0.55, false, true)
		if have.size() < ids.size():
			_line("%d still to find." % (ids.size() - have.size()), 12, 0.5, false, true)


func _ledger() -> void:
	var career := _career()
	var plots: RegionPlots = world.get("plots")
	_head("The year %d" % career.year)
	_line("%s in the purse  ·  reputation %d" % [GameUI.money(career.purse), roundi(career.reputation)], 15, 0.95, true)
	if plots != null:
		_line("%d farmyards of %d yours  ·  works paid so far %s  ·  soil heap %.0f m³" % [plots.owned_count(), plots.plots.size(), GameUI.money(plots.spent), plots.soil])
	var kinds := career.notes.keys().filter(func(k): return String(k).begins_with("known:")).size()
	if kinds > 0:
		_line("Kinds you know in full: %d (reputation +%d)" % [kinds, kinds * int(Career.KNOW_A_KIND)])
	_head("Done")
	if career.history.is_empty():
		_line("Nothing yet.", 13, 0.7, false, true)
	for hst: Dictionary in career.history:
		_line("%d  ·  %s  ·  %s, reputation %+.0f" % [int(hst.get("year", 0)), hst.get("what", ""), GameUI.money(float(hst.get("money", 0))), float(hst.get("reputation", 0))])


func _map() -> void:
	var m := RegionMapView.new()
	m.world = world
	m.custom_minimum_size = Vector2(WIDTH - 40, 460)
	m.pin_to = func(at: Vector3, n: String) -> void:
		pin_to.call(at, n)
		close_and_walk()
	_body.add_child(m)
	_line("Click the map to pin a place; the compass at the top of the screen shows the way. Click the pin to clear it.", 12, 0.6, false, true)


func _ground(p: Vector2) -> Vector3:
	var t: TerrainWorld = world.get("terrain")
	return Vector3(p.x, t.get_height(p.x, p.y), p.y)


func _door(addr: String) -> Vector3:
	var houses: RegionHouses = world.get("houses")
	if addr == "" or houses == null:
		return Vector3.INF
	return houses.door(addr)
