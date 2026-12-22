shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, fog_disabled;
// Rubber laid on the road: soft at the sides, broken up along its length.


void fragment() {
	float side = smoothstep(0.0, 0.22, UV.x) * smoothstep(1.0, 0.78, UV.x);
	float grooves = 0.78 + 0.22 * sin(UV.x * 40.0);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * side * grooves;
}
