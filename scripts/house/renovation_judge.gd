class_name RenovationJudge
extends RefCounted
## How a client sees a renovated house. Like the furnishing judge there is no
## pass or fail: goals, comfort (daylight and heat in the rooms that are
## lived in), fashion, and closeness to the period's usual plan combine into
## satisfaction, which sets the fee and the reputation earned.
##
## Breaking from the period plan costs nothing by itself: what costs is a
## dark living room, one nobody can reach, a best room with no fire. The
## plan only earns remarks, weighed by how much the client cares ("norm").

## Rooms where people live and so need daylight; the rest can be dark.
const LIVED := ["voorhuis", "zijkamer", "binnenhaard", "keuken", "zaal", "kamer"]
const HEATED := ["zijkamer", "binnenhaard", "keuken", "zaal"]
## Glass per square metre of room that reads as "light enough".
const LIGHT_OK := 0.08

const GENERIC := {
	"unusual": "{what}",
	"front_room": "A front room off the voorhuis, lit from the street and warmed by its own fire.",
	"best_room": "The best room upstairs over the street, with a fire: the room for feasts and for the best furniture.",
	"kitchen_back": "The kitchen behind, away from the street, with its own hearth.",
	"modern_front": "The front is in the current fashion.",
	"old_front_windows": "Leaded cross windows with shutters still on the front: {standing}.",
	"stepped_gable": "The stepped gable: {standing}.",
	"bell_gable": "A bell gable: {standing}.",
	"sash": "Sash windows: {standing}.",
	"gilt_leather": "Gilt leather on the walls of the best room.",
	"dark_room": "The {what} has no window to the street or the yard: it will be dark all day.",
	"unreachable": "There's no way into the {what}.",
	"cold_best": "The best room has no fireplace.",
	"old_hearth": "The old hooded hearth in the {what}: from an earlier generation.",
	"bed_in_best": "A box bed in the {what}. Houses still had them, but by now the well-to-do were starting to keep beds out of the rooms where they received.",
	"no_voorhuis": "There's no voorhuis at the street door: callers walk straight into a room.",
	"plan_usual": "The plan is the one most houses of the time had: anyone would find their way.",
	"old_gable": "The {what}: {standing}.",
	"plan_off": "Most houses of the time had {what}; this one doesn't. A choice, if you meant it.",
	"money_left": "Done for well under the budget.",
}


## Judge a house for a client (a Dictionary from data/clients_*.json).
## The room use each goal asks for, so the plan remark doesn't repeat it.
const GOAL_USE := {"front_room": "zijkamer", "best_room": "zaal", "kitchen_back": "keuken"}


