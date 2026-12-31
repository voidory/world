class_name RegionPlots
extends Node3D
## Land to buy and work in the start zone: farmyards (erven) round a few
## farmhouses near the start, for sale. On land you own you may dig, raise
## and level, and every stroke is paid for: labour by the cubic metre
## moved, and soil bought in when your own heap runs out. Nowhere else can
## the ground be changed, and not under a house.
##
## Also the region's ledger for ToolController. Saved by RegionWorld: owned plots,
## the soil heap and the terrain edits (the purse is the career's).

signal changed

var ground: RegionGround
var terrain: TerrainWorld
var career: Career
var zones: RegionZones

## Plots: {id, site (index), centre: Vector2, dir: Vector2, half: Vector2
## (along, across), area_ha, price, owned, name}
var plots: Array[Dictionary] = []
var soil := 0.0  # m³ in your heap
var spent := 0.0  # on works, since the start
var last_cost := 0.0  # the last stroke's

var labour_per_m3 := 0.1
var soil_per_m3 := 0.15
var _outlines := {}  # id -> MeshInstance3D
## The region's commissions: their ground is worked on the client's money.
var work: RegionWork
## Whether the last stroke checked was on the job's ground.
var _on_job := false


func setup(p_ground: RegionGround, p_terrain: TerrainWorld, p_career: Career, near: Vector3, p_zones: RegionZones) -> void:
	ground = p_ground
	terrain = p_terrain
	career = p_career
	zones = p_zones
	var W: Dictionary = ground.layout.data.get("works", {})
	labour_per_m3 = float(W.get("labour_per_m3", 0.1))
	soil_per_m3 = float(W.get("soil_per_m3", 0.15))
	var size: Array = W.get("plot_m", [80, 50])
	var per_ha := float(W.get("price_per_ha", 250))
	var count := int(W.get("plots_for_sale", 6))
	# In each zone, the farms nearest where you arrive (the start, or the
	# place the zone's barge or cart comes in to), not too close together.
	for zi in ground.layout.zones.size():
		var zd: Dictionary = ground.layout.zones[zi]
		if zd.get("sketch", false):
			continue
		var at := Vector2(near.x, near.z)
		if zi != _zone(at):
			var st := ground.layout.settlement(String(zd.get("plots_near", "")))
			if st.is_empty():
				continue
			at = st["pos"]
		_offer(zi, at, count, size, per_ha)
	terrain.edit_mask = can_edit_xz
	_draw_all()


func _offer(zone: int, at: Vector2, count: int, size: Array, per_ha: float) -> void:
	var cands: Array[int] = []
	for i in ground.sites.list.size():
		var s: Dictionary = ground.sites.list[i]
		if s["kind"] in ["langhuis", "riverfarm", "stolp", "geest_farm", "hallehuis", "cottage"] and _zone(s["pos"]) == zone:
			cands.append(i)
	cands.sort_custom(func(a, b): return (ground.sites.list[a]["pos"] as Vector2).distance_to(at) < (ground.sites.list[b]["pos"] as Vector2).distance_to(at))
	var n := 0
	for i in cands:
		if n >= count:
			break
		var s: Dictionary = ground.sites.list[i]
		var p: Vector2 = s["pos"]
		var clash := false
		for q in plots:
			if (q["centre"] as Vector2).distance_to(p) < 90.0:
				clash = true
		if clash:
			continue
		var dir: Vector2 = s["dir"]
		var half := Vector2(size[0], size[1]) * 0.5
		# The house stands at the front of its yard, by the road or dike.
		var hs: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3(8, 3, 16))
		var centre: Vector2 = p - dir * (half.x - hs.z * 0.5 - 6.0)
		var ha: float = float(size[0]) * float(size[1]) / 10000.0
		plots.append({"id": "erf_%d" % i, "site": i, "zone": zone, "centre": centre, "dir": dir, "half": half,
			"area_ha": ha, "price": roundf(ha * per_ha), "owned": false, "name": _name(s)})
		n += 1


func for_sale(pl: Dictionary) -> bool:
	return zones == null or zones.is_open(pl["zone"])


func _zone(p: Vector2) -> int:
	var L := ground.layout
	var c := L.cell_of(Vector2(clampf(p.x, 0, L.size.x - 1), clampf(p.y, 0, L.size.y - 1)))
	return L.zone[L.idx(c.x, c.y)]


func _name(s: Dictionary) -> String:
	var kinds := {"langhuis": "Long-house farm", "riverfarm": "River farm", "stolp": "Stolp farm",
		"geest_farm": "Sand farm", "hallehuis": "Hall-house farm", "cottage": "Cottage"}
	return kinds.get(s["kind"], "Farm")


# -- where ------------------------------------------------------------------------------

## (along, across) of p in the plot's frame.
func _local(pl: Dictionary, p: Vector2) -> Vector2:
	var d: Vector2 = pl["dir"]
	var v := p - (pl["centre"] as Vector2)
	return Vector2(v.dot(d), v.dot(d.orthogonal()))


func plot_at(p: Vector3) -> Dictionary:
	var q := Vector2(p.x, p.z)
	for pl in plots:
		var l := _local(pl, q)
		var h: Vector2 = pl["half"]
		if absf(l.x) <= h.x and absf(l.y) <= h.y:
			return pl
	return {}


## Under the farmhouse (and a metre round it), where the ground stays.
func _under_house(pl: Dictionary, q: Vector2) -> bool:
	var s: Dictionary = ground.sites.list[pl["site"]]
	var size: Vector3 = RegionModels.SIZES.get(s["kind"], Vector3(8, 3, 16))
	var d: Vector2 = s["dir"]
	var v := q - (s["pos"] as Vector2)
	return absf(v.dot(d)) <= size.z * 0.5 + 1.0 and absf(v.dot(d.orthogonal())) <= size.x * 0.5 + 1.0


