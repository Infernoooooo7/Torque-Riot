// What a race did to the body (RedlineWear). Paint, trim and glass bend by the same dents, so nothing gapes.
instance uniform vec4 dent_0 : instance_index(7) = vec4(0.0);  // where (car space), depth (m)
instance uniform vec4 dent_1 : instance_index(8) = vec4(0.0);
instance uniform vec4 dent_2 : instance_index(9) = vec4(0.0);
instance uniform vec4 dent_3 : instance_index(10) = vec4(0.0);
instance uniform vec4 wear : instance_index(11) = vec4(0.0);  // paint scraped off left, right; dirt; 0

const float DENT_REACH = 0.62;  // m
const float DENT_FULL = 0.09;  // m: as crumpled as it gets

void one_dent(vec4 d, vec3 at, inout vec3 p, inout vec3 n, inout float crushed) {
	vec3 to = at - d.xyz;
	float q = dot(to, to) / (DENT_REACH * DENT_REACH);
	if (d.w > 0.0 && q < 1.0) {
		vec3 dir = normalize(vec3(-d.x * 1.8, 0.0, -d.z) + vec3(0.0, 0.0, 0.0001));  // in, towards the middle
		float h = d.w * (1.0 - q) * (1.0 - q);
		p += dir * h;
		n += dot(dir, n) * d.w * 4.0 * (1.0 - q) / (DENT_REACH * DENT_REACH) * to;
		crushed = max(crushed, h / DENT_FULL);
	}
}

// 0..1: how crushed the panel is here.
float bend(inout vec3 p, inout vec3 n) {
	float crushed = 0.0;
	vec3 at = p;
	one_dent(dent_0, at, p, n, crushed);
	one_dent(dent_1, at, p, n, crushed);
	one_dent(dent_2, at, p, n, crushed);
	one_dent(dent_3, at, p, n, crushed);
	n = normalize(n);
	return crushed;
}

// Where dirt settles: low on the flanks, over the tail, a thin film everywhere.
float dirt_at(vec3 pos, float n) {
	float low = 1.0 - smoothstep(0.15, 0.95, pos.y);
	float tail = smoothstep(1.2, 2.1, pos.z) * 0.85;
	return clamp((low * 0.85 + tail + 0.12) * mix(0.35, 1.25, n), 0.0, 1.0) * wear.z;
}
