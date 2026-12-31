class_name RegionModels
extends RefCounted
## Stand-in models for the region: farms by type, mills, village houses and
## churches, town gates and towers, bridges, sluices, willows. Low-poly,
## flat-shaded, coloured per vertex, made once per kind and shared.
##
## These are placeholders for the hand-made or kit-built pieces to come, so
## they aim for the right size, proportion and roof, which is what reads
## from across a polder: a long thatched roof on the peat, a square pyramid
## in the drained lake, a huge low roof on the sand. The proportions are my
## judgement from the type descriptions (data/region_holland.json), not
## measured buildings.
##
## Local axes: the front (the house end, the gate, the bridge's way) faces
## -Z; Y up; the origin is at ground level in the middle of the footprint.

const BRICK := Color(0.63, 0.31, 0.24)
const BRICK_DARK := Color(0.5, 0.25, 0.2)
const THATCH := Color(0.62, 0.53, 0.33)
const THATCH_OLD := Color(0.5, 0.45, 0.32)
const TILES := Color(0.67, 0.34, 0.22)
const SLATE := Color(0.35, 0.38, 0.43)
const TAR := Color(0.2, 0.21, 0.2)
const GREEN_BOARD := Color(0.24, 0.38, 0.3)
const DARK := Color(0.15, 0.17, 0.2)
const FRAME := Color(0.92, 0.9, 0.84)
const STONE := Color(0.78, 0.75, 0.68)
const WOOD := Color(0.5, 0.36, 0.24)
const SAIL := Color(0.9, 0.87, 0.78)
const HEDGE := Color(0.22, 0.4, 0.24)
const LEAF := Color(0.42, 0.56, 0.32)
const BARK := Color(0.38, 0.33, 0.27)

## Footprints (width across, length along) and eave heights, for pads and
## collision.
const SIZES := {
	"langhuis": Vector3(9.0, 3.0, 28.0),
	"riverfarm": Vector3(8.0, 3.0, 24.0),
	"geest_farm": Vector3(7.0, 2.8, 16.0),
	"stolp": Vector3(18.0, 2.6, 18.0),
	"hallehuis": Vector3(12.0, 2.2, 26.0),
	"cottage": Vector3(5.0, 2.4, 8.0),
	"buitenplaats": Vector3(14.0, 7.0, 12.0),
	"house": Vector3(6.0, 4.5, 9.0),
	"garden_wall": Vector3(0.35, 1.9, 1.0),
	"quay_wall": Vector3(1.7, 2.6, 1.0),
	"church": Vector3(10.0, 8.0, 26.0),
	"tower": Vector3(8.0, 24.0, 8.0),
	"townhall": Vector3(40.0, 18.0, 20.0),
	# The port (tools/region_kit/harbour.py).
	"warehouse": Vector3(7.0, 12.0, 18.0),
	"waag": Vector3(22.0, 9.0, 14.0),
	"hofje": Vector3(24.0, 6.0, 28.0),
	"palisade": Vector3(6.0, 1.3, 0.4),
}

static var _cache := {}
## Buildings and trees modelled in Blender (tools/region_kit): the long
## house, stolp, town houses, town hall, church, mill and sails, and the
## trees; used in place of the stand-ins built here when there is one for
## the kind (the stand-ins are still drawn past RegionProps.KIT_RANGE).
const KIT_DIR := "res://assets/region/"


## A kit model as one mesh, its vertex colours turned back to sRGB (glTF
## stores them linear; the models shader reads sRGB, as for the stand-ins).
static func _kit_mesh(kind: String) -> ArrayMesh:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(ProjectSettings.globalize_path(KIT_DIR + kind + ".glb"), state) != OK:
		push_error("RegionModels: cannot read %s" % kind)
		return ArrayMesh.new()
	var scene := doc.generate_scene(state)
	var out := ArrayMesh.new()
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var src: Mesh = (node as MeshInstance3D).mesh
		for i in src.get_surface_count():
			var arrays := src.surface_get_arrays(i)
			var cols: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
			for k in cols.size():
				var c := cols[k]
				var g := Color(c.r, c.g, c.b).linear_to_srgb()
				cols[k] = Color(g.r, g.g, g.b, c.a)
			arrays[Mesh.ARRAY_COLOR] = cols
			arrays[Mesh.ARRAY_TANGENT] = null
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	scene.free()
	return out


## The material for every region model: the look's shader (RegionLook).
static func material() -> Material:
	return RegionLook.models_material()


## The mesh for a kind (a farm type, "mill_body", "sails", "house",
## "church", "town_gate", "tower", "bridge", "sluice", "willow"; a town
## gate site's model is "town_gate", "gate" being the garden's).
static func mesh(kind: String) -> ArrayMesh:
	if not _cache.has(kind) and has_kit(kind):
		_cache[kind] = _kit_mesh(kind)
	return stand_in(kind) if not _cache.has(kind) else _cache[kind]


## Whether a kind has a model in the Blender kit.
static func has_kit(kind: String) -> bool:
	return FileAccess.file_exists(KIT_DIR + kind + ".glb")


## The simple mesh built here for a kind: its whole look where there's no
## kit model, its distant look where there is. House variants share one.
static func stand_in(kind: String) -> ArrayMesh:
	if kind.begins_with("house_"):
		kind = "house"
	if kind.begins_with("bridge_"):
		kind = "bridge"
	var key := "~" + kind
	if not _cache.has(key):
		var b := _Builder.new()
		match kind:
			"langhuis":
				_long_house(b, SIZES[kind], THATCH, BRICK)
			"riverfarm":
				_long_house(b, SIZES[kind], THATCH_OLD, BRICK_DARK)
			"geest_farm":
				_long_house(b, SIZES[kind], THATCH, Color(0.85, 0.82, 0.74))
			"stolp":
				_stolp(b)
			"hallehuis":
				_hallehuis(b)
			"cottage":
				_cottage(b)
			"buitenplaats":
				_buitenplaats(b)
			"buitenplaats_garden":
				_buitenplaats_garden(b)
			"house":
				_town_house(b)
			"church":
				_church(b)
			"mill_body":
				_mill_body(b)
			"sails":
				_sails(b)
			"town_gate":
				_gate(b)
			"tower":
				_tower(b)
			"townhall":
				_townhall(b)
			"bridge":
				_bridge(b)
			"sluice":
				_sluice(b)
			"willow":
				_willow(b)
			"tree":
				_tree(b)
			"fruit_tree":
				_fruit_tree(b)
			"avenue_tree":
				_avenue_tree(b)
			"garden_wall":
				_garden_wall(b)
			"quay_wall":
				_quay_wall(b)
			"pakhuis":
				_warehouse(b)
			"waag":
				_waag(b)
			"hofje":
				_hofje(b)
			"fluit":
				_ship(b)
			"palisade":
				for i in 14:
					b.box(Vector3(-2.9 + i * 0.42, -1.0, 0), Vector3(0.3, 4.6, 0.3), WOOD.darkened(0.2))
				b.box(Vector3(0, 0.82, -0.27), Vector3(6.0, 0.25, 0.23), WOOD)
			"hedge":
				_hedge(b, 0.9, 1.8, HEDGE)
			"low_hedge":
				_hedge(b, 0.35, 0.45, HEDGE.lightened(0.08))
			"path":
				b.box(Vector3(0, 0.03, 0), Vector3(2.0, 0.08, 1.0), SHELL)
			"kitchen_bed":
				_kitchen_bed(b)
			"broderie":
				_broderie(b)
			"hay_barrack":
				_hay_barrack(b)
			"footbridge":
				_footbridge(b)
			"gate":
				_garden_gate(b)
			"pavilion":
				_pavilion(b)
			"statue":
				_statue(b)
			"fir":
				_fir(b)
			"canopy":
				_canopy(b)
			"barge":
				_barge(b)
			"cart":
				_cart(b)
			"person":
				_person(b)
			"skater_0":
				_skater(b, Color(0.12, 0.12, 0.13), Color(0.12, 0.12, 0.13), true)
			"skater_1":
				_skater(b, Color(0.42, 0.3, 0.2), Color(0.22, 0.2, 0.18), true)
			"skater_2":
				_skater_woman(b, Color(0.62, 0.16, 0.12), Color(0.16, 0.16, 0.2))
			"skater_3":
				_skater_woman(b, Color(0.28, 0.32, 0.4), Color(0.4, 0.28, 0.2))
			"skater_4":
				_skater(b, Color(0.55, 0.5, 0.42), Color(0.3, 0.26, 0.22), false)
			"sleigh":
				_sleigh(b)
			"push_sledge":
				_push_sledge(b)
			_:
				b.box(Vector3(0, 1, 0), Vector3(2, 2, 2), Color.MAGENTA)
		_cache[key] = b.commit()
	return _cache[key]


