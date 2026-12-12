class_name WorldData
extends Resource
## The authored base world, produced by tools/generate_world.gd and then
## sculpted by hand if wanted. TerrainWorld reads its heights and biomes;
## the game reads its spawn point and landmark sites.

enum Biome { SEA, BEACH, MEADOW, FOREST, HEATH, WETLAND, ROCK, ALPINE, LAKE, RIVER }

const BIOME_NAMES := ["Sea", "Beach", "Meadow", "Forest", "Heath", "Wetland", "Rock", "Alpine", "Lake", "River"]
## Map and ground colours per biome (the lake and river entries are the
## colour on the map; their beds in the game use mud under the water).
const BIOME_COLOURS := [
	Color(0.16, 0.36, 0.5), Color(0.86, 0.8, 0.6), Color(0.52, 0.72, 0.38), Color(0.24, 0.46, 0.27),
	Color(0.66, 0.62, 0.4), Color(0.36, 0.58, 0.5), Color(0.5, 0.48, 0.46), Color(0.68, 0.66, 0.6),
	Color(0.22, 0.45, 0.62), Color(0.2, 0.42, 0.6),
]
## Marks "no lake here" in `water`.
const NO_WATER := -1000.0

## Vertices per side (a world of size-1 metres at 1 m spacing).
@export var size := 0
## Height of every vertex in metres, row by row (z outer, x inner). Sea level is 0.
@export var heights := PackedFloat32Array()
## Biome id per vertex.
@export var biomes := PackedByteArray()
## Upstream area per vertex in m² (how much land drains through it): rivers are the high values.
@export var flow := PackedFloat32Array()
## Lake or river surface height per vertex, or NO_WATER. Rivers slope; lakes
## are flat. (The sea is everything below 0.)
@export var water := PackedFloat32Array()
@export var spawn := Vector3.ZERO
## Suggested landmark sites, best first: {position: Vector3, score: float, kind: String}.
@export var landmarks: Array[Dictionary] = []
## The settings the generator ran with, for reproducing it.
@export var settings := {}


func biome_name(id: int) -> String:
	return BIOME_NAMES[id] if id >= 0 and id < BIOME_NAMES.size() else "?"
