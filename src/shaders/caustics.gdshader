shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Dancing light caustics projected on the arena floor (additive, cheap: a few sines, no textures).

uniform vec3 tint : source_color = vec3(0.55, 0.9, 1.0);
uniform float strength = 0.4;
uniform float scale = 0.35;

float caustic(vec2 p, float t) {
	vec2 q = p;
	float c = 0.0;
	for (int i = 0; i < 3; i++) {
		q += vec2(sin(q.y * 1.3 + t), cos(q.x * 1.1 - t * 0.8)) * 0.6;
		c += 1.0 / (1.0 + 18.0 * abs(sin(q.x) * sin(q.y)));
	}
	return c / 3.0;
}

void fragment() {
	vec2 p = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xz * scale;
	float c = pow(caustic(p, TIME * 0.6), 2.0);
	ALBEDO = tint * c * strength;
}