# -- farms ------------------------------------------------------------------------------------

## A long house: the dwelling at the front under a brick gable, the byre and
## barn behind under the same long roof, hipped at the back.
static func _long_house(b: _Builder, s: Vector3, roof: Color, wall: Color) -> void:
	var w := s.x
	var e := s.y
	var l := s.z
	var ridge := e + w * 0.85
	b.box(Vector3(0, e * 0.5, 0), Vector3(w, e, l), wall)
	b.box(Vector3(0, e * 0.5 + 0.01, l * 0.2), Vector3(w + 0.02, e, l * 0.6), TAR if wall != BRICK_DARK else GREEN_BOARD)
	# Front gable in brick, roof gabled at the front and hipped at the back.
	b.gable_end(Vector3(0, e, -l * 0.5), w, ridge - e, wall, -1.0)
	b.roof(Vector3(0, e, 0), w + 0.6, l, ridge - e, roof, 0.0, 0.35)
	_windows(b, -l * 0.5 - 0.03, w, e, 2, true)
	b.box(Vector3(0, 1.0, -l * 0.5 - 0.04), Vector3(1.0, 2.0, 0.1), DARK)
	# Big barn doors on the side towards the back.
	b.box(Vector3(w * 0.5 + 0.04, 1.4, l * 0.25), Vector3(0.1, 2.8, 3.2), GREEN_BOARD)
	b.box(Vector3(0, ridge - 0.2, -l * 0.5 + 1.5), Vector3(0.8, 2.0, 0.8), BRICK_DARK)


## The stolp: a square block under a pyramid roof, the brick house front
## in the middle of one side.
static func _stolp(b: _Builder) -> void:
	var s: Vector3 = SIZES["stolp"]
	var h := s.y
	b.box(Vector3(0, h * 0.5, 0), Vector3(s.x, h, s.z), TAR)
	b.box(Vector3(0, h * 0.5 + 0.01, -s.z * 0.5 + 0.02), Vector3(9.0, h, 0.1), BRICK)
	b.pyramid(Vector3(0, h, 0), s.x + 1.2, s.z + 1.2, 11.5, THATCH)
	# A brick front gable rising through the roof, with the door.
	b.gable_end(Vector3(0, h, -s.z * 0.5 - 0.06), 6.0, 4.0, BRICK, -1.0)
	_windows(b, -s.z * 0.5 - 0.12, 8.0, h, 2, false)
	b.box(Vector3(0, 1.0, -s.z * 0.5 - 0.12), Vector3(1.0, 2.0, 0.1), DARK)
	b.box(Vector3(2.5, h + 9.5, -1.0), Vector3(0.8, 2.0, 0.8), BRICK_DARK)


## The hall house: low side walls and one huge roof, half-hipped at both
## ends, the big doors at the back end (the front here) facing the green.
static func _hallehuis(b: _Builder) -> void:
	var s: Vector3 = SIZES["hallehuis"]
	var e := s.y
	b.box(Vector3(0, e * 0.5, 0), Vector3(s.x, e, s.z), Color(0.58, 0.48, 0.38))
	b.roof(Vector3(0, e, 0), s.x + 1.6, s.z, 8.0, THATCH_OLD, 0.25, 0.25)
	b.gable_end(Vector3(0, e, -s.z * 0.5), s.x * 0.7, 4.5, Color(0.42, 0.34, 0.26), -1.0)
	b.box(Vector3(0, 1.7, -s.z * 0.5 - 0.05), Vector3(3.6, 3.4, 0.12), GREEN_BOARD)


static func _cottage(b: _Builder) -> void:
	var s: Vector3 = SIZES["cottage"]
	b.box(Vector3(0, s.y * 0.5, 0), s, BRICK)
	b.gable_end(Vector3(0, s.y, -s.z * 0.5), s.x, 3.0, BRICK, -1.0)
	b.gable_end(Vector3(0, s.y, s.z * 0.5), s.x, 3.0, BRICK, 1.0)
	b.roof(Vector3(0, s.y, 0), s.x + 0.5, s.z + 0.4, 3.0, TILES, 0.0, 0.0)
	_windows(b, -s.z * 0.5 - 0.03, s.x, s.y, 1, true)
	b.box(Vector3(0.4, 2.8 + 1.2, 1.5), Vector3(0.6, 1.4, 0.6), BRICK_DARK)


## A merchant's country house: two storeys, symmetric, hipped roof, a
## garden of clipped hedges behind.
static func _buitenplaats(b: _Builder) -> void:
	var s: Vector3 = SIZES["buitenplaats"]
	b.box(Vector3(0, s.y * 0.5, 0), s, BRICK)
	b.box(Vector3(0, 0.4, 0), Vector3(s.x + 0.3, 0.8, s.z + 0.3), STONE)
	b.box(Vector3(0, s.y - 0.2, 0), Vector3(s.x + 0.3, 0.4, s.z + 0.3), STONE)
	b.roof(Vector3(0, s.y, 0), s.x + 0.8, s.z + 0.8, 4.5, SLATE, 0.5, 0.5)
	for floor_y: float in [1.9, 4.9]:
		for i in 5:
			var x := -s.x * 0.5 + s.x * (i + 0.5) / 5.0
			b.box(Vector3(x, floor_y, -s.z * 0.5 - 0.05), Vector3(1.2, 1.9, 0.1), FRAME)
			b.box(Vector3(x, floor_y, -s.z * 0.5 - 0.1), Vector3(0.9, 1.6, 0.1), DARK)
	b.box(Vector3(0, 1.4, -s.z * 0.5 - 0.15), Vector3(1.6, 2.6, 0.1), FRAME)


