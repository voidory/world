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
// Wear on rounded edges (rounded boxes mark their bevels in vertex colour),
// broken up by noise so it reads as handling, not as a stripe.
#define WEAR_EDGE (smoothstep(0.3, 0.9, wear_v) * smoothstep(0.35, 0.65, fbm(wpos.xz * 9.0 + wpos.y * 7.0)) * WEAR_K)
// Antialiased band lo..hi of a 0..1 cell coordinate x, filter width w.
float aband(float x, float lo, float hi, float w) {
	w = max(w, 1e-4);
	return clamp((x - lo) / w + 0.5, 0.0, 1.0) * clamp((hi - x) / w + 0.5, 0.0, 1.0);
}
// 0 when a pattern cell spans many pixels, 1 when it shrinks to a few: fade
// the pattern to its average colour there instead of letting it shimmer.
float pfade(vec2 w) { return smoothstep(0.1, 0.4, max(w.x, w.y)); }
// A small random tilt of a tile's surface (as laid by hand), world space.
vec3 tiltn(vec2 cell, float k) {
	vec3 a = abs(wnrm.y) > 0.7 ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec3 t1 = normalize(cross(wnrm, a));
	vec3 t2 = cross(wnrm, t1);
	return (t1 * (hash(cell + 5.0) - 0.5) + t2 * (hash(cell + 8.0) - 0.5)) * k;
}
// Planar UV in metres, picked by the dominant world normal.
vec2 wuv() {
	vec3 n = abs(wnrm);
	if (n.y > n.x && n.y > n.z) return wpos.xz;
	if (n.x > n.z) return vec2(wpos.z, wpos.y);
	return vec2(wpos.x, wpos.y);
}
varying float wear_v;
void vertex() {
	wear_v = 1.0 - COLOR.r;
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
	"wood": [0.35, 0.0, Color(0, 0, 0), 0.12], "ebony": [0.45, 0.0, Color(0, 0, 0), 0.0],
	"green_paint": [0.6, 0.0, Color(0, 0, 0), 0.4], "cream": [0.4, 0.0, Color(0, 0, 0), 0.5],
	"carpet": [0.0, 1.0, Color(0, 0, 0), 1.0], "leaves": [0.0, 0.4, Color(0.25, 0.4, 0.08), 0.8],
	"wax": [0.3, 0.2, Color(0.9, 0.55, 0.25), 0.2], "plaster": [0.0, 0.0, Color(0, 0, 0), 1.2],
	"brick": [0.0, 0.0, Color(0, 0, 0), 1.0], "brick_buff": [0.0, 0.0, Color(0, 0, 0), 1.0],
	"stone": [0.0, 0.0, Color(0, 0, 0), 0.8], "cobbles": [0.2, 0.0, Color(0, 0, 0), 0.8],
	"planks": [0.25, 0.0, Color(0, 0, 0), 0.15], "brass": [0.6, 0.0, Color(0, 0, 0), 0.0],
	"gilt": [0.5, 0.0, Color(0, 0, 0), 0.3], "canvas": [0.6, 0.0, Color(0, 0, 0), 0.5],
	"bark": [0.0, 0.0, Color(0, 0, 0), 1.0], "dark": [0.0, 0.0, Color(0, 0, 0), 0.0],
	"oak": [0.18, 0.0, Color(0, 0, 0), 0.12], "walnut": [0.6, 0.0, Color(0, 0, 0), 0.05],
	"leather": [0.4, 0.15, Color(0, 0, 0), 0.5], "porcelain": [1.0, 0.0, Color(0.05, 0.05, 0.06), 0.0],
	"pewter": [0.3, 0.0, Color(0, 0, 0), 0.1], "lemon": [0.6, 0.1, Color(0.4, 0.3, 0.02), 0.6],
	"pith": [0.0, 0.2, Color(0.3, 0.28, 0.2), 0.3], "earthen": [0.9, 0.0, Color(0, 0, 0), 0.2],
	"tiles_red": [0.15, 0.0, Color(0, 0, 0), 0.5], "delft_fig": [1.0, 0.0, Color(0, 0, 0), 0.2],
	"map": [0.0, 0.1, Color(0.15, 0.12, 0.08), 0.3], "canvas_sea": [0.6, 0.0, Color(0, 0, 0), 0.5],
	"canvas_still": [0.6, 0.0, Color(0, 0, 0), 0.5], "canvas_portrait": [0.6, 0.0, Color(0, 0, 0), 0.5],
	"velvet": [0.0, 1.2, Color(0, 0, 0), 0.6], "serge_green": [0.0, 0.6, Color(0.05, 0.12, 0.06), 0.8],
	"serge_red": [0.0, 0.7, Color(0.15, 0.03, 0.02), 0.8], "linen": [0.0, 0.4, Color(0.3, 0.3, 0.27), 0.5],
	"iron": [0.0, 0.0, Color(0, 0, 0), 0.6], "fireback": [0.0, 0.0, Color(0, 0, 0), 1.0],
	"mirror": [0.0, 0.0, Color(0, 0, 0), 0.0], "keys": [0.5, 0.0, Color(0, 0, 0), 0.0],
	"ember": [0.0, 0.0, Color(0, 0, 0), 0.0], "paper": [0.0, 0.2, Color(0.3, 0.27, 0.2), 0.3],
	"bread": [0.0, 0.2, Color(0, 0, 0), 1.0], "broom": [0.0, 0.3, Color(0, 0, 0), 1.0],
	"slate": [0.3, 0.0, Color(0, 0, 0), 0.4], "ochre_paint": [0.5, 0.0, Color(0, 0, 0), 0.3],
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
	vec3 c = vec3(0.94, 0.9, 0.82);
	c *= 0.92 + 0.1 * fbm(p * 1.3);
	c *= 0.97 + 0.04 * hash(floor(p * 220.0));
	float grime = smoothstep(0.6, 0.0, wpos.y) * 0.08;
	ALBEDO = c * (1.0 - grime);
	ROUGHNESS = 0.92;
""",
	"delft": """
	vec2 p = wuv() / 0.13;
	vec2 w = fwidth(p);
	float fade = pfade(w);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float grout = mix(aband(f.x, 0.035, 0.965, w.x) * aband(f.y, 0.035, 0.965, w.y), 0.86, fade);
	vec3 glaze = vec3(0.95, 0.95, 0.91) * (0.96 + 0.05 * hash(cell));
	vec3 blue = vec3(0.16, 0.26, 0.58);
	float r = length(f - 0.5);
	float motif = smoothstep(0.03, 0.015, abs(r - 0.2));
	motif = max(motif, smoothstep(0.08, 0.06, r) * (0.5 + 0.5 * step(0.5, hash(cell + 3.0))));
	vec2 k = min(f, 1.0 - f);
	motif = max(motif, smoothstep(0.03, 0.015, abs(length(k) - 0.11)));
	motif = mix(motif, 0.22, fade);
	vec3 c = mix(glaze, blue, motif * (0.85 + 0.15 * fbm(p * 8.0)));
	ALBEDO = mix(vec3(0.72, 0.7, 0.65), c, grout);
	ROUGHNESS = mix(0.8, 0.12, grout);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tiltn(cell, 0.09) * (1.0 - fade), 0.0)).xyz);
