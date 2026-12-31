shader_type spatial;
render_mode cull_back, specular_disabled;
#include "res://assets/shaders/look_light.gdshaderinc"
// The whole region seen from afar: a flat grid lifted by a height texture
// (16 m cells) and coloured from a cover texture. Near the player, where the
// 1 m chunks are, it is cut away (and sunk a little at the cut, so the two
// never fight).

uniform sampler2D heightmap : filter_linear, repeat_disable;
uniform sampler2D colormap : source_color, filter_linear, repeat_disable;
uniform vec2 world_size = vec2(16000.0, 16000.0);
uniform vec3 focus = vec3(0.0);
uniform float hole_radius = 250.0;
// How far a tile's skirt (UV2.x = 1) hangs below its edge, to hide cracks
// between tiles drawn at different detail.
uniform float skirt = 6.0;

varying vec3 world_pos;

float height_at(vec2 xz) {
	return textureLod(heightmap, xz / world_size, 0.0).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height_at(w.xz);
	float near = 1.0 - smoothstep(hole_radius, hole_radius * 1.5, distance(w.xz, focus.xz));
	VERTEX.y = h - 0.8 * near - skirt * UV2.x;
	float e = 24.0;
	float dx = height_at(w.xz + vec2(e, 0.0)) - height_at(w.xz - vec2(e, 0.0));
	float dz = height_at(w.xz + vec2(0.0, e)) - height_at(w.xz - vec2(0.0, e));
	NORMAL = normalize(vec3(-dx, 2.0 * e, -dz));
	world_pos = vec3(w.x, h, w.z);
}

void fragment() {
	if (distance(world_pos.xz, focus.xz) < hole_radius) {
		discard;
	}
	vec3 c = texture(colormap, world_pos.xz / world_size).rgb;
	// The year: green ground takes the grass's tint; snow lies on all but
	// the water (dark and blue).
	float green = smoothstep(0.0, 0.05, c.g - max(c.r, c.b));
	c *= mix(vec3(1.0), season_grass, green);
	float wet = smoothstep(0.02, 0.0, c.r - c.b);
	c = mix(c, vec3(0.56, 0.58, 0.62), season.y * 0.85 * (1.0 - wet));
	ALBEDO = c;
	ROUGHNESS = 0.95;
}
