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


func run_market() -> void:
	print("houses for sale and buyers")
	var c := Career.new()
	c.save_path = "user://test_career.json"
	var bad := []
	var small := HouseData.load_file("res://data/houses/huisje_1620.json", c.kit)
	for f in small.fixtures:
		if small.fixture_problem(f) != "":
			bad.append("%s: %s" % [f["type"], small.fixture_problem(f)])
	for o in small.openings:
		if small.opening_problem(o) != "":
			bad.append("%s: %s" % [o["type"], small.opening_problem(o)])
	r.check(bad.is_empty(), "the craftsman's house of 1620 keeps the house rules (%s)" % str(bad))
	r.check(small.rooms(0).size() == 2 and small.rooms(1).size() == 2, "two rooms down, two up")

	var ls := c.listings()
	var price := {}
	var locked := {}
	for l in ls:
		price[l["id"]] = l["price"]
		locked[l["id"]] = l["locked"]
	r.check(price["huisje_tuinen"] < price["huis_oude_kade"] and price["huis_oude_kade"] < price["huis_herenwal"],
		"prices follow size and district (%s)" % str(price))
	r.check(locked["huis_herenwal"] and not locked["huisje_tuinen"], "the Herenwal wants a reputation first")
	r.check(c.buy("huis_herenwal") != "", "and won't sell without one")

	# Buy the small house, renovate a little, show it.
	r.check(c.buy("huisje_tuinen") == "" and c.job["kind"] == "spec", "a house in De Tuinen bought on credit for %s" % RenovationState.money(c.job["price"]))
	var house := c.market.house_of(c.market.listing("huisje_tuinen"))
	var before := c.viewing(house)
	r.check(before.size() >= 2 and not before[0]["judge"]["reactions"].is_empty(), "buyers come and say what they think (%d)" % before.size())
	var rs := RenovationState.new(house, c.works_allowance())
	# The hearth put back and the back room lived in again.
	var errs := [rs.place_fixture({"s": 0, "type": "schouw_kap", "cell": Vector2i(0, 20), "rot": 3}),
		rs.set_use(0, Vector2i(10, 24), "binnenhaard"), rs.set_use(1, Vector2i(10, 24), "kamer")]
	r.check(errs.all(func(e): return e == ""), "a hearth back in the hearth room, the rooms lived in (%s)" % str(errs))
	c.job["works"] = rs.spent
	var after := c.viewing(house)
	var best_before: float = before[0]["offer"]
	var best_after: float = after[0]["offer"]
	r.check(best_after > best_before, "the work raises the best offer (%s to %s)" % [RenovationState.money(best_before), RenovationState.money(best_after)])
	var owed := c.debt()
	r.check(owed > c.job["price"] + c.job["works"], "interest runs on the debt (%s owed)" % RenovationState.money(owed))
	c.wait_season()
	r.check(c.debt() > owed and c.viewing_year() == c.taste.start_year + 3, "waiting a season costs interest and brings other buyers")
	var purse0 := c.purse
	var res := c.sell(best_after, after[0]["appeal"], house)
	r.check(is_equal_approx(c.purse, purse0 + res["gain"]) and c.job.is_empty(), "selling pays off the debt (%s gained)" % RenovationState.money(res["gain"]))
	r.check(c.year == c.taste.start_year + 3 and c.history.size() == 1, "and the years have passed (%d)" % c.year)

	# Commissions, and keeping it all.
	var c2 := Career.new()
	c2.save_path = "user://test_career.json"
	# (The canal-house clients come and go a few at a time: region_tests.)
	var in_town := func(cc: Career) -> Array: return cc.commissions().filter(func(x): return not x.get("region", false) and not (x["client"] as Dictionary).has("commission"))
	r.check(in_town.call(c2).size() == 2, "two commissions open in town at the start")
	c2.take_commission("weduwe_corsten")
	c2.finish_commission(80.0, 9.0)
	r.check(c2.purse == 230.0 and c2.year == 1665 and in_town.call(c2).size() == 1, "a finished commission pays, moves the year on and closes")
	c2.nudges["tuinen"] = 1.0
	c2.save("user://test_career.json")
	var c3 := Career.load_saved("user://test_career.json")
	r.check(c3.purse == 230.0 and c3.done == ["weduwe_corsten"] and c3.nudge("tuinen") == 1.0, "the career saves and loads")
	# Mol's house has an address: the job points at it, the house in hand is
	# the work kept with the job, and the house as left is kept after.
	c3.take_commission("koopman_mol")
	var mh := c3.house_at("koopman_mol")
	r.check(c3.job.get("address", "") == "koopman_mol" and c3.client_at("koopman_mol") == "koopman_mol" and mh != null and mh.facade["gable"] == "trapgevel",
		"Mol's commission is at his house's address; the house starts as his data has it")
	mh.facade["gable"] = "halsgevel"
	c3.job["house"] = mh.to_dict()
	r.check(c3.house_at("koopman_mol").facade["gable"] == "halsgevel", "while working, the house is the work in hand")
	c3.houses["koopman_mol"] = mh.to_dict()
	c3.finish_commission(160.0, 10.0)
	c3.save("user://test_career.json")
	var c4 := Career.load_saved("user://test_career.json")
	r.check(c4.house_at("koopman_mol").facade["gable"] == "halsgevel" and "koopman_mol" in c4.done, "after the job the house stays as you left it, through a save")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_career.json"))
	Career.current = null


