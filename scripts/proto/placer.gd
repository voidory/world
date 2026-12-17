class_name Placer
extends Node3D
## Placing, moving and selling pieces in build mode.
##
## Two ways to place, switched with G (or the toggle in the interface):
## - grid: positions snap to a 25 cm grid, turns to quarter turns;
## - free: positions follow the mouse, turns go in 15° steps, and pieces
##   that come near a wall back up against it and face the room, the way
##   furniture stood in a Dutch house.
##
## The snapping is pure (`target_for` takes a ray and returns a placement),
## so the rules can be tested without a screen.

signal hint(text: String)            # why a placement is refused, or ""
signal verdict(state: String)        # good, warn (allowed, unusual), bad (refused), or ""
signal picked(id: String)            # the piece in hand changed ("" = none)
signal selected(uid: int)            # a placed piece was selected (-1 = none)

const GRID := 0.25
const WALL_SNAP := 0.35              # free mode: back up against a wall within this
const FREE_TURN := PI / 12.0

var room: RoomState
var view: FurnitureView
var mats: LookMaterials
var cam: Camera3D
var grid := true
var enabled := true

var held_id := ""                    # catalogue id in hand
var moving_uid := -1                 # placed piece being moved (-1: new piece)
var rot := 0.0
var _rot_set := false                # the player turned the piece by hand
var target := {}                     # last computed placement
var advice := ""                     # what the period says against it ("" if nothing)
var valid := false
var selected_uid := -1
## Room space's place in the world (a room of a renovated house); the placer
## node itself should sit there too, so ghosts draw in room space.
var origin := Vector3.ZERO
## Leave clicks that hit no piece for the scene (to choose a room).
var pass_empty_clicks := false

var _ghost: Node3D
var _ghost_mat: StandardMaterial3D
var _foot: MeshInstance3D
var _foot_mat: ShaderMaterial


func _init(state: RoomState, furniture: FurnitureView, materials: LookMaterials, camera: Camera3D) -> void:
	room = state
	view = furniture
	mats = materials
	cam = camera
	name = "Placer"


# -- picking up and putting down ------------------------------------------------

## Take a new piece from the catalogue into hand.
func pick(id: String) -> void:
	cancel()
	held_id = id
	rot = 0.0
	_rot_set = false
	_make_ghost()
	picked.emit(id)


## Pick up a placed piece to move it.
func pick_up(uid: int) -> void:
	var p := room.get_piece(uid)
	if p.is_empty():
		return
	cancel()
	held_id = p["id"]
	moving_uid = uid
	rot = p["rot"]
	_rot_set = true
	_make_ghost()
	if view.nodes.has(uid):
		view.nodes[uid].visible = false
	picked.emit(held_id)


func cancel() -> void:
	if moving_uid >= 0 and view.nodes.has(moving_uid):
		view.nodes[moving_uid].visible = true
	held_id = ""
	moving_uid = -1
	target = {}
	valid = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	hint.emit("")
	picked.emit("")


## Put the piece in hand down where the ghost is. Returns the uid or -1.
func commit() -> int:
	if held_id == "" or target.is_empty():
		return -1
	var uid := -1
	if moving_uid >= 0:
		if room.move(moving_uid, target["pos"], target["rot"], target["host"], target["wall"]):
			uid = moving_uid
			view.nodes[uid].visible = true
			moving_uid = -1
			cancel()
	else:
		uid = room.add(held_id, target["pos"], target["rot"], target["host"], target["wall"])
	if uid < 0:
		hint.emit(room.last_error)
	return uid


## Sell a placed piece back (and what rests on it). Returns the refund.
func sell(uid: int) -> float:
	if uid < 0:
		return 0.0
	if uid == selected_uid:
		select(-1)
	return room.remove(uid)


func select(uid: int) -> void:
	selected_uid = uid
	selected.emit(uid)


func turn(dir: int) -> void:
	rot = wrapf(rot + dir * (PI * 0.5 if grid else FREE_TURN), -PI, PI)
	_rot_set = true


# -- where the mouse points ----------------------------------------------------------

