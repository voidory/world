shader_type spatial;
render_mode cull_disabled;
// Ditches, channels and lakes: dark peat water that mirrors the sky at a
// glancing angle (the sky's reflection does that, through Fresnel), with a
// slow ripple. In a frost (season.z) it freezes, unless the vertex colour
// says it stays open (the sea): grey ice, scored by skates, under snow
// when there's snow.
#include "res://assets/shaders/look_noise.gdshaderinc"
#include "res://assets/shaders/look_light.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (look_style == 0) {
		ALBEDO = vec3(0.033, 0.133, 0.214);
		ROUGHNESS = 0.08;
		METALLIC = 0.25;
	} else {
		vec2 p = wpos.xz * vec2(0.22, 0.5) + vec2(TIME * 0.04, TIME * 0.02);
		float e = 0.15;
		float n0 = lk_fbm(p);
		float nx = lk_fbm(p + vec2(e, 0.0)) - n0;
		float nz = lk_fbm(p + vec2(0.0, e)) - n0;
		float fw = length(fwidth(wpos.xz));
		float k = (look_style == 1 ? 0.1 : 0.06) * (1.0 - smoothstep(0.5, 4.0, fw));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(-nx * k / e, 0.0, -nz * k / e, 0.0)).xyz);
		ALBEDO = look_style == 1 ? vec3(0.02, 0.06, 0.07) : vec3(0.025, 0.03, 0.022);
		ROUGHNESS = 0.03;
		METALLIC = 0.0;
		SPECULAR = 0.6;
	}
	float ice = season.z * COLOR.r;
	if (ice > 0.001) {
		float n = lk_fbm(wpos.xz * 0.15);
		vec3 col = mix(vec3(0.08, 0.1, 0.12), vec3(0.2, 0.23, 0.26), n);
		// Skate marks: long, faint, crossing arcs.
		float sc = lk_noise(vec2(wpos.x * 0.08 + wpos.z * 0.9, wpos.z * 0.08)) ;
		col *= 1.0 + smoothstep(0.48, 0.5, sc) * smoothstep(0.52, 0.5, sc) * 0.25;
		// Thin ice first, at the edges of the freeze, darker.
		col = mix(ALBEDO, col, smoothstep(0.0, 0.6, ice));
		// Snow lies thin on ice, blown into drifts and swept by skaters.
		float snow = season.y * 0.7 * smoothstep(0.5, 0.75, lk_fbm(wpos.xz * 0.12 + 3.0));
		col = mix(col, vec3(0.54, 0.56, 0.6), snow);
		ALBEDO = col;
		NORMAL = mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, ice);
		ROUGHNESS = mix(ROUGHNESS, mix(0.12, 0.9, snow), ice);
		SPECULAR = mix(SPECULAR, 0.5, ice);
	}
}
