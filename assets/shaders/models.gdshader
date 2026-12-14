shader_type spatial;
render_mode cull_back;
// The region's buildings, trees and pieces (vertex-coloured): in the toy and
// painterly looks, a faint mottle so a painted wall or a thatched roof isn't
// one flat colour.
#include "res://assets/shaders/look_noise.gdshaderinc"
#include "res://assets/shaders/look_light.gdshaderinc"

varying vec3 wpos;

float aband_(float x, float lo, float hi, float w) {
	w = max(w, 1e-4);
	return clamp((x - lo) / w + 0.5, 0.0, 1.0) * clamp((hi - x) / w + 0.5, 0.0, 1.0);
}
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 c = lk_srgb(COLOR.rgb);
	if (look_style != 0) {
		vec3 n = abs(wnrm);
		vec2 uv = n.y > max(n.x, n.z) ? wpos.xz : (n.x > n.z ? wpos.zy : wpos.xy);
		float fw = length(fwidth(uv));
		float m = lk_fbm(uv * 1.7) - 0.5;
		c *= 1.0 + m * 0.2 * (1.0 - smoothstep(0.1, 0.6, fw));
		float kind = COLOR.a;
		float near = 1.0 - smoothstep(0.02, 0.06, fw);
		if (kind > 0.6 && kind < 0.9 && n.y < 0.7) {
			// Brick: 0.21 x 0.07 m in running bond, lime mortar, each brick a
			// shade of its own.
			vec2 b = vec2(uv.x / 0.23, uv.y / 0.075);
			float row = floor(b.y);
			b.x += mod(row, 2.0) * 0.5;
			vec2 f = fract(b);
			float mortar = 1.0 - aband_(f.x, 0.06, 1.0, fwidth(b.x)) * aband_(f.y, 0.12, 1.0, fwidth(b.y));
			float tone = lk_hash(floor(b) + 3.0) - 0.5;
			vec3 brick = c * (1.0 + tone * 0.22);
			c = mix(c, mix(brick, vec3(0.55, 0.52, 0.46), mortar * 0.75), near);
		} else if (kind > 0.4 && kind < 0.6) {
			// Thatch: reed strands running down the slope, darker in streaks
			// and weathered in patches.
			vec2 down = length(wnrm.xz) > 0.01 ? normalize(wnrm.xz) : vec2(1.0, 0.0);
			float across = dot(wpos.xz, vec2(-down.y, down.x));
			float along = dot(wpos.xz, down) + wpos.y;
			float strand = lk_noise(vec2(across * 28.0, along * 1.2));
			float near_t = 1.0 - smoothstep(0.01, 0.05, fw);
			c *= 1.0 + (strand - 0.5) * 0.35 * near_t;
			float weather = smoothstep(0.45, 0.75, lk_fbm(wpos.xz * 0.35 + wpos.y));
			c = mix(c, c * vec3(0.72, 0.74, 0.7), weather * 0.6);
		} else if (kind > 0.15 && kind < 0.4 && n.y < 0.7) {
			// Boards: lapped horizontally, 22 cm, a shadow under each lap.
			float v = uv.y / 0.22;
			float lap = smoothstep(0.0, 0.12, fract(v));
			float grain = lk_noise(vec2(uv.x * 2.0, v * 8.0)) - 0.5;
			c *= mix(1.0, mix(0.6, 1.0, lap) * (1.0 + grain * 0.15), near);
		}
	}
	if (look_style == 2) {
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, l * vec3(1.05, 0.97, 0.82), 0.3) * 0.8;
	}
	ALBEDO = c;
	ROUGHNESS = 0.85;
	SPECULAR = 0.3;
}
