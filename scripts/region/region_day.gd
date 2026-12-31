class_name RegionDay
extends Node
## The day going by: the sun across the sky, the light and the haze with
## it, mist in the low ground in the morning, and a few windows lit at
## night. The hour is kept with the region's save.
##
## Light by the hour from keyframes (KEYS), shaped on the painterly look
## (RegionLook): its afternoon is the look as it was set. Mist: morning
## haze thickens the distance, and height fog lies in what's lower than
## where you stand, so from a dike you look down on a polder in mist while
## the towers stand clear. Ground mist forms on still, clear nights over
## wet meadows and burns off in the morning sun: general meteorology,
## and what the Holland painters show (for instance in early-morning river
## views); the amounts here are the game's.
##
## Night: Holland's towns had no street lighting until Jan van der
## Heyden's oil lamps, lit in Amsterdam from 1669 (Wikipedia, "Jan van der
## Heyden"), so the streets here are dark; candles were dear, and only a
## few windows show a light.

## Real seconds for one game hour by day; the night (NIGHT_FROM to
## NIGHT_TO) passes NIGHT_PACE times faster.
@export var seconds_per_hour := 60.0
const NIGHT_PACE := 4.0
const NIGHT_FROM := 21.5
const NIGHT_TO := 5.0
## The keyframes (KEYS) were set for a day with the sun up from 5.8 to
## 20.4: through the year (RegionSeason) the real day is stretched onto
## them, so dawn's colours come at the real sunrise, in June or December.
const SUNRISE := 5.8
const SUNSET := 20.4

## hour -> [sun colour, sun energy, sky top, horizon, cloud lit, cloud
## shade, ambient energy, fog colour, fog density, mist 0..1, exposure,
## night 0..1 (windows lit)].
const KEYS := [
	[0.0, Color(0.55, 0.62, 0.85), 0.2, Color(0.02, 0.03, 0.06), Color(0.07, 0.08, 0.11), Color(0.15, 0.16, 0.2), Color(0.05, 0.06, 0.08), 0.24, Color(0.06, 0.07, 0.1), 0.0006, 0.2, 1.15, 1.0],
	[4.6, Color(0.55, 0.62, 0.85), 0.2, Color(0.03, 0.04, 0.08), Color(0.1, 0.1, 0.14), Color(0.18, 0.18, 0.22), Color(0.06, 0.07, 0.09), 0.24, Color(0.1, 0.1, 0.13), 0.0007, 0.6, 1.15, 1.0],
	[5.6, Color(1.0, 0.52, 0.34), 0.35, Color(0.16, 0.22, 0.36), Color(0.86, 0.58, 0.46), Color(1.0, 0.68, 0.55), Color(0.32, 0.3, 0.38), 0.28, Color(0.66, 0.58, 0.58), 0.0009, 1.0, 1.0, 0.5],
	[7.0, Color(1.0, 0.78, 0.58), 1.15, Color(0.28, 0.4, 0.56), Color(0.84, 0.82, 0.76), Color(1.0, 0.92, 0.8), Color(0.5, 0.52, 0.56), 0.45, Color(0.82, 0.82, 0.8), 0.0009, 0.85, 0.95, 0.0],
	[9.5, Color(1.0, 0.9, 0.76), 1.7, Color(0.3, 0.43, 0.6), Color(0.78, 0.79, 0.76), Color(1.0, 0.97, 0.9), Color(0.5, 0.52, 0.56), 0.55, Color(0.76, 0.78, 0.77), 0.00045, 0.08, 0.9, 0.0],
	[12.5, Color(1.0, 0.95, 0.86), 1.9, Color(0.3, 0.44, 0.62), Color(0.76, 0.78, 0.76), Color(1.0, 0.98, 0.92), Color(0.5, 0.52, 0.56), 0.6, Color(0.74, 0.77, 0.78), 0.00035, 0.0, 0.9, 0.0],
	[16.0, Color(1.0, 0.85, 0.62), 1.7, Color(0.28, 0.38, 0.52), Color(0.72, 0.7, 0.62), Color(1.0, 0.94, 0.8), Color(0.42, 0.44, 0.48), 0.55, Color(0.72, 0.74, 0.72), 0.0004, 0.0, 0.9, 0.0],
	[19.0, Color(1.0, 0.68, 0.42), 1.3, Color(0.25, 0.31, 0.47), Color(0.9, 0.68, 0.5), Color(1.0, 0.8, 0.6), Color(0.4, 0.37, 0.43), 0.4, Color(0.8, 0.68, 0.58), 0.0004, 0.05, 0.92, 0.0],
	[20.4, Color(0.92, 0.45, 0.3), 0.3, Color(0.11, 0.14, 0.26), Color(0.56, 0.38, 0.33), Color(0.62, 0.42, 0.38), Color(0.18, 0.18, 0.24), 0.2, Color(0.3, 0.26, 0.3), 0.0005, 0.3, 1.0, 0.6],
	[21.5, Color(0.55, 0.62, 0.85), 0.2, Color(0.03, 0.04, 0.08), Color(0.09, 0.09, 0.13), Color(0.17, 0.17, 0.21), Color(0.06, 0.07, 0.09), 0.24, Color(0.08, 0.08, 0.11), 0.0006, 0.3, 1.15, 1.0],
	[24.0, Color(0.55, 0.62, 0.85), 0.2, Color(0.02, 0.03, 0.06), Color(0.07, 0.08, 0.11), Color(0.15, 0.16, 0.2), Color(0.05, 0.06, 0.08), 0.24, Color(0.06, 0.07, 0.1), 0.0006, 0.2, 1.15, 1.0],
]

