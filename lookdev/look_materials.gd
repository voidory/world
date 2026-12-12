class_name LookMaterials
extends RefCounted
## Procedural materials for the look-development scene: every surface is a
## shader (no texture assets), detailed in world space so any box size looks
## right. `style` picks the lighting model: "flat" (plain colours, the
## project's current look), "pbr" (stylised realistic) or "toon" (cel bands,
## coloured shadows, rim light; bounced light from GI stays soft) or "toy"
## (toon colour on tactile materials: clearcoat glints, velvet sheen,
## translucent backlight, clay micro-bump; used with bevelled geometry).

var style := "pbr"
var _cache := {}
## Material -> name, for exporting the scene to other engines.
var names := {}

const COMMON := """
varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int k = 0; k < 5; k++) { s += a * vnoise(p); p *= 2.03; a *= 0.5; }
	return s;
}
// Planar UV in metres, picked by the dominant world normal.
vec2 wuv() {
	vec3 n = abs(wnrm);
	if (n.y > n.x && n.y > n.z) return wpos.xz;
	if (n.x > n.z) return vec2(wpos.z, wpos.y);
	return vec2(wpos.x, wpos.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
"""

const TOON_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(0.0, 0.06, ndl);
	float a = mix(ATTENUATION, smoothstep(0.25, 0.6, ATTENUATION), 0.8);
	float l = band * a;
	DIFFUSE_LIGHT += LIGHT_COLOR * l / PI;
	// A soft second band keeps form on surfaces turned half away.
	DIFFUSE_LIGHT += LIGHT_COLOR * smoothstep(0.35, 0.45, ndl) * a * 0.15 / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float s = smoothstep(0.94, 0.97, dot(NORMAL, h)) * (1.0 - ROUGHNESS) * l;
	SPECULAR_LIGHT += LIGHT_COLOR * s * 0.6;
	float rim = smoothstep(0.7, 0.78, 1.0 - dot(NORMAL, VIEW)) * l;
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * 0.35 / PI;
}
"""

const TOY_LIGHT := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float a = mix(ATTENUATION, smoothstep(0.15, 0.7, ATTENUATION), 0.6);
	float band = smoothstep(-0.02, 0.22, ndl);
	float l = band * a;
	DIFFUSE_LIGHT += LIGHT_COLOR * l / PI;
	// Painted shadows: a little cool colour on the side turned away.
	DIFFUSE_LIGHT += LIGHT_COLOR * vec3(0.35, 0.42, 0.65) * (1.0 - l) * smoothstep(-0.7, 0.2, ndl) * 0.07 / PI;
	vec3 h = normalize(VIEW + LIGHT);
	float nh = max(dot(NORMAL, h), 0.0);
	float gloss = 1.0 - ROUGHNESS;
	float spec = pow(nh, mix(6.0, 140.0, gloss)) * gloss * 0.7;
	spec += smoothstep(0.988, 0.996, nh) * COAT * 2.0;  // the clearcoat glint
	SPECULAR_LIGHT += LIGHT_COLOR * spec * l * mix(vec3(1.0), ALBEDO * 1.6, METALLIC);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * fres * SHEEN * a * 0.6 / PI;            // velvet and felt
	DIFFUSE_LIGHT += LIGHT_COLOR * BACK * clamp(-ndl, 0.0, 1.0) * a / PI;  // light through wax and leaves
}
"""

## Toy material response: clearcoat, sheen, backlight colour, micro-bump.
const TOY := {
	"delft": [1.0, 0.0, Color(0, 0, 0), 0.2], "marble": [0.6, 0.0, Color(0, 0, 0), 0.1],
	"wood": [0.35, 0.0, Color(0, 0, 0), 0.12], "ebony": [0.9, 0.0, Color(0, 0, 0), 0.0],
	"green_paint": [0.6, 0.0, Color(0, 0, 0), 0.4], "cream": [0.4, 0.0, Color(0, 0, 0), 0.5],
	"carpet": [0.0, 1.0, Color(0, 0, 0), 1.0], "leaves": [0.0, 0.4, Color(0.25, 0.4, 0.08), 0.8],
	"wax": [0.3, 0.2, Color(0.9, 0.55, 0.25), 0.2], "plaster": [0.0, 0.0, Color(0, 0, 0), 1.2],
	"brick": [0.0, 0.0, Color(0, 0, 0), 1.0], "brick_buff": [0.0, 0.0, Color(0, 0, 0), 1.0],
	"stone": [0.0, 0.0, Color(0, 0, 0), 0.8], "cobbles": [0.2, 0.0, Color(0, 0, 0), 0.8],
	"planks": [0.25, 0.0, Color(0, 0, 0), 0.15], "brass": [0.6, 0.0, Color(0, 0, 0), 0.0],
	"gilt": [0.5, 0.0, Color(0, 0, 0), 0.3], "canvas": [0.6, 0.0, Color(0, 0, 0), 0.5],
	"bark": [0.0, 0.0, Color(0, 0, 0), 1.0], "dark": [0.0, 0.0, Color(0, 0, 0), 0.0],
}

