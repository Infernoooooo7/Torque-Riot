shader_type sky;
// RIOT's menu: dusk behind the car; softboxes in what the car mirrors.

uniform vec3 top : source_color = vec3(0.05, 0.05, 0.1);
uniform vec3 glow : source_color = vec3(0.95, 0.36, 0.08);
uniform vec3 low : source_color = vec3(0.02, 0.015, 0.02);

void sky() {
	float y = EYEDIR.y;
	if (AT_CUBEMAP_PASS) {
		float strip = smoothstep(0.72, 0.9, abs(sin(atan(EYEDIR.x, EYEDIR.z) * 2.0))) * smoothstep(-0.05, 0.1, y);
		COLOR = mix(vec3(0.42, 0.34, 0.28), vec3(1.0, 0.96, 0.98), smoothstep(-0.3, 0.6, y)) + vec3(1.9, 1.6, 1.35) * strip;
	} else {
		float h = max(y, 0.0);
		COLOR = mix(top, glow * 0.4, exp(-h * 9.0)) + glow * 0.7 * exp(-h * 38.0);
		COLOR = mix(low, COLOR, smoothstep(-0.02, 0.02, y));
	}
}