func run_advice() -> void:
	print("advice, not refusal")
	var client: Dictionary = r.widow()
	var on_table: RoomState = r.proto_room()
	var on_floor: RoomState = r.proto_room()
	for room: RoomState in [on_table, on_floor]:
		var t := room.add("tafel_bolpoten", Vector3(2.2, 0, 1.6), 0.0)
		for x in [1.7, 2.7]:
			room.add("spaanse_stoel", Vector3(x, 0, 2.45), 0.0)
		room.add("kussenkast", Vector3(1.6, 0, 6.6), PI)
		if room == on_table:
			room.add("turks_tapijt", Vector3(2.2, 0.76, 1.6), 0.0, t)
		else:
			r.check(room.add("turks_tapijt", Vector3(3.0, 0, 4.2), 0.0) > 0, "a Turkish carpet laid on the floor")
	var jt := Judge.judge(on_table, client)
	var jf := Judge.judge(on_floor, client)
	var remark := false
	for x: Dictionary in jf["reactions"]:
		if x["id"] == "unusual" and String(x["text"]).contains("too precious"):
			remark = true
	r.check(remark, "the widow remarks on the carpet underfoot")
	r.check(jf["satisfaction"] < jt["satisfaction"], "and likes it less than on the table (%.2f < %.2f)" % [jf["satisfaction"], jt["satisfaction"]])

	# The placer puts a hosted piece on the floor when nothing is under the mouse.
	var room: RoomState = r.proto_room()
	var view := FurnitureView.new(room, LookMaterials.new(), null)
	var pl := Placer.new(room, view, LookMaterials.new(), Camera3D.new())
	var floor_t := pl.target_for("tinnen_kan", Vector3(3.0, 5, 4.0), Vector3.DOWN)
	r.check(floor_t.get("host", 0) == -1 and is_zero_approx(floor_t["pos"].y), "a jug with no table under it goes on the floor")
	r.check(room.advice("tinnen_kan", floor_t["pos"], 0.0).contains("floor"), "with a word against it")
	pl.free()
	view.free()

	# The renovation judge remarks on an inside door in the street wall.
	var kit: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/building_1660.json"))
	var h := HouseData.load_file("res://data/houses/oude_huis_1600.json", kit)
	var mol: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))["koopman_mol"]
	var before := RenovationJudge.judge(h, mol)
	for o in h.openings:
		if o["type"] == "kruisvenster_lood" and o["wall"] == "front" and int(o["s"]) == 0:
			o["type"] = "binnendeur"
			break
	var after := RenovationJudge.judge(h, mol)
	var said := false
	for x: Dictionary in after["reactions"]:
		if x["id"] == "unusual":
			said = true
	r.check(said and after["satisfaction"] <= before["satisfaction"], "the merchant remarks on an inside door to the street")
