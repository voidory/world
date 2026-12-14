// Shared noise for the region's shaders (ground, water, models, sky).
float lk_hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float lk_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(lk_hash(i), lk_hash(i + vec2(1.0, 0.0)), u.x), mix(lk_hash(i + vec2(0.0, 1.0)), lk_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float lk_fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int k = 0; k < 5; k++) { s += a * lk_noise(p); p = p * 2.03 + vec2(17.0, 9.0); a *= 0.5; }
	return s;
}
// Vertex colours are authored in sRGB.
vec3 lk_srgb(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
