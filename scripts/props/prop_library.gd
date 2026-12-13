class_name PropLibrary
extends RefCounted
## Loads period furniture built by tools/props (Blender, glTF) and dresses it
## in the toy shaders. Every material in a model is named after a
## LookMaterials shader (walnut, leather, brass...), so art and game agree on
## materials by name alone.
##
## Models are read at runtime with GLTFDocument, so they need no editor
## import step. (An exported game must include *.glb in its export filter.)

const DIR := "res://assets/props/"

var mats: LookMaterials
var _scenes := {}


func _init(materials: LookMaterials) -> void:
	mats = materials


func has(name: String) -> bool:
	return FileAccess.file_exists(DIR + name + ".glb")


## A new instance of a prop, origin on the floor, front facing -Z.
func instance(name: String) -> Node3D:
	if not _scenes.has(name):
		_scenes[name] = _load(name)
	var proto: Node3D = _scenes[name]
	if proto == null:
		return null
	return proto.duplicate()


func _load(name: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(DIR + name + ".glb"), state) != OK:
		push_error("PropLibrary: cannot read %s" % name)
		return null
	var scene := doc.generate_scene(state) as Node3D
	scene.name = name
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = node
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			var mat_name := src.resource_name if src else "wood"
			mi.set_surface_override_material(i, mats.get_mat(mat_name))
	return scene


## The footprint of a prop in its own space (x/z extents and height).
static func bounds(node: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in node.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n
		var b := node.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb() if node.is_inside_tree() else mi.transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box
