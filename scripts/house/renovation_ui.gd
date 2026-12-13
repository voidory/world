class_name RenovationUI
extends ParchmentUI
## The renovation interface over the diorama: the house and storey being
## worked on, the tools, the catalogue of period choices for each tool, a
## style note on whatever is in hand, the rooms of the storey, and what has
## been spent.

signal storey_step(delta: int)
signal outside_toggled
signal mode_changed(mode: String)
## A kind of opening, fixture, finish, use, gable or decoration picked.
signal picked(id: String, key: String)
signal undo_pressed

const TABS := [["walls", "Walls"], ["openings", "Windows & doors"], ["finishes", "Finishes"],
	["rooms", "Rooms"], ["fixtures", "Fixtures"], ["facade", "Facade"]]
const FASHION := {"old": "old-fashioned", "current": "in fashion", "new": "brand new", "future": "ahead of its time",
	"plain": "", "show": "for show"}

var state: RenovationState
var kit: Dictionary
var title := "Warmoesstraat · 1663"
var mode := "walls"
var storey := 0
var exterior := false

var _ui: Control
var _storey_label: Label
var _outside_btn: Button
var _tab_btns := {}
var _undo_btn: Button
var _spent: Label
var _ledger: VBoxContainer
var _rooms: VBoxContainer
var _note_title: Label
var _note_meta: Label
var _note_text: Label
var _note_source: Label
var _hint: Label
var _strip: HBoxContainer
var _strip_title: Label
var _sel_card: PanelContainer
var _sel_label: Label
var _picked_id := ""
## Extra content panel on the left, under the house card (the commission in 2d).
var left_column: VBoxContainer


func _init(s: RenovationState) -> void:
	state = s
	kit = s.kit
	name = "RenovationUI"


func _ready() -> void:
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_top_bar()
	_left()
	_note()
	_strip_card()
	_selection()
	state.changed.connect(refresh)
	set_mode("walls")
	refresh()


func _top_bar() -> void:
	var c := card(_ui)
	c.position = Vector2(18, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	c.add_child(row)
	label("RENOVATIE", 13, OXBLOOD, row, true)
	label(title, 15, INK, row, false, true)
	var down := button("▼", row)
	down.pressed.connect(func(): storey_step.emit(-1))
	_storey_label = label("", 15, INK, row, true)
	_storey_label.custom_minimum_size = Vector2(120, 0)
	_storey_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var up := button("▲", row)
	up.pressed.connect(func(): storey_step.emit(1))
	_outside_btn = button("Outside · F", row)
	_outside_btn.pressed.connect(func(): outside_toggled.emit())
	for t in TABS:
		var b := LinkButton.new()
		b.text = t[1]
		b.underline = LinkButton.UNDERLINE_MODE_NEVER
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_override("font", font(15))
		b.add_theme_font_size_override("font_size", 15)
		var m: String = t[0]
		b.pressed.connect(func(): mode_changed.emit(m))
		row.add_child(b)
		_tab_btns[t[0]] = b
	_undo_btn = button("Undo", row)
	_undo_btn.pressed.connect(func(): undo_pressed.emit())


func _left() -> void:
	left_column = VBoxContainer.new()
	left_column.position = Vector2(18, 74)
	left_column.add_theme_constant_override("separation", 10)
	_ui.add_child(left_column)
	var c := card(left_column, 300)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	c.add_child(v)
	label("THE WORKS", 12, OXBLOOD, v, true)
	_spent = label("", 15, INK, v, true)
	_ledger = VBoxContainer.new()
	v.add_child(_ledger)
	rule(v)
	label("ROOMS ON THIS FLOOR", 12, OXBLOOD, v, true)
	_rooms = VBoxContainer.new()
	v.add_child(_rooms)


func _note() -> void:
	var c := card(_ui, 330)
	c.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	c.position = Vector2(-348, 74)
	c.anchor_left = 1.0
	c.anchor_right = 1.0
	c.offset_left = -348
	c.offset_right = -18
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	label("STYLE NOTE", 12, DELFT, v, true)
	_note_title = label("", 19, INK, v, true, false, 296)
	_note_meta = label("", 12, Color(INK, 0.75), v, false, true, 296)
	_note_text = label("", 14, INK, v, false, false, 296)
	_note_source = label("", 11, Color(INK, 0.6), v, false, true, 296)
	rule(v)
	_hint = label("", 13, OXBLOOD, v, false, true, 296)


func _strip_card() -> void:
	var c := card(_ui)
	c.anchor_top = 1.0
	c.anchor_bottom = 1.0
	c.anchor_right = 1.0
	c.offset_left = 18
	c.offset_right = -18
	c.offset_top = -150
	c.offset_bottom = -14
	var v := VBoxContainer.new()
	c.add_child(v)
	_strip_title = label("", 12, OXBLOOD, v, true)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 92)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 10)
	sc.add_child(_strip)


