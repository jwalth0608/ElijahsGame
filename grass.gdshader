shader_type spatial;
render_mode cull_disabled;
// Grass tufts that sway in the wind. UV.y is 0 at the root and 1 at the tip.

uniform vec4 root_color : source_color = vec4(0.12, 0.17, 0.07, 1.0);
uniform vec4 tip_color : source_color = vec4(0.45, 0.50, 0.22, 1.0);

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sway = sin(TIME * 1.7 + origin.x * 0.35 + origin.z * 0.25) * 0.09;
	VERTEX.x += sway * UV.y * UV.y;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = mix(root_color.rgb, tip_color.rgb, UV.y) * COLOR.rgb;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	// Light both sides of a blade like the ground under it.
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