var hour := 7.0
## Days gone by since the game began: with the hour, the time of year.
var day := 0
## A season held (0 spring .. 3 winter), or -1: they come in turn.
var season_pin := -1
var running := true
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ShaderMaterial
## Where you stand: the mist lies below this height (Node3D, the player).
var watcher: Node3D
var _tick := 0.0
## The look's ambient fill at full day (RegionLook), scaled down at night.
var _fill := Vector3.ZERO


func setup(p_env: Environment, p_sun: DirectionalLight3D, p_watcher: Node3D) -> void:
	env = p_env
	sun = p_sun
	watcher = p_watcher
	relook()


## After RegionLook.apply (which resets the sky material and the light):
## picks the new material and fill up, and lights the hour.
func relook() -> void:
	sky_mat = env.sky.sky_material as ShaderMaterial
	_fill = RegionLook.fill
	apply()


func _process(delta: float) -> void:
	if not running or env == null:
		return
	hour += delta / seconds_per_hour * (NIGHT_PACE if is_night() else 1.0)
	if hour >= 24.0:
		hour -= 24.0
		day += 1
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.1
		apply()


func is_night() -> bool:
	var k := key_hour(hour, year())
	return k >= NIGHT_FROM or k < NIGHT_TO


## Sets the hour (0..24) and lights it at once; past midnight is the next
## day.
func set_hour(h: float) -> void:
	day += floori(h / 24.0)
	hour = fposmod(h, 24.0)
	apply()


## The point of the year (0..1 from 1 March): the days gone by, or the
## season held. A new game (day 0) begins in mid-April.
func year() -> float:
	if season_pin >= 0:
		return RegionSeason.pinned_t(season_pin)
	return fposmod(0.1 + (day + hour / 24.0) / (4.0 * RegionSeason.DAYS_PER_SEASON), 1.0)


## Holds a season (0..3) or lets them come in turn (-1).
func pin_season(s: int) -> void:
	season_pin = s
	apply()


## How the year looks now (RegionSeason.look).
func season_look() -> Dictionary:
	return RegionSeason.look(year())


## Whether the waters bear you and the ground is too hard to dig.
func frozen() -> bool:
	return bool(season_look()["frozen"])


## The keyframes' hour for a real solar hour h on year point t: the day
## (sunrise to sunset) and the night stretched onto KEYS' own.
static func key_hour(h: float, t: float) -> float:
	var span := RegionSeason.day_span(t)
	if h >= span.x and h <= span.y:
		return SUNRISE + (h - span.x) / (span.y - span.x) * (SUNSET - SUNRISE)
	var n := fposmod(h - span.y, 24.0) / (24.0 - (span.y - span.x))
	return fmod(SUNSET + n * (24.0 - (SUNSET - SUNRISE)), 24.0)


## The keyframe values at an hour, blended.
static func at(h: float) -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if h >= float(a[0]) and h <= float(b[0]):
			var t := smoothstep(0.0, 1.0, (h - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.001))
			var out := []
			for k in range(1, a.size()):
				if a[k] is Color:
					out.append((a[k] as Color).lerp(b[k], t))
				else:
					out.append(lerpf(float(a[k]), float(b[k]), t))
			return out
	return at(0.0)


