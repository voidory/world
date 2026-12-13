class_name ParchmentUI
extends CanvasLayer
## The parchment-and-ink interface style set by the mockup, shared by the
## furnishing and renovation build modes: colours, fonts, cards, labels,
## rules and buttons.

const INK := Color(0.2, 0.14, 0.1)
const PARCHMENT := Color(0.95, 0.91, 0.82, 0.95)
const OXBLOOD := Color(0.5, 0.15, 0.1)
const DELFT := Color(0.16, 0.26, 0.55)
const OCHRE := Color(0.7, 0.55, 0.2)
const EDGE := Color(0.42, 0.32, 0.22, 0.9)

var _fonts := {}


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
	b.add_theme_color_override("font_disabled_color", Color(INK, 0.45))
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