## The country house's garden behind it: hedged beds, hedges down the
## sides. Its own model, so it can be left off where the player lays out
## the garden.
static func _buitenplaats_garden(b: _Builder) -> void:
	var s: Vector3 = SIZES["buitenplaats"]
	for i in 4:
		for j in 3:
			var c := Vector3(-9.0 + i * 6.0, 0.5, s.z * 0.5 + 8.0 + j * 8.0)
			b.box(c, Vector3(4.4, 1.0, 5.6), HEDGE)
	for x: float in [-13.0, 13.0]:
		b.box(Vector3(x, 1.2, s.z * 0.5 + 16.0), Vector3(1.2, 2.4, 30.0), HEDGE)


static func _town_house(b: _Builder) -> void:
	var s: Vector3 = SIZES["house"]
	b.box(Vector3(0, s.y * 0.5, 0), s, BRICK)
	b.gable_end(Vector3(0, s.y, -s.z * 0.5), s.x, 4.0, BRICK, -1.0)
	b.roof(Vector3(0, s.y, 0), s.x + 0.4, s.z, 4.0, TILES, 0.0, 0.0)
	_windows(b, -s.z * 0.5 - 0.03, s.x, s.y, 2, true)
	_windows(b, -s.z * 0.5 - 0.03, s.x * 0.6, s.y + 1.8, 1, false)


## The port's buildings, far off (the kit's are in tools/region_kit/harbour.py).
static func _warehouse(b: _Builder) -> void:
	var s: Vector3 = SIZES["warehouse"]
	b.box(Vector3(0, s.y * 0.5, 0), s, BRICK)
	b.roof(Vector3(0, s.y, 0), s.x + 0.4, s.z, 5.6, TILES, 0.0, 0.0)
	b.box(Vector3(0, s.y + 2.6, -s.z * 0.5 + 0.15), Vector3(3.0, 6.6, 0.3), BRICK)
	b.box(Vector3(0, s.y * 0.5, -s.z * 0.5 - 0.03), Vector3(1.6, s.y - 1.0, 0.06), GREEN_BOARD)


static func _waag(b: _Builder) -> void:
	var s: Vector3 = SIZES["waag"]
	b.box(Vector3(0, s.y * 0.5, 0), s, BRICK)
	b.roof(Vector3(0, s.y, 0), s.x + 0.6, s.z + 0.6, 5.0, SLATE, 0.4, 0.4)
	b.box(Vector3(0, 4.7, 0), Vector3(s.x + 0.1, 0.25, s.z + 0.1), STONE)
	for i in 5:
		for z: float in [-s.z * 0.5 - 0.03, s.z * 0.5 + 0.03]:
			b.box(Vector3(-8.0 + i * 4.0, 1.9, z), Vector3(2.4, 2.6, 0.06), DARK)
	b.frustum(Vector3(0, s.y + 4.7, 0), 1.2, 1.2, 1.6, 8, WOOD)
	b.pyramid(Vector3(0, s.y + 6.3, 0), 2.4, 2.4, 2.8, SLATE)


static func _hofje(b: _Builder) -> void:
	# Its front (the gatehouse range) to -Z; the court open in the middle.
	b.box(Vector3(0, 3.0, -10.25), Vector3(24.0, 6.0, 7.5), BRICK)
	b.roof(Vector3(0, 6.0, -10.25), 24.4, 7.9, 4.4, TILES, 0.0, 0.0)
	for x: float in [-9.25, 9.25]:
		b.box(Vector3(x, 1.5, 3.75), Vector3(5.5, 3.0, 20.5), BRICK)
		b.roof(Vector3(x, 3.0, 3.75), 6.2, 20.5, 3.3, TILES, 0.0, 0.0)
	b.box(Vector3(0, 1.5, 11.25), Vector3(13.0, 3.0, 5.5), BRICK)
	b.box(Vector3(0, 0.05, 1.0), Vector3(13.0, 0.1, 15.0), Color(0.36, 0.5, 0.26))
	b.box(Vector3(0, 1.6, -14.03), Vector3(2.8, 3.2, 0.06), Color(0.4, 0.13, 0.1))


## A fluyt: bow to -Z, the waterline at y = 0.
static func _ship(b: _Builder) -> void:
	b.box(Vector3(0, 0.6, 0), Vector3(6.4, 4.4, 26.0), TAR)
	b.box(Vector3(0, 0.6, -15.0), Vector3(3.6, 4.0, 4.0), TAR)
	b.box(Vector3(0, 3.5, 15.0), Vector3(2.8, 5.0, 4.0), TAR)
	for m: Vector2 in [Vector2(-1.5, 30.0), Vector2(-10.0, 25.0), Vector2(9.5, 17.0)]:
		b.beam(Vector3(0, 2.6, m.x), Vector3(0, 2.6 + m.y, m.x), 0.4, WOOD)
		for f: float in [0.32, 0.58, 0.85]:
			if m.y < 20.0 and f != 0.58:
				continue
			b.box(Vector3(0, 2.6 + m.y * f - 0.3, m.x + 0.2), Vector3(m.y * 0.35, 0.5, 0.5), SAIL)
	b.beam(Vector3(0, 3.6, -15.0), Vector3(0, 6.6, -24.0), 0.3, WOOD)


## A village church: nave, a west tower with a spire at the front.
static func _church(b: _Builder) -> void:
	var s: Vector3 = SIZES["church"]
	b.box(Vector3(0, s.y * 0.5, 2.0), Vector3(s.x, s.y, s.z - 4.0), BRICK)
	b.roof(Vector3(0, s.y, 2.0), s.x + 0.6, s.z - 4.0, 6.0, SLATE, 0.0, 0.3)
	b.box(Vector3(0, 9.0, -s.z * 0.5 + 1.0), Vector3(6.0, 18.0, 6.0), BRICK_DARK)
	b.pyramid(Vector3(0, 18.0, -s.z * 0.5 + 1.0), 6.4, 6.4, 12.0, SLATE)
	for i in 4:
		var z := -4.0 + i * 5.0
		for side: float in [-1.0, 1.0]:
			b.box(Vector3(side * (s.x * 0.5 + 0.05), 4.5, z), Vector3(0.1, 4.0, 1.6), DARK)


static func _windows(b: _Builder, z: float, w: float, e: float, n: int, low: bool) -> void:
	for i in n:
		var x := -w * 0.5 + w * (i + 0.5) / n
		if n == 2:
			x = (-1.0 if i == 0 else 1.0) * w * 0.28
		var y := e * 0.55 if low else e + 0.9
		b.box(Vector3(x, y, z), Vector3(1.1, 1.3, 0.06), FRAME)
		b.box(Vector3(x, y, z - 0.03), Vector3(0.8, 1.0, 0.06), DARK)