func _selection() -> void:
	_sel_card = card(_ui, 260)
	_sel_card.anchor_left = 1.0
	_sel_card.anchor_right = 1.0
	_sel_card.anchor_top = 1.0
	_sel_card.anchor_bottom = 1.0
	_sel_card.offset_left = -278
	_sel_card.offset_right = -18
	_sel_card.offset_top = -240
	_sel_card.offset_bottom = -164
	var v := VBoxContainer.new()
	_sel_card.add_child(v)
	_sel_label = label("", 14, INK, v, true, false, 228)
	label("Delete or X to take it out", 12, Color(INK, 0.7), v, false, true)
	_sel_card.visible = false


# ---------------------------------------------------------------------------


func set_mode(m: String) -> void:
	mode = m
	_picked_id = ""
	for k in _tab_btns:
		var b: LinkButton = _tab_btns[k]
		b.add_theme_color_override("font_color", OXBLOOD if k == m else Color(INK, 0.55))
		b.add_theme_font_override("font", font(15, k == m))
	_fill_strip()
	_explain_mode()


func set_storey(s: int, outside: bool) -> void:
	storey = s
	exterior = outside
	_storey_label.text = "Outside" if outside else String(state.house.storeys[s]["name"])
	refresh()


func set_hint(text: String) -> void:
	if text != "":
		_hint.text = text


func show_selection(kind: String, index: int) -> void:
	_sel_card.visible = kind != ""
	if kind == "opening":
		_sel_label.text = state.house.opening_type(state.house.openings[index]).get("en", "")
	elif kind == "fixture":
		_sel_label.text = state.house.fixture_type(state.house.fixtures[index]).get("en", "")


## Show the style note for a thing: kind is a table of the kit.
func show_note(info: Dictionary) -> void:
	var kind: String = info.get("kind", "")
	var id: String = info.get("id", "")
	var t := entry(kind, id)
	if t.is_empty():
		return
	_note_title.text = "%s" % t.get("en", id)
	var meta := []
	if t.has("name") and t["name"] != t.get("en", ""):
		meta.append(t["name"])
	if t.has("date"):
		meta.append(t["date"])
	var fz: String = FASHION.get(t.get("fashion", ""), "")
	if fz != "":
		meta.append(fz)
	if t.has("price"):
		meta.append(money(float(t["price"])))
	elif t.has("price_m2"):
		meta.append("%s per m²" % RenovationState.money(float(t["price_m2"])))
	_note_meta.text = " · ".join(meta)
	_note_text.text = t.get("note", "")
	_note_source.text = t.get("source", "")


## A catalogue entry by kind ("opening", "fixture", "floor", "wall", "use",
## "gable", "decor", "wall_kind").
func entry(kind: String, id: String) -> Dictionary:
	match kind:
		"opening": return kit.get("openings", {}).get(id, {})
		"fixture": return kit.get("fixtures", {}).get(id, {})
		"floor", "wall_finish": return kit.get("finishes", {}).get("floor" if kind == "floor" else "wall", {}).get(id, {})
		"use": return kit.get("uses", {}).get(id, {})
		"gable": return kit.get("gables", {}).get(id, {})
		"decor": return kit.get("decor", {}).get(id, {})
		"wall":
			return {"en": "Brick partition" if id == "brick" else "Timber partition",
				"note": "A brick wall carries a fireplace and keeps fire from spreading; a timber one (boards on studs, plastered) is lighter and cheaper and can stand on any floor." if id == "brick"
					else "Boards on studs, plastered: light, cheap, and quick to put up or take down. No fire may stand against it.",
				"price_m2": float(kit.get("costs", {}).get("wall_brick_m" if id == "brick" else "wall_timber_m", 3)),
				"date": "per metre of wall"}
	return {}


func _explain_mode() -> void:
	var notes := {
		"walls": ["Walls", "The two party walls carry the floor beams and are shared with the neighbours; the street front and the back wall carry the gables. Everything inside can move."],
		"openings": ["Windows and doors", "Light came from the street and the yard only: a deep house is dark in the middle. Where the windows go decides which rooms can be lived in."],
		"finishes": ["Finishes", "Floors and walls by the room: scrubbed tiles where there is water and fire, boards upstairs, marble and gilt leather where callers look."],
		"rooms": ["What each room is for", "Rooms in this house were named by use, and the uses moved during the century: the voorhuis shrank, the best room went upstairs, the kitchen moved to the back."],
		"fixtures": ["Fixtures", "Fireplaces need a brick wall behind them; box beds stand against a wall; a stair needs a way up through the floor above."],
		"facade": ["The facade", "The face the house shows the street. In 1663 the fashion is turning from the cheerful stepped gables of the Renaissance to the calm classical neck gable."],
	}
	var n: Array = notes.get(mode, ["", ""])
	_note_title.text = n[0]
	_note_meta.text = ""
	_note_text.text = n[1]
	_note_source.text = ""


