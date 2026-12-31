class_name Study
extends RefCounted
## Looking closely: what you can study in the region (F) and what the
## sketchbook knows. Every entry comes from the sourced data, never made up
## here: gables, windows, doors and ornament from building_1660.json, farms
## from region_holland.json, canal-house types from street_1660.json, the
## other buildings from study_1660.json.
##
## An entry: {id ("gable:halsgevel"), group, name, en, date, note, source}.
## A reading of something seen: {title, sub, lines: Array of {id, text,
## new}, reading: String (dating a front by eye), ids}.

const DATA := "res://data/study_1660.json"
## How far you can study from (m), and how far off the middle of the view
## a thing may be (radians).
const REACH := 70.0
const CONE := 0.3

var data: Dictionary
var kit: Dictionary
var farms: Dictionary
var types: Dictionary
var taste: Taste
var _entries := {}
var _order := {}


func _init(p_taste: Taste, p_kit: Dictionary) -> void:
	taste = p_taste
	kit = p_kit
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	var region: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/region_holland.json"))
	farms = region.get("farm_types", {})
	var street: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/street_1660.json"))
	types = street.get("types", {})
	for g: Dictionary in data["groups"]:
		_order[g["id"]] = []
	for group: String in ["gable", "decor"]:
		var src: Dictionary = kit["gables" if group == "gable" else "decor"]
		for k: String in src:
			_add(group, k, src[k])
	for k: String in kit["openings"]:
		var o: Dictionary = kit["openings"][k]
		if o.get("kind", "") == "window" and k != "hijsdeur":
			_add("window", k, o)
		elif k.begins_with("voordeur"):
			_add("door", k, o)
	for k: String in types:
		var t: Dictionary = types[k]
		_add("type", k, {"name": t["name"], "en": t["en"], "date": "", "note": t["note"],
			"source": "The game's own types, sized from the plots of the old cores (street_1660.json)."})
	for k: String in farms:
		var f: Dictionary = farms[k]
		_add("farm", k, {"name": f["name"], "en": f["en"], "date": "", "note": "%s %s" % [f["form"], "Found: %s." % f["where"]],
			"source": "%s %s" % [f["source"], f["confidence"]]})
	for k: String in data["sites"]:
		var s: Dictionary = data["sites"][k]
		_add(String(s["group"]), k, s)
	var gardens: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/gardens_1660.json"))
	var from: Dictionary = data.get("garden_from_pieces", {})
	for k: String in from.get("ids", []):
		var pc: Dictionary = gardens["pieces"].get(k, {})
		var src: Array = []
		for sid: String in pc.get("sources", []):
			src.append(String(gardens["sources"].get(sid, sid)))
		_add("garden", k, {"name": pc.get("name", k), "en": pc.get("name", k), "date": "",
			"note": "%s. %s" % [pc.get("what", ""), pc.get("note", "")],
			"source": " ".join(src) if not src.is_empty() else String(from.get(k + "_source", ""))})


func _add(group: String, key: String, d: Dictionary) -> void:
	var id := "%s:%s" % [group, key]
	_entries[id] = {"id": id, "group": group, "key": key, "name": d.get("name", key), "en": d.get("en", ""),
		"date": d.get("date", ""), "note": d.get("note", ""), "source": d.get("source", "")}
	(_order[group] as Array).append(id)


func entry(id: String) -> Dictionary:
	return _entries.get(id, {})


## "Neck gable, Halsgevel"; the one name when both are the same.
func names(id: String) -> String:
	var e := entry(id)
	return e["en"] if String(e["en"]) == String(e["name"]) or String(e["name"]) == "" else "%s, %s" % [e["en"], e["name"]]


func groups() -> Array:
	return data["groups"]


## The ids in a group, in the data's order.
func ids_in(group: String) -> Array:
	return _order.get(group, [])


## The entry for a site of a kind, or "" if there's nothing to study there.
func site_id(s: Dictionary) -> String:
	var kind: String = s["kind"]
	if farms.has(kind):
		return "farm:" + kind
	if kind == "ship":
		return "water:fluit"
	if _entries.has("garden:" + kind):
		return "garden:" + kind
	if data["sites"].has(kind):
		return "%s:%s" % [data["sites"][kind]["group"], kind]
	return ""


