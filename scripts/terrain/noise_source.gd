class_name NoiseSource
extends TerrainSource
## Noise hills, optionally domed into an island. For tests and the fallback.

var size := Vector2(256, 256)
var height := 12.0
var offset := 2.0
var island := true
var dome := 14.0
var _noise := FastNoiseLite.new()


func _init(p_size: Vector2, seed_value: int, p_height: float, p_offset: float, p_island: bool, p_dome: float) -> void:
	size = p_size
	height = p_height
	offset = p_offset
	island = p_island
	dome = p_dome
	_noise.seed = seed_value
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_noise.fractal_octaves = 5
	_noise.frequency = 0.006


func size_m() -> Vector2:
	return size


func fill(x0: int, z0: int, n: int, heights: PackedFloat32Array, ground: PackedByteArray, water: PackedFloat32Array) -> bool:
	ground.fill(NO_GROUND)
	water.fill(WorldData.NO_WATER)
	for j in n:
		for i in n:
			var x := minf(x0 + i, size.x) * TerrainWorld.CELL_SIZE
			var z := minf(z0 + j, size.y) * TerrainWorld.CELL_SIZE
			var h := _noise.get_noise_2d(x, z) * height + offset
			if island:
				var d := Vector2(x / size.x - 0.5, z / size.y - 0.5).length() * 2.0
				h += dome * (1.0 - smoothstep(0.0, 0.85, d))
				h -= smoothstep(0.7, 1.0, d) * 20.0
			heights[j * n + i] = h
	return false
