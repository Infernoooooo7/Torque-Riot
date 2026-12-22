// A searchlight over the city: an additive shaft that sweeps slowly, fading with height.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
uniform vec3 tint : source_color = vec3(0.6, 0.75, 1.0);
uniform float phase = 0.0;

void vertex() {
	float h = UV.y;
	float a = sin(TIME * 0.21 + phase) * 0.35;
	float b = cos(TIME * 0.16 + phase * 2.0) * 0.3;
	float up = VERTEX.y;
	VERTEX.x += up * a;
	VERTEX.z += up * b;
}

void fragment() {
	float facing = abs(dot(NORMAL, VIEW));
	ALBEDO = tint * pow(facing, 2.5) * smoothstep(0.0, 0.9, UV.y) * 0.16;
	FOG = vec4(0.0);
}
