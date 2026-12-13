class_name BuildUI
extends CanvasLayer
## The build-mode interface over the diorama, in the mockup's parchment
## style: the commission card (goals and budget), a style note that teaches
## one true thing about the piece in hand, the catalogue strip, the room's
## readout, and the visit: invite the client and hear what she says.

signal invite_pressed
signal finish_pressed
signal keep_working

const INK := Color(0.2, 0.14, 0.1)
const PARCHMENT := Color(0.95, 0.91, 0.82, 0.95)
const OXBLOOD := Color(0.5, 0.15, 0.1)
const DELFT := Color(0.16, 0.26, 0.55)
const OCHRE := Color(0.7, 0.55, 0.2)
const EDGE := Color(0.42, 0.32, 0.22, 0.9)
const ICON_DIR := "res://assets/icons/"

var room: RoomState
var placer: Placer
var client: Dictionary

var _ui: Control
var _goals: VBoxContainer
var _spent: Label
var _note_card: PanelContainer
var _note_title: Label
var _note_meta: Label
var _note_text: Label
var _note_source: Label
var _note_hint: Label
var _bars := {}
var _cat_row: HBoxContainer
var _tabs: HBoxContainer
var _category := ""
var _mode_btn: Button
var _sel_card: PanelContainer
var _sel_label: Label
var _visit: PanelContainer
var _visit_box: VBoxContainer
var _fonts := {}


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
	_commission()
	_note()
	_readout()
	_strip()
	_selection()
	_visit_card()
	room.changed.connect(refresh)
	placer.picked.connect(_on_picked)
	placer.hint.connect(_on_hint)
	placer.selected.connect(_on_selected)
	_show_category(room.cat.categories()[0])
	refresh()
	_on_picked("")


# -- building blocks --------------------------------------------------------------------

func font(size: int, bold := false, italic := false) -> Font:
	var key := "%s%s" % [bold, italic]
	if _fonts.has(key):
		return _fonts[key]
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Caladea", "Bitstream Charter", "Charter", "Georgia", "Liberation Serif", "FreeSerif", "serif"])
	f.font_weight = 700 if bold else 400
	f.font_italic = italic
	var fb := SystemFont.new()
	fb.font_names = PackedStringArray(["DejaVu Sans", "FreeSerif", "sans-serif"])
	f.fallbacks = [fb]
	_fonts[key] = f
	return f


func card(parent: Control, width := 0.0) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PARCHMENT
	sb.border_color = EDGE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0.15, 0.1, 0.05, 0.25)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(width, 0)
	parent.add_child(p)
	return p


func label(text: String, size: int, color: Color, parent: Control, bold := false, italic := false, wrap_width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(size, bold, italic))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap_width, 0)
	parent.add_child(l)
	return l


func rule(parent: Control) -> void:
	var r := ColorRect.new()
	r.color = Color(0.42, 0.32, 0.22, 0.5)
	r.custom_minimum_size = Vector2(0, 1)
	parent.add_child(r)


func button(text: String, parent: Control, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font(14, primary))
	b.add_theme_font_size_override("font_size", 14)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		var base := OXBLOOD if primary else Color(1.0, 0.98, 0.93)
		sb.bg_color = base.lightened(0.12) if st == "hover" else (base.darkened(0.15) if st == "pressed" else base)
		if st == "disabled":
			sb.bg_color = Color(base, 0.4)
		sb.border_color = OXBLOOD if primary else EDGE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		b.add_theme_stylebox_override(st, sb)
	var fc := PARCHMENT if primary else INK
	b.add_theme_color_override("font_color", fc)
	b.add_theme_color_override("font_hover_color", fc)
	b.add_theme_color_override("font_pressed_color", fc)
	parent.add_child(b)
	return b


func _spacer(parent: Control) -> void:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(s)


static func money(v: float) -> String:
	var n := int(round(v))
	var s := str(absi(n))
	if s.length() > 3:
		s = s.substr(0, s.length() - 3) + "," + s.substr(s.length() - 3)
	return ("−ƒ " if n < 0 else "ƒ ") + s


# -- the cards ---------------------------------------------------------------------------

func _top_bar() -> void:
	var top := card(_ui)
	top.position = Vector2(18, 14)
	var tb := HBoxContainer.new()
	tb.add_theme_constant_override("separation", 18)
	top.add_child(tb)
	label(String(client.get("room", "Voorhuis")).to_upper(), 15, INK, tb, true)
	label("%s  ·  %d" % [client.get("address", ""), int(client.get("year", 1663))], 15, Color(INK, 0.75), tb, false, true)
	label("◆ Furnish", 15, OXBLOOD, tb, true)
	for m in ["Walls", "Floors", "Light"]:
		label(m, 15, Color(INK, 0.35), tb).tooltip_text = "Coming with the renovation tools"
	_mode_btn = button("", tb)
	_mode_btn.pressed.connect(func() -> void:
		placer.grid = not placer.grid
		_update_mode())
	_update_mode()


