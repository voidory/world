extends RefCounted
## Tests for the house as data (phase 2): the old house loads and is valid,
## rooms come out of the walls, walls merge and split, openings follow the
## rules. Called from run_tests.gd with the runner, for its check().

const KIT := "res://data/building_1660.json"
const OLD := "res://data/houses/oude_huis_1600.json"

var r: Object


func _init(runner: Object) -> void:
	r = runner


static func kit() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(KIT))


static func old_house() -> HouseData:
	return HouseData.load_file(OLD, kit())


func run() -> void:
	print("house data")
	var h := old_house()
	r.check(h.storey_count() == 3 and h.nx() == 24 and h.nz() == 44, "the old house loads: 3 storeys on a 24 x 44 grid")
	r.check(absf(h.base_y(1) - 4.0) < 0.001 and absf(h.eaves_y() - 7.0) < 0.001, "storeys stack: first floor at 4 m, eaves at 7 m")
	r.check(h.ridge_y() > h.eaves_y() + 3.5, "the roof rises over 3.5 m above the eaves (%.2f)" % (h.ridge_y() - h.eaves_y()))
	var bad := []
	for o in h.openings:
		var p := h.opening_problem(o)
		if p != "":
			bad.append("%s on %s s%d: %s" % [o["type"], o["wall"], o["s"], p])
	r.check(bad.is_empty(), "every opening of the old house is allowed (%s)" % str(bad))

	var rooms0 := h.rooms(0)
	var uses := []
	for rm in rooms0:
		uses.append(rm["use"])
	uses.sort()
	r.check(uses == ["binnenhaard", "gang", "voorhuis"], "the ground floor has a voorhuis, binnenhaard and passage (%s)" % str(uses))
	var v := rooms0[HouseData.room_of(rooms0, Vector2i(3, 3))]
	r.check(v["rect"] and absf(v["area"] - 33.0) < 0.01, "the voorhuis is a 6 x 5.5 m rectangle (%.2f m2)" % v["area"])
	r.check(h.rooms(1).size() == 2 and h.rooms(2).size() == 1, "two rooms upstairs, one attic")
	r.check(h.floor_holes(1).size() == 36 and h.floor_holes(2).size() == 48, "the stairs open the floors above them (%d, %d cells)" % [h.floor_holes(1).size(), h.floor_holes(2).size()])

	# Openings by the rules.
	var party := {"s": 0, "type": "kruisvenster_lood", "wall": "left", "axis": "z", "line": 0.0, "at": 3.0}
	r.check(h.opening_problem(party).contains("party wall"), "no window in a party wall")
	var corner := {"s": 0, "type": "kruisvenster_lood", "wall": "front", "axis": "x", "line": 0.0, "at": 0.5}
	r.check(h.opening_problem(corner).contains("corner"), "a window keeps clear of the corner")
	var clash := {"s": 0, "type": "kruisvenster_lood", "wall": "front", "axis": "x", "line": 0.0, "at": 1.9}
	r.check(h.opening_problem(clash).contains("another opening"), "windows don't overlap")
	var air := {"s": 0, "type": "binnendeur", "wall": "p", "axis": "x", "line": 3.0, "at": 2.0}
	r.check(h.opening_problem(air).contains("no wall"), "a door needs a wall")
	var hoist := {"s": 0, "type": "hijsdeur", "wall": "front", "axis": "x", "line": 0.0, "at": 4.0}
	r.check(h.opening_problem(hoist) != "", "a hoist door only goes in the gable")
	var junction := {"s": 0, "type": "binnendeur", "wall": "p", "axis": "x", "line": 5.5, "at": 4.25}
	r.check(h.opening_problem(junction).contains("crossing"), "a door doesn't cut through a wall junction")
	var front_inside := {"s": 0, "type": "binnendeur", "wall": "front", "axis": "x", "line": 0.0, "at": 3.0}
	r.check(h.opening_problem(front_inside) != "", "an inside door doesn't go in the facade")
	var attic_win: Vector2 = h.opening_span(h.openings[12])
	r.check(attic_win.y <= HouseData.GABLE_BAND, "attic openings stay under the gable's shoulders (%.2f)" % attic_win.y)

	# Walls: add, merge, split, rooms follow.
	var w := old_house()
	r.check(not w.add_wall(0, Vector2i(2, 2), Vector2i(5, 6)), "walls run along grid lines only")
	r.check(not w.add_wall(0, Vector2i(0, 0), Vector2i(0, 10)), "no partition on top of a party wall")
	r.check(w.add_wall(0, Vector2i(12, 0), Vector2i(12, 10)), "a partition across the voorhuis")
	r.check(w.add_wall(0, Vector2i(12, 10), Vector2i(12, 22)), "and its continuation")
	var merged := 0
	for ww in w.walls_on(0):
		if HouseData.wall_axis(ww) == "z" and (ww["a"] as Vector2i).x == 12:
			merged += 1
	r.check(merged == 1, "collinear runs merge into one wall")
	r.check(w.rooms(0).size() == 4, "the voorhuis splits in two (%d rooms)" % w.rooms(0).size())
	var door := {"s": 0, "type": "binnendeur", "wall": "p", "axis": "z", "line": 3.0, "at": 1.5}
	r.check(w.opening_problem(door) == "", "a door in the new wall: %s" % w.opening_problem(door))
	w.openings.append(door)
	var gone := w.remove_wall(0, Vector2i(12, 14), Vector2i(12, 18))
	r.check(absf(gone - 1.0) < 0.001, "removing a metre of wall (%.2f)" % gone)
	r.check(w.rooms(0).size() == 3, "a gap joins the rooms again")
	r.check(w.walls_on(0).size() == 4, "the wall splits around the gap (%d walls)" % w.walls_on(0).size())
	r.check(door in w.openings, "the door in the part that stays is kept")
	w.remove_wall(0, Vector2i(12, 0), Vector2i(12, 14))
	r.check(not (door in w.openings), "a door goes with its wall")

	# Cells keep their finish when walls move.
	var c := w.cell_info(0, Vector2i(3, 3))
	r.check(c.get("floor", "") == "plavuizen" and c.get("use", "") == "voorhuis", "cells carry their floor and use")

	# Save and load keep everything.
	var again := HouseData.from_dict(JSON.parse_string(JSON.stringify(w.to_dict())), kit())
	r.check(again.walls.size() == w.walls.size() and again.openings.size() == w.openings.size()
		and again.fixtures.size() == w.fixtures.size() and again.rooms(0).size() == w.rooms(0).size(), "a house survives saving and loading")


