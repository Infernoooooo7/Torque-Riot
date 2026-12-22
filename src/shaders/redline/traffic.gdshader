// Streams of headlights and tail lights on a far road. UV = (metres along, 0..1 across).
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float gain = 2.2;

void fragment() {
	float way = step(0.5, UV.y);
	float lane = floor(UV.y * 6.0);
	float x = UV.x * 0.045 + (way * 2.0 - 1.0) * TIME * (0.9 + 0.15 * lane) + lane * 0.37;
	float id = fract(sin(floor(x) * 12.98 + lane * 7.3) * 43758.5);
	float car = step(0.35, id) * smoothstep(0.12, 0.0, abs(fract(x) - 0.5)) * smoothstep(0.5, 0.1, abs(fract(UV.y * 6.0) - 0.5));
	ALBEDO = mix(vec3(1.0, 0.08, 0.05), vec3(1.0, 0.92, 0.75), way) * car * gain + vec3(0.012, 0.01, 0.018);
}
