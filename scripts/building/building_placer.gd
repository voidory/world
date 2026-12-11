class_name BuildingPlacer
extends Node3D
## Places structures on the terrain. Each placement:
##   1. checks the footprint (not protected, not overlapping, slope, cost),
##   2. levels the ground under it (costs or yields soil),
##   3. locks the footprint so the terrain under a building can't be dug out.
## Placed structures are kept as plain data so saves can rebuild them.

signal message(text: String)

## Placeholder catalogue. Replace boxes with real scenes later
## (add a "scene" key and instantiate it in _spawn()).
const CATALOG := {
	"hut": {"size": Vector3(4, 3, 4), "cost": {"stone": 10.0}, "color": Color(0.62, 0.45, 0.3)},
	"watchtower": {"size": Vector3(3, 9, 3), "cost": {"stone": 20.0}, "color": Color(0.55, 0.55, 0.58)},
	"wall": {"size": Vector3(6, 2.5, 1), "cost": {"stone": 6.0}, "color": Color(0.5, 0.48, 0.45)},
}

@export var terrain: TerrainWorld
@export var inventory: Inventory
## Largest height difference across a footprint before it's too steep to level.
@export var max_level_difference := 2.5
## Extra ground levelled around the footprint so edges aren't clipped.
@export var pad_margin := 0.5

var current_type := "hut"
var rotation_steps := 0
var structures: Array[Dictionary] = []  # {type, position, rotation_steps}

var _ghost: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _last_check := {}
var _active := false


func _ready() -> void:
	_ghost = MeshInstance3D.new()
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost.material_override = _ghost_mat
	_ghost.visible = false
	add_child(_ghost)


func cycle_type() -> void:
	var keys := CATALOG.keys()
	current_type = keys[(keys.find(current_type) + 1) % keys.size()]
	message.emit("Building: %s" % current_type)


func rotate_ghost() -> void:
	rotation_steps = (rotation_steps + 1) % 4


func footprint(type: String, pos: Vector3, rot_steps: int) -> Rect2:
	var size: Vector3 = CATALOG[type]["size"]
	var w := size.z if rot_steps % 2 else size.x
	var d := size.x if rot_steps % 2 else size.z
	return Rect2(pos.x - w * 0.5, pos.z - d * 0.5, w, d)


## Returns {ok, reason, target_height, soil_cost}.
func check(type: String, pos: Vector3, rot_steps: int) -> Dictionary:
	var spec: Dictionary = CATALOG[type]
	var rect := footprint(type, pos, rot_steps)
	var pad := rect.grow(pad_margin)
	var result := {"ok": false, "reason": "", "target_height": 0.0, "soil_cost": 0.0}
	if terrain.rect_blocked(pad):
		result.reason = "Blocked: protected ground or another structure"
		return result
	var stats := terrain.rect_stats(pad)
	result.target_height = stats.mean
	if stats.max - stats.min > max_level_difference:
		result.reason = "Too steep to level (%.1f m drop)" % (stats.max - stats.min)
		return result
	result.soil_cost = maxf(0.0, terrain.flatten_rect_cost(pad, stats.mean))
	if inventory.get_amount("soil") < result.soil_cost:
		result.reason = "Need %.1f m³ soil to level the ground" % result.soil_cost
		return result
	if not inventory.can_afford(spec.cost):
		result.reason = "Need %s" % _cost_text(spec.cost)
		return result
	result.ok = true
	return result


func update_preview(active: bool, point: Vector3) -> void:
	_active = active
	_ghost.visible = active
	if not active:
		return
	var spec: Dictionary = CATALOG[current_type]
	_last_check = check(current_type, point, rotation_steps)
	var box := BoxMesh.new()
	box.size = spec.size
	_ghost.mesh = box
	var y: float = _last_check.target_height if _last_check.ok else point.y
	_ghost.global_position = Vector3(point.x, y + spec.size.y * 0.5, point.z)
	_ghost.rotation.y = rotation_steps * PI * 0.5
	_ghost_mat.albedo_color = Color(0.3, 0.9, 0.4, 0.45) if _last_check.ok else Color(0.95, 0.3, 0.25, 0.45)


func hide_preview() -> void:
	update_preview(false, Vector3.ZERO)


## Tries to place the current type at `point`. Returns true on success.
func try_place(point: Vector3) -> bool:
	var c := check(current_type, point, rotation_steps)
	if not c.ok:
		message.emit(c.reason)
		return false
	var spec: Dictionary = CATALOG[current_type]
	inventory.spend(spec.cost)
	var pad := footprint(current_type, point, rotation_steps).grow(pad_margin)
	var soil_delta := terrain.flatten_rect(pad, c.target_height, inventory.get_amount("soil"))
	inventory.add("soil", soil_delta)
	var pos := Vector3(point.x, c.target_height, point.z)
	_add_structure(current_type, pos, rotation_steps)
	message.emit("Built %s" % current_type)
	return true


func _add_structure(type: String, pos: Vector3, rot_steps: int) -> void:
	structures.append({"type": type, "position": pos, "rotation_steps": rot_steps})
	terrain.lock_rect(footprint(type, pos, rot_steps).grow(pad_margin))
	_spawn(type, pos, rot_steps)


func _spawn(type: String, pos: Vector3, rot_steps: int) -> void:
	var spec: Dictionary = CATALOG[type]
	var body := StaticBody3D.new()
	body.add_to_group("structure")
	add_child(body)
	body.global_position = pos + Vector3(0, spec.size.y * 0.5 - 0.15, 0)
	body.rotation.y = rot_steps * PI * 0.5
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = spec.size
	mesh.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = spec.color
	mesh.material_override = mat
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = spec.size
	col.shape = shape
	body.add_child(col)


func clear_all() -> void:
	for n in get_tree().get_nodes_in_group("structure"):
		if is_ancestor_of(n):
			n.free()
	structures.clear()
	terrain.unlock_all_rects()


func to_data() -> Array:
	return structures.duplicate(true)


## Rebuilds structures from save data. Terrain edits (including the levelled
## pads) are restored separately, so nothing is re-levelled or re-paid here.
func from_data(data: Array) -> void:
	clear_all()
	for s: Dictionary in data:
		_add_structure(s.type, s.position, s.rotation_steps)


func _cost_text(cost: Dictionary) -> String:
	var parts := []
	for r in cost:
		parts.append("%d %s" % [cost[r], r])
	return ", ".join(parts)