func run_view(tree: SceneTree) -> void:
	print("house view")
	var h := old_house()
	var mats := LookMaterials.new()
	mats.style = "toy"
	var v := HouseView.new(h, mats)
	tree.root.add_child(v)
	var counts := []
	var worst := 0
	for s in h.storey_count():
		v.storey = s
		v.low_walls = ["front"]
		var t0 := Time.get_ticks_usec()
		v.build()
		worst = maxi(worst, Time.get_ticks_usec() - t0)
		counts.append(v.get_child_count())
	v.exterior = true
	var t1 := Time.get_ticks_usec()
	v.build()
	worst = maxi(worst, Time.get_ticks_usec() - t1)
	var ext := v.get_child_count()
	r.check(counts.all(func(c): return c > 5), "every storey builds (%s nodes)" % str(counts))
	r.check(ext > counts[0], "the outside view adds roof and gable (%d nodes)" % ext)
	print("  (slowest build %.1f ms)" % (worst / 1000.0))
	r.check(worst < 400000, "a rebuild takes under 0.4 s headless (%.1f ms)" % (worst / 1000.0))
	# The cut: nothing on the storey being worked on rises above its cut.
	v.exterior = false
	v.storey = 0
	v.build()
	var top := 0.0
	for c in v.get_children():
		var m := c as MeshInstance3D
		if m and m.name.begins_with("batch_") and m.name != "batch_cobbles":
			top = maxf(top, m.get_aabb().end.y)
	r.check(top <= v.cut_height(0) + 0.01, "with the ground floor open, walls stop at the cut (%.2f)" % top)
	for name in ["schouw_kap", "bedstede"]:
		var n := v.get_node_or_null(name) as Node3D
		var ok := n != null
		if ok:
			var b := PropLibrary.bounds(n)
			# Its back on the wall it stands against: the hood's back at x = 0 (rot 3).
			ok = name != "schouw_kap" or absf(n.position.x - 0.5) < 0.01 and absf(n.rotation.y + PI * 0.5) < 0.01
			ok = ok and b.size.y > 2.0
		r.check(ok, "the %s is its Blender model, set against its wall" % name)
	for g in h.kit["gables"]:
		var poly := v.gable_outline(g)
		r.check(Geometry2D.triangulate_polygon(poly).size() > 0, "the %s outline is a simple polygon" % g)
	v.queue_free()


