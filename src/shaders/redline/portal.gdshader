// A way into the next world: its picture turning like water inside the ring, light pouring off the rim.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec3 glow : source_color = vec3(0.25, 0.8, 1.0);
uniform float ring = 0.65;  // the ring's radius as a share of the quad's half

void fragment() {
	vec2 p = (FRONT_FACING ? UV : vec2(1.0 - UV.x, UV.y)) * 2.0 - 1.0;
	float r = length(p) / ring;
	float a = atan(p.y, p.x);
	float inside = 1.0 - smoothstep(0.97, 1.0, r);
	float turn = pow(clamp(r, 0.0, 1.0), 3.0) * (1.6 + 0.25 * sin(TIME * 1.7));  // still in the middle, whirling at the rim
	float wave = sin(r * 22.0 - TIME * 5.0) * 0.012 * r;
	float b = a + turn;
	vec2 q = vec2(cos(b), sin(b)) * r * (0.92 + wave);
	vec3 c = textureLod(picture, vec2(0.5) + q * vec2(0.36, 0.5), 1.0).rgb * 1.25;
	float arms = 0.5 + 0.5 * sin(a * 5.0 + r * 9.0 - TIME * 3.2);
	float rim = pow(clamp(r, 0.0, 1.0), 6.0);
	c = mix(c, glow * (1.3 + arms), rim * 0.85) + glow * arms * rim * 0.8;
	float halo = r > 1.0 ? exp(-(r - 1.0) * 9.0) * (0.75 + 0.25 * sin(a * 9.0 + TIME * 2.6)) : 0.0;
	halo *= 1.0 - smoothstep(0.85, 1.0, length(p));
	ALBEDO = mix(glow * 1.8, c, inside);
	ALPHA = clamp(inside * 0.96 + halo * 0.6 * (1.0 - inside), 0.0, 1.0);
}
