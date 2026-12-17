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
static var _lock := Mutex.new()


var _extra := {}


func _init(materials: LookMaterials) -> void:
	mats = materials


func has(name: String) -> bool:
	return FileAccess.file_exists(DIR + name + ".glb")


## A new instance of a prop, origin on the floor, front facing -Z.
## Locked: the street's shells are built on worker threads (RegionStreet).
func instance(name: String) -> Node3D:
	_lock.lock()
	var n := _instance_unlocked(name)
	_lock.unlock()
	return n


func _instance_unlocked(name: String) -> Node3D:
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
			mi.set_surface_override_material(i, _material(mat_name))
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


## Shader by name, plus the few prop materials the house shaders lack.
func _material(mat_name: String) -> Material:
	if mat_name == "glass_green":
		if not _extra.has(mat_name):
			# Forest glass: green, clear, glossy (the toy shaders are opaque).
			var g := StandardMaterial3D.new()
			g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			g.albedo_color = Color(0.36, 0.55, 0.22, 0.45)
			g.roughness = 0.05
			g.metallic_specular = 0.8
			g.cull_mode = BaseMaterial3D.CULL_DISABLED
			_extra[mat_name] = g
		return _extra[mat_name]
	return mats.get_mat(mat_name)
