// Drawn just before ghost.gdshader: only how far away the ghost's outer skin is, so nothing inside the car
// shows through it.
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_always, shadows_disabled;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = 0.0;
}
