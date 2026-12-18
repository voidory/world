class_name GameUI
extends CanvasLayer
## The interface style shared by every screen: neutral panels that stay the
## same whatever the town or period, one typeface (Instrument Sans, bundled),
## one accent colour, and fixed colours that carry meaning (good, unusual,
## impossible), each paired with a symbol so colour is never the only cue.
##
## Panels adapt to what is behind them: a small probe renders the scene the
## camera sees, and each card fades between a light and a dark tone by the
## brightness behind it (with hysteresis, so it doesn't flicker).
##
## Colours are passed by role. The constants below are the light-tone values
## and act as role keys: a label made with TEXT (at any alpha) stays "text"
## and is recoloured when its card changes tone.

const TEXT := Color(0.13, 0.145, 0.165)
const ACCENT := Color(0.16, 0.47, 0.45)
const GOOD := Color(0.17, 0.52, 0.3)
const WARN := Color(0.74, 0.5, 0.08)
const BAD := Color(0.73, 0.25, 0.17)
const PANEL := Color(0.975, 0.97, 0.955, 0.94)
const LINE := Color(0.13, 0.145, 0.165, 0.14)

## The dark tone of each role.
const DARK := {
	"text": Color(0.93, 0.93, 0.915),
	"accent": Color(0.47, 0.8, 0.76),
	"good": Color(0.5, 0.82, 0.58),
	"warn": Color(0.96, 0.74, 0.32),
	"bad": Color(0.97, 0.55, 0.45),
	"panel": Color(0.115, 0.125, 0.14, 0.9),
	"line": Color(0.93, 0.93, 0.915, 0.16),
}
const LIGHT := {"text": TEXT, "accent": ACCENT, "good": GOOD, "warn": WARN, "bad": BAD, "panel": PANEL, "line": LINE}

## Symbols that go with the state colours.
const MARK := {"good": "✓", "warn": "!", "bad": "✕"}

## Brightness behind a card below which it turns dark, and above which it
## turns light again.
const DARK_BELOW := 0.3
const LIGHT_ABOVE := 0.42

const FONT := "res://assets/fonts/InstrumentSans.ttf"
const FONT_ITALIC := "res://assets/fonts/InstrumentSans-Italic.ttf"

static var _fonts := {}
## Folded cards, by key, remembered for the session.
static var _folded := {}

## Cards made by card(), each with its tone (0 light .. 1 dark) and target.
var _cards: Array[PanelContainer] = []
var _probe: SubViewport
var _probe_cam: Camera3D
var _probe_img: Image
var _probe_at := 0.0
var _probe_wait := 0


# -- type ---------------------------------------------------------------------

static func font(_size: int, bold := false, italic := false) -> Font:
	var key := "%s%s" % [bold, italic]
	if _fonts.has(key):
		return _fonts[key]
	var f := FontVariation.new()
	var path := FONT_ITALIC if italic else FONT
	if ResourceLoader.exists(path):
		f.base_font = load(path)
	else:
		var sf := SystemFont.new()
		sf.font_names = PackedStringArray(["sans-serif"])
		f.base_font = sf
	var ts := TextServerManager.get_primary_interface()
	f.variation_opentype = {ts.name_to_tag("wght"): 620 if bold else 420}
	_fonts[key] = f
	return f


## Sizes as asked, never below what stays readable once the UI is scaled down.
static func text_size(size: int) -> int:
	return maxi(size + 1, 13)


# -- building blocks ------------------------------------------------------------

func card(parent: Control, width := 0.0) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.18)
	sb.shadow_size = 12
	sb.shadow_offset = Vector2(0, 3)
	sb.set_border_width_all(1)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(width, 0)
	p.set_meta("tone", 0.0)
	p.set_meta("target", 0.0)
	parent.add_child(p)
	_cards.append(p)
	_paint_card(p)
	return p