# -- mills ------------------------------------------------------------------------------------

## An eight-sided thatched mill on a brick base, with its cap. The sails
## are a separate mesh ("sails") that turns about the shaft at (0, 13.2, -2.9).
static func _mill_body(b: _Builder) -> void:
	b.frustum(Vector3(0, 0, 0), 4.8, 4.6, 1.6, 8, BRICK)
	b.frustum(Vector3(0, 1.6, 0), 4.4, 2.6, 11.0, 8, THATCH_OLD)
	b.box(Vector3(0, 12.9, 0), Vector3(4.6, 1.2, 5.6), GREEN_BOARD)
	b.roof(Vector3(0, 13.5, 0), 4.6, 5.6, 1.4, THATCH_OLD, 0.35, 0.35)
	b.box(Vector3(0, 13.2, -2.8), Vector3(0.6, 0.6, 1.0), WOOD)
	# The tail pole and wheel at the back, for turning the cap to the wind.
	b.beam(Vector3(0, 12.6, 2.6), Vector3(0, 0.6, 8.5), 0.3, WOOD)


static func sail_hub() -> Vector3:
	return Vector3(0, 13.2, -3.3)


## Four sails about the origin (the hub), in the XY plane.
static func _sails(b: _Builder) -> void:
	for k in 4:
		var bas := Basis(Vector3.BACK, TAU * k / 4.0)
		b.box(Vector3(0, 6.0, 0), Vector3(0.35, 12.0, 0.35), WOOD, bas)
		b.box(Vector3(0.95, 7.2, 0.15), Vector3(1.6, 8.8, 0.06), SAIL, bas)


# -- town -------------------------------------------------------------------------------------

## A gatehouse: a square brick block with a passage through, a stepped
## roof and a small spire.
static func _gate(b: _Builder) -> void:
	for x: float in [-4.0, 4.0]:
		b.box(Vector3(x, 5.0, 0), Vector3(4.0, 10.0, 8.0), BRICK)
	b.box(Vector3(0, 8.5, 0), Vector3(4.2, 3.0, 8.0), BRICK)
	b.box(Vector3(0, 10.2, 0), Vector3(12.4, 0.5, 8.4), STONE)
	b.roof(Vector3(0, 10.4, 0), 12.0, 8.0, 4.0, SLATE, 0.5, 0.5)
	b.box(Vector3(0, 15.0, 0), Vector3(2.0, 2.4, 2.0), STONE)
	b.pyramid(Vector3(0, 16.2, 0), 2.4, 2.4, 5.0, SLATE)


## A town church tower, seen across the polders.
static func _tower(b: _Builder) -> void:
	b.box(Vector3(0, 12.0, 0), Vector3(8.0, 24.0, 8.0), BRICK_DARK)
	b.box(Vector3(0, 24.4, 0), Vector3(8.6, 0.8, 8.6), STONE)
	b.frustum(Vector3(0, 24.8, 0), 3.6, 3.0, 8.0, 8, STONE)
	b.frustum(Vector3(0, 32.8, 0), 3.0, 0.2, 14.0, 8, SLATE)


## The town hall on the Dam, in the new classical manner (after Amsterdam's,
## built from 1648): a long stone block of three storeys under a low hipped
## roof, a pediment over the middle, and a domed lantern on top.
static func _townhall(b: _Builder) -> void:
	var s: Vector3 = SIZES["townhall"]
	b.box(Vector3(0, 0.6, 0), Vector3(s.x + 1.0, 1.2, s.z + 1.0), STONE.darkened(0.12))
	b.box(Vector3(0, s.y * 0.5, 0), s, STONE)
	b.box(Vector3(0, s.y + 0.3, 0), Vector3(s.x + 0.8, 0.6, s.z + 0.8), STONE.darkened(0.08))
	b.roof(Vector3(0, s.y + 0.6, 0), s.x, s.z, 5.0, SLATE, 0.4, 0.4)
	# The middle bay stands forward a little under its pediment.
	b.box(Vector3(0, s.y * 0.5, -s.z * 0.5 - 0.6), Vector3(14.0, s.y, 1.2), STONE.lightened(0.05))
	b.pyramid(Vector3(0, s.y, -s.z * 0.5 - 0.6), 14.0, 1.2, 3.2, STONE.lightened(0.05))
	# The lantern: a drum, a dome and a vane.
	b.frustum(Vector3(0, s.y + 3.0, 0), 3.2, 3.2, 5.0, 8, STONE)
	b.frustum(Vector3(0, s.y + 8.0, 0), 3.4, 1.0, 3.4, 8, SLATE.lightened(0.15))
	b.frustum(Vector3(0, s.y + 11.4, 0), 0.6, 0.1, 3.0, 6, WOOD.lightened(0.3))
	# Rows of tall windows; the doors in the middle, small (it was said
	# to keep a mob out).
	for row in 3:
		var y := 3.6 + row * 5.2
		var n := 13
		for i in n:
			var x := -s.x * 0.5 + s.x * (i + 0.5) / n
			b.box(Vector3(x, y, -s.z * 0.5 - (0.66 if absf(x) < 7.0 else 0.04)), Vector3(1.4, 2.6, 0.06), DARK)
	for dx: float in [-3.6, -1.2, 1.2, 3.6]:
		b.box(Vector3(dx, 2.4, -s.z * 0.5 - 1.24), Vector3(1.4, 2.4, 0.06), WOOD.darkened(0.3))


# -- water ------------------------------------------------------------------------------------

## A brick bridge, unit length along Z (scaled to the span), 5 m wide, its
## deck at y = 0.
static func _bridge(b: _Builder) -> void:
	b.box(Vector3(0, -0.25, 0), Vector3(5.0, 0.5, 1.0), BRICK)
	for x: float in [-2.4, 2.4]:
		b.box(Vector3(x, 0.45, 0), Vector3(0.25, 0.9, 1.0), BRICK_DARK)
	b.box(Vector3(0, -0.9, 0), Vector3(4.6, 0.8, 0.96), BRICK_DARK)


## A sluice: brick walls lining the channel, two pairs of wooden gates
## across it, and a stone walkway over the top. Unit width along X (scaled
## to the channel), 6.4 m along the flow, the walkway's top at y = 0.
static func _sluice(b: _Builder) -> void:
	for x: float in [-0.5, 0.5]:
		b.box(Vector3(x, -1.5, 0), Vector3(0.05, 3.4, 6.4), BRICK)
	for z: float in [-2.8, 2.8]:
		b.box(Vector3(0, -1.0, z), Vector3(0.98, 1.9, 0.3), WOOD)
		b.box(Vector3(0, 0.25, z), Vector3(1.0, 0.5, 0.25), WOOD.darkened(0.2))
	b.box(Vector3(0, -0.15, 0), Vector3(1.04, 0.3, 2.0), STONE)
	for x2: float in [-0.48, 0.48]:
		b.box(Vector3(x2, 0.5, 0), Vector3(0.02, 1.0, 0.15), DARK)