## The placement a ray (from the camera through the mouse) asks for:
## {pos, rot, host, wall}, or {} if it points nowhere useful.
func target_for(id: String, o: Vector3, d: Vector3) -> Dictionary:
	var it := room.cat.get_item(id)
	if it.is_empty():
		return {}
	match it["placement"]:
		"floor":
			return _floor_target(it, o, d)
		"wall":
			return _wall_target(it, o, d)
		"ceiling":
			var h: Variant = _plane_hit(o, d, 0.0)
			if h == null:
				return {}
			var hp: Vector3 = h
			var p := Vector3(hp.x, 0.0, hp.z)
			if grid:
				p = _snap(p)
			return {"pos": p, "rot": rot, "host": -1, "wall": ""}
		_:
			return _host_target(it, o, d)


func _floor_target(it: Dictionary, o: Vector3, d: Vector3) -> Dictionary:
	var h: Variant = _plane_hit(o, d, 0.0)
	if h == null:
		return {}
	var hp: Vector3 = h
	var p := Vector3(hp.x, 0.0, hp.z)
	var r := rot
	var s: Vector3 = it["size_v"]
	if grid:
		p = _snap(p)
		r = snappedf(r, PI * 0.5)
	# Back up against the nearest wall when close to it (both modes): in
	# grid mode only when the piece already faces away from that wall.
	var nw: Array = room.spec.nearest_wall(Vector2(p.x, p.z))
	var wall: String = nw[1]
	var face := RoomSpec.facing_from_wall(wall)
	var half_depth := s.z * 0.5
	if not grid and not _rot_set:
		r = face if nw[0] < WALL_SNAP + half_depth else r
	if nw[0] < WALL_SNAP + half_depth and absf(angle_difference(r, face)) < 0.01:
		var gap := 0.02
		match wall:
			"street":
				p.z = half_depth + gap
			"back":
				p.z = room.spec.depth - half_depth - gap
			"left":
				p.x = half_depth + gap
			"right":
				p.x = room.spec.width - half_depth - gap
	return {"pos": p, "rot": r, "host": -1, "wall": ""}


func _wall_target(it: Dictionary, o: Vector3, d: Vector3) -> Dictionary:
	var spec := room.spec
	var best := {}
	var best_t := INF
	# Each wall's inside face as a plane; take the nearest hit inside the room.
	var planes := {"street": [Vector3(0, 0, 1), 0.0], "back": [Vector3(0, 0, -1), spec.depth],
		"left": [Vector3(1, 0, 0), 0.0], "right": [Vector3(-1, 0, 0), spec.width]}
	for w in planes:
		var n: Vector3 = planes[w][0]
		var dn := n.dot(d)
		if dn >= -0.0001:
			continue  # seen from behind: that wall is cut away
		var t: float = -(n.dot(o) + float(planes[w][1])) / dn
		if t <= 0.0 or t >= best_t:
			continue
		var p := o + d * t
		if p.x < -0.01 or p.x > spec.width + 0.01 or p.z < -0.01 or p.z > spec.depth + 0.01 or p.y < 0.0 or p.y > spec.height:
			continue
		best_t = t
		best = {"pos": p, "rot": 0.0, "host": -1, "wall": w}
	if best.is_empty():
		return {}
	var pos: Vector3 = best["pos"]
	var wall: String = best["wall"]
	if grid:
		if wall in ["street", "back"]:
			pos.x = snappedf(pos.x, GRID)
		else:
			pos.z = snappedf(pos.z, GRID)
		pos.y = snappedf(pos.y, 0.1)
	# The chimney breast stands proud of its wall: hang on its sloping face.
	var fp := spec.fixture("fireplace")
	if not fp.is_empty() and fp.get("wall", "") == wall:
		var hood: Vector2 = fp["hood"]
		var along := pos.x if wall in ["street", "back"] else pos.z
		if along > hood.x - 0.3 and along < hood.y + 0.3 and pos.y > float(fp["hood_y"]):
			best["wall"] = "hood"
			pos = _on_hood(fp, pos)
	best["pos"] = pos
	best["rot"] = RoomSpec.facing_from_wall(wall)
	return best


## A point on the chimney breast's front face at the given height.
func _on_hood(fp: Dictionary, p: Vector3) -> Vector3:
	var r: Rect2 = fp["rect"]
	var y0: float = fp["hood_y"]
	var k := clampf((p.y - y0) / (room.spec.height - y0), 0.0, 1.0)
	# The hood leans from the mantel (most of the hearth's depth) back to 0.32 m.
	var full := r.size.x if fp.get("wall", "right") in ["left", "right"] else r.size.y
	var depth := lerpf(full - 0.25, 0.32, k)
	match fp.get("wall", "right"):
		"right":
			p.x = room.spec.width - depth
		"left":
			p.x = depth
		"back":
			p.z = room.spec.depth - depth
		_:
			p.z = depth
	return p


