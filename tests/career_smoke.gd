extends SceneTree
## Headless smoke run of the career loop: the town board, a spec house
## bought, worked on in the renovation scene, shown to buyers and sold, and
## a commission taken and handed over, each time back on the board.
## godot --headless --path . -s tests/career_smoke.gd

const SAVE := "user://smoke_career.json"

var ok := true


func _initialize() -> void:
	_run.call_deferred()


func expect(cond: bool, what: String) -> void:
	if not cond:
		ok = false
		push_error("career smoke: " + what)
	print("  %s %s" % ["ok  " if cond else "FAIL", what])


func _board(c: Career) -> TownBoard:
	var b: TownBoard = load("res://scenes/town_board.tscn").instantiate()
	b.career = c
	b.change_scenes = false
	root.add_child(b)
	return b


func _run() -> void:
	create_timer(180.0).timeout.connect(func() -> void:
		push_error("career smoke: timed out")
		quit(1))
	var c := Career.new()
	c.save_path = SAVE
	Career.current = c
	var board := _board(c)
	await process_frame
	expect(board._jobs.get_child_count() > 4, "the board lists commissions and houses")
	expect(board._talk.get_child_count() >= 8, "and the talk of each district")
	var went := []
	board.job_chosen.connect(func(k: String, _id: String) -> void: went.append(k))
	board.out()
	expect(went == ["region"], "the board's way out leads back into the region")

	# Buy the craftsman's house and open it.
	board.buy("huisje_tuinen")
	expect(c.job.get("kind", "") == "spec", "a house bought from the board")
	board.queue_free()
	var reno: Node3D = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	expect(reno.spec and reno.house.width < 6.0, "the renovation scene opens the bought house")
	expect(not reno.ui._tab_btns.has("furnish"), "spec houses sell unfurnished: no furnish tab")
	var st: RenovationState = reno.state
	expect(st.budget == c.works_allowance(), "the works budget is the lender's allowance (%s)" % RenovationState.money(st.budget))
	var before: Array = reno.show_buyers()
	reno.keep_working()
	st.place_fixture({"s": 0, "type": "schouw_kap", "cell": Vector2i(0, 20), "rot": 3})
	st.set_use(0, Vector2i(10, 24), "binnenhaard")
	st.set_use(1, Vector2i(10, 24), "kamer")
	var after: Array = reno.show_buyers()
	expect(float(after[0]["offer"]) > float(before[0]["offer"]), "the hearth back raises the best offer (%s to %s)" % [RenovationState.money(before[0]["offer"]), RenovationState.money(after[0]["offer"])])
	expect(c.job["works"] == st.spent and not c.job["house"].is_empty(), "the work is kept with the job")
	var owed := c.debt()
	reno.wait_season()
	expect(c.debt() > owed and reno.ui.visit_shown(), "waiting a season: more interest, new buyers")
	var purse0 := c.purse
	var res: Dictionary = reno.sell(0)
	expect(c.job.is_empty() and is_equal_approx(c.purse, purse0 + float(res["gain"])), "sold to %s: %s" % [res["buyer"], RenovationState.money(res["gain"])])
	expect(c.history.size() == 1 and c.year > c.taste.start_year, "the sale is in the book and the years have moved (%d)" % c.year)
	reno.queue_free()
	await process_frame

	# Back on the board: take the merchant's commission.
	board = _board(c)
	await process_frame
	board.take("koopman_mol")
	expect(c.job.get("id", "") == "koopman_mol", "the merchant's commission taken")
	board.queue_free()
	reno = load("res://scenes/renovation.tscn").instantiate()
	root.add_child(reno)
	for i in 3:
		await process_frame
	expect(not reno.spec and reno.client.get("year", 0) == c.year, "the commission opens at the career's year")
	reno.invite()
	var p1 := c.purse
	reno.finish()
	expect(c.purse > p1 and "koopman_mol" in c.done and c.job.is_empty(), "handed over: paid, done, back to the board")
	reno.queue_free()
	await process_frame

	board = _board(c)
	await process_frame
	expect(c.commissions().filter(func(x): return not x.get("region", false) and not (x["client"] as Dictionary).has("commission")).size() == 1,
		"one town commission left on the board, the region's work and the canal clients besides")
	board.queue_free()
	Career.current = null
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	print("career smoke: %s" % ("ok" if ok else "FAILED"))
	quit(0 if ok else 1)