## A card with a title bar that folds it away to just the title. Returns
## the body to fill. The folded state is remembered by key for the session.
func fold_card(parent: Control, title: String, width := 0.0, key := "") -> VBoxContainer:
	var c := card(parent, width)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	c.add_child(v)
	var head := Button.new()
	head.flat = true
	head.focus_mode = Control.FOCUS_NONE
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.add_theme_font_override("font", font(12, true))
	head.add_theme_font_size_override("font_size", text_size(11))
	head.set_meta("role", "accent")
	head.set_meta("alpha", 1.0)
	head.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	v.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 5)
	v.add_child(body)
	var k := key if key != "" else title
	var set_fold := func(folded: bool) -> void:
		_folded[k] = folded
		body.visible = not folded
		head.text = ("▸  " if folded else "▾  ") + title.to_upper()
		head.tooltip_text = "Show" if folded else "Fold away"
	set_fold.call(bool(_folded.get(k, false)))
	head.pressed.connect(func() -> void: set_fold.call(body.visible))
	_paint_card(c)
	return body


func label(text: String, size: int, color: Color, parent: Control, bold := false, italic := false, wrap_width := 0.0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(size, bold, italic))
	l.add_theme_font_size_override("font_size", text_size(size))
	_role(l, color)
	if wrap_width > 0.0:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(wrap_width, 0)
	parent.add_child(l)
	_paint(l, _tone_of(parent))
	return l


## A small coloured mark for a state: ✓ good, ! unusual, ✕ impossible.
func mark(state: String, parent: Control) -> Label:
	var col: Color = {"good": GOOD, "warn": WARN, "bad": BAD}.get(state, Color(TEXT, 0.6))
	var l := label(MARK.get(state, "·"), 14, col, parent, true)
	# One width for every mark, so the text after them lines up.
	l.custom_minimum_size.x = 16
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


