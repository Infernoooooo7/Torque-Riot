shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Tail-light trails: two ribbons behind the car, bent along the path it is turning on (no history kept).
// UV.y = 0 at the lamp .. 1 at the end; COLOR.r = which side.

instance uniform float reach = 0.0;
instance uniform float bend = 0.0;
instance uniform float glow = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.06, 0.03, 1.0);

varying float v_near;

void vertex() {
	float d = UV.y * reach;
	VERTEX.z += d;
	VERTEX.x += 0.5 * bend * d * d;
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	v_near = smoothstep(1.5, 7.0, -view.z);
}

void fragment() {
	float across = 1.0 - abs(UV.x - 0.5) * 2.0;
	float along = 1.0 - UV.y;
	ALBEDO = (tint.rgb + vec3(0.35) * across * along * tint.rgb) * glow * across * along * along * v_near;
}