## How much mist there is now, 0..1.
func mist() -> float:
	return float(at(key_hour(hour, year()))[9]) * float(season_look()["mist"])


func apply() -> void:
	if env == null:
		return
	var t := year()
	var v := at(key_hour(hour, t))
	var ang := RegionSeason.sun(hour, t)
	var sl := RegionSeason.look(t)
	var night := float(v[11])
	# By night the light comes from a moon high in the south-east.
	var el := ang.x if ang.x > 2.0 else 35.0
	var az := ang.y if ang.x > 2.0 else 150.0
	if ang.x <= 2.0 and ang.x > -10.0 and night < 0.99:
		# Dusk and dawn: hold the sun just over the horizon for its colour.
		el = 3.0
	var e := deg_to_rad(el)
	var a := deg_to_rad(az)
	# North is -Z, east +X: where the sun stands, seen from the ground.
	var s := Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))
	sun.global_basis = Basis.looking_at(-s, Vector3.UP if absf(s.y) < 0.99 else Vector3.FORWARD)
	# Winter's light: a weaker, whiter sun under a paler, greyer sky.
	var grey := float(sl["grey"])
	sun.light_color = (v[0] as Color).lerp(Color(0.92, 0.9, 0.86), grey * 0.5)
	sun.light_energy = float(v[1]) * (1.0 - 0.4 * grey)
	if sky_mat != null:
		sky_mat.set_shader_parameter("top_color", _greyed(v[2], grey))
		sky_mat.set_shader_parameter("horizon_color", _greyed(v[3], grey))
		sky_mat.set_shader_parameter("ground_color", _greyed((v[3] as Color).darkened(0.3), grey))
		sky_mat.set_shader_parameter("cloud_lit", _greyed(v[4], grey))
		sky_mat.set_shader_parameter("cloud_shade", _greyed(v[5], grey))
		sky_mat.set_shader_parameter("night", night)
		# No sun disc by night: the moon is the same light, smaller and pale.
		sky_mat.set_shader_parameter("sun_size", 0.99993 if night < 0.5 else 0.99997)
	env.ambient_light_energy = float(v[6])
	RenderingServer.global_shader_parameter_set("look_fill", _fill * lerpf(1.0, 0.6, night))
	RenderingServer.global_shader_parameter_set("day_night", night)
	var m := minf(float(v[9]) * float(sl["mist"]), 1.0)
	_season_globals(sl)
	env.fog_light_color = v[7]
	env.fog_density = float(v[8]) + m * 0.0016
	# Mist in the low ground: thickest below where you stand.
	var ground := watcher.global_position.y - 1.0 if watcher != null else 0.0
	env.fog_height = ground + 0.4
	env.fog_height_density = m * 0.35
	env.tonemap_exposure = float(v[10]) * (1.0 - 0.15 * float(sl["snow"]))


static func _greyed(c: Color, k: float) -> Color:
	var l := c.r * 0.3 + c.g * 0.55 + c.b * 0.15
	return c.lerp(Color(l, l, l * 1.03), k * 0.7)


func _season_globals(sl: Dictionary) -> void:
	RenderingServer.global_shader_parameter_set("season", Vector4(sl["bare"], sl["snow"], sl["ice"], sl["autumn"]))
	var g: Color = sl["grass"]
	var l: Color = sl["leaf"]
	RenderingServer.global_shader_parameter_set("season_grass", Vector3(g.r, g.g, g.b))
	RenderingServer.global_shader_parameter_set("season_leaf", Vector3(l.r, l.g, l.b))


## The part of the day and the time of year in words, for captions: "early
## May, morning".
func say() -> String:
	return "%s, %s" % [RegionSeason.words(year()), words(key_hour(hour, year()))]


## The part of the day (in KEYS' hours), in words.
static func words(h: float) -> String:
	if h < 4.5 or h >= 22.0:
		return "night"
	if h < 6.0:
		return "dawn"
	if h < 9.0:
		return "early morning"
	if h < 11.5:
		return "morning"
	if h < 14.0:
		return "midday"
	if h < 17.5:
		return "afternoon"
	if h < 20.0:
		return "evening"
	return "dusk"
