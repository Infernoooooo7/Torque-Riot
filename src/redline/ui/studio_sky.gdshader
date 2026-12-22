shader_type sky;
// Reflections for the REDLINE showroom: dark hall, long soft boxes overhead and at the sides.
// Drawn once into the radiance map; the showroom turns it slowly (Environment.sky_rotation), so the
// lights glide over the paint at no cost per frame. Mirrored top/bottom for the car under the floor.
uniform vec3 key_color : source_color = vec3(1.0, 0.97, 0.93);
uniform vec3 side_color : source_color = vec3(1.0, 0.16, 0.2);
uniform vec3 cool_color : source_color = vec3(0.45, 0.65, 1.0);
uniform float strength = 9.0;

float box(vec2 p, vec2 half_size, float soft) {
	vec2 d = smoothstep(half_size + soft, half_size - soft, abs(p));
	return d.x * d.y;
}

void sky() {
	vec3 d = normalize(vec3(EYEDIR.x, abs(EYEDIR.y), EYEDIR.z));
	vec3 c = mix(vec3(0.05, 0.055, 0.07), vec3(0.012, 0.013, 0.02), smoothstep(0.0, 0.6, d.y));
	// ceiling: three long boxes on a plane above the car
	if (d.y > 0.08) {
		vec2 p = d.xz / d.y;
		for (int i = -1; i <= 1; i++) {
			c += key_color * strength * box(p - vec2(float(i) * 1.15, 0.0), vec2(0.16, 2.6), 0.05);
		}
	}
	// walls: a red strip on one side, a cool one on the other
	float a = atan(d.x, -d.z);
	c += side_color * strength * 0.8 * box(vec2(a - 1.9, d.y - 0.22), vec2(0.5, 0.035), 0.02);
	c += cool_color * strength * 0.7 * box(vec2(a + 1.7, d.y - 0.28), vec2(0.55, 0.04), 0.02);
	c += key_color * strength * 0.35 * box(vec2(abs(a) - 0.55, d.y - 0.3), vec2(0.035, 0.2), 0.02);
	COLOR = c;
}