""",
	"marble": """
	vec2 p = wuv();
	vec2 r = vec2(p.x + p.y, p.y - p.x) * 0.7071 / 0.45;
	vec2 w = fwidth(r);
	float fade = pfade(w * 4.0);
	vec2 cell = floor(r);
	vec2 f = fract(r);
	vec2 e = min(f, 1.0 - f);
	// Checker edges blend over one pixel so the diagonals don't stair-step.
	float dark = mix(0.5, mod(cell.x + cell.y, 2.0), clamp(min(e.x / max(w.x, 1e-4), e.y / max(w.y, 1e-4)) * 2.0, 0.0, 1.0));
	float joint = mix(aband(f.x, 0.012, 2.0, w.x) * aband(f.y, 0.012, 2.0, w.y), 0.98, fade);
	float vein = abs(sin((r.x * 0.7 + r.y * 0.3 + fbm(r * 2.5 + cell * 7.0) * 2.4) * 5.0));
	vein = smoothstep(0.08, 0.0, vein) * (1.0 - fade);
	vec3 white = vec3(0.9, 0.89, 0.86) * (0.95 + 0.05 * fbm(r * 6.0));
	vec3 black = vec3(0.07, 0.07, 0.08);
	vec3 c = mix(white - vein * 0.25, black + vein * 0.12, dark);
	ALBEDO = c * mix(0.5, 1.0, joint);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tiltn(cell, 0.03) * (1.0 - fade), 0.0)).xyz);
	// Honed rather than mirror-polished: VoxelGI reflections on near-mirror
	// floors are blocky and striped.
	ROUGHNESS = mix(0.4, 0.32, dark);
""",
	"wood": """
	vec2 p = wuv();
	float g = fbm(vec2(p.x * 1.2, p.y * 28.0)) + 0.3 * fbm(vec2(p.y * 1.2, p.x * 28.0));
	vec3 c = vec3(0.2, 0.11, 0.06) * (0.75 + 0.45 * g);
	ALBEDO = mix(c, c * 1.5, WEAR_EDGE);
	ROUGHNESS = 0.55;
""",
	"planks": """
	vec2 p = wuv();
	float row = floor(p.y / 0.24);
	float g = fbm(vec2(p.x * 1.5 + row * 13.0, p.y * 30.0));
	vec3 c = vec3(0.42, 0.28, 0.16) * (0.8 + 0.35 * g) * (0.9 + 0.15 * hash(vec2(row, 1.0)));
	float wy = fwidth(p.y / 0.24);
	float seam = mix(aband(fract(p.y / 0.24), 0.02, 2.0, wy), 0.97, pfade(vec2(wy * 3.0)));
	ALBEDO = c * mix(0.55, 1.0, seam);
	ROUGHNESS = 0.7;