func run_renovation() -> void:
	print("renovation")
	var h := old_house()
	var bad := []
	for f in h.fixtures:
		var p := h.fixture_problem(f)
		if p != "":
			bad.append("%s: %s" % [f["type"], p])
	r.check(bad.is_empty(), "every fixture of the old house stands where it may (%s)" % str(bad))

	var rs := RenovationState.new(h, 600.0)
	# A side room off the voorhuis: a timber wall and a door.
	r.check(rs.build_wall(0, Vector2i(12, 0), Vector2i(12, 22), "timber") == "", "build a partition across the voorhuis")
	r.check(absf(rs.spent - 5.5 * 3.0) < 0.01, "5.5 m of timber wall costs ƒ16.5 (%.1f)" % rs.spent)
	var door := {"s": 0, "type": "binnendeur", "wall": "p", "axis": "z", "line": 3.0, "at": 4.0}
	r.check(rs.place_opening(door) == "", "and a door in it")
	r.check(h.rooms(0).size() == 4, "the voorhuis is now two rooms")
	var before := rs.spent
	r.check(rs.place_opening({"s": 0, "type": "kruisvenster_lood", "wall": "left", "axis": "z", "line": 0.0, "at": 3.0}) != "", "a window in the party wall is refused")
	r.check(rs.spent == before, "a refused change costs nothing")

	# New windows in the old frames' places.
	var win := -1
	for i in h.openings.size():
		if h.openings[i]["type"] == "kruisvenster_lood" and h.openings[i]["wall"] == "front" and int(h.openings[i]["s"]) == 0:
			win = i
			break
	r.check(rs.swap_opening(win, "kruisvenster_draairaam") == "" and h.openings[win]["type"] == "kruisvenster_draairaam", "swap a leaded window for casements")
	r.check(rs.swap_opening(win, "binnendeur") == "" and h.opening_advice(h.openings[win]).contains("weather"), "an inside door in the street wall: allowed, but advised against")
	rs.undo()
	r.check(h.openings[win]["type"] == "kruisvenster_draairaam", "and undone")

	# Finishes and uses by room.
	var spent0 := rs.spent
	r.check(rs.finish_room(0, Vector2i(2, 2), "floor", "marmer") == "", "lay marble in the new front room")
	r.check(absf(rs.spent - spent0 - 3.0 * 5.5 * 6.0) < 0.01, "marble at ƒ6/m² for 16.5 m² (%.1f)" % (rs.spent - spent0))
	r.check(h.cell_info(0, Vector2i(2, 2))["floor"] == "marmer" and h.cell_info(0, Vector2i(20, 2))["floor"] == "plavuizen", "only that room gets the floor")
	r.check(rs.set_use(0, Vector2i(2, 2), "zijkamer") == "" and rs.room_at(0, Vector2i(2, 2))["use"] == "zijkamer", "it becomes the side room")

	# Fixtures by the rules.
	var fire_on_timber := {"s": 0, "type": "schoorsteen_klassiek", "cell": Vector2i(12, 8), "rot": 3}
	r.check(rs.place_fixture(fire_on_timber).contains("brick"), "a fireplace against a timber wall is refused")
	var fire := {"s": 0, "type": "schoorsteen_klassiek", "cell": Vector2i(0, 6), "rot": 3}
	r.check(rs.place_fixture(fire) == "", "a classical chimneypiece on the party wall: %s" % rs.house.fixture_problem(fire))
	var floating := {"s": 0, "type": "bedstede", "cell": Vector2i(4, 30), "rot": 0}
	r.check(rs.place_fixture(floating).contains("wall"), "a box bed needs a wall behind it")
	var on_fire := {"s": 0, "type": "bedstede", "cell": Vector2i(0, 7), "rot": 3}
	r.check(rs.place_fixture(on_fire).contains("runs into"), "fixtures don't overlap")
	var under_window := {"s": 0, "type": "keukenschouw", "cell": Vector2i(4, 40), "rot": 2}
	r.check(h.fixture_problem(under_window) == "" and h.fixture_advice(under_window).contains("block"), "a hearth in front of the back window: allowed, but advised against")
	rs.build_wall(1, Vector2i(0, 12), Vector2i(24, 12), "timber")
	var stair_into_wall := {"s": 0, "type": "steektrap", "cell": Vector2i(14, 6), "rot": 0}
	r.check(rs.place_fixture(stair_into_wall).contains("upstairs"), "a stair can't come up into a wall upstairs")

	# The facade.
	var s2 := rs.spent
	r.check(rs.set_facade("gable", "halsgevel") == "" and h.facade["gable"] == "halsgevel", "a neck gable replaces the stepped one")
	r.check(absf(rs.spent - s2 - 115.0) < 0.01, "a new gable costs its price plus taking the old one down (%.0f)" % (rs.spent - s2))

	# Undo walks it all back.
	var n := 0
	while rs.can_undo():
		rs.undo()
		n += 1
	var fresh := old_house()
	r.check(rs.spent == 0.0 and rs.ledger.is_empty(), "undo returns every guilder (%d steps)" % n)
	r.check(h.walls.size() == fresh.walls.size() and h.openings.size() == fresh.openings.size() and h.facade["gable"] == "trapgevel"
		and h.cell_info(0, Vector2i(2, 2))["floor"] == "plavuizen", "and the house is as it was")

	# The budget holds.
	var poor := RenovationState.new(old_house(), 20.0)
	r.check(poor.set_facade("gable", "halsgevel").contains("left"), "no neck gable on ƒ20")


