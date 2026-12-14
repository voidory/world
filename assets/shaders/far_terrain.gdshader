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
uniform float drop = 0.0;
// The ring past the map's edges: cut away over the map itself.
uniform bool outer = false;

varying vec3 world_pos;

float height_at(vec2 xz) {
	return textureLod(heightmap, xz / world_size, 0.0).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = height_at(w.xz);
	float near = 1.0 - smoothstep(hole_radius, hole_radius * 1.5, distance(w.xz, focus.xz));
	VERTEX.y = h - drop - 0.8 * near;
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
	if (outer && all(greaterThan(world_pos.xz, vec2(8.0))) && all(lessThan(world_pos.xz, world_size - 8.0))) {
		discard;
	}
	ALBEDO = texture(colormap, world_pos.xz / world_size).rgb;
	ROUGHNESS = 0.95;
}