const BUMP := """
	if (BUMP_K > 0.0) {
		vec2 bp = wuv() * 55.0;
		float b0 = fbm(bp);
		vec2 g = vec2(fbm(bp + vec2(0.07, 0.0)) - b0, fbm(bp + vec2(0.0, 0.07)) - b0);
		NORMAL = normalize(NORMAL + vec3(g, 0.0) * BUMP_K * 2.5);
	}
"""

## Fragment bodies: set ALBEDO, ROUGHNESS, METALLIC (and maybe EMISSION/ALPHA).
const BODIES := {
	"plaster": """
	vec2 p = wuv();
	vec3 c = vec3(0.93, 0.91, 0.86);
	c *= 0.92 + 0.1 * fbm(p * 1.3);
	c *= 0.97 + 0.04 * hash(floor(p * 220.0));
	float grime = smoothstep(0.6, 0.0, wpos.y) * 0.08;
	ALBEDO = c * (1.0 - grime);
	ROUGHNESS = 0.92;
""",
	"delft": """
	vec2 p = wuv() / 0.13;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float grout = step(0.035, f.x) * step(0.035, f.y) * step(f.x, 0.965) * step(f.y, 0.965);
	vec3 glaze = vec3(0.95, 0.95, 0.91) * (0.96 + 0.05 * hash(cell));
	vec3 blue = vec3(0.16, 0.26, 0.58);
	float r = length(f - 0.5);
	float motif = smoothstep(0.03, 0.015, abs(r - 0.2));
	motif = max(motif, smoothstep(0.08, 0.06, r) * (0.5 + 0.5 * step(0.5, hash(cell + 3.0))));
	vec2 k = min(f, 1.0 - f);
	motif = max(motif, smoothstep(0.03, 0.015, abs(length(k) - 0.11)));
	vec3 c = mix(glaze, blue, motif * (0.85 + 0.15 * fbm(p * 8.0)));
	ALBEDO = mix(vec3(0.72, 0.7, 0.65), c, grout);
	ROUGHNESS = mix(0.8, 0.12, grout);
""",
	"marble": """
	vec2 p = wuv();
	vec2 r = vec2(p.x + p.y, p.y - p.x) * 0.7071 / 0.45;
	vec2 cell = floor(r);
	float dark = mod(cell.x + cell.y, 2.0);
	vec2 f = fract(r);
	float joint = step(0.012, f.x) * step(0.012, f.y);
	float vein = abs(sin((r.x * 0.7 + r.y * 0.3 + fbm(r * 2.5 + cell * 7.0) * 2.4) * 5.0));
	vein = smoothstep(0.08, 0.0, vein);
	vec3 white = vec3(0.9, 0.89, 0.86) * (0.95 + 0.05 * fbm(r * 6.0));
	vec3 black = vec3(0.07, 0.07, 0.08);
	vec3 c = mix(white - vein * 0.25, black + vein * 0.12, dark);
	ALBEDO = c * mix(0.5, 1.0, joint);
	ROUGHNESS = mix(0.22, 0.12, dark);
""",
	"wood": """
	vec2 p = wuv();
	float g = fbm(vec2(p.x * 1.2, p.y * 28.0)) + 0.3 * fbm(vec2(p.y * 1.2, p.x * 28.0));
	vec3 c = vec3(0.2, 0.11, 0.06) * (0.75 + 0.45 * g);
	ALBEDO = c;
	ROUGHNESS = 0.55;
""",
	"planks": """
	vec2 p = wuv();
	float row = floor(p.y / 0.24);
	float g = fbm(vec2(p.x * 1.5 + row * 13.0, p.y * 30.0));
	vec3 c = vec3(0.42, 0.28, 0.16) * (0.8 + 0.35 * g) * (0.9 + 0.15 * hash(vec2(row, 1.0)));
	float seam = step(0.02, fract(p.y / 0.24));
	ALBEDO = c * mix(0.55, 1.0, seam);
	ROUGHNESS = 0.7;
""",
	"brick": """
	vec2 p = wuv() / vec2(0.22, 0.062);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float m = step(0.04, f.x) * step(f.x, 0.97) * step(0.14, f.y) * step(f.y, 0.94);
	vec3 a = vec3(0.56, 0.21, 0.12);
	vec3 b = vec3(0.38, 0.14, 0.09);
	vec3 c = mix(a, b, hash(cell)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
	c = mix(c, vec3(0.3, 0.27, 0.25), step(0.93, hash(cell + 9.0)) * 0.5);
	ALBEDO = mix(vec3(0.72, 0.69, 0.62), c, m);
	ROUGHNESS = 0.88;
""",
	"brick_buff": """
	vec2 p = wuv() / vec2(0.22, 0.062);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float m = step(0.04, f.x) * step(f.x, 0.97) * step(0.14, f.y) * step(f.y, 0.94);
	vec3 c = mix(vec3(0.66, 0.5, 0.3), vec3(0.52, 0.38, 0.22), hash(cell)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
	ALBEDO = mix(vec3(0.75, 0.72, 0.66), c, m);
	ROUGHNESS = 0.88;
""",
	"stone": """
	vec2 p = wuv();
	ALBEDO = vec3(0.74, 0.72, 0.66) * (0.85 + 0.2 * fbm(p * 4.0));
	ROUGHNESS = 0.8;
""",
	"cobbles": """
	vec2 p = wuv() / 0.2;
	float row = floor(p.y);
	p.x += hash(vec2(row, 4.0)) * 0.8;
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float d = length(f * vec2(1.0, 1.25));
	float s = smoothstep(0.5, 0.36, d);
	vec3 c = mix(vec3(0.42, 0.4, 0.37), vec3(0.3, 0.28, 0.26), hash(cell)) * (0.85 + 0.25 * fbm(wuv() * 12.0));
	ALBEDO = mix(vec3(0.2, 0.18, 0.15), c, s);
	ROUGHNESS = mix(0.95, 0.6, s);
""",
	"carpet": """
	vec2 uv = UV;
	float b = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	vec3 red = vec3(0.5, 0.07, 0.05);
	vec3 navy = vec3(0.08, 0.1, 0.25);
	vec3 gold = vec3(0.75, 0.55, 0.2);
	vec2 q = abs(fract(uv * vec2(5.0, 3.0)) - 0.5);
	float dia = step(q.x + q.y, 0.32) - step(q.x + q.y, 0.22);
	vec3 c = mix(red, gold, dia * 0.8);
	c = mix(c, navy, step(b, 0.09));
	c = mix(c, gold, step(abs(b - 0.1), 0.008));
	ALBEDO = c * (0.85 + 0.2 * hash(floor(uv * 300.0)));
	ROUGHNESS = 1.0;
""",
	"canvas": """
	vec2 uv = UV;
	float hz = 0.62 + 0.04 * sin(uv.x * 7.0);
	vec3 sky = mix(vec3(0.33, 0.42, 0.5), vec3(0.8, 0.78, 0.68), smoothstep(0.0, hz, uv.y));
	float cloud = smoothstep(0.5, 0.8, fbm(uv * vec2(4.0, 7.0)));
	sky = mix(sky, vec3(0.9, 0.88, 0.8), cloud * 0.7);
	vec3 land = vec3(0.22, 0.2, 0.12) * (0.7 + 0.5 * fbm(uv * 12.0));
	vec3 c = uv.y < hz ? sky : land;
	ALBEDO = c * 0.85;
	ROUGHNESS = 0.6;
""",
	"gilt": """
	ALBEDO = vec3(0.7, 0.52, 0.22) * (0.8 + 0.3 * fbm(wuv() * 40.0));
	METALLIC = 1.0;
	ROUGHNESS = 0.35;
""",
	"brass": """
	ALBEDO = vec3(0.8, 0.62, 0.3);
	METALLIC = 1.0;
	ROUGHNESS = 0.25;
""",
	"ebony": """
	ALBEDO = vec3(0.04, 0.03, 0.025);
	ROUGHNESS = 0.3;
""",
	"cream": """
	ALBEDO = vec3(0.86, 0.82, 0.72);
	ROUGHNESS = 0.6;
""",
	"green_paint": """
	ALBEDO = vec3(0.08, 0.2, 0.15) * (0.9 + 0.15 * fbm(wuv() * 6.0));
	ROUGHNESS = 0.5;
""",
	"wax": """
	ALBEDO = vec3(0.95, 0.92, 0.82);
	ROUGHNESS = 0.4;
	SSS_STRENGTH = 0.5;
""",
	"leaves": """
	vec2 p = wuv();
	ALBEDO = mix(vec3(0.18, 0.32, 0.12), vec3(0.32, 0.48, 0.16), fbm(p * 3.0 + wpos.y));
	ROUGHNESS = 0.9;
""",
	"bark": """
	ALBEDO = vec3(0.24, 0.2, 0.16) * (0.7 + 0.4 * fbm(vec2(wpos.x * 30.0, wpos.y * 3.0)));
	ROUGHNESS = 0.95;
""",
	"dark": """
	ALBEDO = vec3(0.02);
	ROUGHNESS = 1.0;
""",
}

