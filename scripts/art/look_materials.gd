class_name LookMaterials
extends RefCounted
## Procedural materials for the look-development scene: every surface is a
## shader (no texture assets), detailed in world space so any box size looks
## right. `style` picks the lighting model: "flat" (plain colours, the
## project's current look), "pbr" (stylised realistic) or "toon" (cel bands,
## coloured shadows, rim light; bounced light from GI stays soft) or "toy"
## (toon colour on tactile materials: clearcoat glints, velvet sheen,
## translucent backlight, clay micro-bump; used with bevelled geometry) or
## "region" (the toy materials lit and graded as the region's kit models
## are, by look_light.gdshaderinc, so a house stands in its street in one
## light: one lighting model and one grade for every surface out there).

var style := "pbr"
var _cache := {}
static var _lock := Mutex.new()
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

## Outdoor surfaces that take snow in the region (RegionSeason): roofs and
## street paving, where they face up.
const SNOW_ON := ["slate", "cobbles"]
const SNOW := """
	if (season.y > 0.001) {
		vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		ALBEDO = mix(ALBEDO, vec3(0.56, 0.58, 0.62), lk_snow(wn.y + 0.25, wp.xz));
	}
"""

const REGION_LIGHT := """
#include "res://assets/shaders/look_light.gdshaderinc"
"""

