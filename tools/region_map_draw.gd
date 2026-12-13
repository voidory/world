extends Node2D
## Draws a RegionLayout as a flat map (used by tools/region_map.gd): the land
## as a shaded raster, then ditches, waters, roads, towns, farms, unlock
## zones, names, a legend and a scale bar.

const COVER_COLORS := {
	RegionLayout.Cover.SEA: Color(0.55, 0.69, 0.79),
	RegionLayout.Cover.INLAND_SEA: Color(0.58, 0.72, 0.81),
	RegionLayout.Cover.BEACH: Color(0.93, 0.88, 0.72),
	RegionLayout.Cover.DUNE: Color(0.89, 0.85, 0.67),
	RegionLayout.Cover.DUNE_VALLEY: Color(0.75, 0.80, 0.61),
	RegionLayout.Cover.GEEST: Color(0.80, 0.83, 0.60),
	RegionLayout.Cover.PEAT: Color(0.63, 0.76, 0.53),
	RegionLayout.Cover.LAKE: Color(0.60, 0.74, 0.83),
	RegionLayout.Cover.DRAINED: Color(0.73, 0.81, 0.52),
	RegionLayout.Cover.RIVER: Color(0.45, 0.62, 0.77),
	RegionLayout.Cover.CANAL: Color(0.45, 0.62, 0.77),
	RegionLayout.Cover.FLOODPLAIN: Color(0.67, 0.80, 0.59),
	RegionLayout.Cover.LEVEE: Color(0.74, 0.78, 0.53),
	RegionLayout.Cover.BASIN: Color(0.58, 0.72, 0.56),
	RegionLayout.Cover.HEATH: Color(0.73, 0.64, 0.63),
	RegionLayout.Cover.WOOD: Color(0.38, 0.53, 0.37),
	RegionLayout.Cover.ES: Color(0.87, 0.80, 0.58),
	RegionLayout.Cover.TOWN: Color(0.79, 0.56, 0.47),
	RegionLayout.Cover.VILLAGE: Color(0.80, 0.63, 0.53),
	RegionLayout.Cover.MARSH: Color(0.64, 0.75, 0.63),
	RegionLayout.Cover.CLAY: Color(0.70, 0.78, 0.58),
}

const FARM_COLORS := {
	"langhuis": Color(0.62, 0.22, 0.16),
	"stolp": Color(0.45, 0.16, 0.30),
	"riverfarm": Color(0.70, 0.36, 0.12),
	"buitenplaats": Color(0.85, 0.70, 0.20),
	"hallehuis": Color(0.42, 0.25, 0.12),
	"geest_farm": Color(0.55, 0.32, 0.20),
	"cottage": Color(0.35, 0.30, 0.45),
}

var layout: RegionLayout
var scale_px := 0.16  ## pixels per metre
var legend_h := 300.0
var _tex: ImageTexture
var _ink := Color(0.16, 0.16, 0.18)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_tex = ImageTexture.create_from_image(_land_image())


func _land_image() -> Image:
	var L := layout
	var img := Image.create(L.w, L.h, false, Image.FORMAT_RGB8)
	for cy in L.h:
		for cx in L.w:
			var k := L.idx(cx, cy)
			var col: Color = COVER_COLORS.get(L.cover[k], Color.MAGENTA)
			# Hillshade from the north-west, strong enough for dunes and the sand.
			var e := L.height[k]
			var ex := L.height[L.idx(mini(cx + 1, L.w - 1), cy)] - e
			var ey := L.height[L.idx(cx, mini(cy + 1, L.h - 1))] - e
			var shade := clampf(1.0 - (ex + ey) * 0.09, 0.75, 1.18)
			if L.cover[k] in RegionLayout.WATER_COVERS:
				shade = 1.0
			img.set_pixel(cx, cy, Color(col.r * shade, col.g * shade, col.b * shade))
	return img


func _p(m: Vector2) -> Vector2:
	return m * scale_px


func _line(pts: PackedVector2Array, col: Color, width: float, dashed := false) -> void:
	if pts.size() < 2:
		return
	var out := PackedVector2Array()
	for q in pts:
		out.append(_p(q))
	if dashed:
		for i in range(0, out.size() - 1, 2):
			draw_line(out[i], out[i + 1], col, width, true)
	else:
		draw_polyline(out, col, width, true)


