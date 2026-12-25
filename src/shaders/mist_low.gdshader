// Mist lying in a valley: one sheet over the low ground. COLOR.a: how deep the ground lies there, so it thins out to
// nothing before it meets a slope or a road.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
#include "res://src/shaders/mist.gdshaderinc"
uniform float thick : hint_range(0.0, 1.0) = 0.5;
varying vec2 v_m;

void vertex() {
	v_m = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float body = mist_body(v_m * 0.6);
	float a = clamp(COLOR.a * (1.0 + body * 0.75), 0.0, 0.96) * thick;
	a = 1.0 - pow(1.0 - a, 1.0 / clamp(abs(dot(normalize(NORMAL), VIEW)) * 2.0, 0.35, 1.0));  // seen along, the eye looks through more of it
	ALPHA = a * mist_air.a * smoothstep(near_clear.x, near_clear.y, length(VERTEX));
	ALBEDO = mist_light(VERTEX, INV_VIEW_MATRIX);
}