## A pollard willow: a short thick trunk and a round head of thin shoots.
static func _willow(b: _Builder) -> void:
	b.frustum(Vector3(0, 0, 0), 0.32, 0.38, 2.2, 6, BARK)
	b.frustum(Vector3(0, 2.2, 0), 0.38, 0.5, 0.3, 6, BARK)
	b.blob(Vector3(0, 3.4, 0), Vector3(1.6, 1.4, 1.6), LEAF)


# -- trees ---------------------------------------------------------------------------------

const CROWN := Color(0.3, 0.45, 0.24)
const CROWN_DARK := Color(0.22, 0.36, 0.2)


## A broadleaf tree, elm or oak or ash: a straight trunk and a two-lobed
## crown, about 12 m.
static func _tree(b: _Builder) -> void:
	b.frustum(Vector3.ZERO, 0.35, 0.25, 5.0, 6, BARK)
	b.blob(Vector3(0, 7.5, 0), Vector3(3.6, 3.4, 3.6), CROWN)
	b.blob(Vector3(0.8, 10.0, 0.5), Vector3(2.4, 2.2, 2.4), CROWN.lightened(0.05))


## A fir: a trunk and two stacked cones.
static func _fir(b: _Builder) -> void:
	b.frustum(Vector3.ZERO, 0.3, 0.2, 3.0, 5, BARK)
	b.frustum(Vector3(0, 2.5, 0), 2.6, 0.0, 6.0, 7, CROWN_DARK)
	b.frustum(Vector3(0, 6.5, 0), 1.8, 0.0, 5.0, 7, CROWN_DARK)


## A wood seen from afar: one low rounded mass of canopy, 32 m across.
static func _canopy(b: _Builder) -> void:
	var c := Vector3(0, 5.0, 0)
	b.centre = c
	var rings := 3
	var segs := 7
	var r := Vector3(19.0, 8.0, 19.0)
	for i in rings:
		var t0 := PI * 0.5 * i / rings
		var t1 := PI * 0.5 * (i + 1) / rings
		for k in segs:
			var p0 := TAU * k / segs
			var p1 := TAU * (k + 1) / segs
			var shade := CROWN.darkened(0.06 * ((k + i) % 3))
			b.quad(b._ell(c, r, t0, p0), b._ell(c, r, t0, p1), b._ell(c, r, t1, p1), b._ell(c, r, t1, p0), shade)
	# A skirt down to the ground, so no light shows under it.
	for k in segs:
		var p0 := TAU * k / segs
		var p1 := TAU * (k + 1) / segs
		var a := b._ell(c, r, PI * 0.5, p0)
		var bb := b._ell(c, r, PI * 0.5, p1)
		b.quad(a, bb, Vector3(bb.x, -1.0, bb.z), Vector3(a.x, -1.0, a.z), CROWN_DARK)


# -- yards and gardens (placed by the player) --------------------------------------

const SHELL := Color(0.86, 0.83, 0.74)
const SOIL := Color(0.36, 0.27, 0.2)
const HAY := Color(0.78, 0.68, 0.4)
const FRUIT := Color(0.38, 0.52, 0.27)


## A standard fruit tree, about 5 m: a short trunk and a round head.
static func _fruit_tree(b: _Builder) -> void:
	b.frustum(Vector3.ZERO, 0.14, 0.1, 1.8, 5, BARK)
	b.blob(Vector3(0, 3.0, 0), Vector3(1.9, 1.5, 1.9), FRUIT)


## A young lime for an avenue, about 9 m: a clean trunk and a tall oval crown.
static func _avenue_tree(b: _Builder) -> void:
	b.frustum(Vector3.ZERO, 0.2, 0.14, 3.6, 6, BARK)
	b.blob(Vector3(0, 6.0, 0), Vector3(2.2, 3.0, 2.2), CROWN.lightened(0.06))


## A clipped hedge, unit length along Z (scaled to the run).
static func _hedge(b: _Builder, w: float, h: float, col: Color) -> void:
	b.box(Vector3(0, h * 0.5, 0), Vector3(w, h, 1.0), col)


## A town garden's brick wall, a metre of it (scaled along Z), with a
## brick-on-edge coping.
static func _garden_wall(b: _Builder) -> void:
	var s: Vector3 = SIZES["garden_wall"]
	b.box(Vector3(0, s.y * 0.5, 0), Vector3(s.x, s.y, s.z), BRICK)
	b.box(Vector3(0, s.y + 0.06, 0), Vector3(s.x + 0.08, 0.12, s.z), BRICK_DARK)


## A canal's quay wall, a metre of it (scaled along Z): brick from under
## the water up to the quay, a stone kerb along the top, wide enough to
## cover the ground's 1 m step down to the water. Its origin is at the
## quay's level.
static func _quay_wall(b: _Builder) -> void:
	var s: Vector3 = SIZES["quay_wall"]
	b.box(Vector3(0, -s.y * 0.5, 0), Vector3(s.x, s.y, s.z), BRICK_DARK)
	b.box(Vector3(0, 0.02, 0), Vector3(s.x + 0.1, 0.12, s.z), STONE.darkened(0.15))


## A kitchen bed, 4 m by 1.5: dark soil and rows of greens.
static func _kitchen_bed(b: _Builder) -> void:
	b.box(Vector3(0, 0.08, 0), Vector3(1.5, 0.16, 4.0), SOIL)
	for x: float in [-0.45, 0.0, 0.45]:
		for i in 6:
			b.box(Vector3(x, 0.24, -1.6 + i * 0.64), Vector3(0.26, 0.18, 0.3), LEAF)


## A broderie bed, 6 m across (X) and 9 m long (Z): red gravel with dark
## gravel bands, a low box edge, and box scrolls mirrored across both axes.
static func _broderie(b: _Builder) -> void:
	b.box(Vector3(0, 0.03, 0), Vector3(6.0, 0.06, 9.0), Color(0.62, 0.36, 0.28))
	b.box(Vector3(0, 0.035, 0), Vector3(0.5, 0.06, 9.0), Color(0.28, 0.27, 0.26))
	var y := 0.16
	for sx: float in [-1.0, 1.0]:
		b.box(Vector3(sx * 2.9, y, 0), Vector3(0.22, 0.24, 9.0), HEDGE)
		b.box(Vector3(0, y, sx * 4.4), Vector3(5.6, 0.24, 0.22), HEDGE)
	# One scroll, a spiral S, drawn in a quarter and mirrored to all four.
	var pts: Array[Vector2] = []
	for i in 25:
		var t := float(i) / 24.0
		var a := PI * 0.5 + t * TAU * 1.35
		var r := 1.15 - 0.85 * t
		pts.append(Vector2(1.35 + cos(a) * r, 2.3 + sin(a) * r * 1.3))
	# its tail sweeps in towards the middle of the bed
	pts.push_front(Vector2(0.55, 1.0))
	pts.push_front(Vector2(0.45, 0.2))
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			for i in range(1, pts.size()):
				var p0 := Vector3(pts[i - 1].x * sx, y, pts[i - 1].y * sz)
				var p1 := Vector3(pts[i].x * sx, y, pts[i].y * sz)
				b.beam(p0, p1, 0.16, HEDGE)
			b.blob(Vector3(0.9 * sx, 0.3, 0.6 * sz), Vector3(0.3, 0.3, 0.3), HEDGE)


