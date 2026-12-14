class_name RegionZones
extends RefCounted
## Which parts of the region are open to you, and the people who open them.
##
## Each zone but the start has a contact: someone living in a zone that's
## reachable before it (a timber merchant in Zijlmonde for Spaarnhem, the
## dike-reeve at Ameldorp for the Wijde, and so on; data/region_holland.json).
## Once your reputation reaches the zone's number, go and see them: they
## introduce you, and the zone opens. A locked zone can still be walked
## into; nothing there is for sale to you, and no barge or cart takes you in.

## A contact: {zone (index), id, name, who, at (settlement id), pos: Vector2,
## dir: Vector2 (the way they face, out of their door), met}
var contacts: Array[Dictionary] = []
var layout: RegionLayout
var _open := {}  # zone index -> true

const TALK_RADIUS := 6.0


func _init(p_layout: RegionLayout, sites: RegionSites) -> void:
	layout = p_layout
	_open[layout.zone_index(String(layout.zones[0]["id"]))] = true
	var used := {}
	for zd: Dictionary in layout.zones:
		if not zd.has("contact"):
			continue
		var c: Dictionary = zd["contact"]
		var st := layout.settlement(String(c["at"]))
		if st.is_empty():
			continue
		# Their house: the nearest one to the middle of their place not
		# already somebody's, a step out of the front door.
		var centre: Vector2 = st["pos"]
		var best := -1
		var bd := INF
		for i in sites.list.size():
			var s: Dictionary = sites.list[i]
			if not s["kind"] in ["house", "langhuis", "riverfarm", "cottage", "hallehuis"] or used.has(i):
				continue
			var taken := false
			for other in contacts:
				if (other["pos"] as Vector2).distance_to(s["pos"]) < 40.0:
					taken = true
			if taken:
				continue
			if not Geometry2D.is_point_in_polygon(s["pos"], st["poly"]) and (s["pos"] as Vector2).distance_to(centre) > 400.0:
				continue
			var d := (s["pos"] as Vector2).distance_to(centre)
			var dp := door(s)
			# A door on dry ground, off the dikes along the water.
			var wet := false
			for k in 9:
				var q := dp if k == 8 else dp + Vector2.from_angle(TAU * k / 8.0) * 35.0
				wet = wet or layout.is_water(q)
			if wet:
				continue
			if d < bd:
				bd = d
				best = i
		var pos := centre
		var dir := Vector2.DOWN
		if best >= 0:
			used[best] = true
			var s2: Dictionary = sites.list[best]
			dir = s2["dir"]
			pos = door(s2)
		contacts.append({"zone": layout.zone_index(String(zd["id"])), "id": String(zd["id"]),
			"name": c["name"], "who": c["who"], "at": c["at"], "pos": pos, "dir": dir, "met": false})


## A step out of a house's front door.
static func door(s: Dictionary) -> Vector2:
	var size: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3(6, 4, 9))
	var sc: Vector3 = s["scale"]
	return (s["pos"] as Vector2) + (s["dir"] as Vector2) * (size.z * sc.z * 0.5 + 2.0)


func is_open(zone: int) -> bool:
	return _open.has(zone)


func zone_data(zone: int) -> Dictionary:
	return layout.zones[zone] if zone >= 0 and zone < layout.zones.size() else {}


func zone_at(p: Vector2) -> int:
	var c := layout.cell_of(Vector2(clampf(p.x, 0, layout.size.x - 1), clampf(p.y, 0, layout.size.y - 1)))
	return layout.zone[layout.idx(c.x, c.y)]


func open_count() -> int:
	return _open.size()


## The contact within talking distance of p, or {}.
func contact_near(p: Vector3) -> Dictionary:
	for c in contacts:
		if (c["pos"] as Vector2).distance_to(Vector2(p.x, p.z)) < TALK_RADIUS:
			return c
	return {}


## The contact who opens a zone, or {}.
func contact_for(zone: int) -> Dictionary:
	for c in contacts:
		if c["zone"] == zone:
			return c
	return {}


## Talking to a contact: they introduce you if you're known well enough.
## Returns {opened: bool, text}.
func talk(c: Dictionary, reputation: float) -> Dictionary:
	var zd := zone_data(c["zone"])
	var zname: String = zd.get("name", "")
	if is_open(c["zone"]):
		return {"opened": false, "text": "%s: \"You know your way round %s now.\"" % [c["name"], zname]}
	if zd.get("sketch", false):
		return {"opened": false, "text": "%s can't help you there yet." % c["name"]}
	var need := float(zd.get("reputation", 0))
	if reputation < need:
		return {"opened": false, "text": "%s, %s: \"Come back when people talk of your work.\" (reputation %d of %d)" % [c["name"], c["who"], int(reputation), int(need)]}
	c["met"] = true
	_open[c["zone"]] = true
	return {"opened": true, "text": "%s introduces you in %s. It's open to you now." % [c["name"], zname]}


## Why a zone is closed, for the HUD and the skippers; "" if open.
func why_closed(zone: int, reputation: float) -> String:
	if is_open(zone):
		return ""
	var zd := zone_data(zone)
	if zd.get("sketch", false):
		return "%s: not built yet" % zd.get("name", "")
	var c := contact_for(zone)
	var need := int(zd.get("reputation", 0))
	var who := "%s in %s" % [c.get("name", "someone"), String(layout.settlement(String(c.get("at", ""))).get("name", "?"))]
	if reputation < need:
		return "Needs reputation %d (you have %d) and an introduction from %s" % [need, int(reputation), who]
	return "Ask %s for an introduction" % who


func to_dict() -> Dictionary:
	var met: Array = []
	for c in contacts:
		if c["met"]:
			met.append(c["id"])
	return {"met": met}


func apply_dict(d: Dictionary) -> void:
	_open.clear()
	_open[layout.zone_index(String(layout.zones[0]["id"]))] = true
	var met: Array = d.get("met", [])
	for c in contacts:
		c["met"] = c["id"] in met
		if c["met"]:
			_open[c["zone"]] = true