## Plain colours for the "flat" style (one colour per material).
const FLAT := {
	"plaster": Color(0.9, 0.88, 0.82), "delft": Color(0.8, 0.82, 0.88), "marble": Color(0.6, 0.6, 0.6),
	"wood": Color(0.25, 0.15, 0.08), "planks": Color(0.45, 0.3, 0.18), "brick": Color(0.5, 0.2, 0.12),
	"brick_buff": Color(0.6, 0.45, 0.28), "stone": Color(0.7, 0.7, 0.65), "cobbles": Color(0.38, 0.36, 0.33),
	"carpet": Color(0.5, 0.1, 0.06), "canvas": Color(0.5, 0.5, 0.4), "gilt": Color(0.7, 0.55, 0.25),
	"brass": Color(0.8, 0.62, 0.3), "ebony": Color(0.05, 0.04, 0.03), "cream": Color(0.86, 0.82, 0.72),
	"green_paint": Color(0.08, 0.2, 0.15), "wax": Color(0.95, 0.92, 0.82), "leaves": Color(0.25, 0.4, 0.15),
	"bark": Color(0.24, 0.2, 0.16), "dark": Color(0.02, 0.02, 0.02),
}


func get_mat(name: String) -> Material:
	if _cache.has(name):
		return _cache[name]
	var m: Material
	if style == "flat":
		var s := StandardMaterial3D.new()
		s.albedo_color = FLAT[name]
		s.roughness = 0.8
		m = s
	else:
		var sh := Shader.new()
		var modes := "render_mode cull_back;\n"
		if style == "toy":
			var t: Array = TOY.get(name, [0.0, 0.0, Color(0, 0, 0), 0.0])
			var b: Color = t[2]
			var consts := "const float COAT = %.3f;\nconst float SHEEN = %.3f;\nconst vec3 BACK = vec3(%.3f, %.3f, %.3f);\nconst float BUMP_K = %.3f;\n" % [t[0], t[1], b.r, b.g, b.b, t[3]]
			sh.code = "shader_type spatial;\n" + modes + consts + COMMON + "void fragment() {" + BODIES[name] + BUMP + "}\n" + TOY_LIGHT
		else:
			sh.code = "shader_type spatial;\n" + modes + COMMON + "void fragment() {" + BODIES[name] + "}\n" + (TOON_LIGHT if style == "toon" else "")
		var sm := ShaderMaterial.new()
		sm.shader = sh
		m = sm
	_cache[name] = m
	names[m] = name
	return m


