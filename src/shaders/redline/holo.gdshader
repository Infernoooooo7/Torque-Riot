// A hologram of an atlas board hanging in the air: additive, scan lines, a slow shimmer.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
global uniform float air_thick;  // 1/m, set by GreyboxArena in fog
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform vec4 cell = vec4(0.0, 0.0, 0.25, 0.25);
uniform vec3 tint : source_color = vec3(0.5, 0.9, 1.0);
uniform float gain = 0.8;

void fragment() {
	vec2 uv = FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y);
	float slip = step(0.985, fract(sin(floor(TIME * 9.0) + floor(uv.y * 24.0) * 7.7) * 43758.5)) * 0.03;
	vec3 c = texture(atlas, cell.xy + clamp(uv + vec2(slip, 0.0), 0.004, 0.996) * cell.zw).rgb;
	float scan = 0.7 + 0.3 * sin(uv.y * 220.0 + TIME * 5.0);
	vec2 e = smoothstep(vec2(0.0), vec2(0.05), uv) * smoothstep(vec2(0.0), vec2(0.05), 1.0 - uv);
	ALBEDO = c * mix(vec3(1.0), tint, 0.45) * scan * e.x * e.y * gain * (0.9 + 0.1 * sin(TIME * 2.3));
	FOG = vec4(0.0);
	ALBEDO *= exp(length(VERTEX) * -air_thick);  // added light sinks into a fog bank instead of turning grey
}
