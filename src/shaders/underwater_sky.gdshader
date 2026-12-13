shader_type sky;
// Deep sea seen from 20 m down: bright, rippling surface glow overhead with god rays,
// fading through teal to navy at the horizon and near-black below.

uniform vec3 surface_color : source_color = vec3(0.55, 0.85, 0.95);
uniform vec3 mid_color : source_color = vec3(0.04, 0.32, 0.45);
uniform vec3 deep_color : source_color = vec3(0.005, 0.03, 0.08);

float rays(vec2 d, float t) {
	float a = atan(d.y, d.x);
	return 0.5 + 0.25 * sin(a * 23.0 + t * 0.3) + 0.25 * sin(a * 41.0 - t * 0.5);
}

void sky() {
	vec3 d = EYEDIR;
	float up = clamp(d.y, -1.0, 1.0);
	vec3 col = mix(mid_color, deep_color, smoothstep(0.05, -0.6, up));
	float hi = smoothstep(0.0, 1.0, up);
	col = mix(col, surface_color, pow(hi, 2.2));
	if (up > 0.0) {
		// Snell's window: rippling light overhead + rays fanning down from it.
		vec2 p = d.xz / max(up, 0.05);
		float ripple = sin(p.x * 3.0 + TIME * 0.8) * sin(p.y * 3.4 - TIME * 0.6);
		col += surface_color * 0.25 * ripple * pow(hi, 3.0);
		col += surface_color * 0.18 * rays(d.xz, TIME) * pow(hi, 1.4) * (1.0 - hi);
	}
	COLOR = col;
}
