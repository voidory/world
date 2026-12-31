class_name RegionWork
extends Node3D
## The region's own work: clients out in the country who want their yard
## or garden made (data/gardens_1660.json, "commissions"). Each one has a
## house (a farm or a country house of the asked kind, nearest the place
## named, not one that's for sale), a work area round it marked with a teal
## ribbon while the job is yours, a budget for the works, and goals the
## client checks when you hand it in.
##
## Take it on the town board or at the client's door (E); work it with the
## tools (dig, raise, level; 4 to plant and lay out), the works paid from
## the client's budget and, past it, from your purse; hand it in at the
## door. The judge reads each goal off the ground and the garden, answers
## in the client's voice, and pays a fee and reputation by how well it did.

signal changed

var ground: RegionGround
var terrain: TerrainWorld
var garden: RegionGarden
var career: Career
var data: Dictionary

## id -> {id, def, site, pos, dir, centre, half, house: Vector3 size, zone}
var jobs := {}
var _ribbon: MeshInstance3D
## The last time E was pressed at the door with the job unfinished (to
## hand it in as it is on a second press).
var _confirm_at := -100000


## taken_sites: sites already spoken for (farmyards for sale); avoid:
## points to keep clear of (the contacts' doors).
func setup(p_ground: RegionGround, p_terrain: TerrainWorld, p_garden: RegionGarden, p_career: Career, taken_sites: Array, avoid: Array = []) -> void:
	ground = p_ground
	terrain = p_terrain
	garden = p_garden
	career = p_career
	data = garden.data if not garden.data.is_empty() else RegionGarden.load_data()
	var used := {}
	for i in taken_sites:
		used[i] = true
	var defs: Dictionary = data.get("commissions", {})
	for id: String in defs:
		var def: Dictionary = defs[id]
		var zi := ground.layout.zone_index(String(def["zone"]))
		var st := ground.layout.settlement(String(def["near"]))
		var at: Vector2 = st["pos"] if not st.is_empty() else Vector2.ZERO
		var best := -1
		var bd := INF
		for i in ground.sites.list.size():
			var s: Dictionary = ground.sites.list[i]
			if not s["kind"] in def["kinds"] or used.has(i) or _zone(s["pos"]) != zi or s.has("town"):
				continue
			var clash := false
			for a: Vector2 in avoid:
				clash = clash or a.distance_to(s["pos"]) < 40.0
			for other: Dictionary in jobs.values():
				clash = clash or (other["pos"] as Vector2).distance_to(s["pos"]) < 100.0
			if clash:
				continue
			var dd := (s["pos"] as Vector2).distance_to(at)
			if dd < bd:
				bd = dd
				best = i
		if best < 0:
			push_warning("RegionWork: no %s for %s" % [def["kinds"], id])
			continue
		used[best] = true
		var site: Dictionary = ground.sites.list[best]
		var dir: Vector2 = site["dir"]
		var area: Array = def["area"]
		var half := Vector2(area[0], area[1]) * 0.5
		var hs: Vector3 = RegionModels.SIZES.get(site["kind"], Vector3(8, 3, 16))
		var centre: Vector2 = site["pos"]
		if def.get("house_at", "front") == "front":
			centre = centre - dir * (half.x - hs.z * 0.5 - 6.0)
		jobs[id] = {"id": id, "def": def, "site": best, "pos": site["pos"], "dir": dir, "centre": centre,
			"half": half, "house": hs, "zone": zi, "door": RegionZones.door(site)}
	_draw_ribbon()


func _zone(p: Vector2) -> int:
	var c := ground.layout.cell_of(Vector2(clampf(p.x, 0, ground.layout.size.x - 1), clampf(p.y, 0, ground.layout.size.y - 1)))
	return ground.layout.zone[ground.layout.idx(c.x, c.y)]


# -- the job in hand ------------------------------------------------------------------------

## The region job you're on, or {}.
func active() -> Dictionary:
	if career == null or career.job.get("kind", "") != "garden":
		return {}
	return jobs.get(String(career.job.get("id", "")), {})


## (along, across) of q in the job's frame: along runs to the front.
func local(j: Dictionary, q: Vector2) -> Vector2:
	var d: Vector2 = j["dir"]
	var v := q - (j["centre"] as Vector2)
	return Vector2(v.dot(d), v.dot(d.orthogonal()))


