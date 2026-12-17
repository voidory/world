class_name RenovationTools
extends Node3D
## The renovation tools in the diorama: draw and take down walls on the
## grid, put windows and doors in walls, finish and name rooms, place
## fixtures. Each shows a ghost of what it would do, green if allowed and
## red with the reason if not; a click does it through RenovationState.
##
## Walls: drag to build, Shift-drag to take down, B for brick or timber.
## Openings and fixtures: pick a kind, click to place; with nothing picked,
## click one to select it and Delete to take it out. R turns a fixture.

signal plan_shown(on: bool)
signal hint(text: String)
## What the thing in hand would be: good, warn (allowed, unusual), bad (refused), or "".
signal verdict(state: String)
## What the pointer is over or what is picked, for the style note:
## {"kind": "opening"|"fixture"|"finish"|"use"|..., "id": String, ...}.
signal focus(info: Dictionary)
signal selected(kind: String, index: int)

const MODES := ["walls", "openings", "finishes", "rooms", "fixtures", "facade"]

var state: RenovationState
var house: HouseData
var cam: Camera3D
var storey := 0
var mode := "walls"
## The kind of opening, fixture, finish or use in hand ("" for none).
var pick := ""
## For finishes: "floor" or "wall".
var finish_key := "floor"
var wall_kind := "timber"
var rot := 0
var rot_by_hand := false
var enabled := true
## Show the period plan on the floor: a guide to follow or to break.
var show_plan := true
var sel_kind := ""
var sel_index := -1

## Ghost colour for what is allowed but unusual for the period.
const ADVICE := Color(0.95, 0.68, 0.18, 0.5)

var _ghost: MeshInstance3D
var _model_ghost: Node3D
var _model_type := ""
var _model_mat: StandardMaterial3D
var _ghost_mat: StandardMaterial3D
var _overlay: MeshInstance3D
var _overlay_mat: StandardMaterial3D
var _grid: MeshInstance3D
var _plan: Node3D
var _drag_from := Vector2i(-1, -1)
var _drag_remove := false
var _last_floor := Vector3.ZERO
var _target := {}


func _init(s: RenovationState, camera: Camera3D) -> void:
	state = s
	house = s.house
	cam = camera
	name = "RenovationTools"


func _ready() -> void:
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.no_depth_test = true
	_ghost_mat.render_priority = 2
	_ghost = MeshInstance3D.new()
	_ghost.mesh = BoxMesh.new()
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	add_child(_ghost)
	_overlay_mat = StandardMaterial3D.new()
	_overlay_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_overlay_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_overlay_mat.albedo_color = Color(0.85, 0.7, 0.25, 0.28)
	_overlay_mat.no_depth_test = true
	_overlay = MeshInstance3D.new()
	_overlay.material_override = _overlay_mat
	add_child(_overlay)
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.albedo_color = Color(0.25, 0.18, 0.1, 0.22)
	_grid = MeshInstance3D.new()
	_grid.material_override = gm
	add_child(_grid)
	_plan = Node3D.new()
	_plan.name = "PeriodPlan"
	add_child(_plan)
	refresh()


func set_mode(m: String) -> void:
	mode = m
	pick = ""
	_clear_selection()
	_drag_from = Vector2i(-1, -1)
	refresh()


func set_pick(id: String, key := "") -> void:
	pick = id
	if key != "":
		finish_key = key
	_clear_selection()
	rot_by_hand = false
	refresh()


func set_storey(s: int) -> void:
	storey = s
	_drag_from = Vector2i(-1, -1)
	_clear_selection()
	refresh()


func _clear_selection() -> void:
	if sel_kind != "":
		sel_kind = ""
		sel_index = -1
		selected.emit("", -1)


func refresh() -> void:
	_draw_grid()
	_draw_plan()
	_update(_last_floor)


# ---------------------------------------------------------------------------
# Pointer


