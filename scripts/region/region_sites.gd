class_name RegionSites
extends RefCounted
## Where every building and planted thing in the region stands: the farms
## the layout placed, the mills, village houses and churches, and later the
## town's walls, gates and towers, bridges, sluices and willows. Built once
## from the layout, deterministic; RegionGround raises a yard pad under each
## site that wants one, and RegionProps puts the models on them.
##
## A site: {kind, pos: Vector2, dir: Vector2 (the way its front faces),
## pad: Vector3 (half length along dir, half width across, raise; zero for
## none), landmark: bool (seen from afar, always loaded), scale: Vector3}.

## How far a yard stands above the field round it: a low mound, as farms
## on the peat were set (a few decimetres to keep the floor dry).
const PAD_RAISE := 0.4
const YARD := 7.0  # yard margin round a building, each side

var layout: RegionLayout
var list: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _init(p_layout: RegionLayout) -> void:
	layout = p_layout
	_rng.seed = layout.seed_value + 4242
	_farms()
	_mills()
	_villages()


func _site(kind: String, pos: Vector2, dir: Vector2, pad := Vector3.ZERO, landmark := false) -> Dictionary:
	var s := {"kind": kind, "pos": pos, "dir": dir.normalized(), "pad": pad, "landmark": landmark, "scale": Vector3.ONE}
	list.append(s)
	return s


func _pad_for(kind: String) -> Vector3:
	var s: Vector3 = RegionModels.SIZES.get(kind, Vector3(8, 3, 8))
	return Vector3(s.z * 0.5 + YARD, s.x * 0.5 + YARD, PAD_RAISE)


func _farms() -> void:
	for f: Dictionary in layout.farms:
		var kind: String = f["type"]
		var pad := _pad_for(kind)
		if kind == "buitenplaats":
			pad.x += 18.0  # the garden behind
		var s := _site(kind, f["pos"], f["dir"], pad)
		if kind == "buitenplaats":
			s["pad_shift"] = 18.0


func _mills() -> void:
	for m: Dictionary in layout.mills:
		# Sails to the west-south-west, into the prevailing wind.
		var s := _site("mill", m["pos"], Vector2(-1.0, 0.35), Vector3(7, 7, 0.6), true)
		s["mill"] = m["kind"]


## Village houses along the roads through each village, gable ends to the
## road, a church on the green or by the road; the brinks and fishing
## villages have their farms and cottages already, so just a church.
func _villages() -> void:
	for st: Dictionary in layout.settlements:
		var kind: String = st["kind"]
		if kind == "town":
			continue
		var poly: PackedVector2Array = st["poly"]
		var centre: Vector2 = st["pos"]
		var church := _clear_spot(centre, 40.0)
		_site("church", church, Vector2.LEFT, _pad_for("church"), true)
		if kind in ["brink", "fishing"]:
			continue
		var placed := 0
		for rd: Dictionary in layout.roads:
			var pts: PackedVector2Array = rd["points"]
			var edge := 13.0 if rd["kind"] != "dike" else 17.0
			for i in pts.size() - 1:
				var a := pts[i]
				var b := pts[i + 1]
				var len := a.distance_to(b)
				if len < 1.0:
					continue
				var t := (b - a) / len
				var d := 0.0
				while d < len:
					var p := a + t * d
					d += _rng.randf_range(13.0, 19.0)
					if not Geometry2D.is_point_in_polygon(p, poly):
						continue
					for side: float in [-1.0, 1.0]:
						var q := p + t.orthogonal() * side * edge
						if q.distance_to(church) < 26.0 or not _dry(q, 8.0) or _rng.randf() < 0.15:
							continue
						if _crowded(q, 11.0):
							continue
						_site("house", q, -t.orthogonal() * side, _pad_for("house") - Vector3(4, 4, 0))
						placed += 1
		if placed == 0:
			# No road through: a short street east-west through the middle.
			for k in range(-6, 7):
				for side: float in [-1.0, 1.0]:
					var q := centre + Vector2(k * 16.0, side * 12.0)
					if q.distance_to(church) > 26.0 and _dry(q, 8.0):
						_site("house", q, Vector2(0, -side), _pad_for("house") - Vector3(4, 4, 0))


## Dry ground within r: not water, a channel, or a town.
func _dry(p: Vector2, r: float) -> bool:
	for o in [Vector2.ZERO, Vector2(r, 0), Vector2(-r, 0), Vector2(0, r), Vector2(0, -r)]:
		var q: Vector2 = p + o
		if q.x < 0 or q.y < 0 or q.x >= layout.size.x or q.y >= layout.size.y:
			return false
		if layout.is_water(q):
			return false
	return true


func _crowded(p: Vector2, r: float) -> bool:
	for i in range(list.size() - 1, maxi(list.size() - 40, -1), -1):
		if (list[i]["pos"] as Vector2).distance_to(p) < r:
			return true
	return false


## The nearest dry spot to p, searching outward.
func _clear_spot(p: Vector2, r: float) -> Vector2:
	if _dry(p, r * 0.5):
		return p
	for ring in range(1, 8):
		for k in 12:
			var q := p + Vector2.from_angle(TAU * k / 12.0) * ring * 25.0
			if _dry(q, r * 0.5):
				return q
	return p


## The yard pad as a segment along the site's axis: from a to b, half width hw.
static func pad_segment(s: Dictionary) -> Array:
	var pad: Vector3 = s["pad"]
	var dir: Vector2 = s["dir"]
	var c: Vector2 = s["pos"] + dir * -float(s.get("pad_shift", 0.0))
	var half := maxf(pad.x - pad.y, 0.0)
	return [c - dir * half, c + dir * half, pad.y]