static func merchant() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string("res://data/clients_1660.json"))["koopman_mol"]


## The renovation the period would have made: a side room off the voorhuis,
## the best room upstairs, the kitchen behind, a neck gable and casements.
static func period_renovation(rs: RenovationState) -> Array:
	var errs := []
	var h := rs.house
	errs.append(rs.build_wall(0, Vector2i(14, 0), Vector2i(14, 22), "brick"))
	errs.append(rs.place_opening({"s": 0, "type": "binnendeur", "wall": "p", "axis": "z", "line": 3.5, "at": 4.4}))
	errs.append(rs.set_use(0, Vector2i(2, 2), "zijkamer"))
	errs.append(rs.place_fixture({"s": 0, "type": "schoorsteen_klassiek", "cell": Vector2i(0, 6), "rot": 3}))
	errs.append(rs.finish_room(0, Vector2i(2, 2), "floor", "marmer"))
	# The old hearth room becomes the kitchen.
	for i in h.fixtures.size():
		if h.fixtures[i]["type"] == "schouw_kap":
			errs.append(rs.remove_fixture(i))
			break
	errs.append(rs.place_fixture({"s": 0, "type": "keukenschouw", "cell": Vector2i(0, 30), "rot": 3}))
	errs.append(rs.set_use(0, Vector2i(2, 30), "keuken"))
	# Upstairs: the store over the street becomes the best room.
	errs.append(rs.set_use(1, Vector2i(10, 4), "zaal"))
	errs.append(rs.place_fixture({"s": 1, "type": "schoorsteen_klassiek", "cell": Vector2i(21, 8), "rot": 1}))
	errs.append(rs.finish_room(1, Vector2i(10, 4), "wall", "goudleer"))
	# The front.
	errs.append(rs.set_facade("gable", "halsgevel"))
	for i in h.openings.size():
		var o: Dictionary = h.openings[i]
		if o["wall"] == "front" and o["type"] == "kruisvenster_lood":
			errs.append(rs.swap_opening(i, "kruisvenster_draairaam"))
	var out := []
	for e in errs:
		if e != "":
			out.append(e)
	return out