## Toy material response: clearcoat, sheen, backlight colour, micro-bump.
const TOY := {
	"delft": [1.0, 0.0, Color(0, 0, 0), 0.2], "marble": [0.6, 0.0, Color(0, 0, 0), 0.1], "marble_white": [0.5, 0.0, Color(0, 0, 0), 0.05],
	"wood": [0.35, 0.0, Color(0, 0, 0), 0.12], "ebony": [0.45, 0.0, Color(0, 0, 0), 0.0],
	"green_paint": [0.6, 0.0, Color(0, 0, 0), 0.4], "cream": [0.4, 0.0, Color(0, 0, 0), 0.5],
	"wool_red": [0.0, 0.8, Color(0, 0, 0), 0.6], "wool_black": [0.0, 0.6, Color(0, 0, 0), 0.5], "skin": [0.15, 0.1, Color(0.5, 0.15, 0.08), 0.0], "hessian": [0.0, 0.3, Color(0, 0, 0), 1.0], "carpet": [0.0, 1.5, Color(0, 0, 0), 1.2], "crumb": [0.0, 0.2, Color(0.3, 0.25, 0.1), 0.8], "ash": [0.0, 0.0, Color(0, 0, 0), 0.6], "firebrick": [0.0, 0.0, Color(0, 0, 0), 0.8], "leaves": [0.0, 0.4, Color(0.25, 0.4, 0.08), 0.8],
	"wax": [0.3, 0.2, Color(0.9, 0.55, 0.25), 0.2], "plaster": [0.0, 0.0, Color(0, 0, 0), 1.2],
	"brick": [0.0, 0.0, Color(0, 0, 0), 1.0], "brick_buff": [0.0, 0.0, Color(0, 0, 0), 1.0],
	"stone": [0.0, 0.0, Color(0, 0, 0), 0.8], "cobbles": [0.2, 0.0, Color(0, 0, 0), 0.8],
	"planks": [0.25, 0.0, Color(0, 0, 0), 0.15], "brass": [0.6, 0.0, Color(0, 0, 0), 0.0],
	"gilt": [0.5, 0.0, Color(0, 0, 0), 0.3], "canvas": [0.6, 0.0, Color(0, 0, 0), 0.5],
	"bark": [0.0, 0.0, Color(0, 0, 0), 1.0], "dark": [0.0, 0.0, Color(0, 0, 0), 0.0],
	"oak": [0.18, 0.0, Color(0, 0, 0), 0.12], "walnut": [0.6, 0.0, Color(0, 0, 0), 0.05],
	"leather": [0.4, 0.15, Color(0, 0, 0), 0.5], "porcelain": [1.0, 0.0, Color(0.05, 0.05, 0.06), 0.0], "kraak": [0.6, 0.0, Color(0.05, 0.05, 0.06), 0.0],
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
	"hessian": """
	vec2 hp = wuv() * 320.0;
	float weave = 0.5 + 0.5 * sin(hp.x) * sin(hp.y);
	ALBEDO = vec3(0.52, 0.42, 0.28) * (0.8 + 0.25 * fbm(wuv() * 8.0)) * mix(0.85 + 0.15 * weave, 1.0, pfade(fwidth(hp) / 6.28));
	ROUGHNESS = 1.0;
""",
	"wool_red": """
	ALBEDO = vec3(0.46, 0.1, 0.07) * (0.85 + 0.2 * fbm(wuv() * 10.0));
	ROUGHNESS = 1.0;
""",
	"wool_black": """
	ALBEDO = vec3(0.045, 0.04, 0.045) * (0.85 + 0.3 * fbm(wuv() * 12.0));
	ROUGHNESS = 0.9;
""",
	"skin": """
	ALBEDO = vec3(0.84, 0.62, 0.5) * (0.95 + 0.06 * fbm(wuv() * 30.0));
	ROUGHNESS = 0.6;
""",
	"firebrick": """
	// The back of the fire opening: small yellow-grey bricks, blackened with
	// soot that thickens upwards and in the middle where the smoke rises.
	vec2 p = vec2(wpos.z, wpos.y) / vec2(0.18, 0.045);
	p.x += step(1.0, mod(floor(p.y), 2.0)) * 0.5;
	vec2 f = fract(p);
	vec2 w = fwidth(p);
	float joint = 1.0 - aband(f.x, 0.04, 0.96, w.x) * aband(f.y, 0.1, 0.9, w.y);
	vec3 c = vec3(0.36, 0.24, 0.17) * (0.75 + 0.35 * hash(floor(p)));
	c = mix(c, vec3(0.22, 0.2, 0.18), joint);
	float soot = (0.25 + 0.75 * smoothstep(0.05, 1.1, wpos.y)) * (1.0 - 0.5 * smoothstep(0.3, 0.9, abs(wpos.z - 3.5)));
	soot = clamp(soot * (0.9 + 0.4 * fbm(wuv() * 6.0)), 0.0, 0.95);
	ALBEDO = mix(c, vec3(0.025, 0.022, 0.02), soot);
	ROUGHNESS = 0.95;
""",
	"ash": """
	vec2 ap = wuv() * 40.0;
	vec3 c = mix(vec3(0.42, 0.4, 0.38), vec3(0.62, 0.6, 0.57), fbm(ap));
	float coal = smoothstep(0.66, 0.72, fbm(ap * 2.0 + 5.0));
	ALBEDO = mix(c, vec3(0.04, 0.035, 0.03), coal);
	ROUGHNESS = 1.0;
""",
	"crumb": """
	vec2 bp = wuv() * 260.0;
	float holes = smoothstep(0.58, 0.66, fbm(bp));
	ALBEDO = vec3(0.9, 0.82, 0.64) * (0.9 + 0.12 * fbm(bp * 0.5)) * (1.0 - holes * 0.4);
	ROUGHNESS = 0.95;
""",
	"plaster": """
	// Limewash: warm, uneven, greyed by grime near the floor and by candle
	// and hearth soot under the ceiling.
	vec2 p = wuv();
	vec3 c = vec3(0.56, 0.47, 0.34);
	c *= 0.92 + 0.1 * fbm(p * 1.3);
	c *= 0.97 + 0.04 * hash(floor(p * 220.0));
	float grime = smoothstep(0.7, 0.0, wpos.y) * (0.1 + 0.06 * fbm(p * 4.0));
	float soot = smoothstep(2.6, 3.8, wpos.y) * (0.1 + 0.08 * fbm(p * 2.0));
	ALBEDO = c * (1.0 - grime - soot) * vec3(1.0, 0.985, 0.96);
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
	"marble_white": """
	// Carved white marble (chimneypieces): veined, no tile joints.
	vec2 r = vec2(wpos.x + wpos.z, wpos.y) * 3.0;
	float vein = abs(sin((r.x * 0.6 + r.y * 0.45 + fbm(r * 1.7) * 3.0) * 3.2));
	vein = smoothstep(0.1, 0.0, vein);
	vec3 c = vec3(0.9, 0.89, 0.86) * (0.94 + 0.06 * fbm(r * 5.0)) - vein * vec3(0.22, 0.21, 0.2);
	ALBEDO = c;
	ROUGHNESS = 0.36;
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
	// The region kit's brick and dark brick (tools/region_kit/kit.py, sRGB
	// 0.6/0.29/0.21 and 0.42/0.22/0.17), here in linear, so a house drawn
	// from its data stands in the same brick as its neighbours.
	vec3 a = vec3(0.32, 0.069, 0.037);
	vec3 b = vec3(0.147, 0.04, 0.024);
	vec3 c = mix(a, b, mix(hash(cell), 0.5, fade)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
	c = mix(c, vec3(0.12, 0.1, 0.09), step(0.93, hash(cell + 9.0)) * 0.5 * (1.0 - fade));
	ALBEDO = mix(vec3(0.5, 0.47, 0.42), c, m);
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
	// The kit's buff brick (sRGB 0.76/0.63/0.43), in linear.
	vec3 c = mix(vec3(0.54, 0.355, 0.156), vec3(0.4, 0.26, 0.11), mix(hash(cell), 0.5, fade)) * (0.85 + 0.25 * fbm(wuv() * 9.0));
	ALBEDO = mix(vec3(0.5, 0.47, 0.42), c, m);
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
	// A "Lotto" carpet (Ushak, 16th–17th c.) as painted on Dutch tables: a
	// yellow arabesque of serrated, hooked leaves and scrolling stems,
	// outlined dark, on brick red, in a border of cartouches on indigo.
	// Knotted pile: the design is sampled once per knot (3.2 mm), so every
	// edge is stepped at knot scale and dithered where the coverage is
	// partial; each knot is a small tuft with its own shade; the red
	// wanders in bands across the warp (abrash); the pile is worn pale
	// where plates and elbows rest and where it rolls over the table edge.
	// Sizes in metres for the 2.74 x 2.04 m cloth.
	vec2 sz = vec2(2.74, 2.04);
	float K = 0.0032;
	vec2 mc = UV * sz;
	vec2 kn = mc / K;
	vec2 kid = floor(kn);
	float kh = hash(kid);
	float kh2 = hash(kid + 17.3);
	float far = pfade(fwidth(kn) * 0.7);
	vec2 m = mix((kid + 0.5) * K, mc, far);
	float bm = min(min(m.x, sz.x - m.x), min(m.y, sz.y - m.y));
	vec3 red = vec3(0.4, 0.085, 0.05);
	vec3 yel = vec3(0.8, 0.58, 0.18);
	vec3 navy = vec3(0.07, 0.09, 0.2);
	vec3 ivory = vec3(0.82, 0.76, 0.62);
	vec3 green = vec3(0.16, 0.3, 0.22);
	vec3 brown = vec3(0.12, 0.06, 0.05);
	// --- Field -------------------------------------------------------------
	float P = 0.15;
	vec2 g = m / P;
	g += (vec2(fbm(m * 5.0), fbm(m * 5.0 + 3.1)) - 0.5) * 0.06;
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float ek = K / P * 1.2;          // one knot, in cell units
	float leaf = 0.0;
	float outl = 0.0;
	float rib = 0.0;
	vec2 corner = vec2(f.x < 0.0 ? -0.5 : 0.5, f.y < 0.0 ? -0.5 : 0.5);
	for (int i = 0; i < 8; i++) {
		vec2 o = vec2(0.0);
		float ang = 0.7854 + float(i) * 1.5708;
		float len = 0.34;
		float wid = 0.07;
		if (i >= 4) {
			o = corner;
			ang = float(i - 4) * 1.5708;
			len = 0.27;
			wid = 0.06;
		}
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 p = f - o;
		float u = dot(p, dir) / len;
		float v = dot(p, vec2(-dir.y, dir.x));
		float curl = (mod(float(i), 2.0) < 0.5 ? 1.0 : -1.0) * 0.07;
		v -= curl * u * u + curl * 1.6 * smoothstep(0.7, 1.0, u);
		float w = wid * pow(max(sin(3.1416 * clamp(u, 0.0, 1.0)), 0.0), 0.7) * (1.0 + 0.28 * sin(u * 25.0));
		float inside = step(0.0, u) * step(u, 1.0);
		leaf = max(leaf, inside * (1.0 - smoothstep(w - ek, w + ek, abs(v))));
		outl = max(outl, inside * (1.0 - smoothstep(w + ek, w + 3.0 * ek, abs(v))));
		rib = max(rib, inside * step(u, 0.8) * (1.0 - smoothstep(0.004, 0.004 + ek, abs(v))));
	}
	// Scrolling stems: a thin wavy vine along the cell borders, joining
	// the leaf tips into the lattice.
	vec2 fb = 0.5 - abs(f);
	float wv = 0.025 * sin((abs(f.x) > abs(f.y) ? f.y : f.x) * 18.85);
	float stem = abs(min(fb.x, fb.y) - wv);
	float stemc = 1.0 - smoothstep(0.009, 0.009 + ek, stem);
	float stemo = 1.0 - smoothstep(0.009 + ek, 0.009 + 3.0 * ek, stem);
	float ros = 1.0 - smoothstep(0.045, 0.045 + ek, length(f));
	float rosc = 1.0 - smoothstep(0.018, 0.018 + ek, length(f));
	float cdot = 1.0 - smoothstep(0.045, 0.045 + ek, abs(f.x - corner.x) + abs(f.y - corner.y));
	// Dither partial coverage per knot: edges step and fray.
	float near = 1.0 - far;
	leaf = mix(leaf, step(kh, leaf), near);
	outl = mix(outl, step(kh, outl), near);
	stemc = mix(stemc, step(kh2, stemc), near);
	stemo = mix(stemo, step(kh2, stemo), near);
	ros = mix(ros, step(kh, ros), near);
	vec3 c = red;
	c = mix(c, brown, max(outl, stemo) * 0.85);
	c = mix(c, yel, max(leaf, stemc));
	c = mix(c, red * 1.1, rib * leaf * 0.9);
	c = mix(c, mix(navy, green, step(0.5, hash(cell + 3.0))), ros);
	c = mix(c, mix(ivory, yel, 0.5), rosc * 0.8);
	c = mix(c, red * 0.8, cdot);
	// --- Border ------------------------------------------------------------
	float bw = 0.21;
	float along = (min(m.x, sz.x - m.x) < min(m.y, sz.y - m.y)) ? m.y : m.x;
	float ph = fract(along / 0.24) - 0.5;
	float acr = (bm - 0.045) / 0.12 - 0.5;
	vec3 bc = navy;
	float cart = max(abs(ph) / 0.34 + abs(acr) * 0.7, abs(acr) / 0.36);
	bc = mix(bc, yel, step(cart, 1.0));
	bc = mix(bc, red, step(cart, 0.82));
	bc = mix(bc, yel, step(abs(acr), 0.03) * step(cart, 0.7) * step(abs(ph), 0.2));
	float rr = length(vec2((abs(ph) - 0.5) * 0.24, acr * 0.12));
	float petals = 0.025 + 0.008 * cos(atan(acr, abs(ph) - 0.5) * 8.0);
	bc = mix(bc, ivory, step(rr, petals));
	bc = mix(bc, red, step(rr, 0.01));
	float guard_o = step(0.016, bm) * step(bm, 0.04);
	float guard_i = step(0.168, bm) * step(bm, 0.2);
	bc = mix(bc, ivory, guard_o);
	bc = mix(bc, red, guard_o * step(length(vec2(fract(along / 0.03) - 0.5, (bm - 0.028) / 0.03)), 0.22));
	float tre = step(0.0, sin(along / 0.04 * 6.2832) * ((bm - 0.168) / 0.032 - 0.5));
	bc = mix(bc, mix(yel, red, tre), guard_i);
	bc = mix(bc, brown, step(abs(bm - 0.168), 0.003) + step(abs(bm - 0.042), 0.003));
	bc = mix(bc, red * 0.7, step(bm, 0.016));
	c = mix(c, bc, step(bm, bw));
	// --- Dye, pile and wear -------------------------------------------------
	// Abrash: each dye lot of wool gives a band across the warp.
	float band = fbm(vec2(m.x * 1.6, 0.37));
	c = mix(c, c * vec3(0.7, 0.8, 1.1), smoothstep(0.4, 0.58, band));
	c = mix(c, c * vec3(1.12, 1.0, 0.85), smoothstep(0.6, 0.4, fbm(vec2(m.x * 3.1, 7.7))) * 0.7);
	c *= 0.93 + 0.12 * smoothstep(0.3, 0.7, fbm(vec2(m.x * 4.0, 2.2)));
	// Per-knot shade and hue wander.
	c *= mix(vec3(0.86 + 0.18 * kh) * vec3(1.0, 0.97 + 0.06 * kh2, 1.0), vec3(1.0), far);
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float edge = smoothstep(0.95, 0.65, wn.y) * smoothstep(0.1, 0.35, wn.y) * step(0.62, wpos.y);
	vec2 tc = sz * 0.5;
	float rest = 0.0;
	rest += exp(-dot(mc - tc - vec2(-0.2, 0.22), mc - tc - vec2(-0.2, 0.22)) / 0.018);
	rest += exp(-dot(mc - tc - vec2(0.33, 0.22), mc - tc - vec2(0.33, 0.22)) / 0.015);
	rest += exp(-dot((mc - tc - vec2(-0.3, 0.42)) * vec2(0.6, 1.6), (mc - tc - vec2(-0.3, 0.42)) * vec2(0.6, 1.6)) / 0.02);
	rest += exp(-dot((mc - tc - vec2(0.4, -0.42)) * vec2(0.6, 1.6), (mc - tc - vec2(0.4, -0.42)) * vec2(0.6, 1.6)) / 0.02);
	// Forearms resting along both long sides of the top wear a band in
	// from each edge, patchy where people actually sit.
	vec2 dc = abs(mc - tc);
	rest += smoothstep(0.18, 0.36, dc.y) * step(dc.y, 0.47) * step(dc.x, 0.72) * smoothstep(0.45, 0.7, fbm(mc * vec2(3.0, 6.0) + 1.3)) * 1.4;
	float worn = 0.2 * smoothstep(0.58, 0.8, fbm(m * 1.6)) + 0.8 * edge * (0.5 + 0.6 * fbm(m * 18.0)) + 0.7 * clamp(rest, 0.0, 1.0) * (0.6 + 0.5 * fbm(m * 25.0));
	worn = clamp(worn, 0.0, 1.0);
	// Where it is worn the pile is short: colours pale, and the knot rows
	// and the beige warp between them show through.
	vec2 kf = fract(kn) - 0.5;
	float tuft = 1.0 - length(kf * vec2(1.0, 1.3)) * 1.5;
	float warpline = smoothstep(0.38, 0.5, abs(kf.y));
	vec3 warp = vec3(0.62, 0.52, 0.38);
	c = mix(c, mix(c * 1.15, warp, 0.55), worn);
	c = mix(c, warp * 0.9, warpline * worn * near * 0.8);
	// The tuft: each knot rounded, darker in the gaps between knots.
	c *= mix(0.72 + 0.36 * clamp(tuft, 0.0, 1.0) * (1.0 - 0.5 * worn), 1.0, far);
	// Fibre sheen: wool pile catches light at grazing angles.
	float graze = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.0);
	c *= 1.0 + 0.35 * graze;
	ALBEDO = c;
	ROUGHNESS = 1.0;
""",
	"canvas": """
	// A tonal river landscape (after van Goyen and Ruisdael): low land, a
	// church spire and a windmill against a great sky, a band of water.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float hz = 0.3 + 0.015 * sin(uv.x * 9.0);
	// A Dutch sky: grey-blue above, warm haze at the horizon, heaped cumulus
	// lit from above-left.
	vec3 sky = mix(vec3(0.74, 0.71, 0.6), vec3(0.42, 0.48, 0.52), smoothstep(hz, 1.0, uv.y));
	vec2 cp = uv * vec2(2.4, 3.6) + vec2(0.3, 1.7);
	float d = fbm(cp) + 0.5 * fbm(cp * 2.3) - 0.35 * (uv.y - hz);
	float dup = fbm(cp + vec2(-0.05, 0.09)) + 0.5 * fbm((cp + vec2(-0.05, 0.09)) * 2.3) - 0.35 * (uv.y + 0.025 - hz);
	float cl = smoothstep(0.52, 0.72, d) * smoothstep(hz, hz + 0.06, uv.y);
	vec3 ccol = mix(vec3(0.5, 0.5, 0.46), vec3(0.93, 0.88, 0.76), smoothstep(-0.04, 0.05, d - dup));
	sky = mix(sky, ccol, cl);

	vec3 land = mix(vec3(0.24, 0.22, 0.13), vec3(0.42, 0.38, 0.24), smoothstep(0.0, hz, uv.y)) * (0.8 + 0.4 * fbm(uv * vec2(9.0, 30.0)));
	float sunlit = smoothstep(0.5, 0.7, fbm(vec2(uv.x * 3.0, 1.0)));
	land = mix(land, land * 1.5 + vec3(0.06, 0.05, 0.0), sunlit * step(0.12, uv.y));
	float water = step(abs(uv.y - 0.08 - 0.03 * sin(uv.x * 5.0)), 0.025);
	land = mix(land, sky * 0.75, water);
	vec3 c = uv.y > hz ? sky : land;
	float spire = step(abs(uv.x - 0.7), 0.012) * step(hz, uv.y) * step(uv.y, hz + 0.09);
	spire = max(spire, step(abs(uv.x - 0.7), 0.012 * (hz + 0.16 - uv.y) / 0.07) * step(hz + 0.09, uv.y) * step(uv.y, hz + 0.16));
	spire = max(spire, step(abs(uv.x - 0.68), 0.035) * step(hz, uv.y) * step(uv.y, hz + 0.04));
	vec2 wm = uv - vec2(0.25, hz + 0.05);
	float mill = step(abs(wm.x), 0.012) * step(-0.05, wm.y) * step(wm.y, 0.01);
	float blades = max(step(abs(wm.x - wm.y), 0.003), step(abs(wm.x + wm.y), 0.003)) * step(length(wm), 0.06);
	c = mix(c, vec3(0.16, 0.14, 0.11), clamp(spire + mill + blades, 0.0, 1.0));
	// Old varnish: a warm yellowing and a faint craquelure.
	vec2 cq = uv * 90.0;
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(fbm(cq) - 0.5)) * 0.6;
	c *= vec3(1.0, 0.95, 0.82) * mix(1.0, crack, 0.35 * (1.0 - pfade(fwidth(cq) * 0.5)));
	ALBEDO = c;
	ROUGHNESS = 0.22;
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
	// Split oak logs, charred black and cracked where the fire has had them.
	vec2 bp = vec2(wpos.x * 30.0 + wpos.z * 30.0, wpos.y * 3.0);
	vec3 c = vec3(0.24, 0.2, 0.16) * (0.7 + 0.4 * fbm(bp));
	float char = smoothstep(0.35, 0.6, fbm(wpos.xz * 9.0) + (0.25 - wpos.y) * 1.5);
	vec2 ck = wpos.xz * 70.0 + wpos.y * 40.0;
	float cracks = 1.0 - smoothstep(0.0, 0.06, abs(fract(ck.x + 0.3 * fbm(ck * 0.2)) - 0.5) - 0.42);
	vec3 burnt = mix(vec3(0.03, 0.028, 0.026), vec3(0.32, 0.3, 0.28), cracks * 0.6);
	ALBEDO = mix(c, burnt, char);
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
	"kraak": """
	// Kraak porcelain (Chinese export blue-and-white, Wanli to Transitional,
	// c. 1600-1660) and the Delftware that copied it: the body divided into
	// radiating panels with blue borders, each panel with a loose painted
	// motif, solid blue bands at the neck and the foot.
	vec2 uv = UV;
	float v = uv.y;
	vec3 white = vec3(0.94, 0.95, 0.96) * (0.97 + 0.04 * fbm(uv * 30.0));
	vec3 blue = vec3(0.1, 0.17, 0.52);
	float seg = fract(uv.x * 8.0);
	float body = step(0.24, v) * step(v, 0.74);
	float border = smoothstep(0.07, 0.03, min(seg, 1.0 - seg)) * body;
	vec2 pc = vec2((seg - 0.5) * 1.6, (v - 0.49) * 3.2);
	float motif = smoothstep(0.52, 0.6, fbm(vec2(uv.x * 34.0, v * 11.0) + floor(uv.x * 8.0) * 3.1));
	motif = max(motif * 0.85, smoothstep(0.03, 0.0, abs(length(pc) - 0.32)) * 0.9) * body;
	float bands = max(step(v, 0.1), step(0.82, v) * step(v, 0.9)) * 0.9;
	bands = max(bands, smoothstep(0.012, 0.0, abs(v - 0.2)) + smoothstep(0.012, 0.0, abs(v - 0.78)));
	ALBEDO = mix(white, blue * (0.85 + 0.3 * fbm(uv * 50.0)), clamp(max(max(border, motif), bands), 0.0, 1.0));
	ROUGHNESS = 0.12;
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
	// A tonal marine (after de Vlieger and van de Velde): low horizon, a
	// great sky, a grey-green sea with whitecaps, ships under sail.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float hz = 0.27;
	// A Dutch sky: grey-blue above, warm haze at the horizon, heaped cumulus
	// lit from above-left.
	vec3 sky = mix(vec3(0.74, 0.71, 0.6), vec3(0.42, 0.48, 0.52), smoothstep(hz, 1.0, uv.y));
	vec2 cp = uv * vec2(2.4, 3.6) + vec2(0.3, 1.7);
	float d = fbm(cp) + 0.5 * fbm(cp * 2.3) - 0.35 * (uv.y - hz);
	float dup = fbm(cp + vec2(-0.05, 0.09)) + 0.5 * fbm((cp + vec2(-0.05, 0.09)) * 2.3) - 0.35 * (uv.y + 0.025 - hz);
	float cl = smoothstep(0.52, 0.72, d) * smoothstep(hz, hz + 0.06, uv.y);
	vec3 ccol = mix(vec3(0.5, 0.5, 0.46), vec3(0.93, 0.88, 0.76), smoothstep(-0.04, 0.05, d - dup));
	sky = mix(sky, ccol, cl);

	vec3 sea = mix(vec3(0.22, 0.25, 0.21), vec3(0.42, 0.44, 0.38), smoothstep(0.0, hz, uv.y));
	sea *= 0.85 + 0.3 * fbm(vec2(uv.x * 14.0, uv.y * 40.0));
	float cap = smoothstep(0.72, 0.8, fbm(vec2(uv.x * 30.0, uv.y * 90.0))) * smoothstep(hz, 0.02, uv.y);
	sea = mix(sea, vec3(0.8, 0.78, 0.7), cap * 0.7);
	sea = mix(sea, vec3(0.62, 0.6, 0.52), smoothstep(0.012, 0.0, abs(uv.y - hz + 0.004)) * 0.5);
	vec3 c = uv.y > hz ? sky : sea;
	for (int i = 0; i < 3; i++) {
		vec3 sp = i == 0 ? vec3(0.62, hz + 0.01, 1.0) : (i == 1 ? vec3(0.24, hz + 0.004, 0.45) : vec3(0.86, hz + 0.002, 0.28));
		vec2 q = (uv - sp.xy) / sp.z * vec2(1.46, 1.0);
		float hull = step(abs(q.x - 0.01), 0.075 + q.y * 1.2) * step(-0.028, q.y) * step(q.y, 0.0);
		hull = max(hull, step(0.05, q.x) * step(q.x, 0.09) * step(q.y, 0.025) * step(-0.02, q.y));
		float masts = 0.0;
		float sails = 0.0;
		for (int m = 0; m < 3; m++) {
			float mx = -0.045 + float(m) * 0.045;
			float mh = m == 1 ? 0.2 : 0.16;
			masts += step(abs(q.x - mx), 0.0025) * step(0.0, q.y) * step(q.y, mh);
			for (int k = 0; k < 2; k++) {
				float y0 = 0.025 + float(k) * 0.07;
				float w = (k == 0 ? 0.032 : 0.024) * (1.0 + 0.25 * sin((q.y - y0) * 40.0));
				sails += step(abs(q.x - mx - 0.006), w) * step(y0, q.y) * step(q.y, y0 + 0.055);
			}
		}
		sails = clamp(sails, 0.0, 1.0);
		vec3 sailc = mix(vec3(0.86, 0.8, 0.66), vec3(0.55, 0.52, 0.45), smoothstep(-0.02, 0.06, q.x));
		float refl = step(abs(q.x), 0.08) * step(-0.07, q.y) * step(q.y, -0.028) * (0.5 + 0.5 * sin(q.y * 300.0));
		c = mix(c, c * 0.6, refl * 0.5);
		c = mix(c, sailc, sails);
		c = mix(c, vec3(0.12, 0.09, 0.07), clamp(hull + masts, 0.0, 1.0));
	}
	// Old varnish: a warm yellowing and a faint craquelure.
	vec2 cq = uv * 90.0;
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(fbm(cq) - 0.5)) * 0.6;
	c *= vec3(1.0, 0.95, 0.82) * mix(1.0, crack, 0.35 * (1.0 - pfade(fwidth(cq) * 0.5)));
	ALBEDO = c;
	ROUGHNESS = 0.22;
""",
	"canvas_still": """
	// A breakfast piece: dark ground, a table edge, a roemer, a peeled
	// lemon on a pewter dish, a loaf.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec3 c = vec3(0.1, 0.09, 0.06) * (0.8 + 0.4 * fbm(uv * 4.0));
	c += vec3(0.08, 0.07, 0.04) * smoothstep(0.6, 0.0, length(uv - vec2(0.65, 0.6)));
	float table = step(uv.y, 0.3);
	c = mix(c, vec3(0.3, 0.26, 0.18) * (0.8 + 0.3 * fbm(uv * vec2(20.0, 3.0))), table);
	vec2 gq = (uv - vec2(0.36, 0.48)) * vec2(1.0, 0.55);
	float glass = step(length(gq), 0.11) * step(0.38, uv.y);
	c = mix(c, mix(vec3(0.3, 0.38, 0.25), vec3(0.7, 0.76, 0.6), smoothstep(0.05, -0.08, gq.x)), glass * 0.7);
	c = mix(c, vec3(0.9, 0.92, 0.85), step(length(gq - vec2(-0.05, 0.04)), 0.012) * glass);
	float stem = step(abs(uv.x - 0.36), 0.02) * step(0.3, uv.y) * step(uv.y, 0.4);
	c = mix(c, vec3(0.3, 0.38, 0.25), stem);
	vec2 dq = (uv - vec2(0.62, 0.3)) * vec2(0.55, 2.4);
	float dish = step(length(dq), 0.15);
	c = mix(c, mix(vec3(0.35, 0.35, 0.33), vec3(0.75, 0.74, 0.7), smoothstep(0.1, -0.1, dq.x)), dish);
	vec2 lq = (uv - vec2(0.64, 0.34)) * vec2(1.0, 1.5);
	float lem = step(length(lq), 0.065);
	c = mix(c, mix(vec3(0.55, 0.38, 0.06), vec3(0.95, 0.78, 0.25), smoothstep(0.04, -0.05, lq.x)), lem);
	float peel = step(abs(uv.y - 0.27 - 0.03 * sin(uv.x * 40.0)), 0.008) * step(0.66, uv.x) * step(uv.x, 0.8);
	c = mix(c, vec3(0.85, 0.66, 0.15), peel);
	vec2 bq = (uv - vec2(0.18, 0.36)) * vec2(1.0, 1.6);
	float loaf = step(length(bq), 0.1);
	c = mix(c, mix(vec3(0.3, 0.17, 0.07), vec3(0.65, 0.42, 0.2), smoothstep(0.06, -0.06, bq.x)), loaf);
	// Old varnish: a warm yellowing and a faint craquelure.
	vec2 cq = uv * 90.0;
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(fbm(cq) - 0.5)) * 0.6;
	c *= vec3(1.0, 0.95, 0.82) * mix(1.0, crack, 0.35 * (1.0 - pfade(fwidth(cq) * 0.5)));
	ALBEDO = c;
	ROUGHNESS = 0.22;
""",
	"canvas_portrait": """
	// A burgher's portrait: dark ground lighter behind the lit side of the
	// head, black coat, a flat white collar (bef), long hair, a three-
	// quarter face modelled by light from the left.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 p = uv * vec2(0.8, 1.0);
	vec3 c = vec3(0.08, 0.07, 0.05) * (0.85 + 0.3 * fbm(uv * 3.0));
	c += vec3(0.1, 0.08, 0.05) * exp(-dot(uv - vec2(0.3, 0.7), uv - vec2(0.3, 0.7)) * 9.0);
	float coat = step(length((p - vec2(0.4, -0.06)) * vec2(1.0, 1.35)), 0.38);
	c = mix(c, vec3(0.035, 0.03, 0.03) * (0.8 + 0.5 * smoothstep(0.2, 0.0, p.x - 0.3)), coat);
	vec2 hc = p - vec2(0.385, 0.6);
	float hair = step(length(hc * vec2(1.0, 0.82)), 0.165) * step(0.38, uv.y);
	c = mix(c, vec3(0.13, 0.08, 0.05) * (0.7 + 0.6 * fbm(vec2(uv.x * 40.0, uv.y * 6.0))), hair);
	vec2 cc = uv - vec2(0.48, 0.405);
	float collar = step(abs(cc.x), 0.12 + (0.04 - cc.y) * 0.9) * step(-0.07, cc.y) * step(cc.y, 0.04);
	vec3 linen = vec3(0.9, 0.88, 0.82) * (0.8 + 0.25 * smoothstep(0.1, -0.08, cc.x));
	linen *= 1.0 - 0.15 * smoothstep(0.004, 0.0, abs(cc.x));
	c = mix(c, linen, collar);
	vec2 fq = (p - vec2(0.37, 0.615)) / vec2(0.09, 0.125);
	float face = step(length(fq), 1.0);
	float lit = smoothstep(0.7, -0.5, fq.x) * (1.0 - 0.25 * smoothstep(0.3, 1.0, length(fq)));
	vec3 flesh = mix(vec3(0.42, 0.27, 0.19), vec3(0.88, 0.7, 0.56), lit);
	flesh = mix(flesh, vec3(0.8, 0.5, 0.42), 0.25 * exp(-dot(fq - vec2(-0.35, -0.2), fq - vec2(-0.35, -0.2)) * 6.0));
	float eyes = step(length((fq - vec2(-0.38, 0.18)) * vec2(1.0, 2.0)), 0.13) + step(length((fq - vec2(0.3, 0.18)) * vec2(1.3, 2.0)), 0.11);
	float brows = step(abs(fq.y - 0.36 - 0.05 * cos(fq.x * 3.0)), 0.035) * step(abs(fq.x + 0.04), 0.65);
	float nose = smoothstep(0.08, 0.0, abs(fq.x - 0.08 + fq.y * 0.15)) * step(-0.3, fq.y) * step(fq.y, 0.15);
	float mouth = step(abs(fq.y + 0.5), 0.03) * step(abs(fq.x + 0.02), 0.26);
	float tache = step(abs(fq.y + 0.4), 0.04) * step(abs(fq.x + 0.02), 0.3) * 0.6;
	flesh = mix(flesh, vec3(0.1, 0.06, 0.04), clamp(eyes + brows * 0.8 + mouth * 0.7 + tache, 0.0, 1.0));
	flesh = mix(flesh, flesh * 0.65, nose);
	c = mix(c, flesh, face);
	// Old varnish: a warm yellowing and a faint craquelure.
	vec2 cq = uv * 90.0;
	float crack = 1.0 - smoothstep(0.0, 0.035, abs(fbm(cq) - 0.5)) * 0.6;
	c *= vec3(1.0, 0.95, 0.82) * mix(1.0, crack, 0.35 * (1.0 - pfade(fwidth(cq) * 0.5)));
	ALBEDO = c;
	ROUGHNESS = 0.22;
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
	ALBEDO = vec3(0.8, 0.77, 0.69) * (0.9 + 0.08 * fbm(wuv() * 40.0)) * mix(0.94 + 0.06 * weave, 1.0, pfade(fwidth(wv) / 6.28));
	ROUGHNESS = 0.9;
""",
	"iron": """
	ALBEDO = vec3(0.07, 0.065, 0.06) * (0.8 + 0.4 * fbm(wuv() * 20.0));
	METALLIC = 0.6;
	ROUGHNESS = 0.6;
""",
	"fireback": """
	// Cast-iron fireback with an arched top and a relief: a moulded border,
	// a shield under a crown and the date. Height field shading only.
	vec2 q = vec2(wpos.z - 3.5, wpos.y - 0.03);
	float hgt = 0.0;
	float frame = smoothstep(0.03, 0.0, abs(max(abs(q.x) - 0.44, abs(q.y - 0.4) - 0.36)));
	vec2 sh = (q - vec2(0.0, 0.4)) * vec2(1.0, 0.8);
	float shield = smoothstep(0.012, 0.0, abs(max(abs(sh.x) - 0.15 + max(-sh.y, 0.0) * 0.6, abs(sh.y) - 0.17)));
	float charge = step(length(sh - vec2(0.0, 0.02)), 0.06) * 0.7;
	vec2 cr = q - vec2(0.0, 0.66);
	float crown = step(abs(cr.x), 0.12) * step(0.0, cr.y) * step(cr.y, 0.03 + 0.04 * step(0.5, fract(cr.x * 16.0)));
	float date = step(abs(q.y - 0.12), 0.025) * step(abs(q.x), 0.12) * step(0.4, fract(q.x * 33.0));
	hgt = clamp(frame + shield + charge + crown + date * 0.8, 0.0, 1.0);
	float soot = smoothstep(0.1, 0.8, q.y);
	vec3 iron = mix(vec3(0.09, 0.075, 0.065), vec3(0.04, 0.035, 0.03), soot) * (0.75 + 0.5 * fbm(q * 30.0));
	iron = mix(iron, vec3(0.2, 0.16, 0.13), hgt * 0.75);
	iron = mix(iron, vec3(0.25, 0.12, 0.06), 0.25 * smoothstep(0.6, 0.85, fbm(q * 12.0)) * (1.0 - soot));
	ALBEDO = iron;
	METALLIC = 0.35;
	ROUGHNESS = mix(0.8, 0.5, hgt);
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
	vec3 c = vec3(0.8, 0.74, 0.6) * (0.9 + 0.1 * fbm(wuv() * 20.0));
	c *= 1.0 - 0.18 * smoothstep(0.05, 0.0, abs(uv.x - 0.5)) * step(uv.x, 0.5);
	c *= 1.0 - 0.08 * smoothstep(0.5, 0.0, min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y)) * 10.0);
	ALBEDO = mix(c, vec3(0.2, 0.15, 0.1), ink * 0.85);
	ROUGHNESS = 0.9;
""",
	"bread": """
	// Crust of a round loaf, in the loaf's own space: deep brown where it
	// rose highest, a paler bloom low on the sides, three scores opened in
	// the oven showing pale crumb with dark, singed "ears" along their
	// lips, pores, and a dusting of flour on the crown.
	vec3 lp = (inverse(MODEL_MATRIX) * vec4(wpos, 1.0)).xyz;
	vec3 wn = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec2 bp = wuv() * 60.0;
	float up = clamp(lp.y / 0.04, -1.0, 1.0);
	vec3 c = mix(vec3(0.25, 0.12, 0.04), vec3(0.12, 0.05, 0.018), smoothstep(-0.6, 0.6, up));
	c *= 0.78 + 0.4 * fbm(bp);
	float pores = smoothstep(0.62, 0.7, fbm(bp * 3.0));
	c *= 1.0 - pores * 0.3;
	// Scores: parallel cuts across the crown, curved, fading out low down.
	float sc = lp.x * 1.0 + 0.25 * lp.z * lp.z / 0.05;
	float cell = fract(sc / 0.026 + 0.5) - 0.5;
	float lane = abs(floor(sc / 0.026 + 0.5));
	float reach = step(lane, 1.0) * smoothstep(-0.2, 0.25, up) * smoothstep(0.052, 0.03, abs(lp.z));
	float wid = 0.14 + 0.08 * fbm(lp.xz * 140.0);
	float cut = smoothstep(wid, wid * 0.55, abs(cell)) * reach;
	float ear = smoothstep(wid + 0.1, wid + 0.02, abs(cell)) * reach * (1.0 - cut);
	c = mix(c, c * 0.45, ear);
	vec3 crumb = vec3(0.78, 0.6, 0.36) * (0.85 + 0.25 * fbm(lp.xz * 300.0));
	c = mix(c, crumb, cut);
	float flour = smoothstep(0.6, 0.75, fbm(lp.xz * 220.0 + 4.0)) * smoothstep(0.55, 0.95, up) * (1.0 - cut);
	flour += 0.5 * step(0.9, hash(floor(lp.xz * 900.0))) * smoothstep(0.4, 0.9, up);
	c = mix(c, vec3(0.88, 0.84, 0.76), clamp(flour, 0.0, 1.0) * 0.7);
	ALBEDO = c;
	ROUGHNESS = mix(0.8, 0.95, cut + flour);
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
	"hessian": Color(0.52, 0.42, 0.28),
	"wool_red": Color(0.46, 0.1, 0.07), "wool_black": Color(0.05, 0.04, 0.05), "skin": Color(0.84, 0.62, 0.5),
	"crumb": Color(0.88, 0.8, 0.62), "ash": Color(0.5, 0.48, 0.46), "firebrick": Color(0.2, 0.16, 0.13),
	"plaster": Color(0.9, 0.88, 0.82), "delft": Color(0.8, 0.82, 0.88), "marble": Color(0.6, 0.6, 0.6), "marble_white": Color(0.88, 0.87, 0.84),
	"wood": Color(0.25, 0.15, 0.08), "planks": Color(0.45, 0.3, 0.18), "brick": Color(0.5, 0.2, 0.12),
	"brick_buff": Color(0.6, 0.45, 0.28), "stone": Color(0.7, 0.7, 0.65), "cobbles": Color(0.38, 0.36, 0.33),
	"carpet": Color(0.5, 0.1, 0.06), "canvas": Color(0.5, 0.5, 0.4), "gilt": Color(0.7, 0.55, 0.25),
	"brass": Color(0.8, 0.62, 0.3), "ebony": Color(0.05, 0.04, 0.03), "cream": Color(0.86, 0.82, 0.72),
	"green_paint": Color(0.08, 0.2, 0.15), "wax": Color(0.95, 0.92, 0.82), "leaves": Color(0.25, 0.4, 0.15),
	"bark": Color(0.24, 0.2, 0.16), "dark": Color(0.02, 0.02, 0.02),
	"oak": Color(0.36, 0.22, 0.11), "walnut": Color(0.22, 0.13, 0.07), "leather": Color(0.3, 0.12, 0.06),
	"porcelain": Color(0.85, 0.88, 0.95), "kraak": Color(0.78, 0.82, 0.92), "pewter": Color(0.6, 0.6, 0.58), "lemon": Color(0.92, 0.72, 0.12),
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


## Locked: the street's shells are built on worker threads (RegionStreet).
func get_mat(name: String) -> Material:
	_lock.lock()
	var m := _get_mat_unlocked(name)
	_lock.unlock()
	return m


func _get_mat_unlocked(name: String) -> Material:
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
		if style == "region":
			var t: Array = TOY.get(name, [0.0, 0.0, Color(0, 0, 0), 0.0])
			var b: Color = t[2]
			var consts := "const float COAT = %.3f;\nconst float SHEEN = %.3f;\nconst vec3 BACK = vec3(%.3f, %.3f, %.3f);\nconst float BUMP_K = %.3f;\n" % [t[0], t[1], b.r, b.g, b.b, t[3]]
			var snow := SNOW if name in SNOW_ON else ""
			sh.code = "shader_type spatial;\n" + modes + consts + COMMON + REGION_LIGHT + "void fragment() {" + BODIES[name] + BUMP + "\n\tALBEDO = lk_grade(ALBEDO);\n" + snow + "}\n"
		elif style == "toy":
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


## By night (RegionDay's day_night) about one window in five shows a
## candle's light, chosen by where it is: glass shaders add this.
const NIGHT_GLOW := """
	if (day_night > 0.01) {
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float lit = step(0.8, hash(floor(wp.xz / 1.6) + floor(wp.y / 2.8) * 17.0));
		EMISSION = vec3(1.0, 0.6, 0.28) * 0.9 * lit * day_night * GLOW_MASK;
	}