## Pieces that rest on others: find the host under the mouse.
func _host_target(it: Dictionary, o: Vector3, d: Vector3) -> Dictionary:
	var best := {}
	var best_t := INF
	for p in room.pieces:
		if p["uid"] == moving_uid:
			continue
		var hit := room.item_of(p)
		var y := -1.0
		match it["placement"]:
			"top":
				if hit.has("surface"):
					y = room.surface_height(p["uid"])
			"table_cover":
				if hit["kind"] == "table":
					y = float(hit["surface"])
			"seat":
				if hit["kind"] in ["chair", "bench"]:
					y = float(hit.get("seat_height", 0.46))
		if y < 0.0:
			continue
		var h: Variant = _plane_hit(o, d, y)
		if h == null:
			continue
		var hp: Vector3 = h
		var t := (hp - o).length()
		if t >= best_t:
			continue
		if not Geometry2D.is_point_in_polygon(Vector2(hp.x, hp.z), room.footprint(p["id"], p["pos"], p["rot"], 0.05)):
			continue
		best_t = t
		var pos := Vector3(hp.x, y, hp.z)
		var r := rot
		if it["placement"] != "top":
			# Carpets and cushions lie square on their host.
			pos = Vector3(p["pos"].x, y, p["pos"].z)
			r = p["rot"]
		elif grid:
			var local: Vector3 = (pos - p["pos"]).rotated(Vector3.UP, -p["rot"])
			local.x = snappedf(local.x, 0.1)
			local.z = snappedf(local.z, 0.1)
			pos = p["pos"] + local.rotated(Vector3.UP, p["rot"])
			pos.y = y
			r = p["rot"] + snappedf(rot, PI * 0.5)
		best = {"pos": pos, "rot": r, "host": p["uid"], "wall": ""}
	if best.is_empty():
		# Nothing to rest on under the mouse: the floor.
		var fh: Variant = _plane_hit(o, d, 0.0)
		if fh == null:
			return {}
		var fp: Vector3 = fh
		fp.y = 0.0
		if grid:
			fp = _snap(fp)
		best = {"pos": fp, "rot": rot, "host": -1, "wall": ""}
	return best


func _snap(p: Vector3) -> Vector3:
	return Vector3(snappedf(p.x, GRID), p.y, snappedf(p.z, GRID))


func _plane_hit(o: Vector3, d: Vector3, y: float) -> Variant:
	if absf(d.y) < 0.0001:
		return null
	var t := (y - o.y) / d.y
	if t <= 0.0:
		return null
	return o + d * t


## The pointer's ray in the room's frame: [origin, direction]. The room's
## view may stand anywhere (a house turned to its street in the region).
func room_ray(mp: Vector2) -> Array:
	var o := cam.project_ray_origin(mp)
	var d := cam.project_ray_normal(mp)
	if view != null and view.is_inside_tree():
		var inv := view.global_transform.affine_inverse()
		return [inv * o, (inv.basis * d).normalized()]
	return [o - origin, d]


## The placed piece under a ray in the room's frame (by its box), or -1.
func piece_at(o: Vector3, d: Vector3) -> int:
	var best := -1
	var best_t := INF
	for p in room.pieces:
		if not view.nodes.has(p["uid"]):
			continue
		var n: Node3D = view.nodes[p["uid"]]
		var s: Vector3 = room.item_of(p)["size_v"]
		var inv := (view.global_transform.affine_inverse() * n.global_transform).affine_inverse() if view.is_inside_tree() else n.transform.affine_inverse()
		var lo := inv * o
		var ld := (inv.basis * d)
		var box := AABB(Vector3(-s.x * 0.5, 0.0, -s.z * 0.5), s)
		var hit: Variant = box.intersects_ray(lo, ld)
		if hit == null:
			continue
		var t := ((hit as Vector3) - lo).length()
		if t < best_t:
			best_t = t
			best = p["uid"]
	return best


# -- input ----------------------------------------------------------------------------

