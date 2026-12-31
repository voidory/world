class_name RenovationUI
extends GameUI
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
signal plan_toggled
signal invite_pressed
signal finish_pressed
signal keep_working
## Spec house: show it to buyers, sell to the i-th, wait a season, go back to the board.
signal buyers_pressed
signal sell_pressed(i: int)
signal wait_pressed
signal town_pressed

const TABS := [["walls", "Walls"], ["openings", "Windows & doors"], ["finishes", "Finishes"],
	["rooms", "Rooms"], ["fixtures", "Fixtures"], ["facade", "Facade"], ["furnish", "Furnish"]]
const FASHION := {"old": "old-fashioned", "current": "in fashion", "new": "brand new", "future": "ahead of its time",
	"plain": "", "show": "for show"}

var state: RenovationState
var kit: Dictionary
## The furniture catalogue, for the furnish tab (set before adding the UI).
var cat: Catalogue
## What the furniture has cost so far (kept by the scene).
var furnishing_spent := 0.0
var title := "Oude Kade · 1663"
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
var _hint_mark: Label
var _strip: HBoxContainer
var _strip_title: Label
var _sel_card: PanelContainer
var _sel_label: Label
var _picked_id := ""
## Extra content panel on the left, under the house card (the commission in 2d).
var left_column: VBoxContainer
## The client, when there is a commission; empty otherwise.
var client: Dictionary = {}
## Where a gable, window or ornament stands in fashion here and now, if
## you've studied one (Career.notes): (kind, id) -> "here in 1667, going
## out"; "?" if not studied yet; "" for things fashion doesn't touch.
var standing: Callable
## Whether you'd studied the house before handing it in (READ_THE_PLACE).
var read_first := false
var _goals: VBoxContainer
var _plan_btn: Button
var _visit: PanelContainer
var _visit_box: VBoxContainer
var _strip_box: Control
var _right_box: VBoxContainer
## A spec house being worked on: {title, street, year, pitch, price, district,
## lender, rate}; empty for a commission. Set before adding the UI.
var spec: Dictionary = {}
## The taste timeline and year to judge by (a career's); null for the defaults.
var judge_taste: Taste
var judge_year := -1.0
## Offer a way back to the town board when a job ends.
var to_town := false
## What that way back says (in the region: out onto the street).
var town_label := "Back to the town"


func _init(s: RenovationState, who: Dictionary = {}) -> void:
	state = s
	kit = s.kit
	client = who
	if not who.is_empty():
		title = "%s · %d" % [String(who.get("address", "")).split(",")[0], int(who.get("year", 1663))]
	name = "RenovationUI"


func _ready() -> void:
	if not spec.is_empty():
		title = "%s · %d" % [spec.get("street", ""), int(spec.get("year", 1663))]
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ui)
	_top_bar()
	_strip_card()
	_left()
	_note()
	_selection()
	_visit_card()
	state.changed.connect(refresh)
	set_mode("walls")
	refresh()


func _top_bar() -> void:
	var c := card(_ui)
	c.position = Vector2(18, 14)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	c.add_child(row)
	label("RENOVATION", 12, ACCENT, row, true)
	label(title, 15, TEXT, row)
	var down := button("▼", row)
	down.pressed.connect(func(): storey_step.emit(-1))
	_storey_label = label("", 15, TEXT, row, true)
	_storey_label.custom_minimum_size = Vector2(120, 0)
	_storey_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var up := button("▲", row)
	up.pressed.connect(func(): storey_step.emit(1))
	_outside_btn = button("Outside · F", row)
	_outside_btn.pressed.connect(func(): outside_toggled.emit())
	_plan_btn = button("Plan · P", row)
	_plan_btn.toggle_mode = true
	_plan_btn.button_pressed = true
	_plan_btn.tooltip_text = "Show how a house of the 1660s was usually laid out: a guide to follow or to break."
	_plan_btn.pressed.connect(func(): plan_toggled.emit())
	_undo_btn = button("Undo", row)
	_undo_btn.pressed.connect(func(): undo_pressed.emit())