## A hay barrack: four tall poles, a square roof that slides on them, and
## the hay stacked under it.
static func _hay_barrack(b: _Builder) -> void:
	for x: float in [-2.2, 2.2]:
		for z: float in [-2.2, 2.2]:
			b.box(Vector3(x, 4.0, z), Vector3(0.2, 8.0, 0.2), WOOD)
	b.box(Vector3(0, 1.6, 0), Vector3(4.2, 3.2, 4.2), HAY)
	b.pyramid(Vector3(0, 3.2, 0), 4.2, 4.2, 1.2, HAY.darkened(0.1))
	b.pyramid(Vector3(0, 5.2, 0), 5.2, 5.2, 2.4, THATCH)


## A plank footbridge, 4 m long along Z, 1.2 m wide, with a rail.
static func _footbridge(b: _Builder) -> void:
	b.box(Vector3(0, 0.1, 0), Vector3(1.2, 0.12, 4.0), WOOD)
	for z: float in [-1.8, 0.0, 1.8]:
		b.box(Vector3(0.55, 0.55, z), Vector3(0.08, 0.9, 0.08), WOOD.darkened(0.15))
	b.box(Vector3(0.55, 1.0, 0), Vector3(0.08, 0.08, 3.8), WOOD.darkened(0.15))


## A gate between brick piers with stone caps, the way through along Z.
static func _garden_gate(b: _Builder) -> void:
	for x: float in [-2.0, 2.0]:
		b.box(Vector3(x, 1.2, 0), Vector3(0.6, 2.4, 0.6), BRICK)
		b.box(Vector3(x, 2.5, 0), Vector3(0.75, 0.2, 0.75), STONE)
		b.blob(Vector3(x, 2.8, 0), Vector3(0.22, 0.22, 0.22), STONE)
	b.box(Vector3(0, 1.0, 0), Vector3(3.4, 1.6, 0.08), GREEN_BOARD)


## A garden pavilion: a small square brick room under a pointed roof.
static func _pavilion(b: _Builder) -> void:
	b.box(Vector3(0, 1.6, 0), Vector3(4.0, 3.2, 4.0), BRICK)
	b.box(Vector3(0, 3.3, 0), Vector3(4.3, 0.2, 4.3), STONE)
	b.pyramid(Vector3(0, 3.4, 0), 4.4, 4.4, 2.8, SLATE)
	b.blob(Vector3(0, 6.3, 0), Vector3(0.2, 0.3, 0.2), WOOD.lightened(0.3))
	for k in 4:
		var bas := Basis(Vector3.UP, TAU * k / 4.0)
		b.box(Vector3(0, 1.8, -2.03), Vector3(1.2, 1.6, 0.06), DARK, bas)


## A figure on a stone pedestal.
static func _statue(b: _Builder) -> void:
	b.box(Vector3(0, 0.6, 0), Vector3(0.9, 1.2, 0.9), STONE.darkened(0.08))
	b.frustum(Vector3(0, 1.2, 0), 0.3, 0.22, 1.3, 6, STONE.lightened(0.08))
	b.blob(Vector3(0, 2.7, 0), Vector3(0.2, 0.24, 0.2), STONE.lightened(0.08))


# -- travel and people -------------------------------------------------------------------

## A trekschuit: a long low tarred hull with a cabin roof over most of it
## and a short towing mast. Front to -Z, the waterline at y = 0.
static func _barge(b: _Builder) -> void:
	b.box(Vector3(0, 0.25, 0), Vector3(2.6, 0.9, 13.0), TAR)
	b.box(Vector3(0, 0.25, -7.0), Vector3(1.6, 0.9, 1.2), TAR)
	b.box(Vector3(0, 0.72, 0), Vector3(2.7, 0.08, 13.1), WOOD)
	b.box(Vector3(0, 1.4, 0.8), Vector3(2.4, 1.3, 7.5), GREEN_BOARD)
	b.roof(Vector3(0, 2.05, 0.8), 2.7, 7.6, 0.45, Color(0.55, 0.22, 0.18), 0.0, 0.0)
	for z in [-2.0, -0.5, 1.0, 2.5, 4.0]:
		for x: float in [-1.21, 1.21]:
			b.box(Vector3(x, 1.5, z), Vector3(0.04, 0.55, 0.8), FRAME)
	b.beam(Vector3(0, 0.7, -4.5), Vector3(0, 4.2, -4.5), 0.16, WOOD)
	b.box(Vector3(0, 0.95, 5.9), Vector3(0.12, 0.5, 0.9), WOOD)


## A farm cart with its horse: two big wheels, a plank bed, shafts. Front
## to -Z, the ground at y = 0.
static func _cart(b: _Builder) -> void:
	b.box(Vector3(0, 1.0, 0.8), Vector3(1.7, 0.12, 3.0), WOOD)
	for x: float in [-0.85, 0.85]:
		b.box(Vector3(x, 1.25, 0.8), Vector3(0.08, 0.45, 3.0), WOOD.darkened(0.15))
	# Wheels: two squares turned 45 degrees to each other, about the hub.
	var turn := Basis(Vector3.RIGHT, PI / 4.0)
	for x2: float in [-1.0, 1.0]:
		var hub := Vector3(x2, 0.65, 0.9)
		b.box(hub, Vector3(0.1, 1.15, 1.15), WOOD.darkened(0.3))
		b.box(turn.inverse() * hub, Vector3(0.1, 1.15, 1.15), WOOD.darkened(0.3), turn)
	for x3: float in [-0.45, 0.45]:
		b.beam(Vector3(x3, 0.95, -0.6), Vector3(x3 * 0.8, 1.0, -2.8), 0.08, WOOD)
	# The horse.
	b.box(Vector3(0, 1.35, -3.3), Vector3(0.6, 0.65, 1.7), Color(0.35, 0.25, 0.18))
	for lx: float in [-0.2, 0.2]:
		for lz: float in [-3.9, -2.7]:
			b.box(Vector3(lx, 0.52, lz), Vector3(0.14, 1.05, 0.14), Color(0.3, 0.22, 0.16))
	b.beam(Vector3(0, 1.5, -4.0), Vector3(0, 2.05, -4.45), 0.3, Color(0.35, 0.25, 0.18))
	b.box(Vector3(0, 2.0, -4.7), Vector3(0.26, 0.28, 0.6), Color(0.33, 0.24, 0.17))


