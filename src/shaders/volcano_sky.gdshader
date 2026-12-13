shader_type sky;
// Volcanic sky: churning charcoal smoke overhead, lit from below by the lava glow near the horizon,
// a dim red sun disc through the haze. Procedural and cheap (3 octaves).

uniform vec3 smoke : source_color = vec3(0.13, 0.12, 0.12);
uniform vec3 glow : source_color = vec3(0.5, 0.15, 0.04);
uniform vec3 deep : source_color = vec3(0.015, 0.012, 0.012);

float h(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }
float n3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(h(i), h(i + vec3(1, 0, 0)), f.x), mix(h(i + vec3(0, 1, 0)), h(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(h(i + vec3(0, 0, 1)), h(i + vec3(1, 0, 1)), f.x), mix(h(i + vec3(0, 1, 1)), h(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = d.y;
	vec3 p = d * 3.0 + vec3(TIME * 0.01, 0.0, TIME * 0.006);
	float clouds = n3(p) * 0.55 + n3(p * 2.2) * 0.3 + n3(p * 5.0) * 0.15;
	float horizon = exp(-max(up, 0.0) * 6.0);  // lava glow reflected off the smoke, low in the sky
	vec3 col = mix(smoke * 0.6, smoke * 2.0, clouds);
	col += glow * horizon * (0.5 + 0.7 * clouds);
	col = mix(col, deep, smoothstep(0.0, -0.4, up));
	float sun = max(dot(d, LIGHT0_DIRECTION), 0.0);
	col += vec3(1.0, 0.35, 0.1) * pow(sun, 400.0) * 2.0 + vec3(0.6, 0.15, 0.05) * pow(sun, 20.0) * 0.3;
	COLOR = col;
}
