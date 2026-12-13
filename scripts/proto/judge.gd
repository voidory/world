class_name Judge
extends RefCounted
## How a client (or later, a buyer and a district) sees a furnished room.
##
## There is no pass or fail. Three qualities (propriety, comfort, light) and
## a taste fit on the period's own axes combine into satisfaction, which sets
## the fee and the reputation earned. Reactions explain why, in the client's
## voice where they have one, and each teaches something about how the
## period lived.

## Saturation of each taste axis: how much of a thing makes a room "full" of it.
const TASTE_K := {"show": 4.0, "porcelain": 1.0, "pictures": 2.0, "learning": 1.2, "comfort": 1.8}

const GENERIC := {
	"chairs_orderly": "The chairs stand against the walls and at the table, as they should when callers come.",
	"chairs_adrift": "Chairs left in the middle of the room look as if the household has just got up. When no one sits, chairs stand against the walls.",
	"carpet_on_table": "A Turkish carpet on the table: you see at once this is a house of standing.",
	"garniture": "Porcelain along the top of the cupboard: the cupboard and its treasure, both on show.",
	"table_light": "The table stands in the window light: good for letters and needlework.",
	"mirror_light": "The mirror near the window doubles the daylight.",
	"hearth_chair": "A chair by the hearth for the cold months.",
	"stoof": "A foot warmer by the chair: the tiles are cold in winter.",
	"pictures_many": "Pictures on the walls: a Dutch house without paintings looks poor.",
	"no_pictures": "Bare walls. Even a baker's house has a picture or two.",
	"learning": "{what}: the marks of a cultivated household.",
	"passage": "Callers can walk from the street door to the back room without squeezing past anything.",
	"passage_blocked": "There's no clear way from the street door to the back room.",
	"rush_chairs": "Rush chairs belong in the kitchen, not the front room.",
	"chest_old": "A chest in the front room is old-fashioned now; people expect a cupboard.",
	"too_few_seats": "Where will callers sit?",
	"too_showy": "Too much display ({what}): it smells of new money.",
	"too_plain": "It is clean, but bare. People will think the family has come down in the world.",
	"cluttered": "So many things: a front room should have space to breathe.",
	"chandelier": "A brass crown: it will be lit when there are guests.",
	"bare": "The room is still nearly empty.",
	"unusual": "{what}",
}