func _unhandled_input(e: InputEvent) -> void:
	if not enabled:
		return
	if e is InputEventMouseMotion and held_id != "":
		update_ghost(get_viewport().get_mouse_position())
	elif e is InputEventMouseButton and e.pressed:
		var b := e as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_LEFT:
			var mp := b.position
			if held_id != "":
				update_ghost(mp)
				commit()
			else:
				var ray := room_ray(mp)
				var uid := piece_at(ray[0], ray[1])
				select(uid)
				# In a house, a click on bare floor may be choosing another room.
				if uid < 0 and pass_empty_clicks:
					return
			get_viewport().set_input_as_handled()
		elif b.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and held_id != "" and b.shift_pressed:
			turn(1 if b.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			update_ghost(b.position)
			get_viewport().set_input_as_handled()
	elif e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).keycode:
			KEY_R:
				turn(1)
				update_ghost(get_viewport().get_mouse_position())
			KEY_G:
				grid = not grid
				if held_id != "":
					update_ghost(get_viewport().get_mouse_position())
			KEY_ESCAPE:
				if held_id != "":
					cancel()
				else:
					select(-1)
			KEY_M:
				if selected_uid >= 0:
					var uid := selected_uid
					select(-1)
					pick_up(uid)
			KEY_DELETE, KEY_BACKSPACE, KEY_X:
				if selected_uid >= 0:
					sell(selected_uid)


# -- the ghost --------------------------------------------------------------------------

## Move the ghost under a screen point and colour it by whether it fits.
func update_ghost(mp: Vector2) -> void:
	if held_id == "" or _ghost == null:
		return
	var ray := room_ray(mp)
	target = target_for(held_id, ray[0], ray[1])
	show_target()


## Show the ghost at `target` (set by update_ghost, or directly by tests and
## screenshots) and colour it by whether the piece may stand there.
func show_target() -> void:
	if _ghost == null:
		return
	if target.is_empty():
		_ghost.visible = false
		valid = false
		hint.emit("")
		verdict.emit("")
		return
	_ghost.visible = true
	var why := room.can_place(held_id, target["pos"], target["rot"], target["host"], target["wall"], moving_uid)
	valid = why == ""
	# Allowed but unusual: amber, with the period's word against it.
	advice = room.advice(held_id, target["pos"], target["rot"], target["host"], target["wall"], moving_uid) if valid else ""
	var p := {"uid": -1, "id": held_id, "pos": target["pos"], "rot": target["rot"], "host": target["host"], "wall": target["wall"]}
	view.place_node(_ghost, p)
	var col := Color(1.0, 0.55, 0.45, 0.62)
	var tint := Color(0.9, 0.3, 0.2)
	if valid and advice != "":
		col = Color(1.0, 0.82, 0.4, 0.62)
		tint = Color(0.9, 0.62, 0.15)
	elif valid:
		col = Color(0.78, 0.88, 1.0, 0.62)
		tint = Color(0.35, 0.55, 0.95)
	_ghost_mat.albedo_color = col
	_foot_mat.set_shader_parameter("tint", tint)
	hint.emit(why if not valid else ("Allowed, but: " + advice if advice != "" else ""))
	verdict.emit("bad" if not valid else ("warn" if advice != "" else "good"))


func _make_ghost() -> void:
	_ghost = view.make_node(held_id)
	_ghost.name = "Ghost"
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.albedo_color = Color(0.78, 0.88, 1.0, 0.62)
	for n in _ghost.find_children("*", "GeometryInstance3D", true, false):
		var g: GeometryInstance3D = n
		g.material_override = _ghost_mat
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _ghost is GeometryInstance3D:
		(_ghost as GeometryInstance3D).material_override = _ghost_mat
	var s: Vector3 = room.cat.get_item(held_id)["size_v"]
	_foot = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(s.x + 0.1, s.z + 0.1)
	_foot.mesh = pm
	if _foot_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
uniform vec3 tint : source_color = vec3(0.35, 0.55, 0.95);
void fragment() {
	vec2 d = min(UV, 1.0 - UV);
	float e = min(d.x, d.y);
	float dash = step(0.5, fract((UV.x + UV.y) * 14.0));
	float border = step(e, 0.03) * dash;
	ALBEDO = mix(tint, tint * 0.25, border);
	ALPHA = border * 0.95 + 0.38;
}
"""
		_foot_mat = ShaderMaterial.new()
		_foot_mat.shader = sh
	_foot.material_override = _foot_mat
	_foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foot.position = Vector3(0, 0.012, 0)
	var placement: String = room.cat.get_item(held_id)["placement"]
	_foot.visible = placement in ["floor", "top"]
	_ghost.add_child(_foot)
	_ghost.visible = false
	add_child(_ghost)