func can_edit_xz(x: float, z: float) -> bool:
	if work != null and work.can_work_at(Vector2(x, z)):
		return true
	var pl := plot_at(Vector3(x, 0, z))
	return not pl.is_empty() and pl["owned"] and not _under_house(pl, Vector2(x, z))


## Whether you may plant or lay out at q (Vector2): your land or the job's.
func can_place_at(q: Vector2) -> bool:
	return can_edit_xz(q.x, q.y)


## Pays for a piece placed at q: the job's budget if it's the job's
## ground, else your purse. "" if paid, else why not.
func pay_for(cost: float, q: Vector2) -> String:
	if work != null and work.can_work_at(q):
		work.charge(cost)
	else:
		if career.purse < cost:
			return "Not enough money: %s wanted" % GameUI.money(cost)
		career.purse -= cost
		spent += cost
	changed.emit()
	return ""


# -- the ledger (ToolController) ---------------------------------------------------------

## () -> bool: the ground frozen hard (RegionDay.frozen): no digging.
var frost: Callable


## Whether the ground is frozen too hard to dig.
func frozen() -> bool:
	return frost.is_valid() and bool(frost.call())


func can_edit_at(p: Vector3) -> bool:
	_on_job = work != null and work.can_work_at(Vector2(p.x, p.z))
	return can_edit_xz(p.x, p.z)


func can_work() -> bool:
	return _on_job or career.purse > 0.0


## Soil to raise with: the heap, and as much more as the purse can buy.
func soil_available() -> float:
	var money := maxf(career.purse, 0.0) + (maxf(work.budget_left(), 0.0) if _on_job else 0.0)
	return soil + money / soil_per_m3


## Pays for a stroke: moved m³ of labour, and soil bought if the heap ran out.
func settle(moved: float, soil_delta: float) -> void:
	soil += soil_delta
	var cost := moved * labour_per_m3
	if soil < 0.0:
		cost += -soil * soil_per_m3
		soil = 0.0
	if _on_job:
		work.charge(cost)
	else:
		career.purse -= cost
		spent += cost
	last_cost = cost
	changed.emit()


# -- buying -------------------------------------------------------------------------------

## Buys the plot; "" if done, else why not.
func buy(pl: Dictionary) -> String:
	if pl.is_empty():
		return "No land for sale here"
	if pl["owned"]:
		return "It's yours already"
	if not for_sale(pl):
		return "Not for sale to you yet. " + zones.why_closed(pl["zone"], career.reputation)
	if career.purse < pl["price"]:
		return "Not enough money: %s wanted" % GameUI.money(pl["price"])
	career.purse -= pl["price"]
	pl["owned"] = true
	_draw(pl)
	changed.emit()
	return ""


func owned_count() -> int:
	return plots.filter(func(p): return p["owned"]).size()


# -- outlines -----------------------------------------------------------------------------

func _draw_all() -> void:
	for pl in plots:
		if pl["owned"] or for_sale(pl):
			_draw(pl)
		elif _outlines.has(pl["id"]):
			_outlines[pl["id"]].queue_free()
			_outlines.erase(pl["id"])


## A ribbon on the ground round the plot: ochre for sale, green owned.
func _draw(pl: Dictionary) -> void:
	if _outlines.has(pl["id"]):
		_outlines[pl["id"]].queue_free()
	var col := Color(0.35, 0.75, 0.35) if pl["owned"] else Color(0.95, 0.7, 0.25)
	var mi := ribbon(terrain, pl["centre"], pl["dir"], pl["half"], col)
	add_child(mi)
	_outlines[pl["id"]] = mi


## A ribbon on the ground round a rectangle (centre, its front dir, half
## sizes along and across), with a stake at each corner.
static func ribbon(terrain: TerrainWorld, c: Vector2, d: Vector2, h: Vector2, col: Color) -> MeshInstance3D:
	var o := d.orthogonal()
	var corners := [c + d * h.x + o * h.y, c - d * h.x + o * h.y, c - d * h.x - o * h.y, c + d * h.x - o * h.y]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(col)
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var n := ceili(a.distance_to(b) / 2.0)
		var inward := ((c - a.lerp(b, 0.5)).normalized()) * 0.35
		for i in n:
			var p0 := a.lerp(b, float(i) / n)
			var p1 := a.lerp(b, float(i + 1) / n)
			var y0 := terrain.get_height(p0.x, p0.y) + 0.12
			var y1 := terrain.get_height(p1.x, p1.y) + 0.12
			var q0 := p0 + inward
			var q1 := p1 + inward
			var v := [Vector3(p0.x, y0, p0.y), Vector3(p1.x, y1, p1.y), Vector3(q1.x, y1, q1.y), Vector3(q0.x, y0, q0.y)]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(v[idx])
		# A stake at each corner.
		var y := terrain.get_height(a.x, a.y)
		for idx2 in [[-1, -1], [1, -1], [1, 1], [-1, -1], [1, 1], [-1, 1]]:
			st.add_vertex(Vector3(a.x + idx2[0] * 0.08, y + (1.3 if idx2[1] > 0 else 0.0), a.y + idx2[0] * 0.08))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Redraws the ribbons after the ground changed under them (a load).
func redraw() -> void:
	_draw_all()


# -- saving -------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"owned": plots.filter(func(p): return p["owned"]).map(func(p): return p["id"]),
		"soil": soil, "spent": spent}


func apply_dict(d: Dictionary) -> void:
	var owned: Array = d.get("owned", [])
	for pl in plots:
		pl["owned"] = pl["id"] in owned
	soil = float(d.get("soil", 0.0))
	spent = float(d.get("spent", 0.0))
	_draw_all()
	changed.emit()
