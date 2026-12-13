class_name BuildUI
extends GameUI
## The furnishing interface over the diorama: the commission card (goals and budget), a style note that teaches
## one true thing about the piece in hand, the catalogue strip, the room's
## readout, and the visit: invite the client and hear what she says.

signal invite_pressed
signal finish_pressed
signal keep_working
signal town_pressed

const ICON_DIR := "res://assets/icons/"

var room: RoomState
var placer: Placer
var client: Dictionary

var _ui: Control
var _goals: VBoxContainer
var _spent: Label
var _note_title: Label
var _note_meta: Label
var _note_text: Label
var _note_source: Label
var _note_hint: Label
var _hint_mark: Label
var _bars := {}
var _cat_row: HBoxContainer
var _tabs: HBoxContainer
var _category := ""
var _mode_btn: Button
var _sel_card: PanelContainer
var _sel_label: Label
var _visit: PanelContainer
## Offer a way back to the town board when the job ends.
var to_town := false
var _visit_box: VBoxContainer
var _strip_box: Control
var _right_box: VBoxContainer


func _init(state: RoomState, place: Placer, who: Dictionary) -> void:
	room = state
	placer = place
	client = who
	name = "BuildUI"


func _ready() -> void:
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_top_bar()
	_strip()
	_left()
	_note()
	_selection()
	_visit_card()
	room.changed.connect(refresh)
	placer.picked.connect(_on_picked)
	placer.hint.connect(_on_hint)
	placer.verdict.connect(_on_verdict)
	placer.selected.connect(_on_selected)
	_show_category(room.cat.categories()[0])
	refresh()
	_on_picked("")


# -- the cards ---------------------------------------------------------------------------

func _top_bar() -> void:
	var top := card(_ui)
	top.position = Vector2(18, 14)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 14)
	top.add_child(tb)
	label("FURNISHING", 12, ACCENT, tb, true)
	label(String(client.get("room", "Voorhuis")), 15, TEXT, tb, true)
	label("%s  ·  %d" % [client.get("address", ""), int(client.get("year", 1663))], 15, Color(TEXT, 0.7), tb)
	_mode_btn = button("", tb)
	# How the room stands, always in view.
	for m in [["propriety", "Propriety"], ["comfort", "Comfort"], ["light", "Light"]]:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		tb.add_child(hb)
		label(m[1], 12, Color(TEXT, 0.7), hb).size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(56, 7)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		# Mid grey track and the accent fill read on light and dark panels alike.
		var bgs := StyleBoxFlat.new()
		bgs.bg_color = Color(0.5, 0.52, 0.55, 0.28)
		bgs.set_corner_radius_all(4)
		var fgs := StyleBoxFlat.new()
		fgs.bg_color = ACCENT.lightened(0.1)
		fgs.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bgs)
		bar.add_theme_stylebox_override("fill", fgs)
		hb.add_child(bar)
		_bars[m[0]] = bar
	_mode_btn.pressed.connect(func() -> void:
		placer.grid = not placer.grid
		_update_mode())
	_update_mode()


func _update_mode() -> void:
	_mode_btn.text = "Grid  ·  G" if placer.grid else "Free  ·  G"
	_mode_btn.tooltip_text = "Grid: 25 cm steps and quarter turns. Free: follow the mouse, 15° turns, back up to walls."


func _left() -> void:
	var col := side_column(_ui, Vector2(18, 74), _strip_box)
	var bv := fold_card(col, "Commission", 300, "build_commission")
	label(client["name"], 19, TEXT, bv, true)
	label(client.get("about", ""), 12, Color(TEXT, 0.75), bv, false, true, 268)
	rule(bv)
	label("“%s”" % client["quote"], 13, TEXT, bv, false, true, 268)
	rule(bv)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", 2)
	bv.add_child(_goals)
	rule(bv)
	var budget := HBoxContainer.new()
	bv.add_child(budget)
	label("Spent", 13, Color(TEXT, 0.7), budget)
	_spacer(budget)
	_spent = label("", 14, TEXT, budget, true)
	button("Invite %s to see it" % String(client.get("short", String(client["name"]).split(" ")[0])), bv, true).pressed.connect(
		func() -> void: invite_pressed.emit())