func _left() -> void:
	left_column = side_column(_ui, Vector2(18, 74), _strip_box)
	if not client.is_empty():
		_commission()
	elif not spec.is_empty():
		_spec_card()
	var v := fold_card(left_column, "The works", 300, "reno_works")
	_spent = label("", 15, TEXT, v, true)
	_ledger = VBoxContainer.new()
	v.add_child(_ledger)
	var r := fold_card(left_column, "Rooms on this floor", 300, "reno_rooms")
	_rooms = VBoxContainer.new()
	r.add_child(_rooms)


## The merchant's brief: who he is, what he wants, how it stands.
func _commission() -> void:
	var v := fold_card(left_column, "Commission", 300, "reno_commission")
	label(client["name"], 19, TEXT, v, true)
	label(client.get("about", ""), 12, Color(TEXT, 0.75), v, false, true, 268)
	rule(v)
	label("“%s”" % client["quote"], 13, TEXT, v, false, true, 268)
	rule(v)
	_goals = VBoxContainer.new()
	_goals.add_theme_constant_override("separation", 2)
	v.add_child(_goals)
	button("Invite %s to see it" % String(client.get("short", String(client["name"]).split(" ")[0])), v, true).pressed.connect(
		func() -> void: invite_pressed.emit())


## The spec house: what it is, what it cost, and the door to the buyers.
func _spec_card() -> void:
	var v := fold_card(left_column, "Your house, to sell", 300, "reno_spec")
	label(spec["title"], 17, TEXT, v, true, false, 268)
	label(spec.get("pitch", ""), 12, Color(TEXT, 0.75), v, false, true, 268)
	rule(v)
	label("Bought for %s on credit from %s, at %d%% a year. Spec houses sell unfurnished." % [money(spec["price"]), spec["lender"], roundi(float(spec["rate"]) * 100.0)], 12, TEXT, v, false, false, 268)
	button("Show it to buyers", v, true).pressed.connect(func() -> void: buyers_pressed.emit())


func set_plan_shown(on: bool) -> void:
	_plan_btn.set_pressed_no_signal(on)


func _note() -> void:
	var box := side_column(_ui, Vector2(-348, 74), _strip_box, true)
	box.custom_minimum_size = Vector2(330, 0)
	_right_box = box
	# What the thing in hand would do: always in view, with its mark.
	var hc := card(box, 330)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	hc.add_child(hrow)
	_hint_mark = mark("", hrow)
	_hint = label("", 13, TEXT, hrow, false, false, 280)
	var v := fold_card(box, "Style note", 330, "reno_note")
	_note_title = label("", 19, TEXT, v, true, false, 296)
	_note_meta = label("", 12, Color(TEXT, 0.7), v, false, false, 296)
	_note_text = label("", 14, TEXT, v, false, false, 296)
	_note_source = label("", 11, Color(TEXT, 0.6), v, false, true, 296)


func _strip_card() -> void:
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
	# The catalogue sits on the bottom edge and folds down to its title.
	var box := VBoxContainer.new()
	box.anchor_top = 1.0
	box.anchor_bottom = 1.0
	box.anchor_right = 1.0
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_END
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(box)
	_strip_box = box
	var v := fold_card(box, "Catalogue", 0, "reno_strip")
	# What to work on: the tabs choose what the catalogue below offers.
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	v.add_child(tabs)
	for t in TABS:
		if t[0] == "furnish" and not spec.is_empty():
			continue
		var b := button(t[1], tabs)
		b.toggle_mode = true
		var m: String = t[0]
		b.pressed.connect(func(): mode_changed.emit(m))
		_tab_btns[t[0]] = b
	_strip_title = label("", 12, Color(TEXT, 0.7), v)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 92)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	_strip = HBoxContainer.new()
	_strip.add_theme_constant_override("separation", 10)
	sc.add_child(_strip)


func _selection() -> void:
	# Under the hint, in the right column.
	_sel_card = card(_right_box, 330)
	_right_box.move_child(_sel_card, 1)
	var v := VBoxContainer.new()
	_sel_card.add_child(v)
	_sel_label = label("", 14, TEXT, v, true, false, 228)
	label("Delete or X to take it out", 12, Color(TEXT, 0.7), v, false, true)
	_sel_card.visible = false


