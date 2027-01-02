// The region's buildings, trees and pieces. Colour from the vertices (sRGB);
// the alpha is the surface kind in eighths (tools/region_kit/kit.py): 8 plain,
// 7 dressed stone, 6 brick, 5 roof tiles, 4 thatch, 3 leaded glass, 2 boards,
// 1 slate, 0 leaves.
// In the toy and painterly looks each kind gets its detail drawn in world
// space (fading where it would shimmer), and walls get damp and grime low
// down and rain streaks.
#include "res://assets/shaders/look_noise.gdshaderinc"
#include "res://assets/shaders/look_light.gdshaderinc"

// Tufts, reeds and flowers (Vegetation's material sets 1): they take the
// grass's colour through the year.
uniform float plant = 0.0;

varying vec3 wpos;
varying vec3 wnrm;
varying float ly;

float aband_(float x, float lo, float hi, float w) {
	w = max(w, 1e-4);
	return clamp((x - lo) / w + 0.5, 0.0, 1.0) * clamp((hi - x) / w + 0.5, 0.0, 1.0);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	ly = VERTEX.y;
}

void fragment() {
#ifdef PLANTS
	// Blades are single sheets drawn from both sides: the back face's
	// normal is flipped by the renderer; turn it up again, so the plant
	// is lit as the ground under it is.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
#endif
	vec3 c = lk_srgb(COLOR.rgb);
	float rough = 0.85;
	float spec = 0.3;
	if (plant > 0.5) {
		// Grass, reeds and flowers through the year; dead and straw-pale
		// once the trees are bare.
		c *= season_grass;
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		c = mix(c, vec3(l * 1.25, l * 1.0, l * 0.55), season.x * 0.75);
	}
	// The year on the trees (RegionSeason): leaves turned (season.w) and
	// gone (season.x), but not on firs; twig colour where they're gone.
	vec3 twig = vec3(0.075, 0.06, 0.05);
	if (look_style != 0) {
		int kind = int(round(COLOR.a * 8.0));
		vec3 n = abs(wnrm);
		bool wall = n.y < 0.7;
		vec2 uv = n.y > max(n.x, n.z) ? wpos.xz : (n.x > n.z ? wpos.zy : wpos.xy);
		float fw = length(fwidth(uv));
		float near = 1.0 - smoothstep(0.02, 0.06, fw);
		float mid = 1.0 - smoothstep(0.1, 0.6, fw);
		c *= 1.0 + (lk_fbm(uv * 1.7) - 0.5) * 0.2 * mid;
		// Down the slope, for roofs: strands and tile courses follow it.
		vec2 down = length(wnrm.xz) > 0.01 ? normalize(wnrm.xz) : vec2(1.0, 0.0);
		float across = dot(wpos.xz, vec2(-down.y, down.x));
		float along = dot(wpos.xz, down) + wpos.y * 1.2;
		if (kind == 6 && wall) {
			// Brick, 0.21 x 0.07 m in running bond, lime mortar; each brick a
			// shade of its own, some overburnt dark, weathered in patches.
			vec2 b = vec2(uv.x / 0.23, uv.y / 0.075);
			float row = floor(b.y);
			b.x += mod(row, 2.0) * 0.5;
			vec2 f = fract(b);
			float mortar = 1.0 - aband_(f.x, 0.06, 1.0, fwidth(b.x)) * aband_(f.y, 0.12, 1.0, fwidth(b.y));
			float hb = lk_hash(floor(b) + 3.0);
			vec3 brick = c * (1.0 + (hb - 0.5) * 0.25) * (hb > 0.93 ? 0.6 : 1.0);
			c = mix(c, mix(brick, vec3(0.5, 0.47, 0.42), mortar * 0.7), near);
			float weather = smoothstep(0.5, 0.8, lk_fbm(uv * 0.5 + 7.0));
			c = mix(c, c * vec3(0.85, 0.82, 0.8) + vec3(0.03), weather * 0.5 * mid);
		} else if (kind == 7 && wall) {
			// Dressed stone in courses, fine joints.
			vec2 b = vec2(uv.x / 0.6, uv.y / 0.3);
			b.x += mod(floor(b.y), 2.0) * 0.5;
			vec2 f = fract(b);
			float joint = 1.0 - aband_(f.x, 0.02, 1.0, fwidth(b.x)) * aband_(f.y, 0.04, 1.0, fwidth(b.y));
			c *= (1.0 + (lk_hash(floor(b)) - 0.5) * 0.08) * mix(1.0, 0.8, joint * near);
		} else if (kind == 5) {
			// Pantiles: courses down the slope, each tile's S-curve a
			// light ridge and a dark trough, tiles of slightly different
			// firing, the lower courses darker with lichen.
			float t = across / 0.21;
			float k2 = along / 0.32;
			float wave = sin(t * 6.2832);
			float lap = smoothstep(0.0, 0.18, fract(k2));
			float ht = lk_hash(vec2(floor(t), floor(k2)));
			vec3 tile = c * (1.0 + wave * 0.16 * near) * mix(0.7, 1.0, lap * near + (1.0 - near)) * (1.0 + (ht - 0.5) * 0.18 * mid);
			float lichen = smoothstep(0.55, 0.8, lk_fbm(wpos.xz * 0.6 + 3.0));
			c = mix(tile, tile * vec3(0.75, 0.8, 0.65), lichen * 0.5);
			rough = 0.55;
			spec = 0.4;
		} else if (kind == 4) {
			// Thatch: reed strands down the slope, darker in streaks,
			// greyed and mossy in patches.
			float strand = lk_noise(vec2(across * 28.0, along * 1.2));
			c *= 1.0 + (strand - 0.5) * 0.35 * (1.0 - smoothstep(0.01, 0.05, fw));
			float weather = smoothstep(0.45, 0.75, lk_fbm(wpos.xz * 0.35 + wpos.y));
			c = mix(c, c * vec3(0.72, 0.74, 0.7), weather * 0.6);
			float moss = smoothstep(0.6, 0.85, lk_fbm(wpos.xz * 0.5 + 11.0));
			c = mix(c, vec3(0.13, 0.17, 0.07), moss * 0.55);
			rough = 0.95;
			spec = 0.1;
		} else if (kind == 3) {
			// Leaded glass: small panes, a slight tint per pane; smooth, so
			// it takes the sky.
			vec2 b = uv / vec2(0.14, 0.18);
			vec2 f = fract(b);
			float lead = 1.0 - aband_(f.x, 0.07, 0.93, fwidth(b.x)) * aband_(f.y, 0.06, 0.94, fwidth(b.y));
			c = mix(c * (0.9 + lk_hash(floor(b)) * 0.3), vec3(0.04), lead * near);
			rough = mix(0.04, 0.6, lead * near);
			spec = 0.9;
		} else if (kind == 1) {
			// Slates, small and square-cut in courses, each a little
			// different, lighter where weathered.
			vec2 b = vec2(across / 0.3, along / 0.2);
			b.x += mod(floor(b.y), 2.0) * 0.5;
			vec2 f = fract(b);
			float hs = lk_hash(floor(b) + 7.0);
			c *= (1.0 + (hs - 0.5) * 0.22 * mid) * mix(1.0, 0.75, (1.0 - smoothstep(0.0, 0.15, f.y)) * near);
			rough = 0.6;
			spec = 0.45;
		} else if (kind == 0) {
			// Leaves: the crowns' clusters and the cards over them. A card
			// (u > 0: its shape in whole u, 0 broad, 1 narrow willow, 2 fir) gets a
			// sprig drawn on it, a stem with leaves alternating up it, and
			// the rest cut away, which breaks the crown's outline. Far off
			// the leaves fatten, so the sprig holds together rather than
			// shimmering. Clumps of light and shade over it all; matt.
			if (UV.x > 0.005) {
				float shape = floor(UV.x);
				vec2 q = vec2(fract(UV.x), 1.0 - UV.y);
				float grow = 1.0 + clamp(length(fwidth(q)) * 3.0, 0.0, 0.45);
				float best = -1.0;
				float vein = 1.0;
				float id = 0.0;
				if (shape > 1.5) {
					// A fir's spray (shape 2): a comb of needles both sides
					// of the stem, swept forward, shortening to the tip.
					float dx = abs(q.x - 0.5);
					float reach = 0.34 * (1.0 - 0.6 * q.y) * grow;
					float row = (q.y - dx * 0.7) / 0.065;
					float f = fract(row);
					float w = min(0.45 * grow, 0.8);
					if (q.y > 0.04 && q.y < 0.95 && dx < reach && f < w) {
						best = 1.0 - dx / reach;
						vein = f / w;
						id = floor(row) * 2.0 + step(0.5, q.x);
					}
				}
				for (int i = 0; i < (shape > 1.5 ? 0 : 9); i++) {
					float t = 0.1 + 0.095 * float(i);
					float side = i == 8 ? 0.0 : (i % 2 == 0 ? 1.0 : -1.0);
					float ang = side * (shape > 0.5 ? 0.4 : 0.75);
					vec2 dir = vec2(sin(ang), cos(ang));
					vec2 rel = q - vec2(0.5, t);
					float lx = dot(rel, dir) / ((shape > 0.5 ? 0.36 : 0.27) * (1.0 - 0.35 * t) * grow);
					float wid = (shape > 0.5 ? 0.03 : 0.075) * grow * sin(3.1416 * clamp(lx, 0.0, 1.0)) + 1e-4;
					float ac = abs(dot(rel, vec2(dir.y, -dir.x)));
					float e = (lx > 0.0 && lx < 1.0) ? 1.0 - ac / wid : -1.0;
					if (e > best) {
						best = e;
						vein = ac / wid;
						id = float(i);
					}
				}
				bool stem = abs(q.x - 0.5) < 0.012 * grow && q.y < 0.9;
				// Leaves fall patch by patch: where they're gone the sprig
				// is its stem and leaf ribs, a spray of twigs.
				bool gone = shape < 1.5 && lk_hash(floor(wpos.xz * 1.4) + floor(wpos.y * 1.4) * 3.7) < season.x;
				if (gone) {
					if (!(stem || (best > 0.0 && vein < 0.16 * grow))) {
						discard;
					}
					c = twig;
				} else {
					if (best <= 0.0 && !stem) {
						discard;
					}
					c *= mix(0.82, 1.15, lk_hash(vec2(id, floor(wpos.x * 2.0) + floor(wpos.z * 2.0) * 7.0)));
					c *= mix(0.8, 1.0, smoothstep(0.0, 0.25, vein));
				}
				if (shape > 1.5) {
					c /= season_leaf;
				}
			} else {
				// A cluster's core under the cards (its UV (0, 1) after
				// glTF's flip; stand-ins and firs have none): the crown's
				// shaded inside. Bare, it thins to a haze of twigs.
				float lace = lk_noise(wpos.xz * 5.0 + vec2(wpos.y * 3.0));
				if (lace < season.x * (UV.y > 0.5 ? 0.85 : 0.6)) {
					discard;
				}
				if (UV.y > 0.5) {
					c *= 0.55;
				}
				c = mix(c, twig, smoothstep(0.2, 0.7, season.x));
			}
			// Leaves still on: spring's fresh green to summer's dark, then
			// autumn's yellows and browns, a tree at a time.
			float tree = lk_hash(floor(wpos.xz / 5.0) + 31.0);
			vec3 turned = mix(vec3(0.42, 0.24, 0.03), vec3(0.2, 0.07, 0.015), tree) * (0.8 + 0.4 * lk_hash(floor(wpos.xz * 2.0)));
			c *= season_leaf;
			c = mix(c, turned, season.w * (0.55 + 0.45 * tree) * (1.0 - step(1.5, floor(UV.x))));
			float clump = lk_fbm(wpos.xz * 1.6 + wpos.y * 1.3);
			c *= mix(0.68, 1.15, smoothstep(0.25, 0.75, clump));
			c *= mix(0.78, 1.05, wnrm.y * 0.5 + 0.5);
			rough = 1.0;
			spec = 0.05;
		} else if (kind == 2 && wall) {
			// Boards, lapped, 22 cm; a shadow under each lap.
			float v = uv.y / 0.22;
			float lap = smoothstep(0.0, 0.12, fract(v));
			float grain = lk_noise(vec2(uv.x * 2.0, v * 8.0)) - 0.5;
			c *= mix(1.0, mix(0.6, 1.0, lap) * (1.0 + grain * 0.15), near);
		}
		if (wall && kind != 3) {
			// Damp and splashed dirt low on the walls, a ragged line.
			float edge = 0.55 + 0.35 * lk_noise(vec2(uv.x * 1.3, 2.0));
			c *= mix(0.7, 1.0, smoothstep(0.05, edge, ly));
			// Rain streaks down from sills and eaves.
			float streak = smoothstep(0.62, 0.9, lk_noise(vec2(uv.x * 4.0, ly * 0.25)));
			c *= 1.0 - streak * 0.12 * mid;
		}
		c = lk_grade(c);
		if (season.y > 0.001 && plant < 0.5) {
			// Snow on roofs and on what faces up; lightly on boughs.
			float roof = (kind == 5 || kind == 4 || kind == 1) ? 1.0 : (kind == 0 ? 0.5 : 0.0);
			float lie = lk_snow(max(wnrm.y, roof * smoothstep(0.25, 0.45, wnrm.y)), wpos.xz) * max(roof, step(0.7, wnrm.y));
			c = mix(c, vec3(0.56, 0.58, 0.62), lie);
		}
	}
	ALBEDO = c;
	ROUGHNESS = rough;
	SPECULAR = spec;
}
