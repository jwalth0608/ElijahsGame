shader_type spatial;
render_mode cull_disabled;
// Lake surface. UV.x is 0 in the middle, 1 at the waterline, and above 1 on the beach.

uniform sampler2D ripple_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 deep : source_color = vec4(0.02, 0.13, 0.22, 1.0);
uniform vec4 shallow : source_color = vec4(0.12, 0.45, 0.47, 1.0);
uniform vec4 foam : source_color = vec4(0.85, 0.94, 0.93, 1.0);
uniform vec4 sand : source_color = vec4(0.62, 0.52, 0.36, 1.0);

// Small islands: X and Z of the middle, radius, and turn of the wobbly shore.
uniform vec4 islands[16];
uniform int island_count = 0;
const float SHORE = 50.0; // metres from the beach to deep water

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec3 r1 = texture(ripple_tex, p * 0.045 + vec2(TIME * 0.012, TIME * 0.008)).xyz * 2.0 - 1.0;
	vec3 r2 = texture(ripple_tex, p * 0.11 - vec2(TIME * 0.017, -TIME * 0.011)).xyz * 2.0 - 1.0;
	vec2 ripple = r1.xy + r2.xy * 0.6;

	float shore = UV.x;
	for (int i = 0; i < island_count; i++) {
		vec2 away = p - islands[i].xy;
		float gap = length(away) - islands[i].z;
		if (gap < SHORE) { // the same wobble as _edge() in lake.gd
			float angle = atan(away.y, away.x) + islands[i].w;
			gap -= islands[i].z * (0.05 * sin(angle * 3.0 + 1.0) + 0.03 * sin(angle * 5.0 + 2.3));
			shore = max(shore, 1.0 - gap / SHORE);
		}
	}

	float edge = shore + ripple.x * 0.012 + sin(TIME * 0.9 + p.x * 0.25 + p.y * 0.2) * 0.006;
	float water = 1.0 - smoothstep(0.995, 1.005, edge);
	float depth = smoothstep(1.0, 0.6, edge);
	float surf = smoothstep(0.955, 0.99, edge) * (0.65 + ripple.y * 0.9);

	vec3 lake = mix(shallow.rgb, deep.rgb, depth);
	lake = mix(lake, foam.rgb, clamp(surf, 0.0, 1.0));
	vec3 beach = sand.rgb * mix(0.6, 1.0, smoothstep(1.0, 1.04, edge)); // wet, then dry
	ALBEDO = mix(beach, lake, water);
	ROUGHNESS = mix(0.95, 0.12, water);
	SPECULAR = mix(0.2, 0.6, water);
	ALPHA = 1.0 - smoothstep(1.05, 1.12, shore + ripple.y * 0.03);
	vec3 n = normalize(vec3(ripple.x * 0.16 * water, 1.0, ripple.y * 0.16 * water));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