## Where the pointer ray meets the floor of the storey being worked on.
func floor_point(screen: Vector2) -> Variant:
	# In the house's frame: the house may stand anywhere, turned to its street.
	var inv := global_transform.affine_inverse() if is_inside_tree() else Transform3D.IDENTITY
	var o := inv * cam.project_ray_origin(screen)
	var d := inv.basis * cam.project_ray_normal(screen)
	var plane := Plane(Vector3.UP, house.base_y(storey))
	return plane.intersects_ray(o, d)


static func grid_point(p: Vector3) -> Vector2i:
	return Vector2i(roundi(p.x / HouseData.CELL), roundi(p.z / HouseData.CELL))


static func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / HouseData.CELL), floori(p.z / HouseData.CELL))


func _inside(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < house.nx() and c.y < house.nz()


func _unhandled_input(e: InputEvent) -> void:
	if not enabled or not visible:
		return
	if e is InputEventMouseMotion:
		var p = floor_point((e as InputEventMouseMotion).position)
		if p != null:
			_last_floor = p
			_update(p)
	elif e is InputEventMouseButton:
		var b := e as InputEventMouseButton
		if b.button_index != MOUSE_BUTTON_LEFT:
			return
		var p2 = floor_point(b.position)
		if p2 == null:
			return
		_last_floor = p2
		if b.pressed:
			press(p2, b.shift_pressed)
		else:
			release(p2)
		get_viewport().set_input_as_handled()
	elif e is InputEventKey and (e as InputEventKey).pressed and not (e as InputEventKey).echo:
		match (e as InputEventKey).keycode:
			KEY_P:
				show_plan = not show_plan
				_draw_plan()
				plan_shown.emit(show_plan)
			KEY_B:
				wall_kind = "brick" if wall_kind == "timber" else "timber"
				_update(_last_floor)
			KEY_R:
				rot = (rot + 1) % 4
				rot_by_hand = true
				_update(_last_floor)
			KEY_DELETE, KEY_BACKSPACE, KEY_X:
				take_out()
			KEY_ESCAPE:
				pick = ""
				_drag_from = Vector2i(-1, -1)
				_clear_selection()
				_update(_last_floor)
			KEY_Z:
				if (e as InputEventKey).ctrl_pressed:
					state.undo()


## The pointer went down on the floor at p (public for tests).
func press(p: Vector3, shift := false) -> void:
	match mode:
		"walls":
			_drag_from = grid_point(p)
			_drag_remove = shift
		_:
			click(p)


func release(p: Vector3) -> void:
	if mode == "walls" and _drag_from.x >= 0:
		var a := _drag_from
		var b := _axis_end(a, grid_point(p))
		_drag_from = Vector2i(-1, -1)
		if a != b:
			var why := state.demolish_wall(storey, a, b) if _drag_remove else state.build_wall(storey, a, b, wall_kind)
			hint.emit(why)
		_update(p)


## Snap the drag's end onto the line through a, along the longer axis.
func _axis_end(a: Vector2i, b: Vector2i) -> Vector2i:
	var e := b
	if absi(b.x - a.x) >= absi(b.y - a.y):
		e.y = a.y
	else:
		e.x = a.x
	return Vector2i(clampi(e.x, 0, house.nx()), clampi(e.y, 0, house.nz()))


func click(p: Vector3) -> void:
	_update(p)
	var why := ""
	match mode:
		"openings":
			if _target.is_empty():
				return
			if pick == "":
				_select("opening", int(_target.get("existing", -1)))
				return
			if int(_target.get("existing", -1)) >= 0:
				why = state.swap_opening(int(_target["existing"]), pick)
			else:
				why = state.place_opening(_target["opening"])
		"fixtures":
			if pick == "":
				_select("fixture", state.fixture_at(storey, cell_of(p)))
				return
			if _target.is_empty():
				return
			why = state.place_fixture(_target["fixture"])
		"finishes":
			if pick != "":
				why = state.finish_room(storey, cell_of(p), finish_key, pick)
		"rooms":
			if pick != "":
				why = state.set_use(storey, cell_of(p), pick)
	hint.emit(why)
	_update(p)


func _select(kind: String, i: int) -> void:
	sel_kind = kind if i >= 0 else ""
	sel_index = i
	selected.emit(sel_kind, i)
	_update(_last_floor)


## Take out the selected opening or fixture.
func take_out() -> void:
	var why := ""
	if sel_kind == "opening":
		why = state.remove_opening(sel_index)
	elif sel_kind == "fixture":
		why = state.remove_fixture(sel_index)
	else:
		return
	_clear_selection()
	hint.emit(why)
	_update(_last_floor)


# ---------------------------------------------------------------------------
# Targets and ghosts


func _update(p: Vector3) -> void:
	verdict.emit("")
	_ghost.visible = false
	if _model_ghost:
		_model_ghost.visible = false
	_overlay.mesh = null
	_target = {}
	if not enabled:
		return
	match mode:
		"walls":
			_wall_ghost(p)
		"openings":
			_opening_target(p)
		"fixtures":
			_fixture_target(p)
		"finishes", "rooms":
			_room_target(p)
	if sel_kind == "opening" and sel_index >= 0 and sel_index < house.openings.size():
		_show_opening(house.openings[sel_index], Color(0.2, 0.35, 0.8, 0.45))
	elif sel_kind == "fixture" and sel_index >= 0 and sel_index < house.fixtures.size():
		_show_fixture(house.fixtures[sel_index], Color(0.2, 0.35, 0.8, 0.4))


func _show(lo: Vector3, hi: Vector3, ok: bool, col := Color(0, 0, 0, 0)) -> void:
	(_ghost.mesh as BoxMesh).size = (hi - lo).abs() + Vector3(0.01, 0.01, 0.01)
	_ghost.position = (lo + hi) * 0.5
	_ghost_mat.albedo_color = col if col.a > 0.0 else (Color(0.3, 0.7, 0.35, 0.45) if ok else Color(0.85, 0.2, 0.15, 0.45))
	_ghost.visible = true
	if col.a > 0.0:
		if col.is_equal_approx(ADVICE):
			verdict.emit("warn")
	else:
		verdict.emit("good" if ok else "bad")


func _wall_ghost(p: Vector3) -> void:
	var base := house.base_y(storey)
	var h := minf(house.height_of(storey), 2.4)
	if _drag_from.x < 0:
		var g := HouseData.pt(grid_point(p))
		_show(Vector3(g.x - 0.06, base, g.y - 0.06), Vector3(g.x + 0.06, base + 0.4, g.y + 0.06), true)
		hint.emit("Drag along the grid to build a %s wall; Shift-drag to take walls down; B: brick or timber." % wall_kind)
		focus.emit({"kind": "wall", "id": wall_kind})
		return
	var a := _drag_from
	var b := _axis_end(a, grid_point(p))
	var pa := HouseData.pt(a)
	var pb := HouseData.pt(b)
	var t: float = HouseData.WALL_T.get(wall_kind, 0.1) * 0.5
	var lo := Vector3(minf(pa.x, pb.x) - t, base, minf(pa.y, pb.y) - t)
	var hi := Vector3(maxf(pa.x, pb.x) + t, base + h, maxf(pa.y, pb.y) + t)
	var m := (b - a).length() * HouseData.CELL
	if _drag_remove:
		_show(lo, hi, false, Color(0.85, 0.45, 0.1, 0.4))
		hint.emit("Take down walls along %.2f m" % m)
	else:
		var cost := state.wall_cost(a, b, wall_kind)
		_show(lo, hi, m > 0.0)
		hint.emit("%s wall, %.2f m: %s" % [wall_kind.capitalize(), m, RenovationState.money(cost)])


## The wall nearest a floor point on this storey: {"wall", "axis", "line",
## "at", "dist"} or {}.
func nearest_wall(p: Vector3) -> Dictionary:
	var best := {}
	var cands := [["front", "x", 0.0, 0.0, house.width], ["back", "x", house.depth, 0.0, house.width],
		["left", "z", 0.0, 0.0, house.depth], ["right", "z", house.width, 0.0, house.depth]]
	for w in house.walls_on(storey):
		var axis := HouseData.wall_axis(w)
		var a := HouseData.pt(w["a"])
		var b := HouseData.pt(w["b"])
		if axis == "x":
			cands.append(["p", "x", a.y, a.x, b.x])
		else:
			cands.append(["p", "z", a.x, a.y, b.y])
	for c in cands:
		var along := p.x if c[1] == "x" else p.z
		var across := p.z if c[1] == "x" else p.x
		if along < float(c[3]) - 0.1 or along > float(c[4]) + 0.1:
			continue
		var d := absf(across - float(c[2]))
		if d < 0.6 and (best.is_empty() or d < float(best["dist"])):
			best = {"wall": c[0], "axis": c[1], "line": float(c[2]), "at": clampf(snappedf(along, 0.05), float(c[3]), float(c[4])), "dist": d}
	return best


func _opening_target(p: Vector3) -> void:
	var w := nearest_wall(p)
	if w.is_empty():
		hint.emit("Point at a wall." if pick != "" else "Pick a window or door below, or click one to select it.")
		return
	var existing := -1
	for i in house.openings.size():
		var o: Dictionary = house.openings[i]
		if int(o["s"]) != storey or o["axis"] != w["axis"] or absf(float(o["line"]) - float(w["line"])) > 0.01:
			continue
		var r := house.opening_range(o)
		if float(w["at"]) >= r.x and float(w["at"]) <= r.y:
			existing = i
	_target = {"existing": existing}
	if pick == "":
		if existing >= 0:
			_show_opening(house.openings[existing], Color(0.85, 0.7, 0.25, 0.4))
			focus.emit({"kind": "opening", "id": house.openings[existing]["type"]})
			hint.emit("Click to select; then Delete to take it out.")
		return
	var o2 := {"s": storey, "type": pick, "wall": w["wall"], "axis": w["axis"], "line": w["line"], "at": w["at"]}
	var why := ""
	if existing >= 0:
		var cur: Dictionary = house.openings[existing]
		o2["at"] = cur["at"]
		why = _swap_problem(existing, pick)
		hint.emit("Replace the %s: %s" % [house.opening_type(cur).get("en", "").to_lower(), why if why != "" else RenovationState.money(float(house.kit["openings"][pick].get("price", 0)))])
	else:
		why = house.opening_problem(o2)
		hint.emit(why if why != "" else "%s: %s" % [house.kit["openings"][pick].get("en", pick), RenovationState.money(float(house.kit["openings"][pick].get("price", 0)))])
	# Allowed but unusual: amber, and the period's word against it.
	var adv := house.opening_advice(o2) if why == "" else ""
	if adv != "":
		hint.emit("Allowed, but: %s %s" % [adv, RenovationState.money(float(house.kit["openings"][pick].get("price", 0)))])
	_target["opening"] = o2
	_show_opening(o2, ADVICE if adv != "" else Color(0, 0, 0, 0), why == "")


func _swap_problem(i: int, type: String) -> String:
	var o: Dictionary = house.openings[i].duplicate()
	o["type"] = type
	var old: Dictionary = house.openings[i]
	house.openings.remove_at(i)
	var why := house.opening_problem(o)
	house.openings.insert(i, old)
	return why


func _show_opening(o: Dictionary, col: Color, ok := true) -> void:
	var r := house.opening_range(o)
	var sp := house.opening_span(o)
	var base := house.base_y(int(o["s"]))
	var line := float(o["line"])
	var t := maxf(house.wall_thickness(o), 0.12) * 0.5 + 0.04
	var mid := line
	match o["wall"]:
		"front": mid = -HouseData.FRONT_T * 0.5
		"back": mid = house.depth + HouseData.BACK_T * 0.5
		"left": mid = -HouseData.PARTY_T * 0.5
		"right": mid = house.width + HouseData.PARTY_T * 0.5
	if o["axis"] == "x":
		_show(Vector3(r.x, base + sp.x, mid - t), Vector3(r.y, base + sp.y, mid + t), ok, col)
	else:
		_show(Vector3(mid - t, base + sp.x, r.x), Vector3(mid + t, base + sp.y, r.y), ok, col)


func _fixture_target(p: Vector3) -> void:
	var c := cell_of(p)
	if pick == "":
		var i := state.fixture_at(storey, c)
		if i >= 0:
			_show_fixture(house.fixtures[i], Color(0.85, 0.7, 0.25, 0.4))
			focus.emit({"kind": "fixture", "id": house.fixtures[i]["type"]})
			hint.emit("Click to select; then Delete to take it out.")
		else:
			hint.emit("Pick a fixture below, or click one to select it.")
		return
	var t: Dictionary = house.kit["fixtures"][pick]
	var f := _fixture_at(c, t)
	_target = {"fixture": f}
	var why := house.fixture_problem(f)
	var adv := house.fixture_advice(f) if why == "" else ""
	_show_fixture(f, ADVICE if adv != "" else Color(0, 0, 0, 0), why == "")
	if why != "":
		hint.emit(why)
	elif adv != "":
		hint.emit("Allowed, but: %s %s · R to turn" % [adv, RenovationState.money(float(t.get("price", 0)))])
	else:
		hint.emit("%s: %s · R to turn" % [t.get("en", pick), RenovationState.money(float(t.get("price", 0)))])


## A fixture of type t at cell c. Unless turned by hand, it is turned and
## slid (up to a metre) so its back meets the nearest wall it needs.
func _fixture_at(c: Vector2i, t: Dictionary) -> Dictionary:
	var sz: Array = t.get("cells", [4, 4])
	if rot_by_hand or t.get("needs", "") == "":
		return {"s": storey, "type": pick, "cell": _fixture_rect_for(c, sz, rot).position, "rot": rot}
	var best := {}
	var best_d := 1e9
	for k in 4:
		var rect := _fixture_rect_for(c, sz, k)
		var f := {"s": storey, "type": pick, "cell": rect.position, "rot": k}
		var b := house.fixture_back(f)
		var line := int(b[1])
		# Lines a back of this orientation could meet, and which way it slides.
		var lines := [0, house.nz()] if b[0] == "x" else [0, house.nx()]
		for w in house.walls_on(storey):
			if HouseData.wall_axis(w) == b[0]:
				lines.append((w["a"] as Vector2i).y if b[0] == "x" else (w["a"] as Vector2i).x)
		for l in lines:
			var shift := int(l) - line
			if absi(shift) > 4:
				continue
			var moved := rect
			if b[0] == "x":
				moved.position.y += shift
			else:
				moved.position.x += shift
			var g := {"s": storey, "type": pick, "cell": moved.position, "rot": k}
			if house.wall_behind(g) == "":
				continue
			# The back has to face away from the room: the wall must be behind.
			var nb := house.fixture_back(g)
			if int(nb[1]) != int(l):
				continue
			if absi(shift) < best_d:
				best_d = absi(shift)
				best = g
	if best.is_empty():
		return {"s": storey, "type": pick, "cell": _fixture_rect_for(c, sz, rot).position, "rot": rot}
	return best


static func _fixture_rect_for(c: Vector2i, sz: Array, r: int) -> Rect2i:
	var size := Vector2i(int(sz[0]), int(sz[1]))
	if r % 2 == 1:
		size = Vector2i(size.y, size.x)
	return Rect2i(c - size / 2, size)


func _show_fixture(f: Dictionary, col: Color, ok := true) -> void:
	var r := house.fixture_rect(f)
	var base := house.base_y(int(f["s"]))
	var model := _fixture_ghost(f)
	# With a model to show, the box shrinks to an outline on the floor.
	var h := 0.04 if model else 1.2
	_show(Vector3(r.position.x * HouseData.CELL, base, r.position.y * HouseData.CELL),
		Vector3(r.end.x * HouseData.CELL, base + h, r.end.y * HouseData.CELL), ok, col)
	if model:
		var c := _ghost_mat.albedo_color
		_model_mat.albedo_color = Color(c.r, c.g, c.b, 0.7)
		_model_mat.emission = Color(c.r, c.g, c.b)


## The fixture's own model, see-through, where it would stand (the stairs
## are drawn in code and keep the box). Returns whether there is one.
func _fixture_ghost(f: Dictionary) -> bool:
	var type: String = f["type"]
	if not HouseView.MODELS.has(type) or HouseView.props == null or not HouseView.props.has(type):
		return false
	if _model_type != type:
		if _model_ghost:
			_model_ghost.queue_free()
		_model_ghost = HouseView.props.instance(type)
		_model_type = type
		if _model_mat == null:
			# Shaded, so the model's form reads through the tint.
			_model_mat = StandardMaterial3D.new()
			_model_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			_model_mat.roughness = 0.8
			_model_mat.emission_enabled = true
			_model_mat.emission_energy_multiplier = 0.25
			_model_mat.render_priority = 1
		for n in _model_ghost.find_children("*", "GeometryInstance3D", true, false):
			(n as GeometryInstance3D).material_override = _model_mat
			(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_model_ghost)
	var t := house.fixture_type(f)
	var w := float(t["cells"][0]) * HouseData.CELL
	var d := float(t["cells"][1]) * HouseData.CELL
	var top: float = HouseView.MODELS[type]["top"]
	var sy := minf(1.0, house.height_of(int(f["s"])) / top)
	_model_ghost.scale = Vector3(1, sy, 1)
	var r := house.fixture_rect(f)
	var u := w * 0.5
	var v := d * 0.5
	var base := house.base_y(int(f["s"]))
	var x0 := r.position.x * HouseData.CELL
	var z0 := r.position.y * HouseData.CELL
	var x1 := r.end.x * HouseData.CELL
	var z1 := r.end.y * HouseData.CELL
	var p := Vector3(x0 + u, base, z0 + v)
	match int(f.get("rot", 0)) % 4:
		1: p = Vector3(x1 - v, base, z0 + u)
		2: p = Vector3(x1 - u, base, z1 - v)
		3: p = Vector3(x0 + v, base, z1 - u)
	_model_ghost.position = p
	_model_ghost.rotation.y = PI - float(int(f.get("rot", 0)) % 4) * PI * 0.5
	_model_ghost.visible = true
	return true


func _room_target(p: Vector3) -> void:
	var c := cell_of(p)
	if not _inside(c):
		return
	var rm := state.room_at(storey, c)
	if rm.is_empty():
		return
	_draw_overlay(rm["cells"])
	var uses: Dictionary = house.kit.get("uses", {})
	var name_now: String = uses.get(rm["use"], {}).get("en", "Room")
	if mode == "rooms":
		if pick == "":
			hint.emit("%s, %.1f m². Pick what it is for below." % [name_now, rm["area"]])
			focus.emit({"kind": "use", "id": rm["use"]})
		else:
			hint.emit("Make the %s (%.1f m²) a %s." % [name_now.to_lower(), rm["area"], uses[pick].get("en", pick).to_lower()])
	else:
		if pick == "":
			hint.emit("%s: pick a floor or wall finish below." % name_now)
		else:
			var cost := state.finish_cost(rm, finish_key, pick)
			hint.emit("%s %s for the %s: %s" % [house.kit["finishes"][finish_key][pick].get("en", pick), "floor" if finish_key == "floor" else "walls", name_now.to_lower(), RenovationState.money(cost)])


func _draw_overlay(cells: Array) -> void:
	var im := ImmediateMesh.new()
	var y := house.base_y(storey) + 0.03
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for c in cells:
		var x0: float = c.x * HouseData.CELL
		var z0: float = c.y * HouseData.CELL
		var x1 := x0 + HouseData.CELL
		var z1 := z0 + HouseData.CELL
		for v in [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)]:
			im.surface_add_vertex(v)
	im.surface_end()
	_overlay.mesh = im