## The house's middle in the job's frame.
func house_local(j: Dictionary) -> Vector2:
	return local(j, j["pos"])


func in_area(j: Dictionary, q: Vector2) -> bool:
	if j.is_empty():
		return false
	var l := local(j, q)
	var h: Vector2 = j["half"]
	return absf(l.x) <= h.x and absf(l.y) <= h.y


func under_house(j: Dictionary, q: Vector2) -> bool:
	var hs: Vector3 = j["house"]
	var l := local(j, q) - house_local(j)
	return absf(l.x) <= hs.z * 0.5 + 1.0 and absf(l.y) <= hs.x * 0.5 + 1.0


## Whether q is where the job in hand lets you work.
func can_work_at(q: Vector2) -> bool:
	var j := active()
	return in_area(j, q) and not under_house(j, q)


## Pays cost for the job: from the client's budget first, then your purse.
func charge(cost: float) -> void:
	var j := active()
	if j.is_empty():
		return
	career.job["spent"] = float(career.job.get("spent", 0.0)) + cost
	var left := float(j["def"]["budget"]) - float(career.job["spent"]) + cost
	if cost > maxf(left, 0.0):
		career.purse -= cost - maxf(left, 0.0)
	changed.emit()


func budget_left() -> float:
	var j := active()
	return 0.0 if j.is_empty() else float(j["def"]["budget"]) - float(career.job.get("spent", 0.0))


# -- taking and handing in -------------------------------------------------------------------

## Whether you're known well enough to be asked.
func can_take(id: String) -> bool:
	return career.reputation >= float(jobs[id]["def"].get("reputation_needed", 0)) and not id in career.done


## Takes a job: "" if done, else why not.
func take(id: String) -> String:
	if not career.job.is_empty():
		return "You've a job in hand already"
	if id in career.done:
		return "Done already"
	if not can_take(id):
		return "Come back when people know your name (reputation %d)" % int(jobs[id]["def"].get("reputation_needed", 0))
	career.job = {"kind": "garden", "id": id, "scene": Career.REGION, "spent": 0.0}
	career.save()
	_draw_ribbon()
	changed.emit()
	return ""


## The client whose door is at q (within 6 m), or {}.
func client_near(p: Vector3) -> Dictionary:
	for id in jobs:
		var j: Dictionary = jobs[id]
		if (j["door"] as Vector2).distance_to(Vector2(p.x, p.z)) < 6.0 and not id in career.done:
			return j
	return {}


## E at a client's door: take the job, or hand it in (unfinished needs a
## second E within five seconds).
func talk(j: Dictionary) -> String:
	var def: Dictionary = j["def"]
	var who: Dictionary = def["client"]
	if career.job.is_empty():
		var why := take(j["id"])
		return why if why != "" else "%s: \"%s\"" % [who["name"], def["quote"]]
	if active().get("id", "") != j["id"]:
		return "%s: \"Finish what you have in hand first.\"" % who["name"]
	var res := judge(j)
	var unmet: Array = res["lines"].filter(func(x): return x["mark"] != "ok")
	if not unmet.is_empty() and Time.get_ticks_msec() - _confirm_at > 5000:
		_confirm_at = Time.get_ticks_msec()
		return "Not finished: %s. E again to hand it in as it is" % ", ".join(unmet.map(func(x): return String(x["goal"])))
	return hand_in(j)


## Hands the job in: the client's verdict, the fee and reputation.
func hand_in(j: Dictionary) -> String:
	var res := judge(j)
	var who: Dictionary = j["def"]["client"]
	var extra := career.finish_commission(res["fee"], res["reputation"])
	if extra > 0.0:
		res["reputation"] = float(res["reputation"]) + extra
		res["verdict"] = "%s; you'd studied the place first, and %s saw it (reputation +%d)" % [res["verdict"], String(who["name"]).split(" ")[0], int(extra)]
	if not career.history.is_empty():
		career.history[-1]["what"] = "%s for %s" % [j["def"]["what"], who["name"]]
		career.save()
	last_result = res
	_draw_ribbon()
	changed.emit()
	return "%s pays %s: %s" % [who["name"], GameUI.money(res["fee"]), res["verdict"]]


## The last hand-in's result, for the HUD's card.
var last_result := {}


