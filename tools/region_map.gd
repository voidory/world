extends SceneTree
## Generate the region layout and render it as a flat map, for review.
## xvfb-run -a godot --path . -s tools/region_map.gd -- <out.png> [seed]

const DRAW := preload("res://tools/region_map_draw.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	create_timer(900.0).timeout.connect(func() -> void:
		push_error("region_map: timed out")
		quit(1))
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://region_map.png"
	var L := RegionLayout.load_file()
	if args.size() > 1:
		L.seed_value = int(args[1])
	var t0 := Time.get_ticks_msec()
	L.generate()
	print("region generated in %d ms: %s" % [Time.get_ticks_msec() - t0, L.stats()])
	var d := DRAW.new()
	d.layout = L
	var map_size := L.size * d.scale_px
	var vp := SubViewport.new()
	vp.size = Vector2i(int(map_size.x), int(map_size.y + d.legend_h))
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.transparent_bg = false
	vp.add_child(d)
	root.add_child(vp)
	for i in 4:
		await process_frame
	var img := vp.get_texture().get_image()
	var err := img.save_png(out)
	print("saved " if err == OK else "could not save ", out)
	quit(0 if err == OK else 1)
