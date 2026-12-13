class_name FurnitureView
extends Node3D
## Draws what a RoomState holds: one node per placed piece, kept in step
## with the data. Pieces modelled in Blender come from the PropLibrary; the
## rest stand in as rounded blocks of the right size and material until
## their model is made.

var room: RoomState
var mats: LookMaterials
var lib: PropLibrary
var nodes := {}   # uid -> Node3D

## Stand-in materials by kind, for pieces not modelled yet.
const STAND_IN := {
	"chair": "walnut", "bench": "oak", "cushion": "velvet", "table": "oak", "carpet": "carpet",
	"cupboard": "walnut", "chest": "oak", "instrument": "green_paint", "instrument_small": "wood",
	"map": "map", "picture": "canvas", "mirror": "mirror", "chandelier": "brass", "candle": "brass",
	"warmer": "stoof", "porcelain": "porcelain", "small": "pewter",
}


func _init(state: RoomState, materials: LookMaterials, library: PropLibrary) -> void:
	room = state
	mats = materials
	lib = library
	name = "Furniture"
	room.changed.connect(sync)


## Bring the nodes in line with the data: add new pieces, drop removed ones,
## move the rest.
func sync() -> void:
	var live := {}
	for p in room.pieces:
		live[p["uid"]] = true
		if not nodes.has(p["uid"]):
			var n := make_node(p["id"])
			add_child(n)
			nodes[p["uid"]] = n
		place_node(nodes[p["uid"]], p)
	for uid in nodes.keys():
		if not live.has(uid):
			nodes[uid].queue_free()
			nodes.erase(uid)


## A fresh node for a catalogue piece (also used for the placement ghost).
func make_node(id: String) -> Node3D:
	if lib.has(id):
		return lib.instance(id)
	var it := room.cat.get_item(id)
	var s: Vector3 = it["size_v"]
	var root := Node3D.new()
	root.name = id
	var m := MeshInstance3D.new()
	m.mesh = LookMaterials.rounded_box(s, minf(0.02, minf(s.x, minf(s.y, s.z)) * 0.3))
	m.position = Vector3(0, s.y * 0.5, 0)
	m.material_override = mats.get_mat(STAND_IN.get(it["kind"], "oak"))
	root.add_child(m)
	return root


## Position a node from a piece's data. Models have their origin on the floor
## at the centre and their front towards -Z.
func place_node(n: Node3D, p: Dictionary) -> void:
	var it := room.item_of(p)
	var s: Vector3 = it["size_v"]
	var pos: Vector3 = p["pos"]
	n.rotation = Vector3(0, p["rot"], 0)
	match it["placement"]:
		"wall":
			var wall: String = p["wall"]
			if wall == "hood":
				wall = room.spec.fixture("fireplace").get("wall", "left")
			var nrm := RoomSpec.wall_normal(wall)
			n.rotation = Vector3(0, RoomSpec.facing_from_wall(wall), 0)
			n.position = pos + Vector3(nrm.x, 0, nrm.y) * s.z * 0.5 - Vector3(0, s.y * 0.5, 0)
		"ceiling":
			n.position = Vector3(pos.x, room.spec.height - s.y, pos.z)
		"top", "table_cover", "seat":
			var y := pos.y
			if p["host"] >= 0:
				var host_it := room.item_of(room.get_piece(p["host"]))
				match it["placement"]:
					"top":
						y = room.surface_height(p["host"])
					"table_cover":
						y = float(host_it.get("surface", pos.y))
					_:
						y = float(host_it.get("seat_height", 0.46))
			else:
				# On the floor: just above it, so it doesn't flicker into it.
				y = 0.006
			n.position = Vector3(pos.x, y, pos.z)
		_:
			n.position = Vector3(pos.x, 0.0, pos.z)