# ---------------------------------------------------------------------------


func set_mode(m: String) -> void:
	mode = m
	_picked_id = ""
	for k in _tab_btns:
		(_tab_btns[k] as Button).set_pressed_no_signal(k == m)
	_fill_strip()
	_explain_mode()


func set_storey(s: int, outside: bool) -> void:
	storey = s
	exterior = outside
	_storey_label.text = "Outside" if outside else storey_name(s)
	refresh()


## A storey in plain English (the house data keeps the Dutch names).
func storey_name(s: int) -> String:
	if s == state.house.attic():
		return "Attic"
	return ["Ground floor", "First floor", "Second floor", "Third floor"][mini(s, 3)]


func set_hint(text: String) -> void:
	if text != "":
		_hint.text = text


## good, warn (allowed but unusual), bad (impossible), or "" for plain info.
func set_verdict(state_id: String) -> void:
	_hint_mark.text = MARK.get(state_id, "·")
	recolor(_hint_mark, {"good": GOOD, "warn": WARN, "bad": BAD}.get(state_id, Color(TEXT, 0.5)))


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
	var fz: String = _fashion_words(t, kind, id)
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
		"piece": return cat.get_item(id) if cat else {}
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
		"furnish": ["Furnishing", "Click a room to furnish it, then pick a piece and place it: the same rules as the widow's voorhuis, in any rectangular room of the house. Furniture is bought for the client and is not part of the building works."],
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
		"furnish":
			_strip_title.text = "FURNISHING · click a room, then pick and place; R turns, G grid or free, X sells back"
			if cat:
				for it in cat.items:
					_cell("piece", it["id"], "piece")
		"facade":
			_strip_title.text = "THE FACADE · gables and decoration"
			for id in kit.get("gables", {}):
				_cell("gable", id, "gable")
			for id in kit.get("decor", {}):
				_cell("decor", id, "decor")


func _cell(kind: String, id: String, key: String) -> void:
	var t := entry(kind, id)
	var b := Button.new()
	b.custom_minimum_size = Vector2(212, 86)
	b.clip_contents = true
	b.toggle_mode = true
	tile(b)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.position = Vector2(6, 6)
	row.add_theme_constant_override("separation", 6)
	b.add_child(row)
	var tex := icon_for(kind, id)
	if tex:
		b.custom_minimum_size = Vector2(262, 86)
		var tr := TextureRect.new()
		tr.texture = tex
		tr.custom_minimum_size = Vector2(74, 74)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(tr)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	row.add_child(v)
	for l in [label(t.get("name", t.get("en", id)), 14, TEXT, v, true), label(t.get("en", ""), 11, Color(TEXT, 0.75), v, false, true),
			label(_cell_meta(t, kind, id), 11, Color(TEXT, 0.75), v), label(_cell_price(t), 12, ACCENT, v)]:
		(l as Label).mouse_filter = Control.MOUSE_FILTER_IGNORE
		# Long names end in an ellipsis inside the tile; the style note has them whole.
		(l as Label).custom_minimum_size.x = 170.0 if tex else 240.0
		(l as Label).clip_text = true
		(l as Label).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.tooltip_text = String(t.get("name", t.get("en", id)))
	b.pressed.connect(_on_cell.bind(kind, id, key, b))
	b.mouse_entered.connect(func(): show_note({"kind": kind, "id": id}))
	_strip.add_child(b)


## The picture of a catalogue choice: the furniture's own icon, or the
## renovation kit's (rendered by tools/kit_icons.gd); null if there is none.
static func icon_for(kind: String, id: String) -> Texture2D:
	var path := "res://assets/icons/%s.png" % id if kind == "piece" else "res://assets/icons/kit/%s_%s.png" % [kind, id]
	if ResourceLoader.exists(path):
		return load(path)
	return null