func run_judge() -> void:
	print("renovation judge")
	var client := merchant()
	var before := RenovationJudge.judge(old_house(), client)
	var done_before := []
	for g in before["goals"]:
		if g["done"]:
			done_before.append(g["id"])
	r.check(done_before == ["way_through"], "the old house only has its voorhuis and a way through (%s)" % str(done_before))
	r.check(before["satisfaction"] < 0.4, "and leaves him cold (%.2f)" % before["satisfaction"])
	var ids := []
	for x in before["reactions"]:
		ids.append(x["id"])
	r.check("stepped_gable" in ids and "old_front_windows" in ids, "he sees his grandfather's front (%s)" % str(ids))
	var repeats := false
	for x in before["reactions"]:
		if x["id"] == "plan_off" and ("kitchen" in x["text"] or "best room" in x["text"] or "side room" in x["text"]):
			repeats = true
	r.check(not repeats, "the plan remarks don't repeat what his unmet wishes already ask for")

	var rs := RenovationState.new(old_house(), float(client["budget"]))
	var errs := period_renovation(rs)
	r.check(errs.is_empty(), "the period renovation can be carried out within budget (%s)" % str(errs))
	var after := RenovationJudge.judge(rs.house, client, rs.spent)
	var missing := []
	for g in after["goals"]:
		if not g["done"]:
			missing.append(g["id"])
	r.check(missing.is_empty(), "it meets all his wishes (missing %s)" % str(missing))
	r.check(after["satisfaction"] > 0.8, "he is delighted (%.2f, spent %s)" % [after["satisfaction"], RenovationState.money(rs.spent)])
	r.check(after["fee"] > before["fee"], "and pays more for it")
	var aids := []
	for x in after["reactions"]:
		aids.append(x["id"])
	r.check("gilt_leather" in aids and "plan_usual" in aids, "he notices the gilt leather; the plan is the usual one (%s)" % str(aids))

	# Breaking the plan costs only where it defeats its purpose.
	var odd := RenovationState.new(old_house(), 2000.0)
	period_renovation(odd)
	# The best room at the back instead: remarked on as off the period plan
	# (and its fire is now in the wrong room).
	odd.set_use(1, Vector2i(10, 4), "kamer")
	odd.set_use(1, Vector2i(10, 30), "zaal")
	var j2 := RenovationJudge.judge(odd.house, client, odd.spent)
	var ids2 := []
	for x in j2["reactions"]:
		ids2.append(x["id"])
	r.check("plan_off" in ids2, "a best room at the back is remarked on (%s)" % str(ids2))
	# A room walled off with no door and no window.
	var shut := RenovationState.new(old_house(), 2000.0)
	period_renovation(shut)
	shut.build_wall(0, Vector2i(14, 22), Vector2i(14, 44), "timber")
	shut.build_wall(0, Vector2i(14, 34), Vector2i(17, 34), "timber")
	shut.set_use(0, Vector2i(15, 26), "kamer")
	var j3 := RenovationJudge.judge(shut.house, client, shut.spent)
	var ids3 := []
	for x in j3["reactions"]:
		ids3.append(x["id"])
	r.check("unreachable" in ids3 and "dark_room" in ids3, "a closet with no door or window is noticed (%s)" % str(ids3))
	r.check(j3["satisfaction"] < after["satisfaction"] - 0.1, "and costs him satisfaction (%.2f vs %.2f)" % [j3["satisfaction"], after["satisfaction"]])
	for x in j3["reactions"]:
		r.check(not String(x["text"]).contains("{"), "no placeholder left in %s" % x["id"])


