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
	// The grass through the year (RegionSeason): fields and verges, not
	// paving or tracks.
	float grassy = smoothstep(0.84, 0.9, COLOR.a);
	c *= mix(vec3(1.0), season_grass, grassy);
	// Winter grass stays green in Holland's pastures, but dull.
	c = mix(c, vec3(dot(c, vec3(0.3, 0.55, 0.15))) * vec3(1.05, 1.0, 0.85), season.x * 0.45 * grassy);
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
		float surf = COLOR.a;
		if (surf < 0.62) {
			// Paved: brick pavers (klinkers) in stretcher bond, 20 x 10 cm,
			// each a shade between red, brown and purple-grey, sand joints.
			vec2 b = wpos.xz / vec2(0.2, 0.1);
			b.x += mod(floor(b.y), 2.0) * 0.5;
			vec2 f = fract(b);
			vec2 fwb = fwidth(b);
			float joint = 1.0 - smoothstep(0.0, max(fwb.x, 1e-4) * 1.5, min(f.x, 1.0 - f.x) - 0.04) * smoothstep(0.0, max(fwb.y, 1e-4) * 1.5, min(f.y, 1.0 - f.y) - 0.06);
			float h = lk_hash(floor(b));
			vec3 paver = mix(vec3(0.32, 0.14, 0.1), vec3(0.24, 0.2, 0.2), h) * (0.85 + 0.3 * lk_hash(floor(b) + 7.0));
			float pk = 1.0 - smoothstep(0.03, 0.08, length(fwb) * 0.1);
			vec3 paved = mix(paver, vec3(0.45, 0.4, 0.32), joint * 0.6);
			c = mix(c, mix(c * 0.8, paved, pk), 0.85);
			c *= mix(1.0, 0.8, smoothstep(0.62, 0.8, lk_fbm(wpos.xz * 0.2 + 2.0)) * k);
		} else if (surf < 0.87) {
			// Roads, tracks and yards: pebbles and darker wet patches.
			vec2 cell = floor(wpos.xz / 0.12);
			float h = lk_hash(cell);
			vec2 f = fract(wpos.xz / 0.12) - 0.5;
			float peb = (h > 0.85 ? 1.0 : 0.0) * smoothstep(0.3, 0.18, length(f));
			c = mix(c, c * 1.3 + vec3(0.02), peb * kf * 0.45);
			c *= mix(1.0, 0.75, smoothstep(0.62, 0.8, lk_fbm(wpos.xz * 0.15 + 5.0)) * k);
		} else {
			// In the grass: small dark leaves (clover, plantain) and the
			// odd browner patch.
			float leaf = smoothstep(0.76, 0.86, lk_noise(wpos.xz * 18.0));
			c *= 1.0 - leaf * 0.14 * kf;
			float dead = smoothstep(0.7, 0.85, lk_fbm(wpos.xz * 0.5 + 9.0));
			c = mix(c, c * vec3(1.15, 1.0, 0.75), dead * 0.4 * k);
		}
	}
	if (look_style == 2) {
		// Toward the painters' olive and umber: less chroma, darker greens.
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, l * vec3(0.95, 1.0, 0.72), 0.3) * vec3(0.62, 0.7, 0.58);
	}
	if (season.y > 0.001) {
		// Snow: thinner and trodden on streets and tracks.
		float lie = lk_snow(1.0, wpos.xz) * mix(0.55, 1.0, smoothstep(0.84, 0.9, COLOR.a));
		// Thin snow, the grass showing through in patches and tussocks.
		lie *= smoothstep(0.38, 0.62, lk_fbm(wpos.xz * 0.35) + 0.12 * season.y) * (0.75 + 0.25 * lk_noise(wpos.xz * 3.0));
		c = mix(c, vec3(0.56, 0.58, 0.62), lie);
	}
	ALBEDO = c;
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