func _note() -> void:
	var box := side_column(_ui, Vector2(-348, 74), _strip_box, true)
	box.custom_minimum_size = Vector2(330, 0)
	_right_box = box
	var hc := card(box, 330)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	hc.add_child(hrow)
	_hint_mark = mark("", hrow)
	_note_hint = label("", 13, TEXT, hrow, false, false, 280)
	var nv := fold_card(box, "Style note", 330, "build_note")
	_note_title = label("", 19, TEXT, nv, true, false, 296)
	_note_meta = label("", 12, Color(TEXT, 0.7), nv, false, false, 296)
	_note_text = label("", 14, TEXT, nv, false, false, 296)
	_note_source = label("", 11, Color(TEXT, 0.6), nv, false, true, 296)


func _strip() -> void:
	var holder := Control.new()
	holder.anchor_top = 1.0
	holder.anchor_bottom = 1.0
	holder.anchor_right = 1.0
	holder.offset_left = 18
	holder.offset_right = -18
	holder.offset_top = -14
	holder.offset_bottom = -14
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(holder)
	var box := VBoxContainer.new()
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.anchor_right = 1.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(box)
	_strip_box = box
	var sv := fold_card(box, "Catalogue", 0, "build_strip")
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 6)
	sv.add_child(_tabs)
	for c in room.cat.categories():
		var b := button(c, _tabs)
		b.toggle_mode = true
		b.set_meta("category", c)
		b.pressed.connect(_show_category.bind(c))
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(0, 92)
	sv.add_child(scroll)
	_cat_row = HBoxContainer.new()
	_cat_row.add_theme_constant_override("separation", 10)
	scroll.add_child(_cat_row)


func _show_category(c: String) -> void:
	_category = c
	for t in _tabs.get_children():
		if t is Button:
			(t as Button).set_pressed_no_signal(t.get_meta("category") == c)
	for ch in _cat_row.get_children():
		ch.queue_free()
	for it in room.cat.in_category(c):
		_item_cell(it)


func _item_cell(it: Dictionary) -> void:
	var cell := Button.new()
	cell.toggle_mode = true
	cell.custom_minimum_size = Vector2(228, 84)
	_cat_row.add_child(cell)
	tile(cell)
	cell.set_pressed_no_signal(placer.held_id == it["id"] and placer.moving_uid < 0)
	cell.pressed.connect(func() -> void:
		if placer.held_id == it["id"] and placer.moving_uid < 0:
			placer.cancel()
		else:
			placer.pick(it["id"]))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.position = Vector2(6, 4)
	cell.add_child(h)
	var ip: String = ICON_DIR + it["id"] + ".png"
	if ResourceLoader.exists(ip):
		var tr := TextureRect.new()
		tr.custom_minimum_size = Vector2(72, 72)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.texture = load(ip)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_child(tr)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", 0)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tv)
	for l in [label(it["name"], 14, TEXT, tv, true), label(it["en"], 11, Color(TEXT, 0.7), tv, false, true),
			label(String(it["date"]), 11, Color(TEXT, 0.6), tv), label(money(it["price"]), 13, ACCENT, tv, true)]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE


func _selection() -> void:
	# Under the hint, in the right column.
	_sel_card = card(_right_box, 330)
	_right_box.move_child(_sel_card, 1)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_sel_card.add_child(hb)
	_sel_label = label("", 14, TEXT, hb, true)
	button("Move  ·  M", hb).pressed.connect(func() -> void:
		var uid := placer.selected_uid
		placer.select(-1)
		placer.pick_up(uid))
	button("Sell back  ·  X", hb).pressed.connect(func() -> void: placer.sell(placer.selected_uid))
	_sel_card.visible = false


func _visit_card() -> void:
	_visit = modal_card(_ui, 540)
	_visit_box = _visit.get_meta("body")


# -- live updates -------------------------------------------------------------------------