func glass() -> Material:
	if _cache.has("glass"):
		return _cache["glass"]
	var sh := Shader.new()
	var lead := """
	vec2 p = UV * vec2(4.0, 6.0);
	vec2 f = fract(p);
	float l = step(0.06, f.x) * step(f.x, 0.94) * step(0.06, f.y) * step(f.y, 0.94);
	ALBEDO = mix(vec3(0.08), vec3(0.75, 0.82, 0.78), l);
	ALPHA = mix(1.0, 0.18, l);
	ROUGHNESS = mix(0.6, 0.05, l);
	METALLIC = 0.0;
"""
	if style == "flat":
		lead = "ALBEDO = vec3(0.75, 0.82, 0.78); ALPHA = 0.25; ROUGHNESS = 0.1;"
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_opaque;\n" + COMMON + "void fragment() {" + lead + "}\n"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_cache["glass"] = sm
	names[sm] = "glass"
	return sm


func water() -> Material:
	var s := StandardMaterial3D.new()
	s.albedo_color = Color(0.04, 0.08, 0.07)
	s.roughness = 0.04 if style != "flat" else 0.6
	s.metallic_specular = 0.6
	names[s] = "water"
	return s


func flame() -> Material:
	var s := StandardMaterial3D.new()
	s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.albedo_color = Color(1.0, 0.75, 0.35)
	s.emission_enabled = true
	s.emission = Color(1.0, 0.6, 0.2)
	s.emission_energy_multiplier = 6.0
	names[s] = "flame"
	return s