## The fashion of a thing: where it stands here and now if you've studied
## one, else the catalogue's general word and a nudge to go and look.
func _fashion_words(t: Dictionary, kind: String, id: String) -> String:
	var gen: String = FASHION.get(t.get("fashion", ""), "")
	var live: String = standing.call(kind, id) if standing.is_valid() else ""
	if live == "?":
		return (gen + " (study one in town to know where it stands here now)").strip_edges()
	return live if live != "" else gen


func _cell_meta(t: Dictionary, kind := "", id := "") -> String:
	var bits := []
	if t.has("date"):
		bits.append(t["date"])
	var fz: String = _fashion_words(t, kind, id) if kind != "" else FASHION.get(t.get("fashion", ""), "")
	if fz.contains("(study"):
		fz = fz.get_slice(" (", 0) + " · ?"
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
	if _goals != null:
		for c in _goals.get_children():
			c.queue_free()
		var j := RenovationJudge.judge(state.house, client, state.spent, judge_taste, judge_year)
		for g: Dictionary in j["goals"]:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			_goals.add_child(row)
			var done: bool = g["done"]
			mark("good" if done else "", row)
			label(g["label"], 13, TEXT if done else Color(TEXT, 0.7), row, false, false, 250)
	_spent.text = "%s spent of %s" % [money(state.spent), money(state.budget)] if state.budget > 0.0 else "%s spent" % money(state.spent)
	if furnishing_spent > 0.0:
		_spent.text += "\nand %s on furniture" % money(furnishing_spent)
	for c in _ledger.get_children():
		c.queue_free()
	var n := state.ledger.size()
	for i in range(maxi(0, n - 5), n):
		var e: Dictionary = state.ledger[i]
		label("%s  %s" % [RenovationState.money(float(e["cost"])), e["what"]], 12, Color(TEXT, 0.8), _ledger, false, false, 268)
	_undo_btn.disabled = not state.can_undo()
	for c in _rooms.get_children():
		c.queue_free()
	if exterior:
		label("Seen from the street.", 13, Color(TEXT, 0.7), _rooms, false, true)
		return
	var uses: Dictionary = kit.get("uses", {})
	for rm in state.house.rooms(storey):
		var u: Dictionary = uses.get(rm["use"], {})
		label("%s  ·  %.1f m²" % [u.get("en", "Unnamed room"), rm["area"]], 13, TEXT, _rooms)


# -- the visit ----------------------------------------------------------------------------

func _visit_card() -> void:
	_visit = modal_card(_ui, 560)
	_visit_box = _visit.get_meta("body")


func hide_visit() -> void:
	_visit.visible = false


func visit_shown() -> bool:
	return _visit.visible