## Re-read the room: goals, money, readout.
func refresh() -> void:
	var j := Judge.judge(room, client)
	for c in _goals.get_children():
		c.queue_free()
	for g: Dictionary in j["goals"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		_goals.add_child(row)
		var done: bool = g["done"]
		mark("good" if done else "", row)
		var text: String = g["label"]
		if g["need"] > 0:
			text += "  (%d of %d)" % [mini(g["have"], g["need"]), g["need"]]
		label(text, 14, TEXT if done else Color(TEXT, 0.7), row)
	_spent.text = "%s of %s" % [money(room.spent()), money(room.budget)]
	_spent.add_theme_color_override("font_color", ACCENT if room.spent() > room.budget * 0.9 else TEXT)
	for k in _bars:
		(_bars[k] as ProgressBar).value = float(j[k]) * 100.0
	if _category != "":
		_show_category(_category)


func _on_picked(id: String) -> void:
	if _category != "":
		_show_category(_category)
	if id == "":
		_note_title.text = "Furnishing a voorhuis"
		_note_meta.text = "Zijlmonde, 1660s"
		_note_text.text = "The voorhuis was the front room on the street: where callers waited, business was done and the household showed its standing. Pick a piece from the catalogue to read about it."
		_note_source.text = ""
		_note_hint.text = "Right mouse orbit  ·  wheel zoom  ·  WASD pan  ·  click a piece to select it"
		return
	var it := room.cat.get_item(id)
	_note_title.text = "%s" % it["name"]
	_note_meta.text = "%s  ·  %s  ·  %s" % [it["en"], it["date"], it["materials"]]
	_note_text.text = it["note"]
	var src: Variant = it.get("source", {})
	if src is Dictionary:
		_note_source.text = "Source: %s%s" % [src.get("ref", ""), "  (%s)" % src["confidence"] if src.has("confidence") else ""]
	else:
		_note_source.text = "Source: %s" % str(src)
	_note_hint.text = "Click to place  ·  R turn  ·  G grid/free  ·  Esc put back"


func _on_hint(text: String) -> void:
	if placer.held_id == "":
		return
	_note_hint.text = text if text != "" else "Click to place  ·  R turn  ·  G grid/free  ·  Esc put back"
	_update_mode()


func _on_verdict(state: String) -> void:
	_hint_mark.text = MARK.get(state, "·")
	recolor(_hint_mark, {"good": GOOD, "warn": WARN, "bad": BAD}.get(state, Color(TEXT, 0.4)))


func _on_selected(uid: int) -> void:
	_sel_card.visible = uid >= 0
	if uid >= 0:
		var it := room.item_of(room.get_piece(uid))
		_sel_label.text = "%s  ·  %s" % [it["name"], money(it["price"])]


## The client's visit: what she says, and what it earns.
func show_visit(j: Dictionary) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("THE VISIT", 12, ACCENT, _visit_box, true)
	var sat: float = j["satisfaction"]
	var verdict := "She is delighted." if sat > 0.8 else ("She is pleased." if sat > 0.6 else ("She is polite, no more." if sat > 0.4 else "She is not pleased."))
	label(client["name"], 19, TEXT, _visit_box, true)
	label(verdict, 15, Color(TEXT, 0.8), _visit_box, false, true)
	rule(_visit_box)
	for r: Dictionary in j["reactions"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_visit_box.add_child(row)
		reaction_mark(r, row)
		# Her own words in italics and quotes; the narrator's plain.
		var voice: bool = r.get("voice", false)
		label("“%s”" % r["text"] if voice else r["text"], 14, TEXT, row, false, voice, 460)
	var missing: Array[String] = []
	for g: Dictionary in j["goals"]:
		if not g["done"]:
			missing.append(String(g["label"]).to_lower() + ("  (%d of %d)" % [g["have"], g["need"]] if g["need"] > 0 else ""))
	if not missing.is_empty():
		rule(_visit_box)
		label("She still misses: " + "; ".join(missing) + ".", 14, WARN, _visit_box, false, true, 488)
	rule(_visit_box)
	var money_row := HBoxContainer.new()
	_visit_box.add_child(money_row)
	label("Fee  %s     Reputation  %+d" % [money(j["fee"]), int(round(j["reputation"]))], 15, TEXT, money_row, true)
	_spacer(money_row)
	button("Keep working", money_row).pressed.connect(func() -> void:
		_visit.visible = false
		keep_working.emit())
	button("Hand over the house", money_row, true).pressed.connect(func() -> void: finish_pressed.emit())
	_visit.visible = true


func hide_visit() -> void:
	_visit.visible = false


## The commission is done: what it paid, and where the player stands.
func show_done(fee: float, rep: float, purse: float, reputation: float) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("COMMISSION COMPLETE", 12, ACCENT, _visit_box, true)
	label("The widow Corsten's voorhuis", 19, TEXT, _visit_box, true)
	label("She paid %s. Word of the work goes round the Herenwal (reputation %+d)." % [money(fee), int(round(rep))], 14, TEXT, _visit_box, false, false, 488)
	rule(_visit_box)
	label("Purse  %s     Reputation  %d" % [money(purse), int(round(reputation))], 15, TEXT, _visit_box, true)
	if to_town:
		var row := HBoxContainer.new()
		_visit_box.add_child(row)
		_spacer(row)
		button("Back to the town", row, true).pressed.connect(func() -> void: town_pressed.emit())
	else:
		label("Run the town board (scenes/town_board.tscn) for the whole game: commissions, houses to buy and sell, and taste that moves year by year.", 13, Color(TEXT, 0.7), _visit_box, false, true, 488)
	_visit.visible = true