# -- the judge ------------------------------------------------------------------------------

## Each goal's progress (0..1) and the client's line on it; the overall
## satisfaction; the fee and reputation it earns.
func judge(j: Dictionary) -> Dictionary:
	var def: Dictionary = j["def"]
	var lines := []
	var total := 0.0
	var wsum := 0.0
	for g: Dictionary in def["goals"]:
		var p := clampf(progress(j, g), 0.0, 1.0)
		var w := float(g.get("weight", 1.0))
		total += p * w
		wsum += w
		var mark := "ok" if p >= 1.0 else ("part" if p >= 0.5 else "no")
		lines.append({"goal": g["id"], "progress": p, "mark": mark, "text": g["met"] if p >= 1.0 else g["short"]})
	var sat := total / maxf(wsum, 0.001)
	var spent := float(career.job.get("spent", 0.0)) if active().get("id", "") == j["id"] else 0.0
	var budget := float(def["budget"])
	if spent > budget:
		sat -= minf(0.3, 0.5 * (spent / budget - 1.0))
		lines.append({"goal": "budget", "progress": 0.0, "mark": "no", "text": "And it cost me more than we agreed."})
	var taste := fashion(j)
	if not taste.is_empty():
		sat += float(taste["effect"])
		if String(taste["line"]) != "":
			lines.append({"goal": "taste", "progress": float(taste["score"]), "mark": "ok" if float(taste["effect"]) >= 0.0 else "no", "text": taste["line"]})
	sat = clampf(sat, 0.0, 1.0)
	var fee := roundf(float(def["fee"]) * (0.3 + 0.7 * sat))
	var rep := snappedf(float(def["reputation"]) * sat, 0.1) if sat >= 0.4 else -1.0
	var verdict := "delighted" if sat >= 0.9 else ("content" if sat >= 0.7 else ("let down in places" if sat >= 0.4 else "unhappy"))
	return {"lines": lines, "satisfaction": sat, "fee": fee, "reputation": rep, "verdict": verdict, "fashion": taste}


## The year a job's client's taste stands at (their district's, as for houses).
func taste_year(j: Dictionary) -> float:
	if career == null:
		return 1663.0
	return career.district_year(String(j["def"]["client"].get("district", "")))