## Fashion is read from the taste timeline at the year the client's district
## stands at (Taste.district_year); without one, from the 1663 Oude Kade.
static func judge(house: HouseData, client: Dictionary, spent := 0.0, taste: Taste = null, year := -1.0, nudge := 0.0) -> Dictionary:
	if taste == null:
		taste = _default_taste()
	if year < 0.0:
		year = float(taste.start_year)
	var fy := taste.district_year(client.get("district", "oude_kade"), year, nudge)
	var a := analyse(house, taste, fy)
	var r := []
	var lines: Dictionary = client.get("lines", {})
	var uses: Dictionary = house.kit.get("uses", {})
	var name_of := func(rm: Dictionary) -> String:
		return String(uses.get(rm["use"], {}).get("en", "room")).to_lower()

	# Goals.
	var goals := []
	var met := 0
	for g in client.get("goals", []):
		var done := false
		match g["id"]:
			"front_room": done = not a["front_rooms"].is_empty()
			"best_room": done = not a["best_rooms"].is_empty()
			"kitchen_back": done = not a["back_kitchens"].is_empty()
			"modern_front": done = a["modern_gable"] and a["old_front_windows"] == 0 and a["fashion_parts"]["windows"] >= 0.6
			"way_through": done = a["unreachable"].is_empty() and a["voorhuis_at_door"]
		goals.append({"id": g["id"], "label": g["label"], "done": done, "have": 0, "need": 0})
		if done:
			met += 1
			if g["id"] != "way_through":
				r.append([g["id"], "good"])

	# Comfort: daylight and heat where people live.
	var lived := 0
	var lit := 0
	var warm_need := 0
	var warm := 0
	for rm in a["rooms"]:
		if rm["use"] in LIVED:
			lived += 1
			if rm["light"] >= LIGHT_OK:
				lit += 1
			elif rm["light"] < 0.01 and rm["area"] > 2.0:
				r.append(["dark_room", "bad", {"what": name_of.call(rm)}])
		if rm["use"] in HEATED:
			warm_need += 1
			if rm["heat"]:
				warm += 1
	for rm in a["unreachable"]:
		r.append(["unreachable", "bad", {"what": name_of.call(rm)}])
	if not a["voorhuis_at_door"]:
		r.append(["no_voorhuis", "bad"])
	var zaal_cold := false
	for rm in a["rooms"]:
		if rm["use"] == "zaal" and not rm["heat"]:
			zaal_cold = true
		if rm["use"] in ["zaal", "zijkamer"] and "schouw_kap" in rm["fixtures"]:
			r.append(["old_hearth", "note", {"what": name_of.call(rm)}])
		if rm["use"] in ["zaal", "zijkamer"] and "bedstede" in rm["fixtures"]:
			r.append(["bed_in_best", "note", {"what": name_of.call(rm)}])
		if rm["use"] == "zaal" and rm["wall"] == "goudleer":
			r.append(["gilt_leather", "good"])
	if zaal_cold:
		r.append(["cold_best", "bad"])
	var comfort := 0.5 * (float(lit) / maxf(lived, 1)) + 0.5 * (float(warm) / maxf(warm_need, 1))

	# Fashion, from the timeline: a choice is old when the period has a
	# better-liked one of the same kind; new while it's still coming in.
	var gable: String = house.facade.get("gable", "")
	if a["old_gable"]:
		r.append(["stepped_gable" if gable == "trapgevel" else "old_gable", "bad", {"standing": taste.standing("gable", gable, fy), "what": _en(house, "gables", gable)}])
	elif gable == "klokgevel":
		var bell := taste.value("gable", gable, fy)
		r.append(["bell_gable", "good" if bell >= 0.5 else "note", {"standing": taste.standing("gable", gable, fy)}])
	if a["old_front_windows"] > 0:
		r.append(["old_front_windows", "bad", {"standing": taste.standing("window", "kruisvenster_lood", fy)}])
	if a["sash"] > 0:
		var sv := taste.value("window", "schuifraam", fy)
		r.append(["sash", "good" if sv >= 0.6 else "note", {"standing": taste.standing("window", "schuifraam", fy)}])
	var fashion: float = a["fashion"]

	# The period plan: remarks only.
	var conform: float = a["plan"]["conform"]
	if conform > 0.8:
		r.append(["plan_usual", "note"])
	else:
		# Skip what an unmet goal already asks for: he says it in his own words.
		var wanted := []
		for g in goals:
			if not g["done"]:
				wanted.append(GOAL_USE.get(g["id"], ""))
		var said := 0
		for k in a["plan"]["missing"].size():
			if said < 2 and not (a["plan"]["missing_uses"][k] in wanted):
				r.append(["plan_off", "note", {"what": a["plan"]["missing"][k]}])
				said += 1

	# Things the period did differently: allowed, remarked on (at most three).
	var unusual := house.all_advice()
	var said := {}
	for u: Dictionary in unusual:
		if not said.has(u["text"]) and said.size() < 3:
			said[u["text"]] = true
			r.append(["unusual", "bad", {"what": u["text"]}])

	if client.get("budget", 0) and spent > 0.0 and spent < float(client["budget"]) * 0.7:
		r.append(["money_left", "good"])

	var prefs: Dictionary = client.get("prefs", {})
	var fw := float(prefs.get("fashion", 1.0))
	var nw := float(prefs.get("norm", 0.3))
	var goal_part := float(met) / maxf(goals.size(), 1)
	var penalty: float = 0.12 * a["unreachable"].size() + (0.08 if zaal_cold else 0.0) + minf(0.03 * unusual.size(), 0.09)
	var sat: float = (0.5 * goal_part + 0.22 * comfort + 0.18 * fw * fashion + 0.1 * nw * conform) / (0.5 + 0.22 + 0.18 * fw + 0.1 * nw) - penalty
	sat = clampf(sat, 0.0, 1.0)

	var reactions := []
	for x in r:
		var text: String = lines.get(x[0], GENERIC.get(x[0], x[0]))
		if x.size() > 2:
			var w: Dictionary = x[2]
			text = text.format(w)
		reactions.append({"id": x[0], "tone": x[1], "text": text, "voice": lines.has(x[0])})
	var fee := float(client.get("fee", 100)) * (0.4 + 0.8 * sat)
	return {"satisfaction": sat, "comfort": comfort, "fashion": fashion, "conform": conform, "goals": goals, "fashion_year": fy,
		"reactions": reactions, "fee": roundf(fee), "reputation": roundf(-4.0 + 16.0 * sat)}