func _update_mode() -> void:
	_mode_btn.text = "Grid  ·  G" if placer.grid else "Free  ·  G"
	_mode_btn.tooltip_text = "Grid: 25 cm steps and quarter turns. Free: follow the mouse, 15° turns, back up to walls."


func _commission() -> void:
	var brief := card(_ui, 300)
	brief.position = Vector2(18, 70)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	brief.add_child(bv)
	label("COMMISSION", 12, OXBLOOD, bv, true)
	label(client["name"], 20, INK, bv, true)
	label(client.get("about", ""), 13, Color(INK, 0.75), bv, false, true, 268)
	rule(bv)
	label("“%s”" % client["quote"], 14, INK, bv, false, true, 268)
	rule(bv)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", 3)
	bv.add_child(_goals)
	rule(bv)
	var budget := HBoxContainer.new()
	bv.add_child(budget)
	label("Spent", 13, Color(INK, 0.7), budget, false, true)
	_spacer(budget)
	_spent = label("", 14, INK, budget, true)
	var inv := button("Invite the widow to see it", bv, true)
	inv.pressed.connect(func() -> void: invite_pressed.emit())


func _note() -> void:
	_note_card = card(_ui, 312)
	_note_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_note_card.position = Vector2(get_viewport().get_visible_rect().size.x - 330, 70)
	var nv := VBoxContainer.new()
	nv.add_theme_constant_override("separation", 6)
	_note_card.add_child(nv)
	label("STYLE NOTE", 12, DELFT, nv, true)
	_note_title = label("", 19, INK, nv, true)
	_note_meta = label("", 12, Color(INK, 0.7), nv, false, true, 280)
	_note_text = label("", 14, INK, nv, false, false, 280)
	_note_source = label("", 11, Color(INK, 0.6), nv, false, true, 280)
	rule(nv)
	_note_hint = label("", 13, OXBLOOD, nv, false, true, 280)


func _readout() -> void:
	var rd := card(_ui, 232)
	var vs := get_viewport().get_visible_rect().size
	rd.position = Vector2(vs.x - 250, vs.y - 262)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 4)
	rd.add_child(rv)
	for m in [["propriety", "Propriety", DELFT], ["comfort", "Comfort", OXBLOOD], ["light", "Light", OCHRE]]:
		var hb := HBoxContainer.new()
		rv.add_child(hb)
		label(m[1], 13, INK, hb).custom_minimum_size = Vector2(78, 0)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(130, 8)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bgs := StyleBoxFlat.new()
		bgs.bg_color = Color(0.42, 0.32, 0.22, 0.18)
		bgs.set_corner_radius_all(4)
		var fgs := StyleBoxFlat.new()
		fgs.bg_color = m[2]
		fgs.set_corner_radius_all(4)
		bar.add_theme_stylebox_override("background", bgs)
		bar.add_theme_stylebox_override("fill", fgs)
		hb.add_child(bar)
		_bars[m[0]] = bar


func _strip() -> void:
	var vs := get_viewport().get_visible_rect().size
	var strip := card(_ui, vs.x - 36)
	strip.position = Vector2(18, vs.y - 162)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	strip.add_child(sv)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 14)
	sv.add_child(_tabs)
	label("CATALOGUE", 12, OXBLOOD, _tabs, true)
	for c in room.cat.categories():
		var b := LinkButton.new()
		b.text = c
		b.underline = LinkButton.UNDERLINE_MODE_ON_HOVER
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", font(12))
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(_show_category.bind(c))
		b.set_meta("category", c)
		_tabs.add_child(b)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(vs.x - 72, 92)
	sv.add_child(scroll)
	_cat_row = HBoxContainer.new()
	_cat_row.add_theme_constant_override("separation", 10)
	scroll.add_child(_cat_row)


func _show_category(c: String) -> void:
	_category = c
	for t in _tabs.get_children():
		if t is LinkButton:
			var on: bool = t.get_meta("category") == c
			t.add_theme_color_override("font_color", OXBLOOD if on else Color(INK, 0.6))
			t.add_theme_color_override("font_hover_color", OXBLOOD)
	for ch in _cat_row.get_children():
		ch.queue_free()
	for it in room.cat.in_category(c):
		_cat_row.add_child(_item_cell(it))


func _item_cell(it: Dictionary) -> Control:
	var held: bool = placer.held_id == it["id"] and placer.moving_uid < 0
	var cell := Button.new()
	cell.focus_mode = Control.FOCUS_NONE
	cell.custom_minimum_size = Vector2(228, 84)
	for st in ["normal", "hover", "pressed"]:
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.9, 0.93, 0.98, 0.95) if held else (Color(1.0, 1.0, 0.97) if st == "hover" else Color(1.0, 0.98, 0.93, 0.9))
		cs.border_color = DELFT if held else Color(0.42, 0.32, 0.22, 0.35)
		cs.set_border_width_all(2 if held else 1)
		cs.set_corner_radius_all(4)
		cell.add_theme_stylebox_override(st, cs)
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
	for l in [label(it["name"], 14, INK, tv, true), label(it["en"], 11, Color(INK, 0.7), tv, false, true),
			label(String(it["date"]), 11, Color(INK, 0.6), tv), label(money(it["price"]), 13, OXBLOOD, tv)]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
	return cell


