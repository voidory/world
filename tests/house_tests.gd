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
	for g in h.kit["gables"]:
		var poly := v.gable_outline(g)
		r.check(Geometry2D.triangulate_polygon(poly).size() > 0, "the %s outline is a simple polygon" % g)
	v.queue_free()
