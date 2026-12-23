class_name StreetHouses
extends RefCounted
## The houses along the old cores' canals, each a whole house as data (rooms,
## stairs, a hearth, its front) made from its plot and a type in
## data/street_1660.json, and checked by the same rules as build mode. Only
## their fronts change after: what was in fashion in the district the year
## the house was built, then, as the years pass, brought up to date by its
## owner when it has gone out (sooner where the player's work has moved the
## district on: Career.nudges).
##
## A house: {id, site (index in RegionSites.list), town, district, type,
## width, depth, built, wealth, seed, door_right, front: {gable, window,
## decor, door}, back_window, since (the year its front last changed)}.
## Only fronts are saved (fronts_dict); the rest comes back from the plots.

const DATA := "res://data/street_1660.json"
const GROUPS := ["gable", "window", "decor", "door"]

var data: Dictionary
var taste: Taste
var kit: Dictionary
var houses: Array[Dictionary] = []
var _by_id := {}


func _init(p_taste: Taste, p_kit: Dictionary) -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	taste = p_taste
	kit = p_kit


## The canal houses of the old cores (sites with "quay"), less those at an
## address (handwritten, as Mol's).
func setup(sites: RegionSites) -> void:
	houses.clear()
	_by_id.clear()
	for i in sites.list.size():
		var s: Dictionary = sites.list[i]
		if s["kind"] != "house" or not s.get("quay", false) or s.has("address"):
			continue
		var h := make(sites, i)
		if h.is_empty():
			continue
		houses.append(h)
		_by_id[h["id"]] = h


## A canal house of an old core as generated from its plot (site i), or {}
## if the site isn't one. A site at an address keeps the year it was built
## there (RegionSites.all_addresses).
func make(sites: RegionSites, i: int, id := "") -> Dictionary:
	var districts: Dictionary = data["districts"]
	var s: Dictionary = sites.list[i]
	var town: String = s.get("town", "")
	if not districts.has(town):
		return {}
	var sc: Vector3 = s["scale"]
	if id == "":
		id = "%s_%d" % [town, i]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(id)
	var w := snappedf(sc.x * 6.0, HouseData.CELL)
	var type := type_for(w)
	var t: Dictionary = data["types"][type]
	var dr: Array = t["depth"]
	var plot := sc.z * 9.0
	var d := snappedf(clampf(rng.randf_range(float(dr[0]), float(dr[1])), 6.0, plot), HouseData.CELL)
	var h := {"id": id, "site": i, "town": town, "district": districts[town], "type": type,
		"width": w, "depth": d, "seed": rng.randi(), "door_right": rng.randf() < 0.5,
		"wealth": float(t.get("wealth", 1.0)) * rng.randf_range(0.6, 1.4) * float(taste.district(districts[town]).get("wealth", 1.0))}
	h["built"] = _built_year(rng, type)
	if s.has("built"):
		h["built"] = int(s["built"])
	h["front"] = front_at(h, float(h["built"]))
	h["back_window"] = h["front"]["window"]
	h["since"] = h["built"]
	return h


## The houses at the clients' addresses that have no house of their own in
## the data: address id -> HouseData, as they stood before any work.
func address_houses(sites: RegionSites) -> Dictionary:
	var out := {}
	for id: String in sites.addresses:
		var h := make(sites, sites.addresses[id], id)
		if not h.is_empty():
			out[id] = house_data(h)
	return out


func get_house(id: String) -> Dictionary:
	return _by_id.get(id, {})


func type_for(width: float) -> String:
	for k: String in data["types"]:
		var r: Array = data["types"][k]["width"]
		if width >= float(r[0]) and width < float(r[1]):
			return k
	return "huis"


## A year of building, drawn from the core's building curve (wide houses
## are of the later, richer rebuilding: not before 1625).
func _built_year(rng: RandomNumberGenerator, type: String) -> int:
	var pts: Array = data["built"]["points"]
	var y0 := float(pts[0][0])
	if type == "breed":
		y0 = 1625.0
	var y1 := float(taste.data.get("start_year", 1663)) - 1.0
	for i in 64:
		var y := rng.randf_range(y0, y1)
		if rng.randf() <= Taste.curve(pts, y):
			return int(y)
	return int(y1)


## What a house's front would be if built (or refronted) at a year: the
## district's fashion then.
func front_at(h: Dictionary, year: float) -> Dictionary:
	var dy := taste.district_year(h["district"], year, 0.0)
	var f := {}
	for g: String in ["gable", "window", "decor"]:
		f[g] = taste.best(g, dy)
	# Pilasters were dressed stone: for the richer fronts; plain brick else.
	if f["decor"] == "pilasters" and float(h["wealth"]) < 0.9:
		f["decor"] = "kaal"
	f["door"] = "voordeur_klassiek" if dy >= float(data["fronts"]["door_classical_from"]) and float(h["wealth"]) >= 0.9 else "voordeur_oud"
	return f


