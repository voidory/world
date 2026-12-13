extends RefCounted
## Tests for phase 3: the taste timeline, districts, buyers and the career.

var r: Object


func _init(runner: Object) -> void:
	r = runner


func run_taste() -> void:
	print("taste over time")
	var t := Taste.load_file()
	r.check(is_equal_approx(Taste.curve([[1600, 0.0], [1700, 1.0]], 1650), 0.5) and Taste.curve([[1600, 0.2], [1700, 1.0]], 1500) == 0.2
		and Taste.curve([[1600, 0.2], [1700, 1.0]], 1800) == 1.0, "curves run straight between points and flat beyond")
	# The documented order of the gables.
	r.check(t.value("gable", "trapgevel", 1610) > 0.9 and t.value("gable", "trapgevel", 1675) <= 0.3, "stepped gables: in fashion c. 1600, old by the 1670s")
	r.check(t.value("gable", "halsgevel", 1620) == 0.0 and t.value("gable", "halsgevel", 1663) > 0.9, "neck gables: unknown before 1638, at their height in 1663")
	r.check(t.value("gable", "klokgevel", 1650) == 0.0 and t.value("gable", "klokgevel", 1685) > 0.9, "bell gables: from c. 1660, the fashion by the 1680s")
	r.check(t.value("window", "schuifraam", 1670) == 0.0 and t.value("window", "schuifraam", 1700) > 0.9, "sash windows only from the 1680s")
	r.check(t.value("wall", "goudleer", 1680) > 0.9, "gilt leather still in fashion in 1680")
	r.check(t.value("gable", "nonsense", 1663) == 0.5, "an unknown choice is neutral")
	r.check(t.tag("porcelain", 1690) > t.tag("porcelain", 1660), "porcelain on show counts for more as the century goes on")
	r.check(t.standing("gable", "klokgevel", 1663) == "new and coming in" and t.standing("gable", "trapgevel", 1668) == "old-fashioned",
		"standings in words (%s, %s)" % [t.standing("gable", "klokgevel", 1663), t.standing("gable", "trapgevel", 1668)])

	# Districts and their lag.
	r.check(t.district_ids().size() >= 4, "four districts in two fictional towns")
	for id in t.district_ids():
		var d := t.district(id)
		r.check(d.has("modelled_on") and t.town(d["town"]).has("name"), "%s says what it is modelled on" % d["name"])
	r.check(t.district_year("tuinen", 1663) == 1657.0 and t.district_year("herenwal", 1663) == 1663.0, "De Tuinen lives six years behind the Herenwal")
	r.check(t.district_year("tuinen", 1663, 3.0) == 1660.0 and t.district_year("herenwal", 1663, 3.0) == 1663.0,
		"a nudge pulls a district along the curve, never past the leading edge")

	# A house's fashion, and the nudge a sale gives.
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/building_1660.json"))
	var old := HouseData.load_file("res://data/houses/oude_huis_1600.json", kit)
	var f_then := float(t.house_fashion(old, 1610)["fashion"])
	var f_now := float(t.house_fashion(old, 1675)["fashion"])
	r.check(f_then > f_now + 0.2, "the house of 1600 was fashionable then and isn't by 1675 (%.2f, %.2f)" % [f_then, f_now])
	var new := HouseData.load_file("res://data/houses/oude_huis_1600.json", kit)
	new.facade["gable"] = "klokgevel"
	new.facade["decor"] = "pilasters"
	for o in new.openings:
		if o["type"] == "kruisvenster_lood" and o["wall"] == "front":
			o["type"] = "kruisvenster_draairaam"
	var n1 := t.nudge_after_sale("tuinen", new, 1663, 0.0)
	var n2 := t.nudge_after_sale("tuinen", old, 1675, 0.0)
	var n3 := t.nudge_after_sale("herenwal", new, 1663, 0.0)
	r.check(n1 > 0.0 and n2 < 0.0 and n3 == 0.0, "a modern house pulls De Tuinen on, an old one holds it back, the Herenwal can't be pulled ahead (%.1f, %.1f, %.1f)" % [n1, n2, n3])
	var talk := t.talk("oude_kade", 1663, 0.0, kit)
	var names := []
	for x in talk:
		names.append(x["name"])
	r.check(not talk.is_empty() and talk[0].has("standing"), "the talk of the town names what is coming in and going out (%s)" % ", ".join(names))
