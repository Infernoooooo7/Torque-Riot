// A ghost car: glass-thin where you look through it, bright along its edges, gone when it would be in your face.
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled;
uniform vec3 tint : source_color = vec3(0.55, 0.9, 1.0);
uniform float body = 0.38;
uniform float edge = 0.65;
uniform float near_gone = 5.0;  // m from the eye
uniform float near_full = 13.0;

void fragment() {
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	ALBEDO = tint * mix(0.55, 1.5, rim);
	ALPHA = (body + edge * rim) * smoothstep(near_gone, near_full, length(VERTEX));
}