func _draw() -> void:
	var L := layout
	var map_size := L.size * scale_px
	draw_texture_rect(_tex, Rect2(Vector2.ZERO, map_size), false)
	# Ditches: the edges of every strip and plot.
	var ditch := Color(0.30, 0.48, 0.66, 0.55)
	for pc: Dictionary in L.parcels:
		var poly: PackedVector2Array = (pc["poly"] as PackedVector2Array).duplicate()
		poly.append(poly[0])
		_line(poly, ditch, 1.0)
	# Lakes' shores.
	for lk: Dictionary in L.lakes:
		var poly2: PackedVector2Array = (lk["poly"] as PackedVector2Array).duplicate()
		poly2.append(poly2[0])
		_line(poly2, Color(0.30, 0.46, 0.62, 0.8) if not lk["drained"] else Color(0.28, 0.40, 0.20, 0.9), 1.5)
	# Waters.
	var water := Color(0.36, 0.55, 0.74)
	for wt: Dictionary in L.waters:
		if wt["kind"] in ["estuary", "great_river"]:
			continue  # drawn by the land raster
		_line(wt["points"], water, maxf(float(wt["width"]) * scale_px, 1.6))
	for tc: Dictionary in L.town_canals:
		_line(tc["points"], water, 3.0)
	# Roads.
	for r: Dictionary in L.roads:
		match String(r["kind"]):
			"dike":
				_line(r["points"], Color(0.38, 0.33, 0.22), 2.4)
			"road", "grid":
				_line(r["points"], Color(0.52, 0.42, 0.28), 1.8)
			"towpath":
				_line(r["points"], Color(0.52, 0.42, 0.28), 1.4, true)
			"track":
				_line(r["points"], Color(0.48, 0.36, 0.24), 1.5, true)
			"ferry":
				_line(r["points"], Color(0.15, 0.25, 0.45), 2.0, true)
	# The 1648 border.
	var bd := L.border
	for i in range(0, bd.size() - 1, 3):
		draw_line(_p(bd[i]), _p(bd[mini(i + 1, bd.size() - 1)]), Color(0.62, 0.10, 0.12), 3.0, true)
	# Towns: walls.
	for s: Dictionary in L.settlements:
		if s["kind"] == "town":
			var poly3: PackedVector2Array = (s["poly"] as PackedVector2Array).duplicate()
			poly3.append(poly3[0])
			_line(poly3, Color(0.42, 0.20, 0.16), 2.5)
	# Farms: small oriented blocks.
	for f: Dictionary in L.farms:
		var c := _p(f["pos"])
		var d: Vector2 = f["dir"]
		var size_m := 34.0 if f["type"] == "buitenplaats" else (22.0 if f["type"] != "cottage" else 12.0)
		var a := d * size_m * 0.5 * scale_px * 1.6
		var b := d.orthogonal() * size_m * 0.32 * scale_px * 1.6
		var col: Color = FARM_COLORS.get(f["type"], _ink)
		draw_colored_polygon(PackedVector2Array([c - a - b, c + a - b, c + a + b, c - a + b]), col)
	# Mills.
	for m: Dictionary in L.mills:
		var c2 := _p(m["pos"])
		draw_line(c2 + Vector2(-4, -4), c2 + Vector2(4, 4), _ink, 1.6, true)
		draw_line(c2 + Vector2(-4, 4), c2 + Vector2(4, -4), _ink, 1.6, true)
	_zone_borders()
	_names()
	_legend(map_size)


