extends SceneTree
## Render each house on the market from the street, for the town board's
## listings: assets/icons/houses/<house file name>.png (one per house file,
## shared by the listings that use it).
## xvfb-run -a godot --path . --resolution 640x480 -s tools/house_icons.gd

const OUT := "res://assets/icons/houses/"
const W := 240
const H := 180


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(900.0).timeout.connect(func() -> void:
		push_error("house_icons: timed out")
		quit(1))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var done := {}
	var probe := Career.new()
	for l: Dictionary in probe.listings():
		var file: String = l["house"]
		if done.has(file):
			continue
		done[file] = true
		var c := Career.new()
		c.save_path = "user://house_icons_tmp.json"
		c.job = {"kind": "spec", "listing": l["id"], "district": l["district"], "price": float(l["price"]),
			"works": 0.0, "bought": c.year, "seasons": 0, "house": {}}
		Career.current = c
		var reno: Node3D = load("res://scenes/renovation.tscn").instantiate()
		root.add_child(reno)
		for i in 3:
			await process_frame
		reno.ui.visible = false
		reno.tools.visible = false
		reno.cam.dof = false
		var ca := reno.cam.attributes as CameraAttributesPractical
		if ca:
			ca.dof_blur_near_enabled = false
			ca.dof_blur_far_enabled = false
		reno.set_exterior(true)
		var h: HouseData = reno.house
		reno.cam.target = Vector3(h.width * 0.5, h.ridge_y() * 0.52, h.depth * 0.3)
		reno.cam.yaw = deg_to_rad(-28.0)
		reno.cam.pitch = deg_to_rad(16.0)
		reno.cam.distance = maxf(h.ridge_y(), h.width) * 3.0
		reno.cam.apply()
		reno.rebuild()
		for i in 3:
			await process_frame
		reno.rig.bake()
		for i in 20:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var ch := int(img.get_width() * float(H) / W)
		var crop := img.get_region(Rect2i(0, (img.get_height() - ch) / 2, img.get_width(), ch))
		crop.resize(W, H, Image.INTERPOLATE_LANCZOS)
		var name := file.get_file().get_basename()
		crop.save_png(ProjectSettings.globalize_path(OUT + name + ".png"))
		print("house icon ", name)
		reno.queue_free()
		await process_frame
		await process_frame
	Career.current = null
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://house_icons_tmp.json"))
	quit()
