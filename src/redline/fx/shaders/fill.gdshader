shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
// The street's baked light on your own car (RedlineTrack.light_at): a soft wash from above and a rim
// along its edges, so it never sinks into the night. An overlay, not a light.

uniform vec3 light = vec3(0.0);

void fragment() {
	float up = clamp((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y * 0.5 + 0.5, 0.0, 1.0);
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = light * (0.10 * up * up + 0.20 * rim * (0.3 + 0.7 * up));
}