## The client walks through: what he says, what is still missing, what it earns.
func show_visit(j: Dictionary) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("THE VISIT", 12, ACCENT, _visit_box, true)
	var sat: float = j["satisfaction"]
	var verdict := "He is delighted." if sat > 0.8 else ("He is pleased." if sat > 0.6 else ("He is polite, no more." if sat > 0.4 else "He is not pleased."))
	label(client["name"], 19, TEXT, _visit_box, true)
	label(verdict, 15, Color(TEXT, 0.8), _visit_box, false, true)
	rule(_visit_box)
	for r: Dictionary in j["reactions"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_visit_box.add_child(row)
		reaction_mark(r, row)
		var voice: bool = r.get("voice", false)
		label("“%s”" % r["text"] if voice else r["text"], 14, TEXT, row, false, voice, 480)
	var missing: Array[String] = []
	for g: Dictionary in j["goals"]:
		if not g["done"]:
			missing.append(String(g["label"]).to_lower())
	if not missing.is_empty():
		rule(_visit_box)
		label("Still wanting: " + "; ".join(missing) + ".", 14, WARN, _visit_box, false, false, 508)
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


## The commission is done.
func show_done(fee: float, rep: float, purse: float, reputation: float) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("COMMISSION COMPLETE", 12, ACCENT, _visit_box, true)
	label("%s's house in the %s" % [client["name"], String(client.get("address", "")).split(",")[0]], 19, TEXT, _visit_box, true)
	label("%s paid %s. Word of the work goes round the exchange (reputation %+d)." % [String(client.get("name", "The client")).split(" ")[0], money(fee), int(round(rep))], 14, TEXT, _visit_box, false, false, 508)
	if read_first:
		label("You'd studied the house before you began, and it showed: reputation +%d of that." % int(Career.READ_THE_PLACE), 13, Color(TEXT, 0.75), _visit_box, false, true, 508)
	rule(_visit_box)
	label("Purse  %s     Reputation  %d" % [money(purse), int(round(reputation))], 15, TEXT, _visit_box, true)
	_town_button()
	_visit.visible = true


func _town_button() -> void:
	if to_town:
		var row := HBoxContainer.new()
		_visit_box.add_child(row)
		_spacer(row)
		button(town_label, row, true).pressed.connect(func() -> void: town_pressed.emit())


# -- the viewing (spec houses) -----------------------------------------------------------

## Buyers walk through: each says a little and makes an offer.
func show_viewing(offers: Array, debt: float, year: int, seasons: int) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("THE VIEWING · %d%s" % [year, "" if seasons == 0 else (", %d season%s later" % [seasons, "" if seasons == 1 else "s"])], 12, ACCENT, _visit_box, true)
	if offers.is_empty():
		label("No one came to look.", 15, TEXT, _visit_box, false, true)
	for i in offers.size():
		var o: Dictionary = offers[i]
		var b: Dictionary = o["buyer"]
		rule(_visit_box)
		var head := HBoxContainer.new()
		_visit_box.add_child(head)
		var v := VBoxContainer.new()
		head.add_child(v)
		label(String(b["name"]), 16, TEXT, v, true)
		label(String(b.get("about", "")), 12, Color(TEXT, 0.75), v, false, true, 330)
		_spacer(head)
		var idx := i
		button("Sell for %s" % money(o["offer"]), head, i == 0).pressed.connect(func() -> void: sell_pressed.emit(idx))
		var said := 0
		var rs: Array = (o["judge"]["reactions"] as Array).duplicate()
		rs.sort_custom(func(a, c): return a.get("voice", false) and not c.get("voice", false))
		for r: Dictionary in rs:
			if said >= 3 or r["tone"] == "note":
				continue
			said += 1
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			_visit_box.add_child(row)
			reaction_mark(r, row)
			var voice: bool = r.get("voice", false)
			label("“%s”" % r["text"] if voice else r["text"], 13, TEXT, row, false, voice, 470)
	rule(_visit_box)
	label("You owe %s: the price and the works, with interest." % money(debt), 14, TEXT, _visit_box, true, false, 508)
	var row2 := HBoxContainer.new()
	_visit_box.add_child(row2)
	button("Keep working", row2).pressed.connect(func() -> void:
		_visit.visible = false
		keep_working.emit())
	_spacer(row2)
	button("Wait a season", row2).pressed.connect(func() -> void: wait_pressed.emit())
	_visit.visible = true


## Sold: what came of it.
func show_sold(res: Dictionary, purse: float, reputation: float) -> void:
	for c in _visit_box.get_children():
		c.queue_free()
	label("SOLD", 12, ACCENT, _visit_box, true)
	label("To %s, for %s" % [res["buyer"], money(res["offer"])], 19, TEXT, _visit_box, true)
	var gain: float = res["gain"]
	var how := "a profit of %s" % money(gain) if gain >= 0.0 else "a loss of %s" % money(-gain)
	label("The debt paid off (%s), %s. Reputation %+d." % [money(res["owed"]), how, int(round(float(res["reputation"])))], 14, TEXT, _visit_box, false, false, 508)
	if float(res["nudge"]) > 0.01:
		label("The street noticed: taste in %s moves a little on." % spec.get("district", "the district"), 13, Color(TEXT, 0.75), _visit_box, false, true, 508)
	elif float(res["nudge"]) < -0.01:
		label("The street noticed: an old-fashioned house holds taste in %s back a little." % spec.get("district", "the district"), 13, Color(TEXT, 0.75), _visit_box, false, true, 508)
	rule(_visit_box)
	label("Purse  %s     Reputation  %d" % [money(purse), int(round(reputation))], 15, TEXT, _visit_box, true)
	_town_button()
	_visit.visible = true
