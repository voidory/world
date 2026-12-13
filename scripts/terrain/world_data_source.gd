class_name WorldDataSource
extends TerrainSource
## An authored WorldData (the island): its arrays, cut into chunks.

const MUD := Color(0.3, 0.27, 0.2)

var data: WorldData


func _init(p_data: WorldData) -> void:
	data = p_data


func size_m() -> Vector2:
	return Vector2(data.size - 1, data.size - 1) * TerrainWorld.CELL_SIZE


func fill(x0: int, z0: int, n: int, heights: PackedFloat32Array, ground: PackedByteArray, water: PackedFloat32Array) -> bool:
	var s := data.size
	var has_water := not data.water.is_empty()
	var wet := false
	for j in n:
		var row := mini(z0 + j, s - 1) * s
		for i in n:
			var k := row + mini(x0 + i, s - 1)
			heights[j * n + i] = data.heights[k]
			ground[j * n + i] = data.biomes[k]
			var lv := data.water[k] if has_water else WorldData.NO_WATER
			water[j * n + i] = lv
			wet = wet or lv != WorldData.NO_WATER
	return wet


func ground_colour(ground: int, _h: float, _x := 0.0, _z := 0.0) -> Color:
	if ground == WorldData.Biome.LAKE or ground == WorldData.Biome.RIVER:
		return MUD
	return WorldData.BIOME_COLOURS[ground]


func ground_name(ground: int) -> String:
	return data.biome_name(ground)


func has_ground() -> bool:
	return true


func density(ground: int, kind: int) -> float:
	return Vegetation.DENSITY[ground][kind] if Vegetation.DENSITY.has(ground) else -1.0
