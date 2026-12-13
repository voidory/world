class_name Taste
extends RefCounted
## Taste in the Dutch Republic over time, and where each district of the
## game's towns stands on it. Data in data/taste_<period>.json.
##
## Taste follows the documented curve; a district lives a few years behind
## the leading edge ("lag"), and the houses the player sells pull it a
## little along that same curve ("nudge"), never past what the leading
## district knows that year. So the game can speed up or hold back a
## district, but it can't invent a fashion that never was.

var data: Dictionary
var start_year := 1663
var years_per_job := 2


static func load_file(path := "res://data/taste_1660.json") -> Taste:
	var t := Taste.new()
	t.data = JSON.parse_string(FileAccess.get_file_as_string(path))
	t.start_year = int(t.data.get("start_year", 1663))
	t.years_per_job = int(t.data.get("years_per_job", 2))
	return t


## A piecewise straight curve of [year, value] points, flat beyond its ends.
static func curve(points: Array, year: float) -> float:
	if points.is_empty():
		return 0.5
	if year <= float(points[0][0]):
		return float(points[0][1])
	for i in range(1, points.size()):
		var y0 := float(points[i - 1][0])
		var y1 := float(points[i][0])
		if year <= y1:
			var k := (year - y0) / maxf(y1 - y0, 0.001)
			return lerpf(float(points[i - 1][1]), float(points[i][1]), k)
	return float(points[-1][1])


## How fashionable a choice is at a (fashion) year: 1 at its height, about
## 0.25 old-fashioned, 0 not yet known. Unknown choices are neutral (0.5).
func value(group: String, id: String, year: float) -> float:
	var f: Dictionary = data["features"].get(group, {}).get(id, {})
	if f.is_empty():
		return 0.5
	return curve(f["points"], year)


## The factor on a client's liking for a furnishing taste (show, porcelain...).
func tag(name: String, year: float) -> float:
	var t: Dictionary = data.get("tags", {}).get(name, {})
	return curve(t.get("points", []), year) if not t.is_empty() else 1.0


func district(id: String) -> Dictionary:
	return data["districts"].get(id, {})


func district_ids() -> Array:
	return data["districts"].keys()


func town(id: String) -> Dictionary:
	return data["towns"].get(id, {})


## The year a district's taste stands at: the real year less its lag, moved
## by what the player has sold there, never ahead of the leading edge.
func district_year(id: String, year: float, nudge := 0.0) -> float:
	var d := district(id)
	return minf(year - float(d.get("lag", 0)) + nudge, year)


## Words for where a choice stands: "the height of fashion", "going out"...
func standing(group: String, id: String, year: float) -> String:
	var v := value(group, id, year)
	var later := value(group, id, year + 6.0)
	if v < 0.05:
		return "not yet seen"
	if v >= 0.9:
		return "the height of fashion" if later >= v - 0.05 else "in fashion, but past its best"
	if later > v + 0.1:
		return "new and coming in"
	if v <= 0.35:
		return "old-fashioned"
	return "going out" if later < v - 0.1 else "accepted"


## The most fashionable choice of a kind (gable, window, ...) at a year.
func best(group: String, year: float) -> String:
	var top := ""
	var top_v := -1.0
	for k in data["features"].get(group, {}):
		var v := value(group, k, year)
		if v > top_v:
			top = k
			top_v = v
	return top


## The fashion of a house at a year, 0..1: its gable, the front's windows,
## the fireplaces in lived rooms, wall and floor finishes, the front's
## decoration. Also returns the parts, for remarks.
func house_fashion(house: HouseData, year: float) -> Dictionary:
	var parts := {}
	parts["gable"] = value("gable", house.facade.get("gable", "trapgevel"), year)
	parts["decor"] = value("decor", house.facade.get("decor", "speklagen"), year)
	var wins := []
	for o in house.openings:
		if o["wall"] == "front" and house.opening_type(o).get("kind", "") == "window" and o["type"] != "hijsdeur":
			wins.append(value("window", o["type"], year))
	parts["windows"] = _mean(wins, 0.5)
	var fires := []
	for f in house.fixtures:
		if house.fixture_type(f).get("heat", false) and f["type"] != "keukenschouw":
			fires.append(value("fireplace", f["type"], year))
	parts["fireplaces"] = _mean(fires, 0.5)
	# Finishes, weighed by the area of the rooms that show them, kitchen and
	# attic left out (nobody judged a house by them).
	var walls := []
	var floors := []
	for s in house.storey_count():
		for rm in house.rooms(s):
			if rm["use"] in ["keuken", "zolder", "opslag", "gang"]:
				continue
			var n := maxi(1, int(rm["area"]))
			for i in n:
				walls.append(value("wall", rm.get("wall", "witkalk"), year))
				floors.append(value("floor", rm.get("floor", "grenen"), year))
	parts["walls"] = _mean(walls, 0.5)
	parts["floors"] = _mean(floors, 0.5)
	var w := {"gable": 0.3, "windows": 0.25, "fireplaces": 0.15, "walls": 0.12, "floors": 0.1, "decor": 0.08}
	var total := 0.0
	for k in w:
		total += w[k] * float(parts[k])
	return {"fashion": total, "parts": parts}


static func _mean(a: Array, empty: float) -> float:
	if a.is_empty():
		return empty
	var s := 0.0
	for v in a:
		s += float(v)
	return s / a.size()


## What has moved a district's nudge after the player sells a house there:
## ahead of the district pulls it on, behind holds it back.
func nudge_after_sale(id: String, house: HouseData, year: float, nudge: float) -> float:
	var n: Dictionary = data.get("nudge", {})
	var here: float = house_fashion(house, district_year(id, year, nudge))["fashion"]
	var lead: float = house_fashion(house, year)["fashion"]
	var step := 0.0
	if lead > here + float(n.get("threshold", 0.1)):
		step = float(n.get("ahead", 1.0))
	elif here > lead + float(n.get("threshold", 0.1)):
		step = float(n.get("behind", -0.5))
	var out := clampf(nudge + step, float(n.get("min", -2.0)), float(n.get("max", 3.0)))
	# Never past the leading edge.
	return minf(out, float(district(id).get("lag", 0)))


## The talk of a district: what is coming in and what is going out there,
## for the town board. [{group, id, standing}]
func talk(id: String, year: float, nudge := 0.0, kit: Dictionary = {}) -> Array:
	var y := district_year(id, year, nudge)
	var out := []
	for g in data["features"]:
		for k in data["features"][g]:
			var st := standing(g, k, y)
			if st in ["new and coming in", "going out", "in fashion, but past its best"]:
				out.append({"group": g, "id": k, "standing": st, "name": _name(kit, g, k)})
	return out


static func _name(kit: Dictionary, group: String, id: String) -> String:
	var table := {"gable": "gables", "window": "openings", "fireplace": "fixtures", "decor": "decor"}
	var e: Dictionary = {}
	if group in ["wall", "floor"]:
		e = kit.get("finishes", {}).get(group, {}).get(id, {})
	elif table.has(group):
		e = kit.get(table[group], {}).get(id, {})
	return String(e.get("en", id))