func run_furnish() -> void:
	print("furnishing a renovated room")
	var h := old_house()
	var rooms := h.rooms(0)
	var front := {}
	var hearth := {}
	for rm in rooms:
		if rm["use"] == "voorhuis":
			front = rm
		elif rm["use"] == "binnenhaard":
			hearth = rm
	var spec := RoomSpec.from_house(h, front)
	r.check(spec != null and is_equal_approx(spec.width, 6.0) and absf(spec.depth - 5.39) < 0.001,
		"the voorhuis becomes a room spec to the faces of its walls (%.2f x %.2f)" % [spec.width, spec.depth])
	var kinds := {}
	for o in spec.openings:
		kinds[o["wall"] + ":" + o["kind"]] = kinds.get(o["wall"] + ":" + o["kind"], 0) + 1
	r.check(kinds == {"street:door": 1, "street:window": 2, "back:door": 1}, "with its street door, two windows and the way through (%s)" % str(kinds))
	var hs := RoomSpec.from_house(h, hearth)
	var fp := hs.fixture("fireplace")
	r.check(fp.get("wall", "") == "left" and absf(hs.origin.z - 5.61) < 0.001, "the hearth room's fireplace backs onto its left wall (%s)" % str(fp.get("wall")))
	r.check(not hs.fixture("bedstede").is_empty(), "and the box bed is in the way of furniture")
	# The phase 1 rules work in it: a chair by the fire, nothing through the hearth.
	var cat := Catalogue.load_file("res://data/catalogue_1660.json")
	var st := RoomState.new(hs, cat, 500.0)
	var fr: Rect2 = fp["rect"]
	var bad := st.can_place("spaanse_stoel", Vector3(fr.get_center().x, 0, fr.get_center().y), 0.0)
	var ok := st.can_place("spaanse_stoel", Vector3(fr.end.x + 0.6, 0, fr.get_center().y), -PI * 0.5)
	r.check(bad != "" and ok == "", "a chair can't stand in the hearth (%s) but can stand by it" % bad)
	# Kept with the house: what stands in a room survives a save of the house.
	st.add("spaanse_stoel", Vector3(fr.end.x + 0.6, 0, fr.get_center().y), -PI * 0.5)
	var key := HouseData.room_key(hearth)
	h.furniture[key] = {"s": 0, "pieces": st.to_array()}
	var back := HouseData.from_dict(JSON.parse_string(JSON.stringify(h.to_dict())), h.kit)
	var st2 := RoomState.new(hs, cat, 500.0)
	st2.load_array(back.furniture.get(key, {}).get("pieces", []))
	r.check(st2.pieces.size() == st.pieces.size() and st2.pieces[0]["id"] == "spaanse_stoel"
		and (st2.pieces[0]["pos"] as Vector3).is_equal_approx(st.pieces[0]["pos"]) and is_equal_approx(st2.spent(), st.spent()),
		"a room's furniture is kept in the house's data, through JSON and back (%d pieces)" % st2.pieces.size())
	var uid := st2.add("spaanse_stoel", Vector3(fr.end.x + 0.6, 0, fr.get_center().y + 0.9), -PI * 0.5)
	r.check(uid > int(st.pieces[0]["uid"]), "and new pieces after it take fresh ids")
