extends SceneTree
## Headless smoke run of the renovation build mode: load the scene and use
## the tools the way a player would (drag a wall, click a door into it, lay
## a floor, name the room, place a fireplace, change the gable), then undo.
## godot --headless --path . -s tests/renovation_smoke.gd

var ok := true


func _initialize() -> void:
	_run.call_deferred()


func expect(cond: bool, what: String) -> void:
	if not cond:
		ok = false
		push_error("renovation smoke: " + what)
	print("  %s %s" % ["ok  " if cond else "FAIL", what])


func house_advice(h: HouseData, t: RenovationTools) -> bool:
	return t._target.has("fixture") and h.fixture_advice(t._target["fixture"]) != "" and t._ghost_mat.albedo_color.is_equal_approx(RenovationTools.ADVICE)


func _run() -> void:
	create_timer(120.0).timeout.connect(func() -> void:
		push_error("renovation smoke: timed out")
		quit(1))
	var reno: Node3D = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	var t: RenovationTools = reno.tools
	var h: HouseData = reno.house
	var rooms0 := h.rooms(0).size()

	# A timber wall dragged across the voorhuis at x = 3.
	reno.set_mode("walls")
	t.press(Vector3(3.0, 0, 0.1))
	t.release(Vector3(3.02, 0, 5.4))
	expect(h.rooms(0).size() == rooms0 + 1, "dragging a wall splits the voorhuis (%d rooms)" % h.rooms(0).size())

	# A door in it, by clicking next to the wall with a door picked.
	reno.set_mode("openings")
	t.set_pick("binnendeur")
	t.click(Vector3(3.15, 0, 4.0))
	var doors := 0
	for o in h.openings:
		if o["type"] == "binnendeur" and o["wall"] == "p" and absf(float(o["line"]) - 3.0) < 0.01:
			doors += 1
	expect(doors == 1, "clicking by the wall puts the door in it")

	# Marble in the new side room, and its name.
	reno.set_mode("finishes")
	t.set_pick("marmer", "floor")
	t.click(Vector3(1.5, 0, 2.0))
	expect(h.cell_info(0, Vector2i(6, 8)).get("floor", "") == "marmer", "clicking a room lays the floor in it")
	reno.set_mode("rooms")
	t.set_pick("zijkamer")
	t.click(Vector3(1.5, 0, 2.0))
	expect(reno.state.room_at(0, Vector2i(6, 8)).get("use", "") == "zijkamer", "and names it the side room")

	# A classical chimneypiece, turned and slid onto the party wall.
	reno.set_mode("fixtures")
	t.set_pick("schoorsteen_klassiek")
	t._update(Vector3(0.6, 0, 2.0))
	expect(t._model_ghost != null and t._model_ghost.visible and t._model_type == "schoorsteen_klassiek", "the chimneypiece itself shows, see-through, where it would go")
	t.set_pick("keukenschouw")
	t._update(Vector3(1.6, 0, 10.4))
	expect(house_advice(h, t), "a kitchen hearth before the back window: allowed, but amber")
	t.set_pick("schoorsteen_klassiek")
	t.click(Vector3(0.6, 0, 2.0))
	var fire := -1
	for i in h.fixtures.size():
		if h.fixtures[i]["type"] == "schoorsteen_klassiek":
			fire = i
	expect(fire >= 0 and int(h.fixtures[fire]["rot"]) == 3, "a fireplace clicked near the party wall backs onto it")

	# Upstairs and outside.
	reno.set_storey(1)
	expect(reno.view.storey == 1 and t.storey == 1, "the tools follow the storey")
	reno.set_mode("facade")
	expect(reno.exterior, "the facade tool shows the house from outside")
	reno.ui.picked.emit("halsgevel", "gable")
	expect(h.facade["gable"] == "halsgevel", "a neck gable from the facade strip")

	# The merchant sees it half done, and the plan guide toggles.
	expect(reno.state.budget == 1000.0, "the merchant's purse sets the budget")
	var j: Dictionary = reno.invite()
	expect(reno.ui.visit_shown() and not t.enabled, "inviting him shows the visit and holds the tools")
	expect(j["goals"].size() == 5 and float(j["fee"]) > 0.0, "he judges the goals and names a fee (%s)" % RenovationState.money(float(j["fee"])))
	var said := false
	for r in j["reactions"]:
		if r["id"] == "stepped_gable" or r["id"] == "old_front_windows":
			said = true
	expect(said, "he remarks on the old front")
	reno.keep_working()
	expect(t.enabled, "keep working gives the tools back")
	reno.set_storey(0)
	var guide: Node = t.get_node("PeriodPlan")
	expect(t.show_plan and guide.get_child_count() == 5, "the period plan is drawn on the ground floor: four rooms and their outlines")
	reno.toggle_plan()
	expect(not t.show_plan and guide.get_child_count() == 0, "and P / the Plan button hides it")
	reno.toggle_plan()

	# Furnish the new side room: choose it, then place a chair from the catalogue.
	reno.set_storey(0)
	reno.set_mode("furnish")
	expect(not t.enabled, "the renovation tools rest while furnishing")
	expect(reno.furnish_at(Vector3(1.5, 0, 2.0)) == "" and reno.active_room != "", "clicking the side room starts furnishing it")
	var room: RoomState = reno.furnished[reno.active_room]["state"]
	var pl: Placer = reno.furnished[reno.active_room]["placer"]
	expect(absf(room.spec.width - 2.95) < 0.01, "to the face of the new partition (%.2f m wide)" % room.spec.width)
	reno.ui.picked.emit("spaanse_stoel", "piece")
	expect(pl.held_id == "spaanse_stoel", "a chair picked from the strip is in hand")
	var uid := room.add("spaanse_stoel", Vector3(1.2, 0, 2.5), 0.0)
	expect(uid > 0 and reno.furnishing_spent() > 0.0, "and stands in the room (%s)" % RenovationState.money(reno.furnishing_spent()))
	expect(is_equal_approx(reno.state.remaining(), 1000.0 - reno.state.spent - 6.0), "the chair comes out of the same purse as the works")
	var fv: FurnitureView = reno.furnished[reno.active_room]["view"]
	await process_frame
	expect(fv.get_child_count() == 1 and fv.get_child(0).global_position.distance_to(room.spec.origin + Vector3(1.2, 0, 2.5)) < 0.3,
		"drawn where the room is in the house")
	pl.cancel()
	reno.set_mode("walls")
	expect(t.enabled and not pl.enabled, "back to building, the placer rests")

	var spent: float = reno.state.spent
	expect(spent > 100.0, "it all cost something (%s)" % RenovationState.money(spent))
	while reno.state.can_undo():
		reno.state.undo()
	expect(reno.state.spent == 0.0 and h.rooms(0).size() == rooms0 and h.facade["gable"] == "trapgevel", "undo takes it all back")
	await process_frame
	print("renovation smoke: %s" % ("ok" if ok else "FAILED"))
	reno.queue_free()
	await process_frame
	quit(0 if ok else 1)
