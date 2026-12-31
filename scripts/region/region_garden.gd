class_name RegionGarden
extends Node3D
## What you plant and lay out in the region: fruit and avenue trees,
## hedges, paths, kitchen beds, hay barracks, bridges, gates, pavilions and
## statues (data/gardens_1660.json, "pieces"). Placed on land you own or
## are working for a client, paid as you go (by the ledger), saved with the
## region.
##
## It is the ToolController's placer in the build mode (4): T for the next
## piece, R to turn it, click to place. Pieces with a row spacing (trees)
## and pieces by the metre (hedges, paths) are laid in a line: click where
## the line starts, click where it ends. X takes up the piece nearest the
## cursor, and the money isn't refunded.

signal changed
signal message(text: String)

const DATA := "res://data/gardens_1660.json"
## The order T steps through.
const ORDER := ["fruit_tree", "avenue_tree", "willow", "low_hedge", "hedge", "path", "kitchen_bed",
	"broderie", "hay_barrack", "footbridge", "gate", "pavilion", "statue"]
## How far the cursor may be from a piece to take it up.
const PICK := 2.5

var data: Dictionary
var terrain: TerrainWorld
## Whether you may place at a point (Vector2) -> bool.
var can_place: Callable
## () -> bool: the ground frozen (RegionDay.frozen): nothing is planted.
var frozen: Callable
## Pays for what you place: (cost, at: Vector2) -> String, "" if paid.
var pay: Callable

## Each piece: {type, pos: Vector2, rot: float, len: float (by the metre)}.
var pieces: Array[Dictionary] = []
var type := "fruit_tree"
var rot := 0.0
## Where a line started, while laying one.
var line_start: Variant = null

var _ghost: MeshInstance3D
var _line_ghost: MeshInstance3D
var _drawn := {}  # type -> MultiMeshInstance3D


func _ready() -> void:
	if data.is_empty():
		data = load_data()
	_ghost = MeshInstance3D.new()
	_ghost.material_override = _ghost_material()
	_ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.visible = false
	add_child(_ghost)
	_line_ghost = MeshInstance3D.new()
	_line_ghost.material_override = _ghost.material_override
	_line_ghost.visible = false
	add_child(_line_ghost)
	_ghost.mesh = RegionModels.mesh(type)


static func load_data() -> Dictionary:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	return d if d is Dictionary else {}


func piece(t: String) -> Dictionary:
	return data.get("pieces", {}).get(t, {})


func is_line(t: String) -> bool:
	var p := piece(t)
	return p.has("row") or p.get("per_m", false)


# -- the placer (ToolController's build mode) -------------------------------------------

func cycle_type() -> void:
	type = ORDER[(ORDER.find(type) + 1) % ORDER.size()]
	_ghost.mesh = RegionModels.mesh(type)
	line_start = null
	var p := piece(type)
	message.emit("%s: %s (%s%s)" % [p.get("name", type), p.get("what", ""), GameUI.money(float(p.get("price", 0))), " a metre" if p.get("per_m", false) else ""])


func hide_preview() -> void:
	_ghost.visible = false
	_line_ghost.visible = false
	line_start = null


func rotate_ghost() -> void:
	rot = fmod(rot + PI / 12.0, TAU)


func update_preview(has_target: bool, at: Vector3) -> void:
	_ghost.visible = has_target
	_line_ghost.visible = has_target and line_start != null
	if not has_target:
		return
	var q := Vector2(at.x, at.z)
	var ok: bool = can_place.is_null() or can_place.call(q)
	(_ghost.material_override as StandardMaterial3D).albedo_color = Color(0.6, 0.9, 0.7, 0.5) if ok else Color(0.95, 0.45, 0.35, 0.5)
	if line_start != null:
		_ghost.visible = false
		_line_ghost.mesh = _line_mesh(line_start, q)
		return
	_ghost.global_transform = Transform3D(Basis(Vector3.UP, rot), Vector3(at.x, _y(q), at.z))


func try_place(at: Vector3) -> void:
	var q := Vector2(at.x, at.z)
	if not is_line(type):
		message.emit(place(type, q, rot))
		return
	if line_start == null:
		line_start = q
		message.emit("Click where the %s ends" % String(piece(type).get("name", type)).to_lower())
		return
	var a: Vector2 = line_start
	line_start = null
	message.emit(place_line(type, a, q))


## Places one piece. Returns what happened, for the HUD.
func place(t: String, q: Vector2, r: float) -> String:
	if frozen.is_valid() and bool(frozen.call()):
		return "The ground's frozen: planting waits for the thaw"
	if not can_place.is_null() and not can_place.call(q):
		return "You can only work on your own land or a client's"
	var cost := float(piece(t).get("price", 0.0))
	var why: String = pay.call(cost, q) if not pay.is_null() else ""
	if why != "":
		return why
	pieces.append({"type": t, "pos": q, "rot": r, "len": 1.0})
	_redraw(t)
	changed.emit()
	return "%s, %s" % [piece(t).get("name", t), GameUI.money(cost)]


