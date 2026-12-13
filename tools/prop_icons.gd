extends SceneTree
## Render a catalogue icon for every modelled prop, on a plain parchment
## ground, into assets/icons/<id>.png (the build-mode catalogue strip).
## xvfb-run -a godot --path . --resolution 480x480 -s tools/prop_icons.gd [-- id,id]

const OUT := "res://assets/icons/"
const SIZE := 160


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(1200.0).timeout.connect(func() -> void: quit(1))
	var args := OS.get_cmdline_user_args()
	var cat := Catalogue.load_file("res://data/catalogue_1660.json")
	var ids: Array = []
	if args.size() > 0:
		ids = Array(args[0].split(","))
	else:
		for it in cat.items:
			ids.append(it["id"])
	var mats := LookMaterials.new()
	mats.style = "toy"
	var lib := PropLibrary.new(mats)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.97, 0.94, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.9, 0.88, 0.85)
	env.ambient_light_energy = 0.45
	# A sky only for reflections, so brass, pewter and the mirror have
	# something to show instead of going black.
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.62, 0.7, 0.82)
	sky_mat.sky_horizon_color = Color(0.95, 0.9, 0.8)
	sky_mat.ground_bottom_color = Color(0.35, 0.28, 0.2)
	sky_mat.ground_horizon_color = Color(0.8, 0.72, 0.6)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.85
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var key := DirectionalLight3D.new()
	root.add_child(key)
	# Key from above and to the right of the camera (which looks from the
	# front left), so the pieces get a lit side and a shaded side.
	key.look_at_from_position(Vector3.ZERO, Vector3(-0.75, -0.75, 0.1), Vector3.UP)
	key.light_energy = 1.9
	key.shadow_enabled = true
	var cam := Camera3D.new()
	cam.fov = 30.0
	root.add_child(cam)
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	q.material_override = mats.outline(true)
	q.extra_cull_margin = 16384.0
	cam.add_child(q)
	q.position = Vector3(0, 0, -1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for id in ids:
		if not lib.has(id):
			continue
		var p := lib.instance(id)
		root.add_child(p)
		await process_frame
		var box := PropLibrary.bounds(p)
		var c := box.get_center()
		var r := box.size.length() * 0.5
		var it := cat.get_item(id)
		# Front three-quarter view; wall pieces straight on.
		var view := Vector3(-0.55, 0.42, -0.72).normalized()
		if it["placement"] == "wall":
			view = Vector3(-0.2, 0.08, -1.0).normalized()
		cam.look_at_from_position(c + view * r / tan(deg_to_rad(cam.fov * 0.5)) * 1.05, c, Vector3.UP)
		for i in 6:
			await process_frame
		var img := root.get_viewport().get_texture().get_image()
		var side := mini(img.get_width(), img.get_height())
		var crop := img.get_region(Rect2i((img.get_width() - side) / 2, (img.get_height() - side) / 2, side, side))
		crop.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
		crop.save_png(ProjectSettings.globalize_path(OUT + id + ".png"))
		print("icon ", id)
		p.queue_free()
		await process_frame
	quit()