func _zone_borders() -> void:
	var L := layout
	var col := Color(0.12, 0.10, 0.10, 0.85)
	var s := L.cell * scale_px
	for cy in L.h:
		for cx in L.w:
			var z := L.zone[L.idx(cx, cy)]
			if cx + 1 < L.w and L.zone[L.idx(cx + 1, cy)] != z and (cy % 2 == 0):
				var x := (cx + 1) * s
				draw_line(Vector2(x, cy * s), Vector2(x, (cy + 1) * s), col, 2.0)
			if cy + 1 < L.h and L.zone[L.idx(cx, cy + 1)] != z and (cx % 2 == 0):
				var y := (cy + 1) * s
				draw_line(Vector2(cx * s, y), Vector2((cx + 1) * s, y), col, 2.0)
	# Zone numbers and names at the middle of each zone's land.
	var sums := {}
	for cy in L.h:
		for cx in L.w:
			var k := L.idx(cx, cy)
			if L.cover[k] in RegionLayout.WATER_COVERS:
				continue
			var z := L.zone[k]
			if not sums.has(z):
				sums[z] = [Vector2.ZERO, 0]
			sums[z][0] += L.centre_of(cx, cy)
			sums[z][1] += 1
	for z in sums:
		var c: Vector2 = sums[z][0] / float(sums[z][1])
		var zd: Dictionary = L.zones[z]
		var text := "%d" % (int(zd["order"]) + 1)
		var p := _p(c) + Vector2(0, 70)
		draw_circle(p, 22, Color(1, 1, 1, 0.85))
		draw_arc(p, 22, 0, TAU, 40, _ink, 2.0, true)
		draw_string(GameUI.font(26, true), p + Vector2(-30, 10), text, HORIZONTAL_ALIGNMENT_CENTER, 60, 26, _ink)


