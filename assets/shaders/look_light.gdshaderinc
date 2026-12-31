// The region's lighting model, one per look (global look_style, set by
// RegionLook): 0 flat (plain Lambert, the old look), 1 toy (cel band with a
// soft second band, cool fill in the shade, small hard highlights, a rim),
// 2 painterly (light wrapped round forms, soft shadow edges, warm and
// broad highlights).
global uniform int look_style;
global uniform vec3 look_fill;
// The year (RegionDay, RegionSeason): x leaves gone, y snow, z ice, w
// leaves turned; the grass's and the leaves' tints.
global uniform vec4 season;
global uniform vec3 season_grass;
global uniform vec3 season_leaf;

// Snow lying on an upward face (world normal ny), as much as there is.
float lk_snow(float ny, vec2 xz) {
	return smoothstep(0.35, 0.75, ny) * smoothstep(0.0, 0.6, season.y);
}

// The look's grade on a surface colour (linear), the same for the kit models
// and the houses (LookMaterials "region"): in the painterly look, toward the
// painters' muted, warm palette.
vec3 lk_grade(vec3 c) {
	if (look_style == 2) {
		float l = dot(c, vec3(0.3, 0.55, 0.15));
		return mix(c, l * vec3(1.05, 0.97, 0.82), 0.3) * 0.8;
	}
	return c;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = max(dot(NORMAL, h), 0.0);
	if (look_style == 1) {
		float band = smoothstep(0.0, 0.08, ndl);
		float a = mix(ATTENUATION, smoothstep(0.3, 0.6, ATTENUATION), 0.7);
		float l = band * a;
		DIFFUSE_LIGHT += LIGHT_COLOR * (l + smoothstep(0.4, 0.5, ndl) * a * 0.12) / PI;
		DIFFUSE_LIGHT += look_fill * (1.0 - l) / PI;
		float rim = smoothstep(0.72, 0.8, 1.0 - dot(NORMAL, VIEW)) * l;
		DIFFUSE_LIGHT += LIGHT_COLOR * rim * 0.25 / PI;
		SPECULAR_LIGHT += LIGHT_COLOR * smoothstep(0.96, 0.985, ndh) * (1.0 - ROUGHNESS) * l * 0.8;
	} else if (look_style == 2) {
		float w = clamp((ndl + 0.3) / 1.3, 0.0, 1.0);
		float a = mix(0.18, 1.0, smoothstep(0.1, 0.9, ATTENUATION));
		DIFFUSE_LIGHT += LIGHT_COLOR * w * a / PI;
		DIFFUSE_LIGHT += look_fill * (1.0 - w * a) / PI;
		float shin = mix(8.0, 400.0, 1.0 - ROUGHNESS);
		SPECULAR_LIGHT += LIGHT_COLOR * pow(ndh, shin) * (1.0 - ROUGHNESS) * a * 0.6;
	} else {
		float l = clamp(ndl, 0.0, 1.0) * ATTENUATION;
		DIFFUSE_LIGHT += LIGHT_COLOR * l / PI;
		float shin = mix(8.0, 600.0, 1.0 - ROUGHNESS);
		SPECULAR_LIGHT += LIGHT_COLOR * pow(ndh, shin) * (1.0 - ROUGHNESS) * l * 0.5;
	}
}
