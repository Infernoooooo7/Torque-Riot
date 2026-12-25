shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Nitro flame at one exhaust tip (three crossed cards along +Z): a white-blue core with shock diamonds
// inside a wider orange sheath. `power` 0..1 drives length and brightness, `fire` 0 = nitro blue,
// 1 = a yellow backfire.

instance uniform float power = 0.0;
instance uniform float fire = 0.0;
instance uniform float seed = 0.0;
instance uniform vec4 tint : source_color = vec4(0.03, 0.2, 1.0, 1.0); // the sheath: how strong the nitro is
varying float v_face; // cards seen edge-on fade, the glow at the tip (UV2.x = 1) takes over
varying float v_tip;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float energy : hint_range(2.0, 6.0) = 3.0; // data/bloom.tres

void vertex() {
	float t = UV.y;
	float flick = 0.88 + 0.12 * sin(TIME * 71.0 + seed) + 0.06 * sin(TIME * 133.0 + seed * 2.0);
	v_tip = UV2.x;
	if (UV2.x > 0.5) {
		mat4 inv = inverse(MODELVIEW_MATRIX);
		VERTEX = vec3(0.0, 0.0, 0.03) + (inv * vec4((UV - 0.5) * (0.35 + 0.4 * power) * flick, 0.0, 0.0)).xyz;
	} else {
		VERTEX.z *= power * flick;
		VERTEX.xy *= mix(0.5, 0.55 + 0.45 * power, smoothstep(0.0, 0.3, t));
	}
	vec3 to = normalize((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	v_face = smoothstep(0.0, 0.4, abs(dot(normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), to)));
}

void fragment() {
	if (v_tip > 0.5) {
		float r = length(UV - 0.5) * 2.0;
		float g = smoothstep(1.0, 0.0, r);
		ALBEDO = (mix(tint.rgb * 0.73 + 0.04, vec3(0.67, 0.3, 0.07), fire) * g * g + vec3(0.53) * pow(g, 6.0)) * energy;
		ALPHA = clamp(power * 1.6, 0.0, 1.0);
	} else {
		float x = abs(UV.x - 0.5) * 2.0;
		float t = UV.y;
		float n = texture(noise_tex, vec2(UV.x * 0.7 + seed, t * 0.55 - TIME * 3.1)).r;
		float n2 = texture(noise_tex, vec2(UV.x * 1.6 - seed, t * 1.3 - TIME * 5.3)).r;
		float body = smoothstep(1.0, 0.1, x + t * 0.5 + (n - 0.5) * 0.9 * t);
		float core = smoothstep(0.55 * (1.0 - t * 0.75), 0.0, x) * smoothstep(0.95, 0.15, t);
		float diamonds = 0.65 + 0.55 * pow(abs(cos(t * 13.0)), 3.0);
		vec3 outer = mix(tint.rgb * 0.6 + 0.01, vec3(0.63, 0.21, 0.033), clamp(((t - 0.35) * 1.5 + (n2 - 0.5) * 0.7) * 0.6 + fire, 0.0, 1.0));
		vec3 inner = mix(tint.rgb * 0.47 + vec3(0.5), vec3(1.0, 0.63, 0.23), fire);
		float fade = smoothstep(1.0, 0.45, t) * smoothstep(0.0, 0.05, t);
		ALBEDO = (outer * body * fade * 0.9 + inner * core * diamonds) * energy;
		ALPHA = clamp(power * 1.6, 0.0, 1.0) * v_face;
	}
}