## Facts about a house the judge reasons from.
static func analyse(house: HouseData, taste: Taste = null, fy := 1661.0) -> Dictionary:
	if taste == null:
		taste = _default_taste()
	var rooms := []
	var index := {}
	for s in house.storey_count():
		var list := house.rooms(s)
		for k in list.size():
			var rm: Dictionary = list[k]
			rm["light"] = 0.0
			rm["glass"] = 0.0
			rm["heat"] = false
			rm["fixtures"] = []
			rm["front"] = false
			rm["back"] = false
			rm["key"] = Vector2i(s, k)
			index[Vector2i(s, k)] = rooms.size()
			rooms.append(rm)
	var room_at := func(s: int, c: Vector2i) -> int:
		for i in rooms.size():
			if int(rooms[i]["s"]) == s and c in rooms[i]["cells"]:
				return i
		return -1
	var front_windows := 0
	var old_front := 0
	var sash := 0
	var entrance := -1
	var edges := {}
	var link := func(a: int, b: int) -> void:
		if a < 0 or b < 0:
			return
		if not edges.has(a):
			edges[a] = []
		if not edges.has(b):
			edges[b] = []
		edges[a].append(b)
		edges[b].append(a)
	for o in house.openings:
		var t := house.opening_type(o)
		var s := int(o["s"])
		var cells := house.opening_cells(o)
		var ri: int = room_at.call(s, cells[0])
		if o["wall"] in ["front", "back"]:
			var r := house.opening_range(o)
			var sp := house.opening_span(o)
			var glass := (r.y - r.x) * (sp.y - sp.x) * float(t.get("glaze", 0.0))
			if ri >= 0:
				rooms[ri]["glass"] += glass
				if o["wall"] == "front" and t.get("kind", "") == "window":
					rooms[ri]["front"] = true
				if o["wall"] == "back" and t.get("kind", "") == "window":
					rooms[ri]["back"] = true
			if o["wall"] == "front" and t.get("kind", "") == "window" and s < house.attic():
				front_windows += 1
				if _behind(taste, "window", o["type"], fy):
					old_front += 1
			if o["type"] == "schuifraam":
				sash += 1
			if o["wall"] == "front" and t.get("kind", "") == "door" and s == 0:
				entrance = ri
		elif o["wall"] == "p" and t.get("kind", "") == "door":
			link.call(ri, room_at.call(s, cells[1]))
	for f in house.fixtures:
		var t := house.fixture_type(f)
		var rect := house.fixture_rect(f)
		var ri: int = room_at.call(int(f["s"]), rect.position)
		if ri >= 0:
			rooms[ri]["fixtures"].append(f["type"])
			if t.get("heat", false):
				rooms[ri]["heat"] = true
		if t.get("stair", false):
			link.call(ri, room_at.call(int(f["s"]) + 1, rect.position))
	for rm in rooms:
		rm["light"] = float(rm["glass"]) / maxf(float(rm["area"]), 0.1)
	# Who can be reached from the street door.
	var seen := {}
	if entrance >= 0:
		var stack := [entrance]
		seen[entrance] = true
		while not stack.is_empty():
			var i: int = stack.pop_back()
			for j in edges.get(i, []):
				if not seen.has(j):
					seen[j] = true
					stack.append(j)
	var unreachable := []
	for i in rooms.size():
		if not seen.has(i) and float(rooms[i]["area"]) > 1.5:
			unreachable.append(rooms[i])
	var front_rooms := []
	var best_rooms := []
	var back_kitchens := []
	var cooks_in_binnenhaard := false
	for st in house.period_plan().get("storeys", []):
		for reg in st:
			if reg["use"] == "binnenhaard":
				cooks_in_binnenhaard = true
	for rm in rooms:
		var s := int(rm["s"])
		if s == 0 and rm["use"] == "zijkamer" and rm["front"] and rm["heat"]:
			front_rooms.append(rm)
		if s >= 1 and s < house.attic() and rm["use"] == "zaal" and rm["front"] and rm["heat"]:
			best_rooms.append(rm)
		# A kitchen with its kitchen hearth, or, where the usual plan for the
		# house still cooks there, the binnenhaard with its open hearth.
		if (rm["use"] == "keuken" and "keukenschouw" in rm["fixtures"]) or (cooks_in_binnenhaard and rm["use"] == "binnenhaard" and "schouw_kap" in rm["fixtures"]):
			var touches_front := false
			for c in rm["cells"]:
				if (c as Vector2i).y == 0:
					touches_front = true
					break
			if not touches_front:
				back_kitchens.append(rm)
	var gable: String = house.facade.get("gable", "")
	var hf := taste.house_fashion(house, fy)
	return {"fashion": hf["fashion"], "fashion_parts": hf["parts"],
		"old_gable": _behind(taste, "gable", gable, fy), "modern_gable": not _behind(taste, "gable", gable, fy) and taste.value("gable", gable, fy) >= 0.5,
		"modern_decor": not _behind(taste, "decor", house.facade.get("decor", ""), fy),"rooms": rooms, "unreachable": unreachable, "voorhuis_at_door": entrance >= 0 and rooms[entrance]["use"] == "voorhuis",
		"front_rooms": front_rooms, "best_rooms": best_rooms, "back_kitchens": back_kitchens,
		"front_windows": front_windows, "old_front_windows": old_front, "sash": sash, "plan": plan_match(house)}


