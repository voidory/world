extends SceneTree
## Render props built by tools/props in a sunlit corner, for review.
##
##   godot --path . --rendering-method forward_plus -s tools/prop_preview.gd -- <out_dir> name[,name...] [close]
##
## Writes <out_dir>/prop_<name>.png: a three-quarter view, plus a close-up
## when "close" is given.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0]
	var names: PackedStringArray = args[1].split(",")
	var close := args.size() > 2 and args[2] == "close"
	var mats := LookMaterials.new()
	mats.style = "toy"
	var lib := PropLibrary.new(mats)
	LookRig.setup_viewport(root)
	var rig := LookRig.new(mats)
	root.add_child(rig)
	rig.build(Vector3(0.45, -0.55, 0.7), AABB(Vector3(-2, -0.1, -2), Vector3(4, 3, 4)))
	# An open corner is far brighter than a room lit through windows.
	rig.env.tonemap_exposure = 0.42
	# A corner: marble floor, limewashed walls, a Delft skirting.
	_box(Vector3(-2, -0.05, -2), Vector3(2, 0, 2), mats.get_mat("marble"))
	_box(Vector3(-2, 0, 0.8), Vector3(2, 3, 1.0), mats.get_mat("plaster"))
	_box(Vector3(1.1, 0, -2), Vector3(1.3, 3, 1.0), mats.get_mat("plaster"))
	_box(Vector3(-2, 0, 0.785), Vector3(1.1, 0.26, 0.8), mats.get_mat("delft"))
	var cam := Camera3D.new()
	root.add_child(cam)
	rig.ink(cam)
	for n in names:
		# "a+b": b set on top of a (a carpet on its table, porcelain on a cupboard).
		var parts := n.split("+")
		var p := lib.instance(parts[0])
		if p == null:
			continue
		root.add_child(p)
		for k in range(1, parts.size()):
			var top := lib.instance(parts[k])
			if top:
				var y := _bounds(p).end.y
				p.add_child(top)
				top.position.y = y
		n = n.replace("+", "_on_")
		var box := _bounds(p)
		var c := box.get_center()
		var r := box.size.length() * 0.5
		await process_frame
		print("%s bake %.0f ms, size %s" % [n, rig.bake(), box.size])
		cam.fov = 35.0
		var d := r / tan(deg_to_rad(cam.fov * 0.5)) * 1.15
		cam.look_at_from_position(c + Vector3(-0.6, 0.45, -1.0).normalized() * d, c, Vector3.UP)
		await _shot("%s/prop_%s.png" % [out, n])
		if close:
			cam.fov = 28.0
			var aim := c + Vector3(0, -0.05 * box.size.y, 0)
			cam.look_at_from_position(aim + Vector3(-0.35, 0.3, -0.8).normalized() * r * 1.6, aim, Vector3.UP)
			await _shot("%s/prop_%s_close.png" % [out, n])
		p.queue_free()
		await process_frame
	quit()


func _box(a: Vector3, b: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = b - a
	mi.mesh = bm
	mi.position = (a + b) * 0.5
	mi.material_override = m
	root.add_child(mi)


func _bounds(n: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = c
		var b := mi.global_transform * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _shot(path: String) -> void:
	# Temporal effects (SSIL, SSR) settle in a few frames at review sizes.
	for i in 12:
		await process_frame
	root.get_texture().get_image().save_png(path)
	print("saved ", path)