func _selection() -> void:
	_sel_card = card(_ui)
	var vs := get_viewport().get_visible_rect().size
	_sel_card.position = Vector2(vs.x * 0.5 - 170, vs.y - 230)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	_sel_card.add_child(hb)
	_sel_label = label("", 14, INK, hb, true)
	button("Move  ·  M", hb).pressed.connect(func() -> void:
		var uid := placer.selected_uid
		placer.select(-1)
		placer.pick_up(uid))
	button("Sell back  ·  X", hb).pressed.connect(func() -> void: placer.sell(placer.selected_uid))
	_sel_card.visible = false


func _visit_card() -> void:
	_visit = card(_ui, 520)
	var vs := get_viewport().get_visible_rect().size
	_visit.position = Vector2(vs.x * 0.5 - 260, 90)
	_visit_box = VBoxContainer.new()
	_visit_box.add_theme_constant_override("separation", 8)
	_visit.add_child(_visit_box)
	_visit.visible = false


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
		label("◆" if done else "◇", 13, DELFT if done else Color(INK, 0.5), row)
		var text: String = g["label"]
		if g["need"] > 0:
			text += "  (%d of %d)" % [mini(g["have"], g["need"]), g["need"]]
		label(text, 14, INK if done else Color(INK, 0.7), row)
	_spent.text = "%s of %s" % [money(room.spent()), money(room.budget)]
	_spent.add_theme_color_override("font_color", OXBLOOD if room.spent() > room.budget * 0.9 else INK)
	for k in _bars:
		(_bars[k] as ProgressBar).value = float(j[k]) * 100.0
	if _category != "":
		_show_category(_category)


func _on_picked(id: String) -> void:
	if _category != "":
		_show_category(_category)
	if id == "":
		_note_title.text = "Furnishing a voorhuis"
		_note_meta.text = "Amsterdam, 1660s"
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


func _on_selected(uid: int) -> void:
	_sel_card.visible = uid >= 0
	if uid >= 0:
		var it := room.item_of(room.get_piece(uid))
		_sel_label.text = "%s  ·  %s" % [it["name"], money(it["price"])]


## The client's visit: what she says, and what it earns.
func show_visit(j: Dictionary) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("THE VISIT", 12, OXBLOOD, _visit_box, true)
	var sat: float = j["satisfaction"]
	var verdict := "She is delighted." if sat > 0.8 else ("She is pleased." if sat > 0.6 else ("She is polite, no more." if sat > 0.4 else "She is not pleased."))
	label(client["name"], 19, INK, _visit_box, true)
	label(verdict, 15, Color(INK, 0.8), _visit_box, false, true)
	rule(_visit_box)
	for r: Dictionary in j["reactions"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_visit_box.add_child(row)
		var tone: String = r["tone"]
		label("+" if tone == "good" else ("−" if tone == "bad" else "·"), 15, DELFT if tone == "good" else (OXBLOOD if tone == "bad" else Color(INK, 0.6)), row, true)
		# Her own words in italics and quotes; the narrator's plain.
		var voice: bool = r.get("voice", false)
		label("“%s”" % r["text"] if voice else r["text"], 14, INK, row, false, voice, 460)
	var missing: Array[String] = []
	for g: Dictionary in j["goals"]:
		if not g["done"]:
			missing.append(String(g["label"]).to_lower() + ("  (%d of %d)" % [g["have"], g["need"]] if g["need"] > 0 else ""))
	if not missing.is_empty():
		rule(_visit_box)
		label("She still misses: " + "; ".join(missing) + ".", 14, OXBLOOD, _visit_box, false, true, 488)
	rule(_visit_box)
	var money_row := HBoxContainer.new()
	_visit_box.add_child(money_row)
	label("Fee  %s     Reputation  %+d" % [money(j["fee"]), int(round(j["reputation"]))], 15, INK, money_row, true)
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
	label("COMMISSION COMPLETE", 12, OXBLOOD, _visit_box, true)
	label("The widow Corsten's voorhuis", 19, INK, _visit_box, true)
	label("She paid %s. Word of the work goes round the Herengracht (reputation %+d)." % [money(fee), int(round(rep))], 14, INK, _visit_box, false, false, 488)
	rule(_visit_box)
	label("Purse  %s     Reputation  %d" % [money(purse), int(round(reputation))], 15, INK, _visit_box, true)
	label("Next: a house of your own to fit out and sell, and tastes that shift town by town. (Phase 3.)", 13, Color(INK, 0.7), _visit_box, false, true, 488)
	_visit.visible = true