"""


## Locked: the street's shells are built on worker threads (RegionStreet).
func glass() -> Material:
	_lock.lock()
	var m := _glass_unlocked()
	_lock.unlock()
	return m


func _glass_unlocked() -> Material:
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
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_opaque;\nglobal uniform float day_night;\n" + COMMON + "void fragment() {" + lead + NIGHT_GLOW.replace("GLOW_MASK", "1.0") + "}\n"
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_cache["glass"] = sm
	names[sm] = "glass"
	return sm


## Glass for street shells, which have no rooms behind it: opaque, the dark
## of an unlit room with the sky's sheen, so nobody sees through an empty
## house. Leaded panes keep their cames.
func shell_glass(leaded: bool) -> Material:
	_lock.lock()
	var key := "shell_glass_%s" % leaded
	if not _cache.has(key):
		var sh := Shader.new()
		var cames := "float l = 1.0;"
		if leaded:
			cames = """vec2 p = UV * vec2(3.0, 4.0);
	vec2 f = fract(p);
	float l = step(0.05, f.x) * step(f.x, 0.95) * step(0.05, f.y) * step(f.y, 0.95);"""
		# By night (RegionDay) about one window in five shows a candle's
		# light, chosen by where the window is, warmer low in the pane.
		sh.code = "shader_type spatial;\nrender_mode cull_disabled;\nglobal uniform float day_night;\n" + COMMON + """
