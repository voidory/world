shader_type sky;
// A Holland sky: a gradient to a hazy horizon and cumulus drawn on a plane
// overhead, lit on the sun's side. Parameters per look set by RegionLook.
#include "res://assets/shaders/look_noise.gdshaderinc"

uniform vec3 top_color : source_color = vec3(0.36, 0.53, 0.78);
uniform vec3 horizon_color : source_color = vec3(0.76, 0.82, 0.88);
uniform vec3 ground_color : source_color = vec3(0.5, 0.55, 0.5);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_shade : source_color = vec3(0.6, 0.64, 0.72);
uniform float coverage = 0.5;
uniform float softness = 0.18;
uniform float clouds = 1.0;
uniform float sun_size = 0.99993;
uniform float sun_glow = 0.6;
// 0 by day, 1 by night (RegionDay): stars where the clouds are thin.
uniform float night = 0.0;

void sky() {
	vec3 d = EYEDIR;
	float hy = d.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(hy, 0.0, 1.0), 0.55));
	if (hy < 0.0) {
		col = mix(horizon_color, ground_color, smoothstep(0.0, 0.2, -hy));
	}
	if (night > 0.0 && hy > 0.0) {
		vec2 sp = d.xz / (hy + 0.25) * 180.0;
		float star = step(0.9965, lk_hash(floor(sp))) * (1.0 - smoothstep(0.0, 0.35, length(fract(sp) - 0.5)));
		col += vec3(0.85, 0.88, 1.0) * star * night * smoothstep(0.02, 0.25, hy);
	}
	vec3 sd = LIGHT0_DIRECTION;
	float sdot = dot(d, sd);
	col += LIGHT0_COLOR * sun_glow * 0.15 * pow(max(sdot, 0.0), 8.0);
	if (hy > 0.0 && clouds > 0.0) {
		vec2 uv = d.xz / (hy + 0.12) * 0.42;
		float n = lk_fbm(uv);
		float shape = smoothstep(coverage, coverage + softness, n + 0.08 * lk_noise(uv * 6.0));
		float n2 = lk_fbm(uv + sd.xz * 0.12);
		float lit = clamp(0.55 + (n - n2) * 5.0, 0.0, 1.0);
		float under = smoothstep(coverage + softness * 2.5, coverage, n);
		vec3 cc = mix(cloud_shade, cloud_lit, lit * mix(0.6, 1.0, under));
		float fade = smoothstep(0.0, 0.18, hy);
		col = mix(col, mix(horizon_color, cc, 0.5 + 0.5 * fade), shape * clouds * smoothstep(0.0, 0.05, hy));
	}
	col += LIGHT0_COLOR * 2.0 * smoothstep(sun_size - 0.00004, sun_size, sdot);
	COLOR = col;
}