## Moves the street on from one year to another: each year, an owner whose
## gable, windows, decoration or door has gone out of fashion in the district
## may bring it up to date. nudges: Career.nudges. Returns how many fronts
## changed.
func drift(from_year: int, to_year: int, nudges: Dictionary) -> int:
	var dr: Dictionary = data["drift"]
	var old := float(dr["old"])
	var rates: Dictionary = dr["per_year"]
	var changed := 0
	for y in range(from_year + 1, to_year + 1):
		for h in houses:
			var dy := taste.district_year(h["district"], float(y), float(nudges.get(h["district"], 0.0)))
			var now := front_at(h, float(y) + float(nudges.get(h["district"], 0.0)))
			var f: Dictionary = h["front"]
			var moved := false
			for g: String in GROUPS:
				if f[g] == now[g]:
					continue
				var v := taste.value(g, f[g], dy) if g != "door" else (0.0 if now[g] != f[g] else 1.0)
				if v >= old:
					continue
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([h["seed"], y, g])
				if rng.randf() < float(rates[g]) * float(h["wealth"]):
					f[g] = now[g]
					moved = true
			if moved:
				h["since"] = y
				changed += 1
	return changed


## Brings the street to the career's year (from where the career last left
## it), and keeps its fronts in the career. Returns how many fronts changed.
func bring_to(career: Career) -> int:
	apply_fronts(career.street)
	if career.street_year == 0:
		career.street_year = career.year
	var n := 0
	if career.year > career.street_year:
		n = drift(career.street_year, career.year, career.nudges)
		career.street_year = career.year
		career.street = fronts_dict()
	return n


## The fronts that differ from the year each house was built, for saving.
func fronts_dict() -> Dictionary:
	var out := {}
	for h in houses:
		if int(h["since"]) != int(h["built"]):
			out[h["id"]] = {"front": (h["front"] as Dictionary).duplicate(), "since": h["since"]}
	return out


func apply_fronts(d: Dictionary) -> void:
	for id: String in d:
		if _by_id.has(id):
			var h: Dictionary = _by_id[id]
			h["front"] = (d[id]["front"] as Dictionary).duplicate()
			h["since"] = int(d[id]["since"])


# -- the house itself ---------------------------------------------------------------


## The whole house at a street address, as it stands with its current front.
## Openings and fixtures the rules refuse are left out (and counted in
## last_dropped), so it is always a house build mode would accept.
var last_dropped := 0