## Evaluate a room for a client (a Dictionary from data/clients_*.json).
static func judge(room: RoomState, client: Dictionary) -> Dictionary:
	var spec := room.spec
	var chairs: Array[Dictionary] = []
	var tables: Array[Dictionary] = []
	var n_pictures := 0
	var seats := 0
	var cushions := 0
	var coverage := 0.0
	var sums := {}
	for t in Catalogue.TAGS:
		sums[t] = 0.0
	var kinds := {}
	for p in room.pieces:
		var it := room.item_of(p)
		var k: String = it["kind"]
		kinds[k] = kinds.get(k, 0) + 1
		for t in it.get("tags", {}):
			sums[t] += it["tags"][t]
		if k == "chair":
			chairs.append(p)
		if k == "table":
			tables.append(p)
		if k in ["chair", "bench"]:
			seats += int(it.get("seats", 1))
		if k == "cushion":
			cushions += 1
		if k in ["picture", "map"]:
			n_pictures += 1
		if it["placement"] == "floor":
			coverage += it["size_v"].x * it["size_v"].z
	coverage /= spec.width * spec.depth

	var r := []  # reactions: [id, tone]
	# Order: chairs against a wall or drawn up to a table, facing out.
	var orderly := 0
	for c in chairs:
		if _chair_orderly(room, c, tables):
			orderly += 1
	var order := 1.0 if chairs.is_empty() else float(orderly) / chairs.size()
	if chairs.size() >= 2:
		r.append(["chairs_orderly", "good"] if order >= 0.75 else ["chairs_adrift", "bad"] if order < 0.5 else [])
	var passage := path_clear(room)
	r.append(["passage", "good"] if passage else ["passage_blocked", "bad"])
	var has_cupboard: bool = kinds.has("cupboard")
	if kinds.has("chest") and not has_cupboard:
		r.append(["chest_old", "bad"])
	var rush := 0
	for c in chairs:
		if c["id"] == "biezen_stoel":
			rush += 1
	if rush > 0:
		r.append(["rush_chairs", "bad"])
	if seats < 4 and room.pieces.size() >= 3:
		r.append(["too_few_seats", "bad"])

	var carpet := false
	var garniture := false
	for p in room.pieces:
		var it := room.item_of(p)
		if it["kind"] == "carpet" and p["host"] >= 0:
			carpet = true
		if it["kind"] == "porcelain" and p["host"] >= 0 and room.item_of(room.get_piece(p["host"]))["kind"] == "cupboard":
			garniture = true
	if carpet:
		r.append(["carpet_on_table", "good"])
	if garniture:
		r.append(["garniture", "good"])

	# Light: a table in a window's light, a mirror near a window, candles.
	var table_light := false
	for t in tables:
		if _near_window(spec, t["pos"], 2.0):
			table_light = true
	var mirror_light := false
	for p in room.pieces:
		if room.item_of(p)["kind"] == "mirror" and _mirror_near_window(spec, p):
			mirror_light = true
	if table_light:
		r.append(["table_light", "good"])
	if mirror_light:
		r.append(["mirror_light", "good"])
	if kinds.has("chandelier"):
		r.append(["chandelier", "good"])

	# Warmth: a chair by the hearth, a foot warmer by a chair.
	var hearth := false
	var fp: Dictionary = spec.fixture("fireplace")
	if not fp.is_empty():
		var rect: Rect2 = fp["rect"]
		var n := RoomSpec.wall_normal(fp.get("wall", "left"))
		var rc := rect.get_center()
		var front := rc + n * (absf(n.x) * rect.size.x + absf(n.y) * rect.size.y) * 0.5
		for c in chairs:
			if Vector2(c["pos"].x, c["pos"].z).distance_to(front) < 1.7:
				hearth = true
	var stoof := false
	for p in room.pieces:
		if room.item_of(p)["kind"] == "warmer":
			for c in chairs:
				if Vector2(c["pos"].x - p["pos"].x, c["pos"].z - p["pos"].z).length() < 0.9:
					stoof = true
	if hearth:
		r.append(["hearth_chair", "good"])
	if stoof:
		r.append(["stoof", "good"])
	if n_pictures >= 3:
		r.append(["pictures_many", "good"])
	elif room.pieces.size() >= 4 and n_pictures == 0:
		r.append(["no_pictures", "bad"])
	var learned := []
	if kinds.has("map"):
		learned.append("the map")
	if kinds.has("instrument") or kinds.has("instrument_small"):
		learned.append("the music")
	if not learned.is_empty():
		var w := _join(learned)
		r.append(["learning", "good", {"what": _sentence_start(w), "What": _sentence_start(w)}])
	# What the period did differently: allowed, but remarked on (at most
	# three remarks), and each costs a little propriety.
	var unusual := room.all_advice()
	var said := {}
	var dark := false
	for a: Dictionary in unusual:
		var text: String = a["text"]
		if text.contains("window"):
			dark = true
		if not said.has(text) and said.size() < 3:
			said[text] = true
			r.append(["unusual", "bad", {"what": text}])
	var clutter := clampf((coverage - 0.3) / 0.2, 0.0, 1.0)
	if clutter > 0.3:
		r.append(["cluttered", "bad"])

	# Taste on the period's axes.
	var levels := {}
	var fit_num := 0.0
	var fit_den := 0.0
	var prefs: Dictionary = client.get("prefs", {})
	for t in Catalogue.TAGS:
		levels[t] = 1.0 - exp(-sums[t] / TASTE_K[t])
		if prefs.has(t):
			var w: float = prefs[t]["weight"]
			fit_num += w * absf(levels[t] - prefs[t]["target"])
			fit_den += w
	var fit := 1.0 - (fit_num / fit_den if fit_den > 0 else 0.0)
	if prefs.has("show") and room.pieces.size() >= 4:
		var d: float = levels["show"] - prefs["show"]["target"]
		if d > 0.22:
			var showy := _showiest(room, client)
			r.append(["too_showy", "bad", {"what": showy, "What": _sentence_start(showy)}])
		elif d < -0.25:
			r.append(["too_plain", "bad"])

	var n_chairs := maxf(chairs.size(), 1)
	var cupboard_v := 1.0 if has_cupboard else 0.5 if kinds.has("chest") else 0.0
	var propriety: float = 0.2 * minf(seats / 4.0, 1.0) + 0.2 * order + 0.15 * float(passage) + 0.15 * cupboard_v \
		+ 0.1 * float(not tables.is_empty()) + 0.2 * minf(n_pictures / 4.0, 1.0) - 0.2 * clutter - (0.1 if rush > 0 else 0.0) \
		- minf(0.04 * unusual.size(), 0.12)
	var comfort: float = 0.3 * levels["comfort"] + 0.2 * minf(cushions / n_chairs, 1.0) + 0.15 * float(carpet) + 0.15 * float(stoof) + 0.2 * float(hearth)
	var light: float = 0.4 + 0.25 * float(table_light) + 0.15 * float(mirror_light) + (0.2 if kinds.has("chandelier") else 0.1 if kinds.has("candle") else 0.0)
	propriety = clampf(propriety, 0.0, 1.0)
	comfort = clampf(comfort, 0.0, 1.0)
	if dark:
		light -= 0.15
	light = clampf(light, 0.0, 1.0)
	var sat: float = 0.4 * fit + 0.3 * propriety + 0.15 * comfort + 0.15 * light
	if room.pieces.size() < 3:
		sat *= 0.3
		r.append(["bare", "bad"])

	# Goals: soft, shown as a checklist with progress.
	var goals := []
	for g: Dictionary in client.get("goals", []):
		var done := false
		var have := 0
		match g["id"]:
			"cupboard": done = has_cupboard
			"carpet_on_table": done = carpet
			"pictures":
				have = n_pictures
				done = have >= int(g["need"])
			"seats":
				have = seats
				done = have >= int(g["need"])
			"hearth": done = hearth and passage
		goals.append({"id": g["id"], "label": g["label"], "done": done, "have": have, "need": int(g.get("need", 0))})

	var lines: Dictionary = client.get("lines", {})
	var reactions := []
	for x in r:
		if x.is_empty():
			continue
		var text: String = lines.get(x[0], GENERIC[x[0]])
		if x.size() > 2:
			text = text.format(x[2])
		reactions.append({"id": x[0], "tone": x[1], "text": text, "voice": lines.has(x[0])})
	return {
		"propriety": propriety, "comfort": comfort, "light": light,
		"levels": levels, "fit": fit, "satisfaction": sat,
		"fee": roundi(float(client.get("fee", 0)) * (0.5 + sat)),
		"reputation": roundi((sat - 0.55) * 20.0),
		"goals": goals, "reactions": reactions,
	}


