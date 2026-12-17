class_name LookRig
extends Node3D
## The toy-toon lighting rig from the approved mockup: afternoon sun, sky
## ambient, AgX tone mapping, SSAO/SSIL/SSR, soft bloom, light haze, runtime
## VoxelGI over the house (re-bake after every committed change) and the
## silhouette ink-line pass on the camera.

var sun: DirectionalLight3D
var env: Environment
var gi: VoxelGI
var mats: LookMaterials


func _init(materials: LookMaterials) -> void:
	mats = materials
	name = "LookRig"


## Configure the viewport's shadow atlases. Script-mode runs do not apply the
## project's positional shadow atlas, without which spot and omni lights cast
## no shadows.
static func setup_viewport(vp: Viewport) -> void:
	RenderingServer.directional_shadow_atlas_set_size(8192, true)
	vp.positional_shadow_atlas_size = 8192
	vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)


## Only the bounced light over the house, for a house standing in a scene
## with its own sun and sky (the region).
func build_gi(gi_box: AABB) -> void:
	gi = VoxelGI.new()
	gi.size = gi_box.size
	gi.position = gi_box.get_center()
	gi.subdiv = VoxelGI.SUBDIV_128
	add_child(gi)


## sun_dir points from the sun into the scene.
func build(sun_dir: Vector3, gi_box: AABB) -> void:
	sun = DirectionalLight3D.new()
	add_child(sun)
	sun.look_at_from_position(Vector3.ZERO, sun_dir, Vector3.UP if absf(sun_dir.normalized().y) < 0.99 else Vector3.FORWARD)
	sun.light_energy = 3.6
	sun.light_color = Color(1.0, 0.88, 0.7)
	sun.shadow_enabled = true
	sun.shadow_blur = 0.6
	sun.directional_shadow_max_distance = 40.0
	sun.light_angular_distance = 0.4
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := ProceduralSkyMaterial.new()
	sky.sky_top_color = Color(0.36, 0.52, 0.78)
	sky.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sky.ground_horizon_color = Color(0.62, 0.6, 0.56)
	sky.ground_bottom_color = Color(0.3, 0.28, 0.25)
	env.sky = Sky.new()
	env.sky.sky_material = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.12
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_color = Color(0.96, 0.86, 0.72)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 0.7
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 2.0
	env.ssil_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 96
	env.ssr_fade_in = 0.3
	env.ssr_fade_out = 4.0
	env.ssr_depth_tolerance = 0.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 1.4
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.72, 0.74)
	env.fog_density = 0.007
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	gi = VoxelGI.new()
	gi.size = gi_box.size
	gi.position = gi_box.get_center()
	gi.subdiv = VoxelGI.SUBDIV_128
	add_child(gi)


## Re-bake bounced light; returns the time taken in ms.
func bake() -> float:
	var t := Time.get_ticks_usec()
	gi.bake()
	return (Time.get_ticks_usec() - t) / 1000.0


## Attach the silhouette ink pass to a camera.
func ink(cam: Camera3D) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2, 2)
	q.mesh = qm
	q.material_override = mats.outline(true)
	q.extra_cull_margin = 16384.0
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(q)
	q.position = Vector3(0, 0, -1)
