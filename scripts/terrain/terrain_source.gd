class_name TerrainSource
extends RefCounted
## Where a TerrainWorld's base ground comes from: heights, a ground kind and
## a water level for any block of vertices, made on demand. The world asks
## for one chunk's vertices at a time, so a source can be far bigger than
## memory would hold at 1 m (the 16 km region is 256 million vertices).
##
## Subclasses: NoiseSource (the test island), WorldDataSource (an authored
## WorldData), RegionGround (the region, from a RegionLayout).

## No ground kind (heights only).
const NO_GROUND := 255

const GRASS := Color(0.33, 0.52, 0.24)
const DRY_GRASS := Color(0.55, 0.55, 0.3)
const SAND := Color(0.76, 0.7, 0.5)
const ROCK := Color(0.47, 0.46, 0.44)


## Width and depth of the ground in metres (x, z).
func size_m() -> Vector2:
	return Vector2(256, 256)


## Fills n * n vertices starting at vertex (x0, z0), row by row (z outer).
## heights in metres; ground per vertex (NO_GROUND if the source has none);
## water: the surface height over each vertex, or WorldData.NO_WATER.
## Vertices past the edge are filled from the edge. Returns true if any
## vertex has water (the world then keeps the water array).
func fill(_x0: int, _z0: int, _n: int, heights: PackedFloat32Array, ground: PackedByteArray, water: PackedFloat32Array) -> bool:
	heights.fill(0.0)
	ground.fill(NO_GROUND)
	water.fill(WorldData.NO_WATER)
	return false


## The ground's colour before slope and edit tints, at world x, z.
func ground_colour(_ground: int, h: float, _x := 0.0, _z := 0.0) -> Color:
	var c := GRASS.lerp(DRY_GRASS, clampf((h - 12.0) / 14.0, 0.0, 1.0))
	return SAND if h < 1.2 else c


## What steep ground shows.
func steep_colour() -> Color:
	return ROCK


func ground_name(_ground: int) -> String:
	return ""


## True if the source gives ground kinds (vegetation then uses density()).
func has_ground() -> bool:
	return false


## Grass (kind 0) or tree (kind 1) density 0..1 on a ground kind, or -1 to
## let the vegetation use its defaults.
func density(_ground: int, _kind: int) -> float:
	return -1.0