""",
	"brick": """
	vec2 p = wuv() / vec2(0.22, 0.062);
	vec2 w = fwidth(p);
	float fade = pfade(w);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float m = mix(aband(f.x, 0.04, 0.97, w.x) * aband(f.y, 0.14, 0.94, w.y), 0.75, fade);
	vec3 a = vec3(0.56, 0.21, 0.12);
	vec3 b = vec3(0.38, 0.14, 0.09);
	vec3 c = mix(a, b, mix(hash(cell), 0.5, fade)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
	c = mix(c, vec3(0.3, 0.27, 0.25), step(0.93, hash(cell + 9.0)) * 0.5 * (1.0 - fade));
	ALBEDO = mix(vec3(0.72, 0.69, 0.62), c, m);
	ROUGHNESS = 0.88;
""",
	"brick_buff": """
	vec2 p = wuv() / vec2(0.22, 0.062);
	vec2 w = fwidth(p);
	float fade = pfade(w);
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float m = mix(aband(f.x, 0.04, 0.97, w.x) * aband(f.y, 0.14, 0.94, w.y), 0.75, fade);
	vec3 c = mix(vec3(0.66, 0.5, 0.3), vec3(0.52, 0.38, 0.22), mix(hash(cell), 0.5, fade)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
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
	vec2 w = fwidth(p);
	float fade = pfade(w);
	float row = floor(p.y);
	p.x += hash(vec2(row, 4.0)) * 0.8;
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float d = length(f * vec2(1.0, 1.25));
	float s = mix(smoothstep(0.5 + w.y, 0.36 - w.y, d), 0.6, fade);
	vec3 c = mix(vec3(0.42, 0.4, 0.37), vec3(0.3, 0.28, 0.26), mix(hash(cell), 0.5, fade)) * (0.85 + 0.25 * fbm(wuv() * 12.0));
	ALBEDO = mix(vec3(0.2, 0.18, 0.15), c, s);
	ROUGHNESS = mix(0.95, 0.6, s);
""",
	"carpet": """
	// A Turkish (Ushak-type) table carpet: madder field with small
	// lozenge repeats, a central medallion, an indigo main border with a
	// running motif between ivory guard stripes. Scale is set by the cloth
	// size in UV, so a 2.6 x 2.0 m carpet gets ~15 cm repeats.
	vec2 uv = UV;
	float b = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
	vec3 red = vec3(0.44, 0.07, 0.05);
	vec3 navy = vec3(0.06, 0.08, 0.2);
	vec3 gold = vec3(0.7, 0.52, 0.2);
	vec3 ivory = vec3(0.8, 0.74, 0.6);
	vec3 green = vec3(0.12, 0.26, 0.2);
	// Field: a "Lotto" arabesque lattice, yellow on red, the Ushak type
	// most often painted on Dutch tables. Lines wobble (hand knotting) and
	// the red shifts in horizontal bands (abrash, from dye lots).
	vec2 g = uv * vec2(20.0, 15.0);
	g += (vec2(fbm(uv * 37.0), fbm(uv * 37.0 + 3.1)) - 0.5) * 0.09;
	vec2 f = fract(g) - 0.5;
	vec2 a = abs(f);
	float lw = 0.035;
	float oct = max(max(a.x, a.y), (a.x + a.y) * 0.7071);
	float ring = 1.0 - smoothstep(lw * 0.6, lw, abs(oct - 0.19));
	vec2 cq = 0.5 - a;
	float crs = (1.0 - smoothstep(lw * 0.6, lw, min(cq.x, cq.y))) * step(max(cq.x, cq.y), 0.2);
	float link = (1.0 - smoothstep(lw * 0.5, lw * 0.9, abs(a.x - a.y))) * step(0.15, oct) * step(max(a.x, a.y), 0.33);
	float barb = (1.0 - smoothstep(lw * 0.4, lw * 0.8, abs(oct - 0.26))) * step(abs(a.x - a.y), 0.06);
	float lines = clamp(ring + crs + link + barb, 0.0, 1.0);
	float dotc = 1.0 - smoothstep(0.04, 0.06, length(f));
	float cdot = 1.0 - smoothstep(0.03, 0.05, length(cq));
	float abrash = 0.9 + 0.12 * smoothstep(0.3, 0.7, fbm(vec2(uv.y * 5.0, 0.3)));
	vec3 c = red * abrash * (0.94 + 0.08 * hash(floor(g)));
	c = mix(c, gold * (0.9 + 0.15 * hash(floor(g) + 7.0)), lines * 0.85);
	c = mix(c, mix(navy, green, step(0.5, hash(floor(g) + 3.0))), dotc);
	c = mix(c, ivory * 0.85, cdot * 0.8);
	float border = step(b, 0.11);
	// Border: a "kufic" stepped band, gold on indigo, broken by green.
	float along = (abs(uv.x - 0.5) > abs(uv.y - 0.5) - 0.0) ? uv.y * 34.0 : uv.x * 42.0;
	float across = clamp((b - 0.03) / 0.06, 0.0, 1.0);
	float k1 = step(0.5, fract(along)) * step(abs(across - 0.5), 0.32);
	float k2 = step(abs(fract(along) - 0.25), 0.1) * step(abs(across - 0.5), 0.12);
	vec3 bc = mix(navy, gold, max(k1 - k2, 0.0) * step(0.03, b) * step(b, 0.09) * 0.85);
	bc = mix(bc, green, k2 * 0.7 * step(0.03, b) * step(b, 0.09));
	c = mix(c, bc, border);
	c = mix(c, ivory, step(abs(b - 0.022), 0.006) + step(abs(b - 0.1), 0.006));
	c = mix(c, red * 0.8, step(b, 0.012));
	float pile = 0.88 + 0.18 * hash(floor(uv * 700.0)) - 0.1 * fbm(uv * 30.0);
	ALBEDO = c * pile;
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
	ALBEDO = mix(vec3(0.04, 0.03, 0.025), vec3(0.11, 0.08, 0.06), WEAR_EDGE);
	ROUGHNESS = 0.3;
""",
	"cream": """
	ALBEDO = vec3(0.86, 0.82, 0.72);
	ROUGHNESS = 0.6;
""",
	"green_paint": """
	ALBEDO = vec3(0.08, 0.2, 0.15) * (0.9 + 0.15 * fbm(wuv() * 6.0));
	ALBEDO = mix(ALBEDO, vec3(0.3, 0.2, 0.12), WEAR_EDGE * 0.7);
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
	"oak": """
	vec2 p = wuv();
	float g = fbm(vec2(p.x * 1.5, p.y * 22.0)) + 0.35 * fbm(vec2(p.y * 1.5, p.x * 22.0));
	float ray = smoothstep(0.75, 0.9, fbm(vec2(p.x * 9.0, p.y * 60.0))) * 0.25;
	vec3 c = vec3(0.36, 0.22, 0.11) * (0.72 + 0.4 * g) * (1.0 + ray);
	ALBEDO = mix(c, c * 1.45 + vec3(0.04), WEAR_EDGE);
	ROUGHNESS = mix(0.5, 0.35, WEAR_EDGE);
""",
	"walnut": """
	vec2 p = wuv();
	float g = fbm(vec2(p.x * 2.0, p.y * 14.0) + fbm(p * 3.0));
	vec3 c = vec3(0.22, 0.13, 0.07) * (0.7 + 0.55 * g);
	ALBEDO = mix(c, c * 1.5, WEAR_EDGE);
	ROUGHNESS = 0.4;
""",
	"leather": """
	vec2 uv = UV * vec2(6.0, 6.0);
	vec2 q = abs(fract(uv) - 0.5);
	float tool = smoothstep(0.03, 0.0, abs(q.x + q.y - 0.32)) * 0.6;
	vec3 c = vec3(0.3, 0.12, 0.06) * (0.8 + 0.3 * fbm(wuv() * 18.0));
	c = mix(c, vec3(0.55, 0.38, 0.16), tool);
	ALBEDO = mix(c, c * 1.6, WEAR_EDGE);
	ROUGHNESS = 0.45;
""",
	"porcelain": """
	vec2 uv = UV;
	float v = uv.y;
	vec3 white = vec3(0.93, 0.94, 0.95);
	vec3 blue = vec3(0.1, 0.17, 0.5);
	float band = smoothstep(0.012, 0.0, abs(fract(v * 9.0) - 0.5) - 0.42);
	float flower = smoothstep(0.55, 0.62, fbm(vec2(uv.x * 22.0, v * 9.0)));
	float panel = step(0.25, v) * step(v, 0.8);
	ALBEDO = mix(white, blue, max(band, flower * panel) * 0.9);
	ROUGHNESS = 0.08;
""",
	"pewter": """
	ALBEDO = vec3(0.6, 0.6, 0.58) * (0.85 + 0.2 * fbm(wuv() * 30.0));
	METALLIC = 0.85;
	ROUGHNESS = 0.38;
""",
	"lemon": """
	float pore = fbm(wuv() * 260.0);
	ALBEDO = vec3(0.92, 0.72, 0.12) * (0.88 + 0.2 * pore);
	ROUGHNESS = 0.38;
""",
	"pith": """
	ALBEDO = vec3(0.96, 0.92, 0.78);
	ROUGHNESS = 0.7;
""",
	"earthen": """
	ALBEDO = vec3(0.42, 0.17, 0.07) * (0.8 + 0.3 * fbm(wuv() * 14.0));
	ROUGHNESS = 0.18;
""",
	"tiles_red": """
	vec2 p = wuv() / 0.21;
	vec2 w = fwidth(p);
	float fade = pfade(w);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float grout = mix(aband(f.x, 0.03, 0.97, w.x) * aband(f.y, 0.03, 0.97, w.y), 0.88, fade);
	vec3 a = vec3(0.55, 0.24, 0.13);
	vec3 b = vec3(0.66, 0.42, 0.2);
	vec3 c = mix(a, b, mix(step(0.6, hash(cell)) * 0.7 + hash(cell + 2.0) * 0.3, 0.4, fade));
	c *= 0.82 + 0.3 * fbm(wuv() * 7.0);
	float worn = smoothstep(0.35, 0.0, length(f - 0.5)) * 0.08;
	ALBEDO = mix(vec3(0.5, 0.46, 0.4), c * (1.0 + worn), grout);
	ROUGHNESS = mix(0.95, 0.65, grout);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tiltn(cell, 0.06) * (1.0 - fade), 0.0)).xyz);
""",
	"delft_fig": """
	vec2 p = wuv() / 0.13;
	vec2 w = fwidth(p);
	float fade = pfade(w);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float grout = mix(aband(f.x, 0.035, 0.965, w.x) * aband(f.y, 0.035, 0.965, w.y), 0.86, fade);
	vec3 glaze = vec3(0.94, 0.94, 0.9) * (0.95 + 0.06 * hash(cell));
	vec3 blue = vec3(0.14, 0.22, 0.55);
	// A small figure or ship in a double circle, ox-head corners.
	float r = length(f - 0.5);
	float ring = smoothstep(0.02, 0.008, abs(r - 0.36)) + smoothstep(0.015, 0.005, abs(r - 0.33));
	vec2 g = (f - 0.5) / 0.3;
	float fig = step(fbm(g * 3.0 + cell * 5.3), 0.5 - length(g * vec2(1.6, 0.9)) * 0.45);
	fig *= step(r, 0.3);
	vec2 k = min(f, 1.0 - f);
	float corner = smoothstep(0.04, 0.0, length(k) - 0.06) * step(length(k), 0.12);
	float ground = smoothstep(0.01, 0.0, abs(g.y + 0.55)) * step(r, 0.3);
	float motif = clamp(ring + fig + corner + ground, 0.0, 1.0);
	motif = mix(motif, 0.25, fade);
	ALBEDO = mix(vec3(0.72, 0.7, 0.65), mix(glaze, blue, motif * (0.8 + 0.2 * fbm(p * 10.0))), grout);
	ROUGHNESS = mix(0.8, 0.12, grout);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tiltn(cell, 0.09) * (1.0 - fade), 0.0)).xyz);
""",
	"map": """
	vec2 uv = vec2(1.0 - UV.x, 1.0 - UV.y);
	vec3 paper = vec3(0.86, 0.79, 0.62) * (0.9 + 0.12 * fbm(uv * 9.0));
	float land = smoothstep(0.52, 0.55, fbm(uv * vec2(4.0, 3.0) + vec2(1.7, 0.4)) + (0.5 - uv.x) * 0.25);
	float coast = smoothstep(0.012, 0.0, abs(fbm(uv * vec2(4.0, 3.0) + vec2(1.7, 0.4)) + (0.5 - uv.x) * 0.25 - 0.535));
	float hatch = step(0.6, fract(uv.y * 160.0)) * 0.08 * (1.0 - land);
	vec3 c = mix(paper * vec3(0.92, 0.95, 0.98) - hatch, paper * vec3(0.98, 0.95, 0.82), land);
	c = mix(c, vec3(0.45, 0.55, 0.35), land * smoothstep(0.6, 0.7, fbm(uv * 20.0)) * 0.35);
	c = mix(c, vec3(0.6, 0.25, 0.18), land * smoothstep(0.012, 0.0, abs(fract(uv.x * 7.0 + fbm(uv * 6.0) * 0.6) - 0.5) - 0.49) * 0.6);
	c -= coast * 0.45;
	float grid = smoothstep(0.003, 0.0, abs(fract(uv.x * 8.0) - 0.5) - 0.497) + smoothstep(0.003, 0.0, abs(fract(uv.y * 6.0) - 0.5) - 0.497);
	c -= grid * 0.12;
	float bx = min(uv.x, 1.0 - uv.x);
	float by = min(uv.y, 1.0 - uv.y);
	float border = step(min(bx, by), 0.035);
	vec3 bcol = mix(vec3(0.75, 0.6, 0.35), vec3(0.3, 0.42, 0.55), step(0.5, fract((uv.x + uv.y) * 30.0)));
	c = mix(c, bcol, border * 0.85);
	float title = step(0.84, uv.y) * step(uv.y, 0.94) * step(0.25, uv.x) * step(uv.x, 0.75);
	c = mix(c, vec3(0.92, 0.86, 0.68) - step(0.55, fract(uv.x * 90.0)) * step(0.87, uv.y) * step(uv.y, 0.91) * 0.5, title);
	float cart = smoothstep(0.09, 0.08, length((uv - vec2(0.15, 0.2)) * vec2(1.0, 1.4)));
	c = mix(c, vec3(0.8, 0.68, 0.45) * (0.8 + 0.3 * fbm(uv * 60.0)), cart);
	ALBEDO = c;
	ROUGHNESS = 0.85;
""",
	"canvas_sea": """
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float hz = 0.34;
	vec3 sky = mix(vec3(0.62, 0.62, 0.55), vec3(0.42, 0.48, 0.52), uv.y);
	float cloud = smoothstep(0.45, 0.75, fbm(uv * vec2(3.0, 5.0) + 2.0));
	sky = mix(sky, vec3(0.85, 0.82, 0.72), cloud * 0.8);
	vec3 sea = vec3(0.28, 0.3, 0.26) * (0.7 + 0.5 * fbm(vec2(uv.x * 30.0, uv.y * 4.0)));
	vec3 c = uv.y > hz ? sky : sea;
	vec2 sp = (uv - vec2(0.55, 0.38)) * vec2(1.0, 1.0);
	float hull = step(abs(sp.x), 0.09 - sp.y * 0.6) * step(-0.05, sp.y) * step(sp.y, 0.0);
	float sail = step(abs(sp.x - 0.01), 0.06 * (1.0 - sp.y * 4.0)) * step(0.0, sp.y) * step(sp.y, 0.22) * step(0.004, abs(fract(sp.x * 30.0) - 0.5));
	c = mix(c, vec3(0.2, 0.15, 0.1), hull);
	c = mix(c, vec3(0.82, 0.78, 0.66), sail);
	ALBEDO = c * 0.85;
	ROUGHNESS = 0.55;
""",
	"canvas_still": """
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 c = vec3(0.12, 0.1, 0.07) * (0.8 + 0.4 * fbm(uv * 4.0));
	float table = step(uv.y, 0.3);
	c = mix(c, vec3(0.35, 0.3, 0.22), table);
	float glass = smoothstep(0.1, 0.09, length((uv - vec2(0.38, 0.45)) * vec2(1.6, 0.8)));
	c = mix(c, vec3(0.55, 0.6, 0.45), glass * 0.6);
	float lem = smoothstep(0.08, 0.07, length((uv - vec2(0.62, 0.33)) * vec2(1.0, 1.6)));
	c = mix(c, vec3(0.85, 0.66, 0.15), lem);
	float dish = smoothstep(0.02, 0.0, abs(length((uv - vec2(0.55, 0.3)) * vec2(0.6, 2.4)) - 0.15));
	c = mix(c, vec3(0.6, 0.6, 0.6), dish * 0.8);
	ALBEDO = c;
	ROUGHNESS = 0.5;
""",
	"canvas_portrait": """
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 c = vec3(0.1, 0.09, 0.07) * (0.8 + 0.3 * fbm(uv * 3.0));
	float body = step(length((uv - vec2(0.5, 0.0)) * vec2(1.0, 1.1)), 0.48);
	c = mix(c, vec3(0.05, 0.045, 0.04), body);
	float collar = smoothstep(0.02, 0.0, abs(length((uv - vec2(0.5, 0.46)) * vec2(1.0, 2.4)) - 0.2)) + step(length((uv - vec2(0.5, 0.46)) * vec2(1.0, 2.4)), 0.19) * step(uv.y, 0.47);
	c = mix(c, vec3(0.88, 0.86, 0.8), clamp(collar, 0.0, 1.0));
	float face = step(length((uv - vec2(0.5, 0.62)) * vec2(1.25, 0.95)), 0.13);
	c = mix(c, vec3(0.78, 0.6, 0.48) * (0.85 + 0.2 * fbm(uv * 30.0)), face);
	ALBEDO = c;
	ROUGHNESS = 0.5;
""",
	"velvet": """
	ALBEDO = vec3(0.1, 0.22, 0.14) * (0.85 + 0.25 * fbm(wuv() * 20.0));
	ROUGHNESS = 1.0;
""",
	"serge_green": """
	float weave = 0.92 + 0.08 * step(0.5, fract(wuv().x * 300.0));
	ALBEDO = vec3(0.16, 0.3, 0.2) * weave * (0.85 + 0.2 * fbm(wuv() * 5.0));
	ROUGHNESS = 0.95;
""",
	"serge_red": """
	vec2 uv = UV;
	float fringe = step(0.88, uv.y) * step(0.5, fract(uv.x * 160.0));
	float braid = smoothstep(0.02, 0.0, abs(uv.y - 0.78));
	vec3 c = vec3(0.42, 0.08, 0.06) * (0.85 + 0.2 * fbm(wuv() * 8.0));
	c = mix(c, vec3(0.75, 0.55, 0.22), max(braid, fringe));
	ALBEDO = c;
	ROUGHNESS = 0.95;
""",
	"linen": """
	vec2 wv = wuv() * 900.0;
	float weave = 0.5 + 0.5 * sin(wv.x) * sin(wv.y);
	ALBEDO = vec3(0.86, 0.83, 0.75) * (0.9 + 0.08 * fbm(wuv() * 40.0)) * mix(0.94 + 0.06 * weave, 1.0, pfade(fwidth(wv) / 6.28));
	ROUGHNESS = 0.9;
""",
	"iron": """
	ALBEDO = vec3(0.07, 0.065, 0.06) * (0.8 + 0.4 * fbm(wuv() * 20.0));
	METALLIC = 0.6;
	ROUGHNESS = 0.6;
""",
	"fireback": """
	vec2 uv = UV;
	vec2 g = (uv - vec2(0.5, 0.45)) * vec2(1.0, 1.2);
	float relief = smoothstep(0.02, 0.0, abs(length(g) - 0.3)) + step(fbm(g * 6.0), 0.45 - length(g)) ;
	ALBEDO = vec3(0.06, 0.055, 0.05) * (1.0 + clamp(relief, 0.0, 1.0) * 0.8) * (0.7 + 0.5 * fbm(uv * 30.0));
	METALLIC = 0.4;
	ROUGHNESS = 0.7;
""",
	"mirror": """
	ALBEDO = vec3(0.75, 0.74, 0.7);
	METALLIC = 1.0;
	ROUGHNESS = 0.05 + 0.08 * fbm(wuv() * 4.0);
""",
	"keys": """
	vec2 uv = UV;
	float k = fract(uv.x * 26.0);
	float gap = step(0.07, k);
	vec3 c = vec3(0.12, 0.1, 0.08) * (1.0 - gap) + vec3(0.82, 0.74, 0.55) * gap;
	float sharp = step(0.5, uv.y) * step(0.3, fract(uv.x * 26.0 * 0.5 + 0.25)) * step(fract(uv.x * 26.0 * 0.5 + 0.25), 0.62);
	ALBEDO = mix(c, vec3(0.04), sharp);
	ROUGHNESS = 0.4;
""",
	"ember": """
	// Glowing coals: cracks of orange between darker grey-crusted lumps.
	float n = fbm(wuv() * 14.0);
	float m = fbm(wuv() * 40.0 + 2.0);
	float glow = mix(0.25, 1.0, smoothstep(0.35, 0.65, n)) * (0.6 + 0.6 * m);
	ALBEDO = mix(vec3(0.12, 0.1, 0.09), vec3(0.06, 0.03, 0.02), glow);
	EMISSION = mix(vec3(0.7, 0.12, 0.02), vec3(1.0, 0.45, 0.1), glow) * glow * 2.2;
	ROUGHNESS = 1.0;
""",
	"paper": """
	// A folded letter: three address lines in iron-gall ink, and the fold.
	vec2 uv = UV;
	float row = floor(uv.y * 10.0);
	float inrow = step(abs(fract(uv.y * 10.0) - 0.5), 0.12);
	float len = 0.45 + 0.35 * hash(vec2(row, 2.0));
	float ink = inrow * step(3.5, row) * step(row, 5.5) * step(0.22, uv.x) * step(uv.x, 0.22 + len);
	ink *= step(0.35, hash(floor(vec2(uv.x * 60.0, row))));
	vec3 c = vec3(0.86, 0.81, 0.68) * (0.9 + 0.1 * fbm(wuv() * 20.0));
	c *= 1.0 - 0.08 * smoothstep(0.02, 0.0, abs(uv.x - 0.5));
	ALBEDO = mix(c, vec3(0.2, 0.15, 0.1), ink * 0.85);
	ROUGHNESS = 0.9;
""",
	"bread": """
	ALBEDO = vec3(0.6, 0.38, 0.17) * (0.8 + 0.35 * fbm(wuv() * 25.0));
	ROUGHNESS = 0.8;
""",
	"broom": """
	ALBEDO = vec3(0.6, 0.5, 0.28) * (0.75 + 0.4 * fbm(vec2(wpos.x * 200.0, wpos.y * 4.0)));
	ROUGHNESS = 0.95;
""",
	"slate": """
	ALBEDO = vec3(0.19, 0.19, 0.2) * (0.85 + 0.25 * fbm(wuv() * 6.0));
	ROUGHNESS = 0.6;
""",
	"stoof": """
	vec2 p = wuv();
	float g = fbm(vec2(p.x * 1.5, p.y * 22.0));
	vec3 c = vec3(0.34, 0.21, 0.1) * (0.75 + 0.4 * g);
	vec2 f = fract(UV * 6.0) - 0.5;
	float hole = smoothstep(0.17, 0.12, length(f));
	ALBEDO = c * (1.0 - hole * 0.9);
	ROUGHNESS = 0.6;
""",
	"ochre_paint": """
	ALBEDO = vec3(0.45, 0.2, 0.12) * (0.88 + 0.18 * fbm(wuv() * 6.0));
	ALBEDO = mix(ALBEDO, ALBEDO * 1.5, WEAR_EDGE);
	ROUGHNESS = 0.55;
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
	"oak": Color(0.36, 0.22, 0.11), "walnut": Color(0.22, 0.13, 0.07), "leather": Color(0.3, 0.12, 0.06),
	"porcelain": Color(0.85, 0.88, 0.95), "pewter": Color(0.6, 0.6, 0.58), "lemon": Color(0.92, 0.72, 0.12),
	"pith": Color(0.96, 0.92, 0.78), "earthen": Color(0.42, 0.17, 0.07), "tiles_red": Color(0.58, 0.3, 0.16),
	"delft_fig": Color(0.8, 0.82, 0.88), "map": Color(0.85, 0.78, 0.6), "canvas_sea": Color(0.5, 0.5, 0.45),
	"canvas_still": Color(0.2, 0.17, 0.12), "canvas_portrait": Color(0.15, 0.13, 0.1), "velvet": Color(0.1, 0.22, 0.14),
	"serge_green": Color(0.16, 0.3, 0.2), "serge_red": Color(0.42, 0.08, 0.06), "linen": Color(0.92, 0.9, 0.84),
	"iron": Color(0.07, 0.065, 0.06), "fireback": Color(0.07, 0.06, 0.05), "mirror": Color(0.75, 0.74, 0.7),
	"keys": Color(0.75, 0.68, 0.5), "ember": Color(0.9, 0.4, 0.1), "paper": Color(0.88, 0.84, 0.72),
	"bread": Color(0.6, 0.38, 0.17), "broom": Color(0.6, 0.5, 0.28), "slate": Color(0.19, 0.19, 0.2),
	"ochre_paint": Color(0.45, 0.2, 0.12), "stoof": Color(0.34, 0.21, 0.1),
}

## Materials that are seen from both sides (cloth, thin sheets).
const DOUBLE_SIDED := ["lemon", "carpet", "serge_green", "serge_red", "linen", "map", "paper", "velvet"]

## Edge wear strength per material (0 for most).
const WEAR := {"wood": 0.8, "oak": 1.0, "walnut": 0.8, "ebony": 1.0, "green_paint": 1.0, "leather": 0.8, "ochre_paint": 1.0}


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
		var modes := "render_mode cull_disabled;\n" if name in DOUBLE_SIDED else "render_mode cull_back;\n"
		modes += "const float WEAR_K = %.2f;\n" % float(WEAR.get(name, 0.0))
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


## Green forest glass for a roemer: transparent, glossy, a little thicker
## (darker) at the base.
func roemer() -> Material:
	if _cache.has("roemer"):
		return _cache["roemer"]
	# Rendered opaque: a transparent glass this small breaks depth of field
	# and screen-space reflections. Green forest glass, darker where thick,
	# light along the silhouette and with a hard window highlight.
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_back;\n" + COMMON + """
void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.5);
	ALBEDO = mix(vec3(0.07, 0.15, 0.06), vec3(0.42, 0.58, 0.26), rim);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_cache["roemer"] = sm
	names[sm] = "roemer"
	return sm


## Leaded glazing for a cross window: rectangular quarries in lead cames,
## slightly uneven crown glass, and optionally a painted heraldic roundel.
func leaded(cols: float, rows: float, roundel: bool) -> Material:
	var key := "leaded_%d_%d_%s" % [cols, rows, roundel]
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_opaque;\n" + COMMON + """
void fragment() {
	vec2 p = UV * vec2(%.1f, %.1f);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 w = fwidth(p);
	float lead = 1.0 - aband(f.x, 0.05, 0.95, w.x) * aband(f.y, 0.05, 0.95, w.y);
	vec3 tint = vec3(0.78, 0.84, 0.8) * (0.94 + 0.1 * hash(cell));
	vec3 c = tint;
	float a = 0.16 + 0.06 * hash(cell + 3.0);
	if (%s) {
		vec2 g = UV - vec2(0.5, 0.62);
		g.x *= 0.62;
		float r = length(g);
		float disc = step(r, 0.2);
		if (disc > 0.5) {
			lead = max(lead, smoothstep(0.012, 0.0, abs(r - 0.2)));
			vec3 field = mix(vec3(0.75, 0.62, 0.2), vec3(0.55, 0.1, 0.08), step(0.0, g.x));
			float charge = step(abs(g.x), 0.035) + step(abs(g.y + 0.02), 0.03);
			c = mix(field, vec3(0.9, 0.86, 0.7), clamp(charge, 0.0, 1.0) * step(r, 0.15));
			lead = max(lead, step(r, 0.2) * smoothstep(0.008, 0.0, abs(g.x)) * 0.0);
			a = 0.72;
		}
	}
	ALBEDO = mix(c, vec3(0.08, 0.08, 0.085), lead);
	ALPHA = mix(a, 1.0, lead);
	ROUGHNESS = mix(0.04, 0.5, lead);
	METALLIC = lead * 0.5;
	// Crown glass is never flat: wobble the reflection a little per pane.
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(tiltn(cell, 0.12), 0.0)).xyz * (1.0 - lead));
}
""" % [cols, rows, "true" if roundel else "false"]
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_cache[key] = sm
	names[sm] = "glass"
	return sm


func water() -> Material:
	var s := StandardMaterial3D.new()
	s.albedo_color = Color(0.04, 0.08, 0.07)
	s.roughness = 0.04 if style != "flat" else 0.6
	s.metallic_specular = 0.6
	names[s] = "water"
	return s


## Architectural "poche": the flat dark fill where the build-mode view cuts
## through walls.
func section_cap() -> Material:
	var s := StandardMaterial3D.new()
	s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	s.albedo_color = Color(0.08, 0.06, 0.05)
	s.disable_receive_shadows = true
	names[s] = "section"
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
	var cols := PackedColorArray()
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
					var e := 1.0 - clampf((1.0 - n.dot(face_n)) * 8.0, 0.0, 1.0)
					cols.append(Color(e, e, e))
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
	arrays[Mesh.ARRAY_COLOR] = cols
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