func _fill_strip() -> void:
	for c in _strip.get_children():
		c.queue_free()
	match mode:
		"walls":
			_strip_title.text = "PARTITIONS · drag to build, Shift-drag to take down"
			for k in ["timber", "brick"]:
				_cell("wall", k, "")
		"openings":
			_strip_title.text = "WINDOWS AND DOORS · pick, then click a wall; click one with nothing picked to select it"
			for id in kit.get("openings", {}):
				_cell("opening", id, "")
		"finishes":
			_strip_title.text = "FINISHES · pick, then click a room"
			for id in kit["finishes"]["floor"]:
				_cell("floor", id, "floor")
			for id in kit["finishes"]["wall"]:
				_cell("wall_finish", id, "wall")
		"rooms":
			_strip_title.text = "WHAT A ROOM IS FOR · pick, then click a room"
			for id in kit.get("uses", {}):
				_cell("use", id, "")
		"fixtures":
			_strip_title.text = "FIXTURES · pick, then click; R turns; click one with nothing picked to select it"
			for id in kit.get("fixtures", {}):
				_cell("fixture", id, "")
		"facade":
			_strip_title.text = "THE FACADE · gables and decoration"
			for id in kit.get("gables", {}):
				_cell("gable", id, "gable")
			for id in kit.get("decor", {}):
				_cell("decor", id, "decor")


func _cell(kind: String, id: String, key: String) -> void:
	var t := entry(kind, id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(212, 86)
	b.clip_contents = true
	b.toggle_mode = true
	for st in ["normal", "hover", "pressed"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.98, 0.93) if st == "normal" else (Color(0.98, 0.94, 0.85) if st == "hover" else Color(0.86, 0.9, 0.98))
		sb.border_color = DELFT if st == "pressed" else EDGE
		sb.set_border_width_all(2 if st == "pressed" else 1)
		sb.set_corner_radius_all(4)
		b.add_theme_stylebox_override(st, sb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.position = Vector2(10, 6)
	b.add_child(v)
	for l in [label(t.get("name", t.get("en", id)), 14, INK, v, true), label(t.get("en", ""), 11, Color(INK, 0.75), v, false, true),
			label(_cell_meta(t), 11, Color(INK, 0.75), v), label(_cell_price(t), 12, OXBLOOD, v)]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(_on_cell.bind(kind, id, key, b))
	b.mouse_entered.connect(func(): show_note({"kind": kind, "id": id}))
	_strip.add_child(b)


func _cell_meta(t: Dictionary) -> String:
	var bits := []
	if t.has("date"):
		bits.append(t["date"])
	var fz: String = FASHION.get(t.get("fashion", ""), "")
	if fz != "":
		bits.append(fz)
	return " · ".join(bits)


func _cell_price(t: Dictionary) -> String:
	if t.has("price"):
		return money(float(t["price"]))
	if t.has("price_m2"):
		return "%s / %s" % [RenovationState.money(float(t["price_m2"])), "m" if t.get("date", "") == "per metre of wall" else "m²"]
	return ""


func _on_cell(kind: String, id: String, key: String, b: Button) -> void:
	for c in _strip.get_children():
		if c != b and c is Button:
			(c as Button).button_pressed = false
	_picked_id = id if b.button_pressed else ""
	show_note({"kind": kind, "id": id})
	picked.emit(_picked_id, key if key != "" else kind)


func refresh() -> void:
	_spent.text = "%s spent of %s" % [money(state.spent), money(state.budget)] if state.budget > 0.0 else "%s spent" % money(state.spent)
	for c in _ledger.get_children():
		c.queue_free()
	var n := state.ledger.size()
	for i in range(maxi(0, n - 5), n):
		var e: Dictionary = state.ledger[i]
		label("%s  %s" % [RenovationState.money(float(e["cost"])), e["what"]], 12, Color(INK, 0.8), _ledger, false, false, 268)
	_undo_btn.disabled = not state.can_undo()
	for c in _rooms.get_children():
		c.queue_free()
	if exterior:
		label("Seen from the street.", 13, Color(INK, 0.7), _rooms, false, true)
		return
	var uses: Dictionary = kit.get("uses", {})
	for rm in state.house.rooms(storey):
		var u: Dictionary = uses.get(rm["use"], {})
		label("%s  ·  %.1f m²" % [u.get("en", "Unnamed room"), rm["area"]], 13, INK, _rooms)