## A person standing at their door: a long dark coat, a white collar, a
## broad hat. About 1.75 m.
static func _person(b: _Builder) -> void:
	b.frustum(Vector3.ZERO, 0.32, 0.2, 1.4, 8, Color(0.16, 0.16, 0.18))
	b.frustum(Vector3(0, 1.36, 0), 0.24, 0.1, 0.06, 8, FRAME)
	b.blob(Vector3(0, 1.55, 0), Vector3(0.12, 0.14, 0.12), Color(0.86, 0.7, 0.6))
	b.frustum(Vector3(0, 1.64, 0), 0.3, 0.3, 0.02, 10, Color(0.12, 0.12, 0.13))
	b.frustum(Vector3(0, 1.66, 0), 0.13, 0.11, 0.16, 8, Color(0.12, 0.12, 0.13))


# -- on the ice -------------------------------------------------------------------------------
# Figures for the frozen water (RegionSkaters): front to -Z, the ice at
# y = 0. The posture is the one Avercamp and Van der Neer paint again and
# again: bent forward from the hips, hands clasped behind the back.

const SKIN := Color(0.86, 0.7, 0.6)
const LINEN := Color(0.92, 0.9, 0.84)
const IRON := Color(0.3, 0.3, 0.32)


## A man skating: coat, breeches, a hat (or a boy, bareheaded).
static func _skater(b: _Builder, coat: Color, legs: Color, hat: bool) -> void:
	for x: float in [-0.14, 0.14]:
		b.box(Vector3(x * 1.1, 0.03, -0.04), Vector3(0.06, 0.05, 0.42), IRON)
		b.beam(Vector3(x, 0.05, 0.0), Vector3(x * 0.7, 0.82, 0.06), 0.13, legs)
	b.frustum(Vector3(0, 0.55, 0.06), 0.3, 0.22, 0.45, 8, coat)
	b.beam(Vector3(0, 0.88, 0.08), Vector3(0, 1.36, -0.14), 0.34, coat)
	b.blob(Vector3(0, 1.42, -0.17), Vector3(0.16, 0.05, 0.14), LINEN)
	b.blob(Vector3(0, 1.55, -0.2), Vector3(0.11, 0.13, 0.11), SKIN)
	for x2: float in [-0.19, 0.19]:
		b.beam(Vector3(x2, 1.3, -0.1), Vector3(x2 * 0.35, 0.98, 0.24), 0.09, coat)
	if hat:
		b.frustum(Vector3(0, 1.64, -0.2), 0.26, 0.26, 0.02, 10, Color(0.1, 0.1, 0.11))
		b.frustum(Vector3(0, 1.66, -0.2), 0.12, 0.1, 0.15, 8, Color(0.1, 0.1, 0.11))


## A woman skating: a full skirt to the ankles, bodice, white cap.
static func _skater_woman(b: _Builder, skirt: Color, bodice: Color) -> void:
	for x: float in [-0.12, 0.12]:
		b.box(Vector3(x, 0.03, -0.04), Vector3(0.06, 0.05, 0.4), IRON)
	b.frustum(Vector3(0, 0.05, 0.04), 0.36, 0.2, 0.85, 10, skirt)
	b.beam(Vector3(0, 0.85, 0.05), Vector3(0, 1.3, -0.1), 0.28, bodice)
	b.blob(Vector3(0, 1.34, -0.12), Vector3(0.15, 0.05, 0.12), LINEN)
	b.blob(Vector3(0, 1.47, -0.15), Vector3(0.1, 0.12, 0.1), SKIN)
	b.blob(Vector3(0, 1.53, -0.13), Vector3(0.12, 0.09, 0.12), LINEN)
	for x2: float in [-0.16, 0.16]:
		b.beam(Vector3(x2, 1.24, -0.08), Vector3(x2 * 0.35, 0.95, 0.2), 0.08, bodice)


## A horse sleigh: a painted body with a curled prow on runners, a lady
## seated in it, the driver standing on the runners behind, the horse in
## front with a plume.
static func _sleigh(b: _Builder) -> void:
	var red := Color(0.6, 0.14, 0.1)
	var gilt := Color(0.78, 0.6, 0.25)
	for x: float in [-0.5, 0.5]:
		b.box(Vector3(x, 0.06, 0.4), Vector3(0.06, 0.08, 3.0), IRON)
		b.beam(Vector3(x, 0.08, -1.1), Vector3(x, 0.55, -1.3), 0.06, IRON)
		b.beam(Vector3(x * 0.8, 0.5, -0.9), Vector3(x * 0.6, 0.85, -3.2), 0.06, WOOD)
	b.box(Vector3(0, 0.5, 0.3), Vector3(1.0, 0.55, 1.6), red)
	b.box(Vector3(0, 0.95, -0.55), Vector3(0.9, 0.45, 0.25), gilt)
	b.box(Vector3(0, 0.95, 1.05), Vector3(1.0, 0.5, 0.12), red)
	# The lady, seated.
	b.frustum(Vector3(0, 0.75, 0.45), 0.3, 0.2, 0.55, 8, Color(0.16, 0.18, 0.28))
	b.blob(Vector3(0, 1.4, 0.45), Vector3(0.1, 0.12, 0.1), SKIN)
	b.blob(Vector3(0, 1.46, 0.47), Vector3(0.12, 0.09, 0.12), LINEN)
	# The driver, standing behind.
	b.frustum(Vector3(0, 0.12, 1.55), 0.28, 0.2, 1.3, 8, Color(0.14, 0.14, 0.15))
	b.blob(Vector3(0, 1.55, 1.55), Vector3(0.11, 0.13, 0.11), SKIN)
	b.frustum(Vector3(0, 1.65, 1.55), 0.24, 0.24, 0.02, 10, Color(0.1, 0.1, 0.11))
	b.frustum(Vector3(0, 1.67, 1.55), 0.11, 0.1, 0.14, 8, Color(0.1, 0.1, 0.11))
	# The horse.
	var coat := Color(0.82, 0.8, 0.76)
	b.box(Vector3(0, 1.3, -3.6), Vector3(0.6, 0.65, 1.7), coat)
	b.beam(Vector3(0, 1.45, -4.3), Vector3(0, 1.95, -4.75), 0.32, coat)
	b.box(Vector3(0, 1.95, -5.0), Vector3(0.24, 0.26, 0.55), coat)
	b.beam(Vector3(0, 2.15, -4.65), Vector3(0, 2.55, -4.55), 0.08, red)
	for lx: float in [-0.2, 0.2]:
		for lz: float in [-4.2, -3.0]:
			b.box(Vector3(lx, 0.5, lz), Vector3(0.13, 1.0, 0.13), coat.darkened(0.15))


