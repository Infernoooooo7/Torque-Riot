// Soft light round lamps and signs in wet air: an additive card that always faces the camera.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
global uniform float air_thick;  // 1/m, set by GreyboxArena in fog
uniform float gain = 0.5;
varying flat vec3 tint;

void vertex() {
	vec2 sz = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 c = (VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz;
	float d = -c.z;
	tint = COLOR.rgb * smoothstep(2.0, 14.0, d) * smoothstep(330.0, 200.0, d) * exp(-max(d, 0.0) * air_thick);  // sinks into a fog bank
	POSITION = PROJECTION_MATRIX * vec4(c + vec3(VERTEX.xy * sz, 0.6), 1.0);
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float k = max(1.0 - r, 0.0);
	ALBEDO = tint * k * k * gain;
	FOG = vec4(0.0);
}
