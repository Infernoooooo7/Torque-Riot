// Stunt ramps: a dark steel deck with lit arrows running up it, hazard stripes round the sides.
shader_type spatial;
render_mode cull_disabled;
uniform vec3 lit : source_color = vec3(1.0, 0.55, 0.08);
uniform vec3 deck : source_color = vec3(0.07, 0.075, 0.085);
uniform vec3 stripe : source_color = vec3(0.95, 0.62, 0.05);
uniform float long = 16.0;  // m
uniform float glow = 2.4;

void fragment() {
	float top = 1.0 - step(0.5, UV2.x);
	float x = abs(UV.x - 0.5) * 2.0;
	// Arrows: bands that lead in the middle, moving towards the lip.
	float band = fract((UV.y + x * 1.6) / 3.2 - TIME * 1.3);
	float w = fwidth((UV.y + x * 1.6) / 3.2);
	float arrow = smoothstep(0.0, w + 0.01, band) * smoothstep(0.42 + w + 0.01, 0.42, band) * smoothstep(0.84, 0.78, x);
	float rim = smoothstep(0.93, 0.95, x) + smoothstep(long - 0.35, long - 0.25, UV.y);
	float rise = 0.35 + 0.65 * UV.y / long;
	float hz = step(0.5, fract((UV.y + UV.x * 1.4) * 0.8));
	vec3 side = mix(vec3(0.03), stripe, hz);
	ALBEDO = mix(side * 0.8, deck, top);
	EMISSION = lit * glow * top * max(arrow * rise, min(rim, 1.0) * 1.2) + side * 0.12 * (1.0 - top);
	ROUGHNESS = mix(0.7, 0.45, top);
	METALLIC = 0.4 * top;
}
