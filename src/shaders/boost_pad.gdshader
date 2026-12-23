// A boost pad: dark plate, lit frame, chevrons that run the way the pad points.
shader_type spatial;
render_mode unshaded, shadows_disabled;
uniform vec2 size = vec2(4.0, 6.0);  // m
uniform vec3 tint : source_color = vec3(0.1, 0.85, 1.0);
uniform float gain = 2.6;
uniform float speed = 1.4;
void fragment() {
	vec2 p = (UV - 0.5) * size;
	vec2 to = size * 0.5 - abs(p);
	float aa = fwidth(p.x) + fwidth(p.y) + 0.01;
	float edge = min(to.x, to.y);
	float frame = smoothstep(0.05, 0.05 + aa, edge) * (1.0 - smoothstep(0.17, 0.17 + aa, edge));
	float run = (p.y + abs(p.x) * -0.75) / 1.5 + TIME * speed;
	float f = fract(run);
	float arrow = smoothstep(0.0, aa, f) * (1.0 - smoothstep(0.42, 0.42 + aa, f)) * smoothstep(0.38, 0.38 + aa, edge);
	float ahead = 0.35 + 0.65 * smoothstep(size.y * 0.5, -size.y * 0.5, p.y);
	vec3 plate = vec3(0.012, 0.018, 0.026) + tint * 0.05;
	ALBEDO = mix(plate, tint * gain, max(frame, arrow * ahead));
}