## Which taste features the garden shows now (ids in data "taste").
func features(j: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var has := {
		"moat": func(): return terrain != null and _water_round(j) >= 0.5,
		"avenue": func(): return _in_area(j, "avenue_tree").size() >= 6,
		"symmetry": func(): return _symmetry(j) >= 0.7,
		"box_beds": func():
			var l := 0.0
			for p in _in_area(j, "low_hedge"):
				l += float(p["len"])
			return l >= 20.0,
		"broderie": func(): return not _in_area(j, "broderie").is_empty(),
		"pavilion": func(): return not _in_area(j, "pavilion").is_empty(),
		"statue": func(): return not _in_area(j, "statue").is_empty(),
		"orchard": func(): return _in_area(j, "fruit_tree").size() >= 6,
		"hay_barrack": func(): return not _in_area(j, "hay_barrack").is_empty()}
	for id: String in data.get("taste", {}).get("features", {}):
		if has.has(id) and (has[id] as Callable).call():
			out.append(id)
	return out


## How the garden reads to a client who follows fashion: the mean standing of
## the features shown, at their taste year, moves satisfaction by up to
## max_effect either way. Empty for a client who doesn't care (a farmer).
func fashion(j: Dictionary) -> Dictionary:
	var w := float(j["def"].get("fashion", 0.0))
	var t: Dictionary = data.get("taste", {})
	if w <= 0.0 or t.is_empty():
		return {}
	var y := taste_year(j)
	var fs := features(j)
	if fs.is_empty():
		return {"year": y, "score": 0.5, "effect": 0.0, "line": "", "features": fs}
	var sum := 0.0
	var best := ""
	var worst := ""
	for id in fs:
		var v := Taste.curve(t["features"][id]["points"], y)
		sum += v
		if best == "" or v > Taste.curve(t["features"][best]["points"], y):
			best = id
		if worst == "" or v < Taste.curve(t["features"][worst]["points"], y):
			worst = id
	var score := sum / fs.size()
	var cap := float(t.get("max_effect", 0.15))
	var effect := clampf(w * 0.6 * (score - 0.5), -cap, cap)
	var line := ""
	var wv := Taste.curve(t["features"][worst]["points"], y)
	if wv < 0.45 and String(t["features"][worst].get("dated", "")) != "":
		line = t["features"][worst]["dated"]
	elif String(t["features"][best].get("praise", "")) != "":
		line = t["features"][best]["praise"]
	return {"year": y, "score": score, "effect": effect, "line": line, "features": fs}


## The features at their height in a job's taste year, best first, for the
## job card ("In fashion: ...").
func in_fashion(j: Dictionary, n := 3) -> Array[String]:
	var t: Dictionary = data.get("taste", {}).get("features", {})
	var y := taste_year(j)
	var ids := t.keys()
	ids.sort_custom(func(a, b): return Taste.curve(t[a]["points"], y) > Taste.curve(t[b]["points"], y))
	var out: Array[String] = []
	for id in ids.slice(0, n):
		out.append(String(t[id]["name"]))
	return out


## How far along a goal is, 0..1 (can run over 1).
func progress(j: Dictionary, g: Dictionary) -> float:
	match String(g["check"]):
		"raised":
			return _raised(j, g) / float(g["share"])
		"water_round":
			return _water_round(j) / float(g["share"])
		"count":
			return _in_area(j, g["piece"]).size() / float(g["count"])
		"count_behind":
			var n := _in_area(j, g["piece"]).filter(func(p): return _behind(j, p["pos"])).size()
			return n / float(g["count"])
		"count_front":
			var hl2 := house_local(j)
			var hs2: Vector3 = j["house"]
			var n2 := _in_area(j, g["piece"]).filter(func(p): return local(j, p["pos"]).x > hl2.x + hs2.z * 0.5).size()
			return n2 / float(g["count"])
		"length_behind":
			var len2 := 0.0
			for p in _in_area(j, g["piece"]):
				if _behind(j, p["pos"]):
					len2 += float(p["len"])
			return len2 / float(g["length"])
		"trees_round":
			return _trees_round(j, g)
		"avenue":
			return _avenue(j, g)
		"length_near":
			var len := 0.0
			for p in _in_area(j, g["piece"]):
				if (p["pos"] as Vector2).distance_to(j["pos"]) <= float(g["radius"]):
					len += float(p["len"])
			return len / float(g["length"])
		"near_water":
			for p in _in_area(j, g["piece"]):
				if _water_within(p["pos"], float(g["within"])):
					return 1.0
			return 0.0
		"symmetry":
			return _symmetry(j) / float(g["share"])
	return 0.0


## Behind the house (further from the front than its back wall).
func _behind(j: Dictionary, q: Vector2) -> bool:
	var hs: Vector3 = j["house"]
	return local(j, q).x < house_local(j).x - hs.z * 0.5


func _in_area(j: Dictionary, t: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in garden.of_type(t):
		if in_area(j, p["pos"]):
			out.append(p)
	return out


## The zone a job's house is in.
func zone_of(j: Dictionary) -> int:
	return int(j["zone"])


## A point in the job's frame, back in the world.
func to_world(j: Dictionary, l: Vector2) -> Vector2:
	return _to_world(j, l)


func _to_world(j: Dictionary, l: Vector2) -> Vector2:
	var d: Vector2 = j["dir"]
	return (j["centre"] as Vector2) + d * l.x + d.orthogonal() * l.y


## The share of the ground round the house (from margin[0] to margin[1]
## out from its walls, inside the area) raised by at least rise.
func _raised(j: Dictionary, g: Dictionary) -> float:
	var hl := house_local(j)
	var hs: Vector3 = j["house"]
	var m0: float = g["margin"][0]
	var m1: float = g["margin"][1]
	var hit := 0
	var n := 0
	var x := -hs.z * 0.5 - m1
	while x <= hs.z * 0.5 + m1:
		var y := -hs.x * 0.5 - m1
		while y <= hs.x * 0.5 + m1:
			var out := maxf(absf(x) - hs.z * 0.5, absf(y) - hs.x * 0.5)
			var q := _to_world(j, hl + Vector2(x, y))
			if out >= m0 and in_area(j, q):
				n += 1
				if terrain.vertex_delta(roundi(q.x), roundi(q.y)) >= float(g["rise"]):
					hit += 1
			y += 2.0
		x += 2.0
	return float(hit) / maxf(n, 1)


func _wet(q: Vector2) -> bool:
	var ix := roundi(q.x)
	var iz := roundi(q.y)
	var w := terrain.vertex_water(ix, iz)
	return w != WorldData.NO_WATER and w > terrain.vertex_height(ix, iz) + 0.05


## The share of the area's edge with water along it (within 6 m inside).
func _water_round(j: Dictionary) -> float:
	var h: Vector2 = j["half"]
	var pts: Array[Vector2] = []
	var x := -h.x
	while x <= h.x:
		pts.append(Vector2(x, -h.y))
		pts.append(Vector2(x, h.y))
		x += 3.0
	var y := -h.y
	while y <= h.y:
		pts.append(Vector2(-h.x, y))
		pts.append(Vector2(h.x, y))
		y += 3.0
	var hit := 0
	for l in pts:
		var inward := -Vector2(signf(l.x) if absf(l.x) >= h.x - 0.01 else 0.0, signf(l.y) if absf(l.y) >= h.y - 0.01 else 0.0).normalized()
		for k in [0.0, 2.0, 4.0, 6.0]:
			if _wet(_to_world(j, l + inward * k)):
				hit += 1
				break
	return float(hit) / maxf(pts.size(), 1)


func _water_within(q: Vector2, r: float) -> bool:
	for k in 16:
		for rr in [r * 0.5, r]:
			if _wet(q + Vector2.from_angle(TAU * k / 16.0) * rr):
				return true
	return false


## Trees round the house: enough of them, on enough of its four sides.
func _trees_round(j: Dictionary, g: Dictionary) -> float:
	var hl := house_local(j)
	var n := 0
	var sides := {}
	for t: String in g["pieces"]:
		for p in _in_area(j, t):
			n += 1
			var l := local(j, p["pos"]) - hl
			var side := (0 if l.x > 0 else 1) if absf(l.x) >= absf(l.y) else (2 if l.y > 0 else 3)
			sides[side] = int(sides.get(side, 0)) + 1
	var good_sides := sides.values().filter(func(c): return c >= 2).size()
	return minf(n / float(g["count"]), good_sides / float(g["sides"]))


## An avenue: trees in front of the house, near its axis, as many on the
## left as on the right.
func _avenue(j: Dictionary, g: Dictionary) -> float:
	var hl := house_local(j)
	var hs: Vector3 = j["house"]
	var left := 0
	var right := 0
	for p in _in_area(j, g["piece"]):
		var l := local(j, p["pos"]) - hl
		if l.x > hs.z * 0.5 and absf(l.y) < 20.0:
			if l.y < 0:
				left += 1
			else:
				right += 1
	var balance := 1.0 - absf(left - right) / maxf(left + right, 1)
	return minf((left + right) / float(g["count"]), 1.0) * (0.5 + 0.5 * balance)


## How much of what's laid out answers across the house's axis: the share
## of pieces with a twin of their kind at their mirror (within 2.5 m), or
## on the axis itself. Fewer than six pieces don't make a layout yet.
func _symmetry(j: Dictionary) -> float:
	var mine: Array[Dictionary] = []
	for p in garden.pieces:
		if in_area(j, p["pos"]):
			mine.append(p)
	if mine.size() < 6:
		return 0.0
	var axis := house_local(j).y
	var ok := 0
	for p in mine:
		var l := local(j, p["pos"])
		if absf(l.y - axis) < 1.5:
			ok += 1
			continue
		var m := Vector2(l.x, 2.0 * axis - l.y)
		for o in mine:
			if o["type"] == p["type"] and local(j, o["pos"]).distance_to(m) < 2.5:
				ok += 1
				break
	return float(ok) / mine.size()


# -- the ribbon --------------------------------------------------------------------------------

func _draw_ribbon() -> void:
	if _ribbon != null:
		_ribbon.queue_free()
		_ribbon = null
	var j := active()
	if j.is_empty():
		return
	_ribbon = RegionPlots.ribbon(terrain, j["centre"], j["dir"], j["half"], Color(0.2, 0.62, 0.6))
	add_child(_ribbon)


func redraw() -> void:
	_draw_ribbon()