## Faint grid lines on the floor being worked on, in the walls mode.
func _draw_grid() -> void:
	if mode != "walls":
		_grid.mesh = null
		return
	var im := ImmediateMesh.new()
	var y := house.base_y(storey) + 0.025
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	for i in house.nx() + 1:
		im.surface_add_vertex(Vector3(i * HouseData.CELL, y, 0))
		im.surface_add_vertex(Vector3(i * HouseData.CELL, y, house.depth))
	for j in house.nz() + 1:
		im.surface_add_vertex(Vector3(0, y, j * HouseData.CELL))
		im.surface_add_vertex(Vector3(house.width, y, j * HouseData.CELL))
	im.surface_end()
	_grid.mesh = im



## The period plan for this storey: outlines and names of the rooms a
## house of the time usually had, faint, on the floor.
func _draw_plan() -> void:
	if _plan == null:
		return
	for c in _plan.get_children():
		_plan.remove_child(c)
		c.queue_free()
	var plan: Dictionary = house.period_plan()
	var storeys: Array = plan.get("storeys", [])
	if not show_plan or storey >= storeys.size():
		return
	var y := house.base_y(storey) + 0.035
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.16, 0.26, 0.55, 0.55)
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var uses: Dictionary = house.kit.get("uses", {})
	for reg in storeys[storey]:
		var rc: Array = reg["rect"]
		var x0 := float(rc[0]) * HouseData.CELL + 0.06
		var z0 := float(rc[1]) * HouseData.CELL + 0.06
		var x1 := float(rc[2]) * HouseData.CELL - 0.06
		var z1 := float(rc[3]) * HouseData.CELL - 0.06
		# A dashed outline: short bars along each side.
		for side in [[Vector2(x0, z0), Vector2(x1, z0)], [Vector2(x1, z0), Vector2(x1, z1)], [Vector2(x1, z1), Vector2(x0, z1)], [Vector2(x0, z1), Vector2(x0, z0)]]:
			var a: Vector2 = side[0]
			var b: Vector2 = side[1]
			var n := maxi(1, int(a.distance_to(b) / 0.3))
			for k in n:
				var p0 := a.lerp(b, float(k) / n)
				var p1 := a.lerp(b, (float(k) + 0.55) / n)
				var d := (p1 - p0).normalized()
				var w := Vector2(-d.y, d.x) * 0.025
				var q := [p0 - w, p1 - w, p1 + w, p0 + w]
				for v in [q[0], q[1], q[2], q[0], q[2], q[3]]:
					im.surface_add_vertex(Vector3(v.x, y, v.y))
		var l := Label3D.new()
		l.text = String(uses.get(reg["use"], {}).get("en", reg["use"]))
		l.font_size = 64
		l.pixel_size = 0.004
		l.modulate = Color(0.16, 0.26, 0.55, 0.75)
		l.outline_size = 0
		l.rotation = Vector3(-PI * 0.5, _label_yaw(), 0)
		l.position = Vector3((x0 + x1) * 0.5, y + 0.01, (z0 + z1) * 0.5)
		_plan.add_child(l)
	im.surface_end()
	var m := MeshInstance3D.new()
	m.mesh = im
	m.material_override = mat
	_plan.add_child(m)


## Turn the plan's names to read the right way up from the camera.
func _label_yaw() -> float:
	var f := (global_basis.inverse() * -cam.global_basis.z) if cam and cam.is_inside_tree() else Vector3(0, 0, 1)
	return atan2(-f.x, -f.z)


func _process(_dt: float) -> void:
	if _plan == null or not show_plan:
		return
	var yaw := _label_yaw()
	for c in _plan.get_children():
		if c is Label3D and absf(angle_difference(c.rotation.y, yaw)) > 0.02:
			c.rotation.y = yaw
