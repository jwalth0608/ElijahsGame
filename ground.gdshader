shader_type spatial;
// Blends soil, grass and pebbles in world space, so the pattern runs
// seamlessly across every floor block no matter how it is placed.

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D pebble_tex : repeat_enable, filter_linear_mipmap_anisotropic;

uniform vec4 soil_dark : source_color = vec4(0.20, 0.145, 0.10, 1.0);
uniform vec4 soil_light : source_color = vec4(0.47, 0.375, 0.27, 1.0);
uniform vec4 grass_dark : source_color = vec4(0.13, 0.19, 0.075, 1.0);
uniform vec4 grass_light : source_color = vec4(0.36, 0.41, 0.18, 1.0);
uniform vec4 stone_color : source_color = vec4(0.50, 0.48, 0.45, 1.0);
uniform float bump = 0.75;

varying vec3 world_pos;
varying vec3 world_normal;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(world_normal);
	bool top = abs(n.y) > 0.5;
	vec2 p = world_pos.xz;
	if (!top) {
		p = abs(n.x) > abs(n.z) ? world_pos.zy : world_pos.xy;
	}
	// Turned copies of the pattern hide the repeats.
	vec2 q = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * p;

	float macro = texture(noise_tex, p * 0.004).r;
	float mid = texture(noise_tex, p * 0.021).r;
	float fine = texture(noise_tex, q * 0.13).r;
	float grain = texture(noise_tex, q * 0.71).r;
	float patchy = texture(noise_tex, q * 0.047).r;
	// Bend the stone pattern and vary its size so stones never line up in rows.
	vec2 bend = vec2(fine, texture(noise_tex, p * 0.17).r) - 0.5;
	float pebble = texture(pebble_tex, q * 0.075 + bend * 0.035).r;
	float stone_size = 0.22 * smoothstep(0.48, 0.75, patchy);

	// ground_scatter.gd uses the same macro/mid mix to decide where grass grows.
	float cover = macro * 0.6 + mid * 0.4 + (fine - 0.5) * 0.3 + (grain - 0.5) * 0.2;
	float grass = top ? smoothstep(0.43, 0.57, cover) : 0.0;
	float stones = (1.0 - smoothstep(stone_size * 0.6, stone_size + 0.015, pebble + (grain - 0.5) * 0.08)) * smoothstep(0.02, 0.06, stone_size) * (1.0 - grass * 0.9);

	float detail = clamp(fine * 0.55 + grain * 0.45, 0.0, 1.0);
	vec3 soil = mix(soil_dark.rgb, soil_light.rgb, smoothstep(0.25, 0.75, detail));
	vec3 turf = mix(grass_dark.rgb, grass_light.rgb, smoothstep(0.25, 0.8, detail));
	turf = mix(turf, turf * vec3(1.25, 1.05, 0.7), smoothstep(0.45, 0.75, mid));
	vec3 color = mix(soil, turf, grass);
	color = mix(color, stone_color.rgb * (0.65 + grain * 0.6), stones);
	color *= mix(0.78, 1.15, macro);

	vec3 b1 = texture(normal_tex, q * 0.11).xyz * 2.0 - 1.0;
	vec3 b2 = texture(normal_tex, p * 0.43).xyz * 2.0 - 1.0;
	vec2 slope = (b1.xy + b2.xy * 0.7) * bump;
	vec3 bent = top ? n + vec3(slope.x, 0.0, slope.y) : n + vec3(slope.x, slope.y, slope.x) * 0.5;

	ALBEDO = color;
	ROUGHNESS = mix(0.96, 0.75, stones);
	SPECULAR = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(bent), 0.0)).xyz);
}