func house_data(h: Dictionary) -> HouseData:
	last_dropped = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = int(h["seed"])
	var t: Dictionary = data["types"][h["type"]]
	var st: Array = t["storeys"]
	var w := float(h["width"])
	var d := float(h["depth"])
	var c := HouseData.CELL
	var nx := roundi(w / c)
	var nz := roundi(d / c)
	var pz := roundi(nz * float(t["front_room"]))
	var f: Dictionary = h["front"]
	var right: bool = h["door_right"]
	var h0 := snappedf(rng.randf_range(float(st[0][0]), float(st[0][1])), 0.1)
	var h1 := snappedf(rng.randf_range(float(st[1][0]), float(st[1][1])), 0.1)
	var narrow: bool = h["type"] == "smal"
	var paint := [
		{"s": 0, "rect": [0, 0, nx, pz], "floor": "plavuizen", "wall": "witkalk", "use": "voorhuis"},
		{"s": 0, "rect": [0, pz, nx, nz], "floor": "plavuizen", "wall": "witkalk", "use": "opslag" if narrow else "binnenhaard"},
		{"s": 1, "rect": [0, 0, nx, pz], "floor": "grenen", "wall": "witkalk", "use": "kamer"},
		{"s": 1, "rect": [0, pz, nx, nz], "floor": "grenen", "wall": "witkalk", "use": "opslag" if narrow else "kamer"},
		{"s": 2, "rect": [0, 0, nx, nz], "floor": "grenen", "wall": "witkalk", "use": "zolder"}]
	var house := HouseData.from_dict({"width": w, "depth": d, "roof_pitch": 55.0,
		"storeys": [{"name": "Begane grond", "height": h0}, {"name": "Verdieping", "height": h1}, {"name": "Zolder", "height": 0.0}],
		"walls": [{"s": 0, "a": [0, pz], "b": [nx, pz], "kind": "brick"}, {"s": 1, "a": [0, pz], "b": [nx, pz], "kind": "timber"}],
		"paint": paint,
		"facade": {"gable": f["gable"], "decor": f["decor"], "door_surround": "none"}}, kit)
	var door_w := float(kit["openings"][f["door"]].get("width", 1.0))
	var door_at := w - 0.95 if right else 0.95
	var line := pz * c
	var win: String = f["window"]
	var back_win: String = h.get("back_window", win)
	var ww := float(kit["openings"][win].get("width", 1.3))
	_opening(house, 0, f["door"], "front", door_at)
	# The ground floor's windows fill the front beside the door.
	var a0 := 0.3 if right else door_at + door_w * 0.5 + 0.15
	var a1 := door_at - door_w * 0.5 - 0.15 if right else w - 0.3
	for x in _bays(a0, a1, ww):
		_opening(house, 0, win, "front", x)
	for x in _bays(0.3, w - 0.3, ww):
		_opening(house, 1, win, "front", x)
	_opening(house, 2, "hijsdeur", "front", w * 0.5)
	# Behind: the back door under the front door, a window beside it.
	_opening(house, 0, "achterdeur", "back", door_at)
	var b0 := 0.3 if right else door_at + 0.45 + 0.15
	var b1 := door_at - 0.45 - 0.15 if right else w - 0.3
	var bw := float(kit["openings"][back_win].get("width", 1.3))
	var bb := _bays(b0, b1, bw)
	if not bb.is_empty():
		_opening(house, 0, back_win, "back", bb[0] if bb.size() == 1 else bb[bb.size() - 1 if right else 0])
	_opening(house, 1, back_win, "back", w * 0.5)
	_opening(house, 2, back_win, "back", w * 0.5)
	# Through the brick wall under the door's line; upstairs in the middle.
	_opening(house, 0, "doorgang", "p", door_at, "x", line)
	_opening(house, 1, "doorgang", "p", w * 0.5, "x", line)
	# The winding stair in the voorhuis's back corner away from the door; the
	# straight stair to the attic along the back room's wall on the door side.
	_fixture(house, [{"s": 0, "type": "spiltrap", "cell": [0 if right else nx - 6, pz - 6], "rot": 0},
		{"s": 0, "type": "spiltrap", "cell": [nx - 6 if right else 0, pz - 6], "rot": 0}])
	_fixture(house, [{"s": 1, "type": "steektrap", "cell": [nx - 4 if right else 0, pz + 1], "rot": 0},
		{"s": 1, "type": "steektrap", "cell": [0 if right else nx - 4, pz + 1], "rot": 0}])
	# The hearth against the party wall away from the door, in the back room.
	if not narrow:
		var fire := taste.best("fireplace", taste.district_year(h["district"], float(h["built"]), 0.0))
		var size: Array = kit["fixtures"][fire]["cells"]
		var zf := pz + maxi(1, (nz - pz - int(size[0])) / 2)
		_fixture(house, [{"s": 0, "type": fire, "cell": [0, zf], "rot": 3} if right else {"s": 0, "type": fire, "cell": [nx - int(size[1]), zf], "rot": 1},
			{"s": 0, "type": fire, "cell": [nx - int(size[1]), zf], "rot": 1} if right else {"s": 0, "type": fire, "cell": [0, zf], "rot": 3}])
	return house


## Centres of as many openings of width ow as fit evenly in [a0, a1], with
## piers of at least 0.5 m between them.
static func _bays(a0: float, a1: float, ow: float) -> Array:
	var l := a1 - a0
	var n := floori((l + 0.5) / (ow + 0.5))
	var out := []
	if n <= 0:
		return out
	var g := (l - n * ow) / (n + 1)
	for k in n:
		out.append(snappedf(a0 + g + ow * 0.5 + k * (ow + g), 0.05))
	return out


func _opening(house: HouseData, s: int, type: String, wall: String, at: float, axis := "", line := -1.0) -> void:
	var o := {"s": s, "type": type, "wall": wall, "axis": axis if axis != "" else house.outer_axis(wall),
		"line": line if line >= 0.0 else house.outer_line(wall), "at": at}
	if house.opening_problem(o) == "":
		house.openings.append(o)
	else:
		last_dropped += 1


## The first of the choices the rules accept.
func _fixture(house: HouseData, choices: Array) -> void:
	for ch: Dictionary in choices:
		var f := {"s": int(ch["s"]), "type": ch["type"], "cell": Vector2i(int(ch["cell"][0]), int(ch["cell"][1])), "rot": int(ch["rot"])}
		if house.fixture_problem(f) == "":
			house.fixtures.append(f)
			return
	last_dropped += 1