static func _chair_orderly(room: RoomState, c: Dictionary, tables: Array[Dictionary]) -> bool:
	var p := Vector2(c["pos"].x, c["pos"].z)
	var rot: float = c["rot"]
	var front := Vector2(-sin(rot), -cos(rot))
	var depth: float = room.item_of(c)["size_v"].z
	var nw: Array = room.spec.nearest_wall(p)
	if nw[0] < depth * 0.5 + 0.25 and front.dot(RoomSpec.wall_normal(nw[1])) > 0.85:
		return true
	for t in tables:
		var poly := room.footprint(t["id"], t["pos"], t["rot"])
		var closest := _closest_on_poly(poly, p)
		if closest.distance_to(p) < depth * 0.5 + 0.3 and front.dot((closest - p).normalized()) > 0.7:
			return true
	return false


static func _closest_on_poly(poly: PackedVector2Array, p: Vector2) -> Vector2:
	if Geometry2D.is_point_in_polygon(p, poly):
		return p
	var best := poly[0]
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


static func _near_window(spec: RoomSpec, pos: Vector3, reach: float) -> bool:
	for w in spec.windows():
		if w["wall"] == "street" and pos.z < reach and pos.x > w["a"] - 0.4 and pos.x < w["b"] + 0.4:
			return true
	return false