## A push sledge (prikslee): a low sledge, its rider sitting and driving it
## on with two iron-tipped poles.
static func _push_sledge(b: _Builder) -> void:
	for x: float in [-0.22, 0.22]:
		b.box(Vector3(x, 0.04, 0.0), Vector3(0.04, 0.06, 1.0), IRON)
	b.box(Vector3(0, 0.14, 0.05), Vector3(0.55, 0.1, 0.9), WOOD)
	b.frustum(Vector3(0, 0.2, 0.15), 0.26, 0.18, 0.62, 8, Color(0.3, 0.24, 0.18))
	b.beam(Vector3(0, 0.22, -0.05), Vector3(0, 0.3, -0.4), 0.14, Color(0.2, 0.2, 0.22))
	b.blob(Vector3(0, 0.95, 0.12), Vector3(0.1, 0.12, 0.1), SKIN)
	b.frustum(Vector3(0, 1.04, 0.12), 0.11, 0.08, 0.12, 8, Color(0.25, 0.2, 0.15))
	for x2: float in [-0.25, 0.25]:
		b.beam(Vector3(x2, 0.65, -0.05), Vector3(x2 * 1.4, 0.0, 0.75), 0.04, WOOD.darkened(0.2))


# -- the builder ------------------------------------------------------------------------------

class _Builder:
	var st := SurfaceTool.new()
	## The middle of the solid being added: every face is turned to look
	## away from it, so callers never think about winding.
	var centre := Vector3.ZERO

	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)

	func tri(a: Vector3, b2: Vector3, c: Vector3, col: Color) -> void:
		var n := (b2 - a).cross(c - a)
		if n.length_squared() < 1e-10:
			return
		n = n.normalized()
		if n.dot((a + b2 + c) / 3.0 - centre) < 0.0:
			var t := b2
			b2 = c
			c = t
			n = -n
		# Godot's front faces wind clockwise seen from outside.
		for p: Vector3 in [a, c, b2]:
			st.set_color(col)
			st.set_normal(n)
			st.add_vertex(p)

	func quad(a: Vector3, b2: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
		tri(a, b2, c, col)
		tri(a, c, d, col)

	## A box of size s centred on c; with a basis, the whole box (centre
	## included) is turned about the origin.
	func box(c: Vector3, s: Vector3, col: Color, bas := Basis.IDENTITY) -> void:
		var h := s * 0.5
		var p: Array[Vector3] = []
		for i in 8:
			var v := Vector3(h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z)
			p.append(bas * (c + v))
		centre = bas * c
		quad(p[0], p[1], p[3], p[2], col)
		quad(p[4], p[5], p[7], p[6], col)
		quad(p[0], p[4], p[6], p[2], col)
		quad(p[1], p[5], p[7], p[3], col)
		quad(p[2], p[3], p[7], p[6], col)
		quad(p[0], p[1], p[5], p[4], col)

	## A square beam of thickness t from a to b.
	func beam(a: Vector3, b2: Vector3, t: float, col: Color) -> void:
		var d := b2 - a
		var y := d.normalized()
		var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		var bas := Basis(x, y, z)
		box(bas.inverse() * ((a + b2) * 0.5), Vector3(t, d.length(), t), col, bas)

	## A roof over a w x l rectangle at base c, ridge along Z, height h;
	## hip_front and hip_back (0..0.5) say how far each end is hipped.
	func roof(c: Vector3, w: float, l: float, h: float, col: Color, hip_front: float, hip_back: float) -> void:
		var x := w * 0.5
		var z0 := c.z - l * 0.5
		var z1 := c.z + l * 0.5
		# Hips can't pass the middle: a short roof hipped both ends is a pyramid.
		var r0 := minf(z0 + w * hip_front * 1.6, c.z)
		var r1 := maxf(z1 - w * hip_back * 1.6, c.z)
		var y := c.y
		var a := Vector3(c.x - x, y, z0)
		var b2 := Vector3(c.x + x, y, z0)
		var cc := Vector3(c.x + x, y, z1)
		var d := Vector3(c.x - x, y, z1)
		var f := Vector3(c.x, y + h, r0)
		var g := Vector3(c.x, y + h, r1)
		centre = Vector3(c.x, y + h * 0.3, c.z)
		quad(a, f, g, d, col)
		quad(b2, cc, g, f, col)
		tri(a, b2, f, col)
		tri(cc, d, g, col)
		quad(a, d, cc, b2, col.darkened(0.3))

	## A triangular gable wall at z, facing dir (-1 to the front, +1 back).
	func gable_end(c: Vector3, w: float, h: float, col: Color, dir: float) -> void:
		centre = c + Vector3(0, h * 0.3, -dir)
		tri(Vector3(c.x - w * 0.5, c.y, c.z), Vector3(c.x + w * 0.5, c.y, c.z), Vector3(c.x, c.y + h, c.z), col)

	func pyramid(c: Vector3, w: float, l: float, h: float, col: Color) -> void:
		var a := c + Vector3(-w * 0.5, 0, -l * 0.5)
		var b2 := c + Vector3(w * 0.5, 0, -l * 0.5)
		var cc := c + Vector3(w * 0.5, 0, l * 0.5)
		var d := c + Vector3(-w * 0.5, 0, l * 0.5)
		var t := c + Vector3(0, h, 0)
		centre = c + Vector3(0, h * 0.25, 0)
		tri(a, b2, t, col)
		tri(b2, cc, t, col)
		tri(cc, d, t, col)
		tri(d, a, t, col)
		quad(a, d, cc, b2, col.darkened(0.3))

	## An n-sided frustum standing on c: radius r0 at the bottom, r1 at the top.
	func frustum(c: Vector3, r0: float, r1: float, h: float, n: int, col: Color) -> void:
		centre = c + Vector3(0, h * 0.5, 0)
		for i in n:
			var a0 := TAU * i / n
			var a1 := TAU * (i + 1) / n
			var p0 := c + Vector3(cos(a0) * r0, 0, sin(a0) * r0)
			var p1 := c + Vector3(cos(a1) * r0, 0, sin(a1) * r0)
			var q0 := c + Vector3(cos(a0) * r1, h, sin(a0) * r1)
			var q1 := c + Vector3(cos(a1) * r1, h, sin(a1) * r1)
			quad(p0, q0, q1, p1, col)
			if r1 > 0.01:
				tri(c + Vector3(0, h, 0), q1, q0, col)

	## A faceted ellipsoid, for tree heads.
	func blob(c: Vector3, r: Vector3, col: Color) -> void:
		centre = c
		var rings := 4
		var segs := 7
		for i in rings:
			var t0 := PI * i / rings
			var t1 := PI * (i + 1) / rings
			for k in segs:
				var p0 := TAU * k / segs
				var p1 := TAU * (k + 1) / segs
				var shade := col.darkened(0.08 * ((k * 3 + i) % 3))
				quad(_ell(c, r, t0, p0), _ell(c, r, t0, p1), _ell(c, r, t1, p1), _ell(c, r, t1, p0), shade)

	func _ell(c: Vector3, r: Vector3, t: float, p: float) -> Vector3:
		return c + Vector3(sin(t) * cos(p) * r.x, cos(t) * r.y, sin(t) * sin(p) * r.z)

	func commit() -> ArrayMesh:
		return st.commit()