## The mark before a client's reaction: ✓ pleased, ! something unusual,
## − a complaint, · a remark.
func reaction_mark(r: Dictionary, parent: Control) -> Label:
	if r.get("id", "") == "unusual":
		return mark("warn", parent)
	if String(r.get("tone", "")) == "good":
		return mark("good", parent)
	var bad := String(r.get("tone", "")) == "bad"
	var l := label("−" if bad else "·", 15, BAD if bad else Color(TEXT, 0.5), parent, true)
	l.custom_minimum_size.x = 16
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func rule(parent: Control) -> void:
	var r := ColorRect.new()
	r.custom_minimum_size = Vector2(0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.set_meta("role", "line")
	r.set_meta("alpha", 1.0)
	parent.add_child(r)
	_paint(r, _tone_of(parent))


func button(text: String, parent: Control, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_override("font", font(14, primary))
	b.add_theme_font_size_override("font_size", text_size(13))
	b.set_meta("role", "primary" if primary else "button")
	parent.add_child(b)
	_paint(b, _tone_of(parent))
	return b


## Style a catalogue tile (a toggle button holding a picture and text).
func tile(b: Button) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta("role", "tile")
	_paint(b, _tone_of(b.get_parent()) if b.get_parent() else 0.0)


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


# -- roles and tones ---------------------------------------------------------------

## Remember which role a colour stands for, by matching the role keys.
func _role(c: Control, color: Color) -> void:
	var best := "text"
	var best_d := INF
	for r in ["text", "accent", "good", "warn", "bad"]:
		var k: Color = LIGHT[r]
		var d := Vector3(k.r - color.r, k.g - color.g, k.b - color.b).length()
		if d < best_d:
			best_d = d
			best = r
	if best_d > 0.05:
		# Not a role colour: keep it as given.
		c.set_meta("fixed", color)
		return
	if c.has_meta("fixed"):
		c.remove_meta("fixed")
	c.set_meta("role", best)
	c.set_meta("alpha", color.a)


## A role's colour at a tone (0 light .. 1 dark).
static func role_color(role: String, tone: float) -> Color:
	return (LIGHT[role] as Color).lerp(DARK[role], tone)


## Recolour a label after code changed its role colour.
func recolor(l: Control, color: Color) -> void:
	_role(l, color)
	_paint(l, _tone_of(l))


func _tone_of(n: Node) -> float:
	while n != null:
		if n is PanelContainer and n.has_meta("tone"):
			return float(n.get_meta("tone"))
		n = n.get_parent()
	return 0.0


func _paint(c: Node, tone: float) -> void:
	if not c is Control:
		return
	var ctl := c as Control
	if ctl.has_meta("fixed"):
		if ctl is Label:
			ctl.add_theme_color_override("font_color", ctl.get_meta("fixed"))
		return
	if not ctl.has_meta("role"):
		return
	var role: String = ctl.get_meta("role")
	match role:
		"line":
			(ctl as ColorRect).color = role_color("line", tone)
		"primary", "button":
			_paint_button(ctl as Button, role == "primary", tone)
		"tile":
			_paint_tile(ctl as Button, tone)
		_:
			var col := role_color(role, tone)
			col.a *= float(ctl.get_meta("alpha", 1.0))
			if ctl is Label:
				ctl.add_theme_color_override("font_color", col)
			elif ctl is Button:
				for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
					ctl.add_theme_color_override(k, col)


func _paint_button(b: Button, primary: bool, tone: float) -> void:
	var accent := role_color("accent", tone)
	var text := role_color("text", tone)
	for st in ["normal", "hover", "pressed", "disabled", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		sb.content_margin_top = 6
		sb.content_margin_bottom = 6
		if primary:
			sb.bg_color = accent
			if st == "hover":
				sb.bg_color = accent.lightened(0.1)
			elif st in ["pressed", "hover_pressed"]:
				sb.bg_color = accent.darkened(0.12)
		else:
			sb.bg_color = Color(text, 0.06 if st == "normal" else (0.12 if st == "hover" else 0.2))
			sb.border_color = Color(text, 0.18)
			if st in ["pressed", "hover_pressed"] and b.toggle_mode:
				sb.border_color = accent
				sb.bg_color = Color(accent, 0.18)
			sb.set_border_width_all(1)
		if st == "disabled":
			sb.bg_color = Color(sb.bg_color, sb.bg_color.a * 0.45)
		b.add_theme_stylebox_override(st, sb)
	var fc := text
	if primary:
		fc = Color(0.98, 0.98, 0.97) if tone < 0.5 else Color(0.08, 0.1, 0.11)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(text, 0.4))


func _paint_tile(b: Button, tone: float) -> void:
	var text := role_color("text", tone)
	var accent := role_color("accent", tone)
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := StyleBoxFlat.new()
		sb.set_corner_radius_all(6)
		var on: bool = st in ["pressed", "hover_pressed"]
		sb.bg_color = Color(accent, 0.16) if on else Color(text, 0.04 if st == "normal" else 0.09)
		sb.border_color = accent if on else Color(text, 0.14)
		sb.set_border_width_all(2 if on else 1)
		b.add_theme_stylebox_override(st, sb)


func _paint_card(p: PanelContainer) -> void:
	var tone := float(p.get_meta("tone", 0.0))
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.bg_color = role_color("panel", tone)
		sb.border_color = Color(role_color("text", tone), 0.08)
	for n in p.find_children("*", "Control", true, false):
		# Nested cards keep their own tone.
		if _tone_owner(n) == p:
			_paint(n, tone)


func _tone_owner(n: Node) -> Node:
	var q := n.get_parent()
	while q != null:
		if q is PanelContainer and q.has_meta("tone"):
			return q
		q = q.get_parent()
	return null


# -- adapting to the scene ------------------------------------------------------------

## How bright the scene is behind a screen rectangle, 0..1, or -1 if unknown.
## Subclasses with no 3D scene behind them (the town board) override this.
func luma_behind(rect: Rect2) -> float:
	if _probe_img == null or _probe_img.is_empty():
		return -1.0
	var vs := get_viewport().get_visible_rect().size
	var w := _probe_img.get_width()
	var h := _probe_img.get_height()
	var x0 := clampi(int(rect.position.x / vs.x * w), 0, w - 1)
	var y0 := clampi(int(rect.position.y / vs.y * h), 0, h - 1)
	var x1 := clampi(int(rect.end.x / vs.x * w), x0 + 1, w)
	var y1 := clampi(int(rect.end.y / vs.y * h), y0 + 1, h)
	var sum := 0.0
	var n := 0
	for y in range(y0, y1):
		for x in range(x0, x1):
			sum += _probe_img.get_pixel(x, y).get_luminance()
			n += 1
	return sum / maxf(n, 1)


func _process(dt: float) -> void:
	var t0 := Perf.begin()
	_sample_scene(dt)
	Perf.note("ui probe", t0)
	_cards = _cards.filter(func(c): return is_instance_valid(c))
	# Cards stacked in one column share a tone, so neighbours never disagree.
	var groups := {}
	for p in _cards:
		if not p.is_visible_in_tree():
			continue
		var par := p.get_parent()
		var key: int = par.get_instance_id() if par is VBoxContainer else p.get_instance_id()
		if not groups.has(key):
			groups[key] = []
		groups[key].append(p)
	for key in groups:
		var ps: Array = groups[key]
		var rect: Rect2 = (ps[0] as Control).get_global_rect()
		for p: PanelContainer in ps:
			rect = rect.merge(p.get_global_rect())
		var l := luma_behind(rect)
		for p: PanelContainer in ps:
			var t := float(p.get_meta("tone"))
			var target := float(p.get_meta("target"))
			if l >= 0.0:
				if l < DARK_BELOW:
					target = 1.0
				elif l > LIGHT_ABOVE:
					target = 0.0
				p.set_meta("target", target)
			if absf(target - t) > 0.001:
				t = move_toward(t, target, dt / 0.35)
				p.set_meta("tone", t)
				_paint_card(p)
	_fit()


# -- columns and modal cards --------------------------------------------------------------

var _fits: Array = []


## A column of cards down one side from `at`, that scrolls rather than run
## under `bottom` (the catalogue along the foot of the screen).
## With `right`, at.x is measured from the right edge (negative).
func side_column(parent: Control, at: Vector2, bottom: Control = null, right := false) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.mouse_filter = Control.MOUSE_FILTER_PASS
	if right:
		sc.anchor_left = 1.0
		sc.anchor_right = 1.0
		sc.offset_left = at.x
		sc.offset_top = at.y
	else:
		sc.position = at
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(sc)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	sc.add_child(col)
	_fits.append({"scroll": sc, "bottom": bottom, "margin": 10.0})
	return col


## A card in the middle of the screen over a dimmed scene, scrolling when
## long. Returns the card; its body is card.get_meta("body").
func modal_card(parent: Control, width: float) -> PanelContainer:
	var scrim := ColorRect.new()
	scrim.color = Color(0.05, 0.06, 0.07, 0.32)
	scrim.set_anchors_preset(Control.PRESET_FULL_RECT)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(scrim)
	var c := card(parent, width)
	c.anchor_left = 0.5
	c.anchor_right = 0.5
	c.anchor_top = 0.5
	c.anchor_bottom = 0.5
	c.offset_left = -width * 0.5
	c.offset_right = width * 0.5
	c.grow_horizontal = Control.GROW_DIRECTION_BOTH
	c.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	c.add_child(sc)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	c.set_meta("body", body)
	_fits.append({"scroll": sc, "max": 0.8})
	c.visibility_changed.connect(func() -> void: scrim.visible = c.visible)
	c.visible = false
	scrim.visible = false
	return c


func _fit() -> void:
	var vh := get_viewport().get_visible_rect().size.y
	for f: Dictionary in _fits:
		var sc: ScrollContainer = f["scroll"]
		if not is_instance_valid(sc) or not sc.is_visible_in_tree() or sc.get_child_count() == 0:
			continue
		var content := sc.get_child(0) as Control
		var want := content.get_combined_minimum_size()
		var limit: float
		if f.has("max"):
			limit = vh * float(f["max"])
		else:
			var b: Control = f["bottom"]
			var floor_y := b.get_global_rect().position.y if b != null and is_instance_valid(b) and b.is_visible_in_tree() else vh
			limit = floor_y - sc.global_position.y - float(f["margin"])
		var h := clampf(want.y, 40.0, maxf(limit, 40.0))
		var bar := 14.0 if want.y > h + 0.5 else 0.0
		var sz := Vector2(want.x + bar, h)
		if f.has("max"):
			sc.custom_minimum_size = sz
		else:
			sc.size = sz


## Render the scene small, without the interface, when the view has moved
## (at most once a second). It is a second render of the whole scene, so it
## runs with no screen-space effects and is read back without waiting on
## the GPU.
func _sample_scene(dt: float) -> void:
	# Nothing is drawn in a headless run (tests, CI): keep the light panels.
	if DisplayServer.get_name() == "headless":
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.get_viewport() != get_viewport():
		return
	if _probe == null:
		_probe = SubViewport.new()
		_probe.size = Vector2i(96, 54)
		_probe.world_3d = get_viewport().find_world_3d()
		_probe.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_probe.positional_shadow_atlas_size = 0
		_probe.msaa_3d = Viewport.MSAA_DISABLED
		_probe_cam = Camera3D.new()
		_probe.add_child(_probe_cam)
		add_child(_probe)
	if _probe_wait > 0:
		_probe_wait -= 1
		if _probe_wait == 0:
			_read_probe()
		return
	_probe_at -= dt
	if _probe_at > 0.0:
		return
	# Only when the view has moved: standing still costs nothing.
	var tf := cam.global_transform
	if _probe_img != null and tf.origin.distance_to(_probe_from.origin) < 2.0 and tf.basis.z.dot(_probe_from.basis.z) > 0.99:
		return
	_probe_from = tf
	_probe_at = 1.0
	# Same shape as the screen, so a card's rectangle maps onto the picture.
	var vs := get_viewport().get_visible_rect().size
	_probe.size = Vector2i(96, maxi(roundi(96.0 * vs.y / vs.x), 1))
	_probe_cam.global_transform = tf
	_probe_cam.fov = cam.fov
	_probe_cam.near = cam.near
	_probe_cam.far = cam.far
	_probe_cam.environment = _light_env(cam.environment if cam.environment != null else get_viewport().find_world_3d().environment)
	_probe_cam.attributes = null
	_probe_cam.current = true
	_probe.render_target_update_mode = SubViewport.UPDATE_ONCE
	# Read it back once it has been drawn.
	_probe_wait = 2


var _probe_from := Transform3D()
var _probe_env: Environment
var _probe_env_of: Environment


## The scene's environment without the costly screen-space passes (they
## barely change how light or dark the picture is).
func _light_env(env: Environment) -> Environment:
	if env == null:
		return null
	if _probe_env == null or _probe_env_of != env:
		_probe_env_of = env
		_probe_env = env.duplicate()
	_probe_env.ssao_enabled = false
	_probe_env.ssil_enabled = false
	_probe_env.ssr_enabled = false
	_probe_env.sdfgi_enabled = false
	_probe_env.glow_enabled = false
	_probe_env.volumetric_fog_enabled = false
	return _probe_env


## Asks the GPU for the picture; it arrives a frame or two later.
func _read_probe() -> void:
	var tex := _probe.get_texture()
	if tex == null:
		return
	var rd := RenderingServer.get_rendering_device()
	var rid := RenderingServer.texture_get_rd_texture(tex.get_rid()) if rd != null else RID()
	if rd == null or not rid.is_valid() or _probe_sync:
		var img := tex.get_image()
		if img != null and not img.is_empty():
			_probe_img = img
		return
	var size := _probe.size
	rd.texture_get_data_async(rid, 0, func(data: PackedByteArray) -> void:
		if data.size() == size.x * size.y * 4:
			_probe_img = Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, data)
		else:
			# Not the 8-bit picture expected: read it the slow way from now on.
			_probe_sync = true)


var _probe_sync := false
