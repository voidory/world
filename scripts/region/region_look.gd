class_name RegionLook
extends RefCounted
## The region's look: sky, sun, environment and the shaders' lighting model
## (global look_style). Three candidates, for choosing between: "flat" (the
## first look: plain colours and Lambert light), "toy" (the interiors'
## dolls'-house look taken outdoors: cel-banded light with a cool fill, clean
## saturated colour, puffy clouds) and "painterly" (after the Dutch landscape
## painters: a low warm sun, light wrapped round forms, a big cloudy sky,
## muted colour and deep aerial haze).

const STYLES := ["flat", "toy", "painterly"]

const GROUND := preload("res://assets/shaders/ground.gdshader")
const WATER := preload("res://assets/shaders/water.gdshader")
const MODELS := preload("res://assets/shaders/models.gdshader")
const SKY := preload("res://assets/shaders/sky.gdshader")

static var _ground: ShaderMaterial
static var _water: ShaderMaterial
static var _models: ShaderMaterial
## The ambient fill the look set (look_fill): the day dims it by night, and
## a global shader parameter can't be read back in a running game.
static var fill := Vector3.ZERO


static func ground_material() -> ShaderMaterial:
	if _ground == null:
		_ground = ShaderMaterial.new()
		_ground.shader = GROUND
	return _ground


static func water_material() -> ShaderMaterial:
	if _water == null:
		_water = ShaderMaterial.new()
		_water.shader = WATER
	return _water


static func models_material() -> ShaderMaterial:
	if _models == null:
		_models = ShaderMaterial.new()
		_models.shader = MODELS
	return _models


## Sets the look on a region scene's environment and sun, and for every
## shader that reads look_style.
static func apply(env: Environment, sun: DirectionalLight3D, style: String) -> void:
	var i := maxi(STYLES.find(style), 0)
	RenderingServer.global_shader_parameter_set("look_style", i)
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = SKY
	env.sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ssao_enabled = true
	match style:
		"toy":
			fill = Vector3(0.10, 0.13, 0.22)
			RenderingServer.global_shader_parameter_set("look_fill", fill)
			_sky(sky_mat, Color(0.25, 0.5, 0.86), Color(0.78, 0.86, 0.94), Color(1.0, 1.0, 0.98), Color(0.68, 0.74, 0.86), 0.52, 0.12)
			_sun(sun, -48.0, -35.0, Color(1.0, 0.97, 0.9), 1.25)
			env.tonemap_mode = Environment.TONE_MAPPER_AGX
			env.tonemap_exposure = 1.0
			env.ambient_light_energy = 0.8
			env.ambient_light_sky_contribution = 1.0
			env.ssao_intensity = 1.6
			env.ssil_enabled = true
			env.glow_enabled = false
			env.fog_enabled = true
			env.fog_light_color = Color(0.78, 0.86, 0.94)
			env.fog_density = 0.0002
			env.fog_sky_affect = 0.0
			env.ssr_enabled = true
			env.adjustment_enabled = true
			env.adjustment_saturation = 1.12
			env.adjustment_contrast = 1.04
		"painterly":
			fill = Vector3(0.10, 0.10, 0.11)
			RenderingServer.global_shader_parameter_set("look_fill", fill)
			_sky(sky_mat, Color(0.28, 0.38, 0.52), Color(0.72, 0.7, 0.62), Color(1.0, 0.94, 0.8), Color(0.42, 0.44, 0.48), 0.5, 0.2)
			_sun(sun, -24.0, -125.0, Color(1.0, 0.85, 0.62), 1.7)
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.tonemap_exposure = 0.9
			env.ambient_light_energy = 0.55
			env.ambient_light_sky_contribution = 1.0
			env.ssao_intensity = 1.2
			env.ssil_enabled = true
			env.glow_enabled = false
			env.fog_enabled = true
			env.fog_light_color = Color(0.72, 0.74, 0.72)
			env.fog_density = 0.0004
			env.fog_sky_affect = 0.0
			env.fog_aerial_perspective = 0.4
			env.ssr_enabled = true
			env.adjustment_enabled = true
			env.adjustment_saturation = 0.9
			env.adjustment_contrast = 1.12
		_:
			fill = Vector3.ZERO
			RenderingServer.global_shader_parameter_set("look_fill", fill)
			_sky(sky_mat, Color(0.36, 0.53, 0.78), Color(0.76, 0.82, 0.88), Color(1, 1, 1), Color(0.7, 0.72, 0.78), 0.5, 0.15)
			sky_mat.set_shader_parameter("clouds", 0.0)
			_sun(sun, -30.0, -30.0, Color.WHITE, 1.0)
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
			env.ssil_enabled = false
			env.glow_enabled = false
			env.fog_enabled = true
			env.fog_light_color = Color(0.76, 0.82, 0.88)
			env.fog_density = 0.00028
			env.fog_sky_affect = 0.2
			env.ssr_enabled = false
			env.adjustment_enabled = false


static func _sky(m: ShaderMaterial, top: Color, hor: Color, lit: Color, shade: Color, cover: float, soft: float) -> void:
	m.set_shader_parameter("top_color", top)
	m.set_shader_parameter("horizon_color", hor)
	m.set_shader_parameter("ground_color", hor.darkened(0.3))
	m.set_shader_parameter("cloud_lit", lit)
	m.set_shader_parameter("cloud_shade", shade)
	m.set_shader_parameter("coverage", cover)
	m.set_shader_parameter("softness", soft)


static func _sun(sun: DirectionalLight3D, pitch: float, yaw: float, col: Color, energy: float) -> void:
	sun.rotation_degrees = Vector3(pitch, yaw, 0.0)
	sun.light_color = col
	sun.light_energy = energy