## A canal-house front read by eye: its type, gable, ornament, windows and
## door, and when the front was likely built, from the gable and the
## ornament (windows and doors were changed too often to date by).
## front: {gable, decor, window, door}; built, since: years (the house's
## own, told by a neighbour once you've read it); district for fashion.
func read_front(type: String, front: Dictionary, district: String, year: float, built := 0, since := 0) -> Dictionary:
	var dy := taste.district_year(district, year) if district != "" else year
	var ids: Array = []
	var lines: Array = []
	if types.has(type):
		ids.append("type:" + type)
		lines.append({"id": "type:" + type, "text": "%s, %s" % [types[type]["en"], types[type]["name"]]})
	for g: String in ["gable", "decor", "window", "door"]:
		var k: String = front.get(g, "")
		var e := entry("%s:%s" % [g, k])
		if e.is_empty():
			continue
		ids.append(e["id"])
		var words := ""
		if g != "door" and taste.data.get("features", {}).get(g, {}).has(k):
			words = taste.standing(g, k, dy)
		lines.append({"id": e["id"], "text": "%s%s%s" % [names(e["id"]),
			"  ·  %s" % e["date"] if e["date"] != "" else "", "  ·  here in %d, %s" % [int(year), words] if words != "" else ""]})
	return {"ids": ids, "lines": lines, "reading": date_front(front, built, since)}


## When a front was built, read from its gable and ornament: "" if they
## say nothing. Says so when the two disagree (a front rebuilt above, or
## old ornament kept), and what the neighbours say, when known.
func date_front(front: Dictionary, built := 0, since := 0) -> String:
	var dating: Dictionary = data["dating"]
	var lo := 0
	var hi := 9999
	var clues: Array[String] = []
	var clash := false
	for g: String in ["gable", "decor"]:
		var r: Array = dating.get(g, {}).get(front.get(g, ""), [])
		if r.is_empty():
			continue
		clues.append(String(entry("%s:%s" % [g, front[g]]).get("en", front[g])).to_lower())
		if int(r[0]) > hi or int(r[1]) < lo:
			clash = true
		lo = maxi(lo, int(r[0]))
		hi = mini(hi, int(r[1]))
	if clues.is_empty():
		return ""
	var s := ""
	if clash:
		s = "The %s and the %s don't belong to the same years: one was changed later." % [clues[0], clues[1]]
	elif hi - lo < 10:
		# Ranges that barely meet: built just as fashion turned, or more
		# likely changed since; the eye can't tell which.
		s = "The %s and the %s barely belong to the same years: built about %d, as fashion turned, or one was changed later." % [clues[0], clues[1], lo]
	elif hi >= 1700:
		s = "The %s: built in %d or after." % [" and the ".join(clues), lo]
	else:
		s = "The %s: built between about %d and %d." % [" and the ".join(clues), lo, hi]
	if built > 0:
		s += "  A neighbour says it went up in %d%s." % [built, (", the front redone in %d" % since) if since > built else ""]
	return s


## The thing nearest the middle of the view within reach: {kind: "site",
## i, s} or {}. from/fwd: the camera's eye and look; sites: RegionSites.
## sees: (eye, point, radius) -> bool, whether the point is in sight; the nearest
## few candidates are tried in order of score.
func pick(from: Vector3, fwd: Vector3, sites: RegionSites, height_at: Callable, sees := Callable()) -> Dictionary:
	var found: Array = []
	for i in sites.list.size():
		var s: Dictionary = sites.list[i]
		var p: Vector2 = s["pos"]
		var d := p.distance_to(Vector2(from.x, from.z))
		if d > REACH or d < 0.5:
			continue
		if site_id(s) == "" and not (s["kind"] == "house" and s.has("town")):
			continue
		var y: float = height_at.call(p.x, p.y) + 3.0
		var to := (Vector3(p.x, y, p.y) - from).normalized()
		var a := acos(clampf(to.dot(fwd.normalized()), -1.0, 1.0))
		# Wide buildings fill more of the view: allow a little more off-centre.
		var sz: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3(6, 4, 6)) * (s.get("scale", Vector3.ONE) as Vector3)
		var room := atan2(maxf(sz.x, sz.z) * 0.35, d)
		if a > CONE + room:
			continue
		var score := maxf(a - room, 0.0) * 40.0 + d * 0.05
		# Trees are everywhere: a building in view comes first.
		if site_id(s).begins_with("garden:"):
			score += 4.0
		found.append({"kind": "site", "i": i, "s": s, "score": score, "at": Vector3(p.x, y, p.y), "r": maxf(sz.x, sz.z) * 0.6 + 3.0})
	found.sort_custom(func(x, z): return float(x["score"]) < float(z["score"]))
	for c: Dictionary in found.slice(0, 6):
		if not sees.is_valid() or sees.call(from, c["at"], c["r"]):
			return c
	return {}