## Lays a line from a to b: trees at their spacing, hedges and paths in
## runs of up to 4 m. Only the parts on land you may work are laid.
func place_line(t: String, a: Vector2, b: Vector2) -> String:
	var p := piece(t)
	var length := a.distance_to(b)
	if frozen.is_valid() and bool(frozen.call()):
		return "The ground's frozen: planting waits for the thaw"
	if length < 0.5:
		return place(t, a, rot)
	var d := (b - a) / length
	var heading := atan2(d.x, d.y)
	var spots: Array = []  # [pos, len]
	if p.get("per_m", false):
		var n := maxi(1, ceili(length / 4.0))
		for i in n:
			var p0 := a + d * length * i / n
			var p1 := a + d * length * (i + 1) / n
			spots.append([(p0 + p1) * 0.5, p0.distance_to(p1)])
	else:
		var gap := float(p.get("row", 6.0))
		var n2 := floori(length / gap) + 1
		for i in n2:
			spots.append([a + d * gap * i, 1.0])
	var laid := 0
	var spent := 0.0
	var why := ""
	for s: Array in spots:
		var q: Vector2 = s[0]
		var l: float = s[1]
		if not can_place.is_null() and not can_place.call(q):
			continue
		var cost := float(p.get("price", 0.0)) * (l if p.get("per_m", false) else 1.0)
		why = pay.call(cost, q) if not pay.is_null() else ""
		if why != "":
			break
		pieces.append({"type": t, "pos": q, "rot": heading, "len": l})
		laid += 1
		spent += cost
	_redraw(t)
	changed.emit()
	if laid == 0:
		return why if why != "" else "You can only work on your own land or a client's"
	var what := "%d m of %s" % [roundi(length), String(p.get("name", t)).to_lower()] if p.get("per_m", false) else "%d × %s" % [laid, String(p.get("name", t)).to_lower()]
	return "%s, %s%s" % [what, GameUI.money(spent), ("; " + why) if why != "" else ""]


## Takes up the piece nearest q (within PICK m). Returns what was taken.
func remove_near(q: Vector2) -> String:
	var best := -1
	var bd := PICK
	for i in pieces.size():
		var dist := (pieces[i]["pos"] as Vector2).distance_to(q)
		if dist < bd and (can_place.is_null() or can_place.call(pieces[i]["pos"])):
			bd = dist
			best = i
	if best < 0:
		return "Nothing of yours here to take up"
	var t: String = pieces[best]["type"]
	pieces.remove_at(best)
	_redraw(t)
	changed.emit()
	return "Took up the %s" % String(piece(t).get("name", t)).to_lower()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X:
		var tools := get_parent().get_node_or_null("Tools") as ToolController
		if tools != null and tools.mode == ToolController.Mode.BUILD and tools.has_target:
			message.emit(remove_near(Vector2(tools.target_point.x, tools.target_point.z)))


# -- queries (for the judge) -------------------------------------------------------------

func of_type(t: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for p in pieces:
		if p["type"] == t:
			out.append(p)
	return out


# -- drawing -------------------------------------------------------------------------------

func _y(q: Vector2) -> float:
	return terrain.get_height(q.x, q.y) if terrain != null else 0.0


func _xf(p: Dictionary) -> Transform3D:
	var q: Vector2 = p["pos"]
	var bas := Basis(Vector3.UP, float(p["rot"]))
	if is_line(String(p["type"])) and piece(String(p["type"])).get("per_m", false):
		bas = bas.scaled_local(Vector3(1, 1, float(p["len"])))
	return Transform3D(bas, Vector3(q.x, _y(q) - 0.02, q.y))


func _redraw(t: String) -> void:
	if _drawn.has(t):
		_drawn[t].queue_free()
		_drawn.erase(t)
	var list := of_type(t)
	if list.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = RegionModels.mesh(t)
	mm.instance_count = list.size()
	for i in list.size():
		mm.set_instance_transform(i, _xf(list[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Garden_" + t
	mmi.multimesh = mm
	mmi.material_override = RegionModels.material()
	add_child(mmi)
	_drawn[t] = mmi


func redraw_all() -> void:
	var types := {}
	for t in _drawn.keys():
		types[t] = true
	for p in pieces:
		types[p["type"]] = true
	for t in types:
		_redraw(t)


func _line_mesh(a: Vector2, b: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var d := (b - a).normalized() if a.distance_to(b) > 0.01 else Vector2.RIGHT
	var o := d.orthogonal() * 0.3
	var ya := _y(a) + 0.15
	var yb := _y(b) + 0.15
	var v := [Vector3(a.x + o.x, ya, a.y + o.y), Vector3(b.x + o.x, yb, b.y + o.y), Vector3(b.x - o.x, yb, b.y - o.y), Vector3(a.x - o.x, ya, a.y - o.y)]
	for i in [0, 1, 2, 0, 2, 3]:
		st.add_vertex(v[i])
	return st.commit()


func _ghost_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(0.6, 0.9, 0.7, 0.5)
	return m


# -- saving ----------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	var out := []
	for p in pieces:
		var q: Vector2 = p["pos"]
		out.append([p["type"], q.x, q.y, p["rot"], p["len"]])
	return {"pieces": out}


func apply_dict(d: Dictionary) -> void:
	pieces.clear()
	for e: Array in d.get("pieces", []):
		pieces.append({"type": String(e[0]), "pos": Vector2(e[1], e[2]), "rot": float(e[3]), "len": float(e[4])})
	redraw_all()
	changed.emit()
