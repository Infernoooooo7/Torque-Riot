shader_type sky;
// Deep space: dense star field, a milky-way band, purple/teal nebulae, a ringed gas giant and its
// small moon. All procedural (no textures); star twinkle uses TIME.

uniform vec3 nebula_a : source_color = vec3(0.45, 0.12, 0.55);
uniform vec3 nebula_b : source_color = vec3(0.05, 0.35, 0.5);
uniform vec3 planet_dir = vec3(-0.35, 0.28, -0.9);
uniform float planet_size = 0.2;
uniform vec3 moon_dir = vec3(0.62, 0.45, -0.64);
uniform float moon_size = 0.045;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float n000 = hash13(i), n100 = hash13(i + vec3(1, 0, 0)), n010 = hash13(i + vec3(0, 1, 0)), n110 = hash13(i + vec3(1, 1, 0));
	float n001 = hash13(i + vec3(0, 0, 1)), n101 = hash13(i + vec3(1, 0, 1)), n011 = hash13(i + vec3(0, 1, 1)), n111 = hash13(i + vec3(1, 1, 1));
	return mix(mix(mix(n000, n100, f.x), mix(n010, n110, f.x), f.y), mix(mix(n001, n101, f.x), mix(n011, n111, f.x), f.y), f.z);
}

float fbm(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

float stars(vec3 d, float density, float size) {
	vec3 p = d * density;
	vec3 cell = floor(p);
	float h = hash13(cell);
	vec3 c = cell + 0.5 + (vec3(hash13(cell + 7.1), hash13(cell + 3.7), hash13(cell + 1.3)) - 0.5) * 0.7;
	float dist = length(p - c);
	float on = step(0.88, h);
	float tw = 0.75 + 0.25 * sin(TIME * (2.0 + h * 5.0) + h * 40.0);
	return on * smoothstep(size, 0.0, dist) * tw * (0.4 + 0.6 * fract(h * 13.0));
}

void sky() {
	vec3 d = normalize(EYEDIR);
	// Milky-way band along a tilted great circle.
	vec3 band_n = normalize(vec3(0.3, 0.85, 0.42));
	float band = exp(-pow(dot(d, band_n) * 4.0, 2.0));
	float neb = fbm(d * 3.0 + vec3(0.0, 0.0, TIME * 0.003));
	float neb2 = fbm(d * 6.0 + 11.0);
	vec3 col = vec3(0.004, 0.004, 0.012);
	col += nebula_a * pow(neb, 2.2) * 2.6 * (0.5 + band);
	col += nebula_b * pow(neb2, 2.6) * 2.0;
	col += vec3(0.75, 0.7, 0.85) * band * pow(fbm(d * 14.0), 1.5) * 0.9;
	col += vec3(1.0, 0.97, 0.9) * (stars(d, 70.0, 0.32) * 1.6 + stars(d, 160.0, 0.26) * (0.5 + band * 2.0));
	// Gas giant with banded clouds, lit by the sun, and a ring.
	vec3 pd = normalize(planet_dir);
	float pc = dot(d, pd);
	float pr = cos(planet_size);
	vec3 l = LIGHT0_DIRECTION;  // points towards the sun
	if (pc > pr) {
		vec3 t = (d - pd * pc) / sin(planet_size);  // offset on the disc, length 0..1
		vec3 n = normalize(t - pd * sqrt(max(0.0, 1.0 - dot(t, t))));  // the face turned towards us
		float lat = dot(t, normalize(vec3(0.0, 1.0, 0.2)));
		vec3 bands = mix(vec3(0.85, 0.6, 0.4), vec3(0.6, 0.38, 0.3), 0.5 + 0.5 * sin(lat * 14.0 + fbm(d * 30.0) * 3.0));
		float lit = clamp(dot(n, l) * 0.9 + 0.12, 0.02, 1.0);
		col = bands * lit;
	}
	vec3 ring_n = normalize(vec3(0.25, 1.0, 0.15));
	float rd = length(d - pd) / planet_size;
	float on_plane = abs(dot(d - pd, ring_n)) / planet_size;
	if (rd > 1.25 && rd < 2.1 && on_plane < 0.06 && !(pc > pr && dot(d - pd, ring_n) > 0.0)) {
		col = mix(col, vec3(0.8, 0.72, 0.6) * (0.6 + 0.4 * sin(rd * 40.0)), 0.75);
	}
	// Small grey moon.
	vec3 md = normalize(moon_dir);
	float mc = dot(d, md);
	if (mc > cos(moon_size)) {
		vec3 t = (d - md * mc) / sin(moon_size);
		vec3 n = normalize(t - md * sqrt(max(0.0, 1.0 - dot(t, t))));
		col = vec3(0.7, 0.7, 0.72) * (0.35 + 0.65 * fbm(d * 80.0)) * clamp(dot(n, l) + 0.1, 0.03, 1.0);
	}
	COLOR = col;
}
