extends RefCounted
## Tests for studying (Study, data/study_1660.json) and the sketchbook's
## notes in the career save.

var r: Object


func _init(runner: Object) -> void:
	r = runner


func run() -> void:
	print("study and sketchbook")
	var c := Career.new()
	var st := Study.new(c.taste, c.kit)
	var total := 0
	var bare: Array[String] = []
	for g: Dictionary in st.groups():
		for id: String in st.ids_in(g["id"]):
			total += 1
			var e := st.entry(id)
			if String(e["name"]) == "" or String(e["note"]) == "" or String(e["source"]) == "":
				bare.append(id)
	r.check(total >= 30 and bare.is_empty(), "%d things to study, each with a name, a note and a source%s" % [total, "" if bare.is_empty() else " (missing: %s)" % ", ".join(bare)])
	for g in ["gable", "decor", "window", "door", "type", "farm", "water", "town", "garden"]:
		r.check(not st.ids_in(g).is_empty(), "something to study among the %s" % g)
	# Sites map to entries; plain props don't.
	r.check(st.site_id({"kind": "langhuis"}) == "farm:langhuis" and st.site_id({"kind": "mill"}) == "water:mill"
		and st.site_id({"kind": "ship"}) == "water:fluit" and st.site_id({"kind": "waag"}) == "town:waag"
		and st.site_id({"kind": "willow"}) == "garden:willow" and st.site_id({"kind": "quay_wall"}) == "",
		"farms, mills, ships, the weigh house and pollard willows can be studied; quay walls can't")
	for k: String in st.data["sites"]:
		r.check(k in RegionModels.SIZES or k in ["mill", "sluice", "bridge", "fluit", "gate"], "study entry %s stands for a kind of site" % k)
	# Dating a front by eye.
	var old := st.date_front({"gable": "trapgevel", "decor": "speklagen"})
	r.check(old.contains("between about 1590 and 1640"), "a stepped gable with sandstone bands: %s" % old)
	var new_ := st.date_front({"gable": "halsgevel", "decor": "pilasters"})
	r.check(new_.contains("1638 or after"), "a neck gable with pilasters: %s" % new_)
	var mixed := st.date_front({"gable": "halsgevel", "decor": "speklagen"}, 1612, 1652)
	r.check(mixed.contains("changed later") and mixed.contains("1612") and mixed.contains("1652"),
		"a neck gable over sandstone bands gives itself away; the neighbour says when: %s" % mixed)
	r.check(st.date_front({"gable": "", "decor": "kaal"}) == "", "plain brick alone dates nothing")
	var rd := st.read_front("huis", {"gable": "trapgevel", "decor": "speklagen", "window": "kruisvenster_lood", "door": "voordeur_oud"}, "oude_kade", 1663.0, 1610)
	r.check((rd["ids"] as Array).size() == 5 and String(rd["lines"][1]["text"]).contains("here in 1663"),
		"reading a merchant's house: type, gable, ornament, window, door, with where each stands in 1663 (%s)" % rd["lines"][1]["text"])
	# The sketchbook is saved with the career.
	c.notes["gable:trapgevel"] = {"year": 1663, "where": "Zijlmonde"}
	var c2 := Career.new()
	c2.apply_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	r.check(c2.notes.has("gable:trapgevel") and String(c2.notes["gable:trapgevel"]["where"]) == "Zijlmonde", "the sketchbook's notes are saved with the career")


	# Studying counts: a whole kind known pays once; a client's place read
	# before the hand-in pays on top of a good hand-in, not on a bad one.
	var k := Career.new()
	k.save_path = "user://test_career.json"
	k.notes = {}
	var rep0 := k.reputation
	var known := k.learn(["gable:trapgevel", "gable:halsgevel"], "Zijlmonde", st)
	r.check(known.is_empty() and k.reputation == rep0, "two gables of three: nothing yet")
	known = k.learn(["gable:klokgevel"], "Zijlmonde", st)
	var again := k.learn(["gable:klokgevel"], "Zijlmonde", st)
	r.check(known.size() == 1 and again.is_empty() and k.reputation == rep0 + Career.KNOW_A_KIND,
		"the third gable makes the kind known: reputation +%d, once" % int(Career.KNOW_A_KIND))
	k.take_commission("weduwe_corsten")
	k.learn(["client:weduwe_corsten"], "Zijlmonde", st)
	var r0 := k.reputation
	var extra := k.finish_commission(80.0, 5.0)
	r.check(extra == Career.READ_THE_PLACE and is_equal_approx(k.reputation, r0 + 5.0 + extra) and k.history[-1]["reputation"] == 5.0 + extra,
		"her house studied before the hand-in: reputation +%d on top of a good hand-in" % int(extra))
	var k2 := Career.new()
	k2.save_path = "user://test_career.json"
	k2.take_commission("weduwe_corsten")
	k2.notes = {"client:weduwe_corsten": {}}
	r.check(k2.finish_commission(10.0, -1.0) == 0.0, "but nothing on a hand-in that loses reputation")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_career.json"))
