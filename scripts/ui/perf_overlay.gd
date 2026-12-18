class_name PerfOverlay
extends CanvasLayer
## F3: where the frame's time goes. Frame and GPU times, the renderer's
## counts, each system's main-thread time (from `Perf`), worker time, what
## is still streaming in, and the frames that hitched with the system that
## took longest in them. Shift+F3 copies the report (and writes
## user://perf_report.txt). F4, while it is open, steps the graphics
## quality, so you can see what the screen effects cost on your machine.

const QUALITIES := ["high", "medium", "low"]
const SETTINGS := "user://settings.cfg"
## A frame over this many ms counts as a hitch.
const HITCH_MS := 33.0

## Called with the new quality name when F4 steps it.
var on_quality: Callable
## Extra lines (streaming counts and the like) from the scene.
var extra: Callable

var _label: Label
var _panel: PanelContainer
var _t := 0.0
var _frames := 0
var _sum := 0.0
var _worst := 0.0
var _sys := {}  # key -> [usec sum, usec max]
var _work := {}  # key -> [ms, count] over the last second
var _last := {}  # the previous frame's notes (a long delta is that frame's work)
var _hitches: Array = []  # [time, ms, biggest system, its ms]
var _report := ""


static func quality() -> String:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	var q: String = cf.get_value("graphics", "quality", "high")
	return q if q in QUALITIES else "high"


static func save_quality(q: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS)
	cf.set_value("graphics", "quality", q)
	cf.save(SETTINGS)


## The screen effects and shadow reach for a quality. `env` must already
## carry the look's own settings (high leaves them as they are).
static func apply_quality(q: String, env: Environment, sun: DirectionalLight3D, vp: Viewport) -> void:
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 1.0
	if sun != null:
		sun.directional_shadow_max_distance = 150.0
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		if q != "high":
			# Two cascades: every shadow caster is drawn about half as often.
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	match q:
		"medium":
			env.ssil_enabled = false
			env.ssr_enabled = false
			if sun != null:
				sun.directional_shadow_max_distance = 100.0
		"low":
			env.ssil_enabled = false
			env.ssr_enabled = false
			env.ssao_enabled = false
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			vp.scaling_3d_scale = 0.77
			if sun != null:
				sun.directional_shadow_max_distance = 60.0


func _ready() -> void:
	layer = 100
	visible = false
	process_priority = 1000  # after every system has noted its frame
	process_mode = Node.PROCESS_MODE_ALWAYS
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.06, 0.07, 0.82)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(10)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -380
	_panel.offset_right = -14
	_panel.offset_top = 14
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color", Color(0.9, 0.93, 0.9))
	_label.text = "measuring..."
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(346, 0)
	_panel.add_child(_label)


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if k.physical_keycode == KEY_F3:
		if k.shift_pressed:
			copy_report()
		else:
			toggle()
		get_viewport().set_input_as_handled()
	elif k.physical_keycode == KEY_F4 and visible:
		var q: String = QUALITIES[(QUALITIES.find(quality()) + 1) % QUALITIES.size()]
		save_quality(q)
		if on_quality.is_valid():
			on_quality.call(q)
		_t = 0.0
		get_viewport().set_input_as_handled()


func toggle() -> void:
	visible = not visible
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), visible)
	_reset()


func copy_report() -> void:
	if _report == "":
		_report = _compose(1)
	DisplayServer.clipboard_set(_report)
	var f := FileAccess.open("user://perf_report.txt", FileAccess.WRITE)
	if f != null:
		f.store_string(_report)
	_flash = 2.0


var _flash := 0.0


func _reset() -> void:
	_t = 0.0
	_frames = 0
	_sum = 0.0
	_worst = 0.0
	_sys.clear()
	_work.clear()


func _process(delta: float) -> void:
	var ms := delta * 1000.0
	var notes := Perf.take_frame()
	var done := Perf.take_workers()
	if not visible:
		_last = notes
		return
	_frames += 1
	_sum += ms
	_worst = maxf(_worst, ms)
	if ms > HITCH_MS and _frames > 1:
		var big := ""
		var big_us := 0
		for k: String in _last:
			if int(_last[k]) > big_us:
				big_us = _last[k]
				big = k
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
		_hitches.push_front([Time.get_ticks_msec() / 1000.0, ms, big, big_us / 1000.0, gpu])
		_hitches.resize(mini(_hitches.size(), 6))
	for k: String in done:
		var wa: Array = _work.get(k, [0.0, 0])
		wa[0] += done[k][0]
		wa[1] += done[k][1]
		_work[k] = wa
	for k: String in notes:
		var a: Array = _sys.get(k, [0, 0])
		a[0] += int(notes[k])
		a[1] = maxi(a[1], int(notes[k]))
		_sys[k] = a
	_last = notes
	_flash -= delta
	_t += delta
	if _t < 1.0:
		return
	_report = _compose(_frames)
	_label.text = _report + ("\n\nCopied (also user://perf_report.txt)" if _flash > 0.0 else "\n\nShift+F3 copy  ·  F4 quality")
	_reset()


func _compose(frames: int) -> String:
	frames = maxi(frames, 1)
	var vp := get_viewport().get_viewport_rid()
	var lines := PackedStringArray()
	var avg := _sum / frames
	lines.append("FPS %d   frame %.1f ms (worst %.1f)" % [roundi(1000.0 / maxf(avg, 0.001)), avg, _worst])
	lines.append("GPU %.1f ms   render CPU %.1f ms" % [RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp)])
	lines.append("process step %.1f ms   physics step %.1f ms" % [Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
	lines.append("draws %d   objects %d   tris %dk" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000)])
	lines.append("video mem %d MB   nodes %d" % [int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	var size := get_viewport().get_visible_rect().size
	lines.append("quality %s   %dx%d   vsync %s" % [quality(), size.x, size.y, ["off", "on", "adaptive", "mailbox"][DisplayServer.window_get_vsync_mode()]])
	lines.append(RenderingServer.get_video_adapter_name())
	if not _sys.is_empty():
		lines.append("")
		lines.append("main thread, avg / worst ms a frame:")
		var keys := _sys.keys()
		keys.sort_custom(func(a, b): return _sys[a][0] > _sys[b][0])
		for k: String in keys:
			lines.append("  %-10s %5.2f / %5.1f" % [k, _sys[k][0] / 1000.0 / frames, _sys[k][1] / 1000.0])
	var w := _work
	if not w.is_empty():
		lines.append("workers (last second):")
		for k: String in w:
			lines.append("  %-13s %d done, %.0f ms" % [k, w[k][1], w[k][0]])
	if extra.is_valid():
		var e: String = extra.call()
		if e != "":
			lines.append(e)
	if not _hitches.is_empty():
		lines.append("hitches (at, frame ms: GPU ms, a script over a quarter of it):")
		for h: Array in _hitches:
			var who: String = ("  %s %.1f" % [h[2], h[3]]) if h[2] != "" and h[3] > h[1] * 0.25 else ""
			lines.append("  %.0fs  %.0f ms: GPU %.0f%s" % [h[0], h[1], h[4], who])
	return "\n".join(lines)
