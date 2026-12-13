shader_type spatial;
render_mode cull_disabled;
// Flowing lava: slow-moving bright channels under a cooling dark crust, world-space so it tiles
// seamlessly over any mesh. Two octaves of value noise only (cheap on phones).

uniform vec3 hot : source_color = vec3(1.0, 0.45, 0.05);
uniform vec3 crust : source_color = vec3(0.08, 0.04, 0.03);
uniform float flow = 0.12;
uniform float scale = 0.09;
uniform float glow = 3.0;

float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y);
}

varying vec3 wp;
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wp.xz * scale;
	float n = vnoise(p + vec2(TIME * flow, TIME * flow * 0.6)) * 0.65 + vnoise(p * 2.7 - vec2(TIME * flow * 1.4, 0.0)) * 0.35;
	float channel = smoothstep(0.42, 0.62, n);
	vec3 col = mix(crust, hot, channel);
	ALBEDO = col * 0.4;
	ROUGHNESS = mix(0.95, 0.4, channel);
	EMISSION = hot * pow(channel, 1.5) * glow + vec3(0.25, 0.05, 0.0) * (1.0 - channel) * 0.3;
}
