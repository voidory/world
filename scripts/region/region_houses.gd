class_name RegionHouses
extends Node3D
## The houses that stand at an address (RegionSites.ADDRESSES), drawn from
## their data (HouseData, through the same HouseView as build mode) instead
## of a kit model, so the work done on them shows on their street: the
## gable, windows and door chosen in build mode stand on the quay after.
## Past KIT_RANGE the kit's stand-in takes over, as for the other houses.
##
## A house's frame puts HouseView's origin (the front's left corner, the
## house running back along +z) on the site: the front where the kit
## house's front was, facing the street.

## How near the front door (m) E opens the house.
const DOOR_REACH := 3.0

var sites: RegionSites
var props: RegionProps
var career: Career
## Shared with build mode, so the models load once.
var mats := LookMaterials.new()
var _views := {}  # address -> {"house": HouseView, "far": MeshInstance3D}


func setup(p_sites: RegionSites, p_props: RegionProps, p_career: Career) -> void:
	sites = p_sites
	props = p_props
	career = p_career
	mats.style = "toy"
	for id: String in sites.addresses:
		rebuild(id)


## The house-local frame of an address in the world.
func frame(id: String) -> Transform3D:
	var s := sites.address(id)
	var d: Vector2 = s["dir"]
	var size: Vector3 = (s["scale"] as Vector3) * Vector3(6.0, 1.0, 9.0)
	var y := props.site_transform(s).origin.y + 0.05
	var b := Basis.looking_at(Vector3(d.x, 0.0, d.y), Vector3.UP)
	var p: Vector2 = s["pos"]
	return Transform3D(b, Vector3(p.x, y, p.y)) * Transform3D(Basis.IDENTITY, Vector3(-size.x * 0.5, 0.0, -size.z * 0.5))


## Where the front door is: on the street, before the front's middle.
func door(id: String) -> Vector3:
	var house := career.house_at(id) if career != null else null
	var w := house.width if house != null else 6.0
	return frame(id) * Vector3(w * 0.5, 0.0, -1.2)


## The address whose front door p is at, or "".
func door_near(p: Vector3) -> String:
	for id: String in sites.addresses:
		var d := door(id)
		if Vector2(d.x, d.z).distance_to(Vector2(p.x, p.z)) < DOOR_REACH:
			return id
	return ""


## Draws the house at an address as it stands now (after a job, as left).
func rebuild(id: String) -> void:
	if _views.has(id):
		for n: Node in _views[id].values():
			n.queue_free()
		_views.erase(id)
	var house := career.house_at(id) if career != null else null
	if house == null:
		return
	var hv := HouseView.new(house, mats)
	hv.name = "House_" + id
	hv.exterior = true
	hv.street = false
	hv.transform = frame(id)
	add_child(hv)
	hv.build()
	for g in hv.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).visibility_range_end = RegionProps.KIT_RANGE
	var far := MeshInstance3D.new()
	far.name = "Far_" + id
	far.mesh = RegionModels.stand_in("house")
	far.material_override = RegionModels.material()
	far.transform = props.site_transform(sites.address(id))
	far.visibility_range_begin = RegionProps.KIT_RANGE
	add_child(far)
	_views[id] = {"house": hv, "far": far}


## Hides an address's street house while build mode stands in its place.
func set_shown(id: String, on: bool) -> void:
	if _views.has(id):
		(_views[id]["house"] as Node3D).visible = on


func view(id: String) -> HouseView:
	return _views[id]["house"] if _views.has(id) else null
