// A patrol car's lamps: each half gives two quick flashes, then the other half does.
instance uniform float phase = 0.0;

float beacon(float side) {  // side: -1 left, +1 right
	float t = fract(TIME * 1.7 + phase + (side > 0.0 ? 0.5 : 0.0));
	return smoothstep(0.0, 0.03, t) * (1.0 - smoothstep(0.1, 0.17, t)) + smoothstep(0.2, 0.23, t) * (1.0 - smoothstep(0.3, 0.42, t));
}

vec3 beacon_color(float side) {
	return side > 0.0 ? vec3(0.03, 0.16, 1.0) : vec3(1.0, 0.02, 0.02);
}
