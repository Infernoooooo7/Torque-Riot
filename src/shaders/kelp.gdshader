shader_type spatial;
render_mode cull_disabled;
// Kelp swaying in the current; the sway grows with height and is phased by each instance's position.

uniform vec4 color : source_color = vec4(0.32, 0.4, 0.1, 1.0);
uniform float sway = 0.09;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	float h = max(VERTEX.y, 0.0);
	float s = sin(TIME * 0.9 + origin.x * 0.21 + origin.z * 0.17 + h * 0.25);
	VERTEX.x += s * h * sway;
	VERTEX.z += cos(TIME * 0.7 + origin.z * 0.19 + h * 0.2) * h * sway * 0.6;
}

void fragment() {
	ALBEDO = color.rgb * (0.7 + 0.3 * UV.y);
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
	BACKLIGHT = vec3(0.2, 0.3, 0.05);
}