static func _mirror_near_window(spec: RoomSpec, p: Dictionary) -> bool:
	var wall: String = p["wall"]
	if wall == "street":
		return true
	if wall in ["left", "right"]:
		return p["pos"].z < 2.5
	return false


## Is there a way at least 0.6 m wide from the street door to the back door?
static func path_clear(room: RoomState) -> bool:
	var spec := room.spec
	var a := spec.door("street")
	var b := spec.door("back")
	if a.is_empty() or b.is_empty():
		return true
	var cell := 0.1
	var nx := int(spec.width / cell)
	var nz := int(spec.depth / cell)
	var blocked := PackedByteArray()
	blocked.resize(nx * nz)
	var polys := []
	for p in room.pieces:
		if room.item_of(p)["placement"] == "floor":
			polys.append(room.footprint(p["id"], p["pos"], p["rot"], 0.3))
	for f in spec.fixtures:
		polys.append(RoomState._rect_poly((f["rect"] as Rect2).grow(0.3)))
	for j in nz:
		for i in nx:
			var q := Vector2((i + 0.5) * cell, (j + 0.5) * cell)
			if q.x < 0.3 or q.x > spec.width - 0.3:
				blocked[j * nx + i] = 1
				continue
			for poly in polys:
				if Geometry2D.is_point_in_polygon(q, poly):
					blocked[j * nx + i] = 1
					break
	var start := Vector2i(int((a["a"] + a["b"]) * 0.5 / cell), 1)
	var goal := Vector2i(int((b["a"] + b["b"]) * 0.5 / cell), nz - 2)
	blocked[start.y * nx + start.x] = 0
	blocked[goal.y * nx + goal.x] = 0
	var seen := PackedByteArray()
	seen.resize(nx * nz)
	var queue: Array[Vector2i] = [start]
	seen[start.y * nx + start.x] = 1
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		if c == goal:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x >= nx or n.y >= nz:
				continue
			var k := n.y * nx + n.x
			if seen[k] == 0 and blocked[k] == 0:
				seen[k] = 1
				queue.append(n)
	return false


## Kinds each goal asks for: a client doesn't call showy what she asked for.
const GOAL_KINDS := {"cupboard": ["cupboard"], "carpet_on_table": ["carpet"], "pictures": ["picture"], "seats": ["chair", "bench"]}


## The two showiest pieces the client did not ask for, as words: "a brass
## chandelier and a porcelain garniture". Falls back to all pieces.
static func _showiest(room: RoomState, client: Dictionary) -> String:
	var asked := []
	for g in client.get("goals", []):
		asked.append_array(GOAL_KINDS.get(g["id"], []))
	var best := {}
	for strict in [true, false]:
		for p in room.pieces:
			var it := room.item_of(p)
			var show: float = it.get("tags", {}).get("show", 0.0)
			if show < 0.3 or (strict and it["kind"] in asked):
				continue
			best[it["en"]] = maxf(best.get(it["en"], 0.0), show)
		if not best.is_empty():
			break
	var names := best.keys()
	names.sort_custom(func(a, b) -> bool: return best[a] > best[b])
	var words := []
	for n in names.slice(0, 2):
		words.append(_article(String(n).to_lower()))
	return _join(words)


static func _article(noun: String) -> String:
	return ("an " if noun[0] in "aeiou" else "a ") + noun


static func _join(words: Array) -> String:
	if words.size() <= 1:
		return "".join(words)
	return ", ".join(words.slice(0, -1)) + " and " + words[-1]


static func _sentence_start(s: String) -> String:
	return s.left(1).to_upper() + s.substr(1)
