shader_type spatial;
// Tinted car glass and lamp covers: one sheet, dark tint you can look through, full-strength reflections.
// COLOR.a = how tinted this pane is (1 = window, near 0 = clear lamp cover), COLOR.r = baked occlusion.
render_mode blend_premul_alpha, cull_back, depth_draw_never, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"
#include "res://src/redline/cars/wear.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.03, 0.045, 0.055);
uniform float window_alpha : hint_range(0.0, 1.0) = 0.5;
uniform float rough : hint_range(0.0, 1.0) = 0.03;

instance uniform float travel : instance_index(6) = 0.0;

varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
	bend(VERTEX, NORMAL);
}

void fragment() {
	float g = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float a = clamp(window_alpha * COLOR.a + 0.5 * g * g * g, 0.0, 0.97);
	ALBEDO = tint * a;
	ALPHA = a;
	vec4 radiance;
	vec3 light;
	car_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, MODEL_MATRIX, v_pos, travel, 0.07, radiance, light);
	RADIANCE = radiance;
	EMISSION = light;
	METALLIC = 0.0;
	SPECULAR = 0.7;
	ROUGHNESS = rough;
	AO = mix(0.6, 1.0, COLOR.r) * (1.0 - ROOF_SHADE * roof);
}
