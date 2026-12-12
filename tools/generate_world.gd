extends SceneTree
## Generates the base world and writes world/world_data.res + world/preview.png.
##   godot --headless --path . -s tools/generate_world.gd -- [--seed N] [--size N] [--out DIR]
## Takes about a minute at the default 1025 size. Re-running overwrites the
## files: if you've hand-sculpted the world since, keep a copy first.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var gen := WorldGenerator.new()
	var out := "res://world"
	for i in args.size() - 1:
		match args[i]:
			"--seed": gen.seed_value = int(args[i + 1])
			"--size": gen.size = int(args[i + 1])
			"--out": out = args[i + 1]
	gen.set_logger(func(s: String) -> void: print("  ", s))
	print("Generating %d×%d world, seed %d" % [gen.size, gen.size, gen.seed_value])
	var data := gen.generate()
	DirAccess.make_dir_recursive_absolute(out)
	var err := ResourceSaver.save(data, out + "/world_data.res", ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		printerr("save failed: ", error_string(err))
		quit(1)
		return
	WorldGenerator.preview(data).save_png(out + "/preview.png")
	print(stats(data))
	quit()


static func stats(data: WorldData) -> String:
	var n := data.size
	var counts := {}
	var land := 0
	var steep := 0
	var top := -INF
	for z in n - 1:
		for x in n - 1:
			var i := z * n + x
			var b := data.biomes[i]
			counts[b] = counts.get(b, 0) + 1
			if data.heights[i] >= 0.0:
				land += 1
				top = maxf(top, data.heights[i])
				var g := maxf(absf(data.heights[i + 1] - data.heights[i]), absf(data.heights[i + n] - data.heights[i]))
				if g > tan(deg_to_rad(40.0)):
					steep += 1
	var lines := ["Land %.0f%% of the map, highest point %.0f m, steeper than 40°: %.1f%% of land" % [100.0 * land / ((n - 1) * (n - 1)), top, 100.0 * steep / maxi(land, 1)]]
	var parts := []
	for b in WorldData.BIOME_NAMES.size():
		if b != WorldData.Biome.SEA:
			parts.append("%s %.0f%%" % [WorldData.BIOME_NAMES[b], 100.0 * counts.get(b, 0) / maxi(land, 1)])
	lines.append("Biomes (share of land): " + ", ".join(parts))
	lines.append("Spawn %s" % data.spawn)
	for l in data.landmarks:
		lines.append("Landmark %s at %s, score %.0f" % [l.kind, l.position.round(), l.score])
	return "\n".join(lines)