## Full-screen edge pass: dark ink lines where depth or normals jump. (A
## CompositorEffect would be the production version; this is the quick one.)
func outline(silhouette_only := false) -> Material:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec3 ink = vec3(0.13, 0.09, 0.08);
uniform float normal_edges = 1.0;
uniform float strength = 0.9;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float lin(vec2 uv, mat4 inv) {
	float d = texture(depth_tex, uv).r;
	vec4 v = inv * vec4(uv * 2.0 - 1.0, d, 1.0);
	return -v.z / v.w;
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float d0 = lin(SCREEN_UV, INV_PROJECTION_MATRIX);
	vec3 n0 = texture(normal_tex, SCREEN_UV).xyz * 2.0 - 1.0;
	float edge = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 o = vec2(i == 0 ? 1.0 : (i == 1 ? -1.0 : 0.0), i == 2 ? 1.0 : (i == 3 ? -1.0 : 0.0)) * px * 1.2;
		float d = lin(SCREEN_UV + o, INV_PROJECTION_MATRIX);
		vec3 n = texture(normal_tex, SCREEN_UV + o).xyz * 2.0 - 1.0;
		edge = max(edge, smoothstep(0.03, 0.06, abs(d - d0) / max(d0, 0.1)));
		edge = max(edge, smoothstep(0.75, 0.55, dot(n, n0)) * normal_edges);
	}
	edge *= smoothstep(60.0, 20.0, d0);
	// Blend only the ink over the frame, so glass and other transparent
	// surfaces drawn after the screen copy survive.
	ALBEDO = ink;
	ALPHA = edge * strength;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	if silhouette_only:
		sm.set_shader_parameter("normal_edges", 0.0)
		sm.set_shader_parameter("strength", 0.6)
		sm.set_shader_parameter("ink", Vector3(0.2, 0.12, 0.08))
	return sm


## A box with rounded edges and corners (radius r), so edges catch highlights
## like turned or sanded wood instead of reading as CG. Edge vertices are
## spaced by equal angle; normals are exact.
static func rounded_box(size: Vector3, r: float, seg := 3) -> ArrayMesh:
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.8)
	var inner := h - Vector3(r, r, r)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for axis in 3:
		for sgn in [-1.0, 1.0]:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			var cu := _coords(inner[u], r, seg)
			var cv := _coords(inner[v], r, seg)
			var face_n := Vector3.ZERO
			face_n[axis] = sgn
			var base := verts.size()
			for j in cv.size():
				for i in cu.size():
					var p := Vector3.ZERO
					p[axis] = sgn * h[axis]
					p[u] = cu[i]
					p[v] = cv[j]
					var q := p.clamp(-inner, inner)
					var d := p - q
					var n := face_n if d.length() < 0.000001 else d.normalized()
					verts.append(q + n * r if d.length() >= 0.000001 else p)
					norms.append(n)
					uvs.append(Vector2((cu[i] + h[u]) / size[u], (cv[j] + h[v]) / size[v]))
			var w := cu.size()
			for j in cv.size() - 1:
				for i in w - 1:
					var a := base + j * w + i
					var b := a + 1
					var c := a + w
					var e := c + 1
					# Godot's front faces wind clockwise seen from outside.
					if (verts[b] - verts[a]).cross(verts[c] - verts[a]).dot(face_n) > 0.0:
						idx.append_array([a, c, b, b, c, e])
					else:
						idx.append_array([a, b, c, b, e, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Grid coordinates along one face axis: flat between -inner and inner, and
## seg steps of equal angle over each rounded band.
static func _coords(inner: float, r: float, seg: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for k in range(seg, -1, -1):
		out.append(-(inner + r * tan(PI * 0.25 * k / seg)))
	for k in range(0, seg + 1):
		out.append(inner + r * tan(PI * 0.25 * k / seg))
	return out