func _label(text: String, at: Vector2, size: int, col: Color, bold := false, italic := false, halo := true) -> void:
	var f := GameUI.font(size, bold, italic)
	var wdt := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at - Vector2(wdt * 0.5, -size * 0.35)
	if halo:
		draw_string_outline(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(1, 1, 1, 0.75))
	draw_string(f, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func _names() -> void:
	var L := layout
	for s: Dictionary in L.settlements:
		var town: bool = s["kind"] == "town"
		_label(String(s["name"]).to_upper() if town else String(s["name"]), _p(s["pos"]) + Vector2(0, -0.0 if town else -26.0), 30 if town else 17, _ink, true)
	var wcol := Color(0.18, 0.32, 0.50)
	for wt: Dictionary in L.waters:
		if String(wt["name"]) == "" or wt["kind"] == "ringvaart":
			continue
		var pts: PackedVector2Array = wt["points"]
		var at := pts[int(pts.size() * (0.62 if wt["id"] != "trekvaart" else 0.5))]
		_label(String(wt["name"]), _p(at) + Vector2(0, -16), 17, wcol, false, true)
	for lk: Dictionary in L.lakes:
		if String(lk["name"]) == "":
			continue
		var c := Vector2.ZERO
		for q in lk["poly"]:
			c += q
		c /= (lk["poly"] as PackedVector2Array).size()
		_label(String(lk["name"]), _p(c), 22, wcol if not lk["drained"] else Color(0.25, 0.32, 0.15), false, true)
	var W: Dictionary = L.data["waters"]
	_label(String(W["north_sea"]["name"]), _p(Vector2(330, 4200)), 20, wcol, false, true)
	_label(String(W["binnenzee"]["name"]), _p(Vector2(10200, 420)), 24, wcol, false, true)
	_label("dunes", _p(Vector2(1400, 6200)), 16, Color(0.45, 0.40, 0.25), false, true)
	_label(String(W["breede"]["name"]), _p(Vector2(9000, L.breede_y(9000.0) + 40.0)), 24, Color(0.92, 0.95, 1.0), false, true, false)
	_label("BRABANT AND FLANDERS", _p(Vector2(10500, 12600)), 34, Color(0.30, 0.22, 0.20), true)
	_label("sketched: built in a later milestone", _p(Vector2(10500, 13050)), 18, Color(0.30, 0.22, 0.20), false, true)
	var bmid := L.border[int(L.border.size() * 0.72)]
	_label("the Republic", _p(bmid) + Vector2(0, -22), 16, Color(0.62, 0.10, 0.12), false, true)
	_label("the Spanish Netherlands", _p(bmid) + Vector2(0, 24), 16, Color(0.62, 0.10, 0.12), false, true)
	_label("heath and woods", _p(Vector2(15100, 4100)), 16, Color(0.35, 0.25, 0.25), false, true)


func _legend(map_size: Vector2) -> void:
	var L := layout
	var y0 := map_size.y
	draw_rect(Rect2(0, y0, map_size.x, legend_h), Color(0.975, 0.97, 0.955))
	draw_line(Vector2(0, y0), Vector2(map_size.x, y0), _ink, 2.0)
	var f := GameUI.font(20, true)
	draw_string(f, Vector2(30, y0 + 40), "World map  ·  the Dutch side (north) and Brabant and Flanders (south, sketched), c. 1660  ·  16 × 16 km  ·  seed %d" % L.seed_value, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, _ink)
	# Unlock zones.
	var x := 30.0
	var y := y0 + 80.0
	for zd: Dictionary in L.zones:
		var text := "%d  %s  ·  rep. %d  ·  %s%s" % [int(zd["order"]) + 1, zd["name"], int(zd["reputation"]), zd["reached_by"], "  (later)" if zd.get("sketch", false) else ""]
		draw_string(GameUI.font(16), Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, _ink)
		y += 26.0
	# Land.
	x = 900.0
	y = y0 + 80.0
	var items := [["Dunes", RegionLayout.Cover.DUNE], ["Old dune ridges", RegionLayout.Cover.GEEST], ["Peat meadows", RegionLayout.Cover.PEAT],
		["Drained lake", RegionLayout.Cover.DRAINED], ["River levee", RegionLayout.Cover.LEVEE], ["River basin", RegionLayout.Cover.BASIN],
		["Heath", RegionLayout.Cover.HEATH], ["Woods", RegionLayout.Cover.WOOD], ["Open fields (es)", RegionLayout.Cover.ES], ["Town / village", RegionLayout.Cover.TOWN]]
	for i in items.size():
		var col := 880.0 + (i / 5) * 200.0
		var row := y0 + 70.0 + (i % 5) * 30.0
		draw_rect(Rect2(col, row - 14, 26, 18), COVER_COLORS[items[i][1]])
		draw_string(GameUI.font(15), Vector2(col + 36, row), items[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _ink)
	# Farms.
	var farm_names := {}
	for k in L.data["farm_types"]:
		farm_names[k] = L.data["farm_types"][k]["en"]
	var counts := {}
	for fm: Dictionary in L.farms:
		counts[fm["type"]] = counts.get(fm["type"], 0) + 1
	var i2 := 0
	for k in FARM_COLORS:
		var col2 := 1300.0 + (i2 / 4) * 330.0
		var row2 := y0 + 70.0 + (i2 % 4) * 30.0
		draw_rect(Rect2(col2, row2 - 12, 20, 12), FARM_COLORS[k])
		draw_string(GameUI.font(15), Vector2(col2 + 30, row2), "%s (%d)" % [farm_names.get(k, k), counts.get(k, 0)], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _ink)
		i2 += 1
	# Lines.
	var lx := 1980.0
	var ly := y0 + 70.0
	for item in [["Dike", Color(0.38, 0.33, 0.22), 2.4, false], ["Road", Color(0.52, 0.42, 0.28), 1.8, false], ["Track / towpath", Color(0.48, 0.36, 0.24), 1.5, true], ["Ditch", Color(0.30, 0.48, 0.66, 0.8), 1.2, false], ["Zone border", Color(0.12, 0.10, 0.10), 2.0, false]]:
		if item[3]:
			for j in 4:
				draw_line(Vector2(lx + j * 12, ly - 5), Vector2(lx + j * 12 + 7, ly - 5), item[1], item[2])
		else:
			draw_line(Vector2(lx, ly - 5), Vector2(lx + 44, ly - 5), item[1], item[2])
		draw_string(GameUI.font(15), Vector2(lx + 56, ly), item[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _ink)
		ly += 30.0
	# Scale bar and north.
	var sb := Vector2(2230, y0 + 250)
	var km := 1000.0 * scale_px
	for j in 4:
		draw_rect(Rect2(sb + Vector2(j * km * 0.5, -8), Vector2(km * 0.5, 8)), _ink if j % 2 == 0 else Color.WHITE)
	draw_rect(Rect2(sb + Vector2(0, -8), Vector2(km * 2, 8)), _ink, false, 1.5)
	draw_string(GameUI.font(15), sb + Vector2(0, 24), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _ink)
	draw_string(GameUI.font(15), sb + Vector2(km * 2 - 20, 24), "2 km", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, _ink)
	var na := Vector2(2480, y0 + 120)
	draw_colored_polygon(PackedVector2Array([na + Vector2(0, -40), na + Vector2(14, 10), na + Vector2(0, 0), na + Vector2(-14, 10)]), _ink)
	draw_string(GameUI.font(18, true), na + Vector2(-7, 40), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, _ink)
