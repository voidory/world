shader_type spatial;
render_mode cull_back;
// The near ground (1 m chunks): its colour comes from the vertices (cover,
// parcel, edits); in the toy and painterly looks, clumps and grain break
// it up, fading out where they'd get finer than a few pixels.
#include "res://assets/shaders/look_noise.gdshaderinc"
#include "res://assets/shaders/look_light.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 c = lk_srgb(COLOR.rgb);
	if (look_style != 0) {
		float fw = length(fwidth(wpos.xz));
		float clump = lk_fbm(wpos.xz * 0.28) - 0.5;
		float fine = lk_noise(wpos.xz * 2.3) - 0.5;
		float k = 1.0 - smoothstep(0.5, 2.5, fw);
		float kf = 1.0 - smoothstep(0.08, 0.4, fw);
		vec3 lush = c * vec3(0.8, 0.97, 0.86);
		vec3 dry = c * vec3(1.18, 1.12, 0.86);
		c = mix(c, clump > 0.0 ? dry : lush, min(abs(clump) * 1.6, 1.0) * k);
		c *= 1.0 + fine * 0.22 * kf;
	}
	if (look_style == 2) {
		// Toward the painters' olive and umber: less chroma, darker greens.
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, l * vec3(1.0, 0.98, 0.66), 0.4) * vec3(0.66, 0.7, 0.62);
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
