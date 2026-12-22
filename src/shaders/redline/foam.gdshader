// Surf round the rocks: drifting white water on the sea's surface.
shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 e = 1.0 - abs(UV - 0.5) * 2.0;
	float n = texture(noise_tex, wpos.xz * 0.045 + vec2(TIME * 0.012, sin(TIME * 0.4 + wpos.x * 0.05) * 0.02)).a;
	float m = texture(noise_tex, wpos.zx * 0.017 - TIME * 0.006).g;
	ALPHA = smoothstep(0.5, 0.78, n * 0.75 + m * 0.4 + e.x * e.y * 0.35 - 0.1) * smoothstep(0.0, 0.5, e.x * e.y) * 0.8;
	ALBEDO = vec3(0.92, 0.94, 0.95);
	ROUGHNESS = 0.9;
}
