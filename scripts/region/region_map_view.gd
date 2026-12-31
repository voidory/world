class_name RegionMapView
extends Control
## The sketchbook's map: the region drawn from its layout (the colours of
## tools/region_map_draw.gd), towns and waters by name, where you stand and
## which way you face, the people asking for work, the town hall, your
## land, and the pin. Click to pin a place; click the pin to clear it.
## Zones not yet open to you are washed out, as unknown country.

const DRAW := preload("res://tools/region_map_draw.gd")
## The land image, made once (half the layout's cells: 32 m a pixel).
static var _land: ImageTexture
static var _land_for := 0

var world: Node3D
var pin_to: Callable
var _scale := 1.0
var _off := Vector2.ZERO
var _ink := Color(0.16, 0.16, 0.18)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var L: RegionLayout = world.get("layout")
	if _land == null or _land_for != L.seed_value:
		_land = ImageTexture.create_from_image(land_image(L))
		_land_for = L.seed_value


static func land_image(L: RegionLayout) -> Image:
	var step := 2
	var img := Image.create(L.w / step, L.h / step, false, Image.FORMAT_RGB8)
	for py in img.get_height():
		for px in img.get_width():
			var cx := px * step
			var cy := py * step
			var k := L.idx(cx, cy)
			var col: Color = DRAW.COVER_COLORS.get(L.cover[k], Color(0.7, 0.7, 0.7))
			var e := L.height[k]
			var ex := L.height[L.idx(mini(cx + step, L.w - 1), cy)] - e
			var ey := L.height[L.idx(cx, mini(cy + step, L.h - 1))] - e
			var shade := clampf(1.0 - (ex + ey) * 0.06, 0.78, 1.15)
			if L.cover[k] in RegionLayout.WATER_COVERS:
				shade = 1.0
			# Paper under it: the colours a little faded, as a drawn map.
			col = Color(col.r * shade, col.g * shade, col.b * shade).lerp(Color(0.93, 0.9, 0.82), 0.22)
			img.set_pixel(px, py, col)
	return img


func _fit() -> void:
	var L: RegionLayout = world.get("layout")
	_scale = minf(size.x / L.size.x, size.y / L.size.y)
	_off = (size - L.size * _scale) * 0.5


func to_map(p: Vector2) -> Vector2:
	return _off + p * _scale


func to_world(m: Vector2) -> Vector2:
	return (m - _off) / _scale


func _draw() -> void:
	_fit()
	var L: RegionLayout = world.get("layout")
	draw_texture_rect(_land, Rect2(_off, L.size * _scale), false)
	draw_rect(Rect2(_off, L.size * _scale), Color(_ink, 0.6), false, 1.5)
	# Roads and dikes (the grid's lanes and field tracks left out: too fine).
	for rd: Dictionary in L.roads:
		var kind: String = rd.get("kind", "")
		if kind in ["track", "grid", "ferry"]:
			continue
		var pts: PackedVector2Array = rd["points"]
		var line := PackedVector2Array()
		for q in pts:
			line.append(to_map(q))
		if line.size() >= 2:
			draw_polyline(line, Color(0.42, 0.3, 0.2, 0.7) if kind != "dike" else Color(0.3, 0.35, 0.22, 0.75), 1.2 if kind != "dike" else 1.6, true)
	var f := GameUI.font(13, true)
	var fi := GameUI.font(12, false, true)
	for wt: Dictionary in L.waters:
		if String(wt.get("name", "")) == "" or wt["kind"] == "ringvaart":
			continue
		var pts: PackedVector2Array = wt["points"]
		var at := pts[int(pts.size() * (0.62 if wt["id"] != "trekvaart" else 0.5))]
		_label(String(wt["name"]), to_map(at) + Vector2(0, -6), fi, 12, Color(0.18, 0.32, 0.5))
	for s: Dictionary in L.settlements:
		var town: bool = s["kind"] == "town"
		_label(String(s["name"]).to_upper() if town else String(s["name"]), to_map(s["pos"]) + Vector2(0, 0 if town else -8), f if town else fi, 14 if town else 11, _ink)
	# Your land, the people asking, the town hall.
	var plots: RegionPlots = world.get("plots")
	if plots != null:
		for pl: Dictionary in plots.plots:
			if pl.get("owned", false):
				draw_circle(to_map(pl["centre"]), 4.0, Color(0.85, 0.55, 0.1))
	var work: RegionWork = world.get("work")
	var career: Career = world.get("career")
	if work != null:
		for id: String in work.jobs:
			if id in career.done:
				continue
			_mark(to_map(work.jobs[id]["door"]), Color(0.16, 0.47, 0.45))
	var th: Dictionary = world.get("town_hall")
	if not th.is_empty():
		_mark(to_map(th["pos"]), Color(0.55, 0.2, 0.2))
	# You: a dot and the way you face.
	var player: Player = world.get("player")
	var me := to_map(Vector2(player.global_position.x, player.global_position.z))
	var fwd := -player.camera.global_basis.z
	var d := Vector2(fwd.x, fwd.z).normalized()
	draw_line(me, me + d * 14.0, _ink, 2.5)
	draw_circle(me, 5.0, Color(1, 1, 1))
	draw_circle(me, 3.5, _ink)
	var hud: Node = world.get_node_or_null("HUD")
	if hud != null and hud.get("pin") != Vector3.INF:
		var pp: Vector3 = hud.get("pin")
		var q := to_map(Vector2(pp.x, pp.z))
		draw_line(q, q + Vector2(0, -16), Color(0.73, 0.25, 0.17), 2.5)
		draw_circle(q + Vector2(0, -16), 5.0, Color(0.73, 0.25, 0.17))
		_label(String(hud.get("pin_name")), q + Vector2(0, -26), f, 12, Color(0.73, 0.25, 0.17))
	# Legend.
	var y := size.y - 8.0
	draw_string(fi, Vector2(_off.x + 8, y), "● you    ◆ asking for work (teal)    ◆ town hall (red)    ● your land (orange)    — roads, dikes", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(_ink, 0.8))


func _mark(p: Vector2, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)]), col)


func _label(text: String, p: Vector2, f: Font, sz: int, col: Color) -> void:
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var at := p - Vector2(w * 0.5, 0)
	draw_string_outline(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, Color(0.95, 0.93, 0.87, 0.8))
	draw_string(f, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var hud: Node = world.get_node_or_null("HUD")
	if hud != null and hud.get("pin") != Vector3.INF:
		var pp: Vector3 = hud.get("pin")
		if to_map(Vector2(pp.x, pp.z)).distance_to(event.position) < 14.0:
			hud.call("set_pin", Vector3.INF, "")
			queue_redraw()
			return
	var q := to_world(event.position)
	var L: RegionLayout = world.get("layout")
	if q.x < 0 or q.y < 0 or q.x > L.size.x or q.y > L.size.y:
		return
	var t: TerrainWorld = world.get("terrain")
	pin_to.call(Vector3(q.x, t.get_height(q.x, q.y), q.y), _name_near(q))


## What to call a place pinned on the map: the nearest town or village
## within 600 m, else "Your pin".
func _name_near(q: Vector2) -> String:
	var L: RegionLayout = world.get("layout")
	var best := 600.0
	var n := "Your pin"
	for s: Dictionary in L.settlements:
		var d := (s["pos"] as Vector2).distance_to(q)
		if d < best:
			best = d
			n = s["name"]
	return n