static var _taste_cache: Taste


static func _default_taste() -> Taste:
	if _taste_cache == null:
		_taste_cache = Taste.load_file()
	return _taste_cache


## True if the period has a clearly better-liked choice of the same kind.
static func _behind(taste: Taste, group: String, id: String, fy: float) -> bool:
	var v := taste.value(group, id, fy)
	var best := v
	for k in taste.data["features"].get(group, {}):
		best = maxf(best, taste.value(group, k, fy))
	return best - v > 0.3


static func _en(house: HouseData, table: String, id: String) -> String:
	return String(house.kit.get(table, {}).get(id, {}).get("en", id))


## How closely the house follows the period plan: the share of the plan's
## regions whose cells are mostly used as the plan has them, and what the
## plan has that the house doesn't ("a side room at the front").
static func plan_match(house: HouseData) -> Dictionary:
	var plan: Dictionary = house.period_plan()
	var storeys: Array = plan.get("storeys", [])
	var uses: Dictionary = house.kit.get("uses", {})
	var total := 0
	var ok := 0
	var missing := []
	var missing_uses := []
	for s in mini(storeys.size(), house.storey_count()):
		for reg in storeys[s]:
			var rc: Array = reg["rect"]
			var n := 0
			var same := 0
			for i in range(int(rc[0]), int(rc[2])):
				for j in range(int(rc[1]), int(rc[3])):
					n += 1
					if house.cell_info(s, Vector2i(i, j)).get("use", "") == reg["use"]:
						same += 1
			total += 1
			if n > 0 and float(same) / n >= 0.6:
				ok += 1
			else:
				var where := "at the front" if int(rc[1]) == 0 else "behind"
				if s > 0:
					where += " upstairs" if s < house.attic() else " in the attic"
				missing.append("a %s %s" % [String(uses.get(reg["use"], {}).get("en", reg["use"])).to_lower(), where])
				missing_uses.append(reg["use"])
	return {"conform": float(ok) / maxf(total, 1), "missing": missing, "missing_uses": missing_uses}
