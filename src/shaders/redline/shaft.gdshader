// Low sun falling through an arch: an additive sheet, brightest at the opening.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
global uniform float air_thick;  // 1/m, set by GreyboxArena in fog
uniform vec3 tint : source_color = vec3(1.0, 0.7, 0.4);
uniform float gain = 0.09;
uniform float near_clear = 9.0;  // m from the eye with no haze

void fragment() {
	float side = smoothstep(0.0, 0.18, UV.y) * smoothstep(1.0, 0.82, UV.y);
	ALBEDO = tint * pow(1.0 - UV.x, 1.4) * side * gain;
	ALBEDO *= smoothstep(near_clear, near_clear * 2.5, length(VERTEX));  // never a veil over your own car
	FOG = vec4(0.0);
	ALBEDO *= exp(length(VERTEX) * -air_thick);  // added light sinks into a fog bank instead of turning grey
}
