// What a painted surface gives back of baked lamp light (graphics brief, effect 7). White paint right under a lamp levels
// off below plain white, so only the lamps themselves are bright enough to glow (Bloom).
const float LIT_KNEE = 0.45;
const float LIT_MOST = 0.85;

vec3 lit_by(vec3 col, vec3 light) {
	vec3 c = col * light;
	float most = max(c.r, max(c.g, c.b));
	float room = LIT_MOST - LIT_KNEE;
	return most > LIT_KNEE ? c * (LIT_KNEE + room * (1.0 - exp((LIT_KNEE - most) / room))) / most : c;
}