void fragment() {
	%s
	float up = 1.0 - UV.y;
	vec3 pane = mix(vec3(0.018, 0.02, 0.022), vec3(0.05, 0.06, 0.07), up);
	ALBEDO = mix(vec3(0.06), pane, l);
	ROUGHNESS = mix(0.6, 0.08, l);
	METALLIC = 0.0;
	SPECULAR = mix(0.5, 0.8, l);
	if (day_night > 0.01) {
		vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float lit = step(0.8, hash(floor(wp.xz / 1.6) + floor(wp.y / 2.8) * 17.0));
		EMISSION = vec3(1.0, 0.6, 0.28) * (0.6 + 0.8 * UV.y) * 1.4 * lit * l * day_night;
	}
}
""" % cames
		var sm := ShaderMaterial.new()
		sm.shader = sh
		_cache[key] = sm
		names[sm] = key
	var m: Material = _cache[key]
	_lock.unlock()
	return m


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
	ROUGHNESS = 0.09;
	SPECULAR = 0.35;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_cache["roemer"] = sm
	names[sm] = "roemer"
	return sm


## Leaded glazing for a cross window: rectangular quarries in lead cames,
## slightly uneven crown glass, and optionally a painted heraldic roundel.
## Locked: the street's shells are built on worker threads (RegionStreet).
func leaded(cols: float, rows: float, roundel: bool) -> Material:
	_lock.lock()
	var m := _leaded_unlocked(cols, rows, roundel)
	_lock.unlock()
	return m


func _leaded_unlocked(cols: float, rows: float, roundel: bool) -> Material:
	var key := "leaded_%d_%d_%s" % [cols, rows, roundel]
	if _cache.has(key):
		return _cache[key]
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nrender_mode cull_disabled, depth_draw_opaque;\nglobal uniform float day_night;\n" + COMMON + """
void fragment() {
	vec2 p = UV * vec2(%.1f, %.1f);
	vec2 cell = floor(p);
	vec2 f = fract(p);
	vec2 w = fwidth(p);
	float lead = 1.0 - aband(f.x, 0.05, 0.95, w.x) * aband(f.y, 0.05, 0.95, w.y);
	vec3 tint = vec3(0.74, 0.82, 0.76) * (0.92 + 0.12 * hash(cell));
	float e = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float rim = 1.0 - smoothstep(0.05, 0.2, e);
	float seed = step(0.93, hash(floor(p * 9.0))) * (1.0 - smoothstep(0.0, 0.25, length(fract(p * 9.0) - 0.5)));
	vec3 c = tint * (1.0 - 0.3 * rim) + seed * 0.25;
	float a = 0.16 + 0.06 * hash(cell + 3.0) + 0.22 * rim;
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
""" % [cols, rows, "true" if roundel else "false"] + NIGHT_GLOW.replace("GLOW_MASK", "(1.0 - lead)") + "\n}\n"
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
## Locked: the street's shells are built on worker threads (RegionStreet).
func section_cap() -> Material:
	_lock.lock()
	var m := _section_cap_unlocked()
	_lock.unlock()
	return m


func _section_cap_unlocked() -> Material:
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
