shader_type spatial;
// The hall round the car: near-black panels, thin vertical lights that a slow wave runs through,
// and a red glow low on the horizon.
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec3 light_color : source_color = vec3(1.0, 0.93, 0.88);
uniform vec3 glow_color : source_color = vec3(0.85, 0.05, 0.09);
uniform float lights = 28.0;
uniform float wave_speed = 0.22;
uniform float brightness = 2.4;

void fragment() {
	float h = 1.0 - UV.y;
	vec3 c = mix(vec3(0.018, 0.018, 0.026), vec3(0.004, 0.004, 0.007), h);
	c += glow_color * 0.5 * exp(-h * 7.0) * (0.55 + 0.45 * sin(UV.x * TAU + TIME * 0.15));
	c += vec3(0.05, 0.065, 0.1) * exp(-h * 3.0);
	float cell = UV.x * lights;
	float id = floor(cell);
	float x = abs(fract(cell) - 0.5);
	float wave = pow(0.5 + 0.5 * sin(TAU * (id / lights * 2.0 - TIME * wave_speed)), 6.0);
	float tall = smoothstep(0.08, 0.1, h) * smoothstep(0.78, 0.7, h);
	vec3 lamp = mix(light_color, glow_color, step(0.5, fract(id * 0.25 + 0.1)) * 0.85);
	c += lamp * tall * smoothstep(0.02, 0.012, x) * (0.12 + brightness * wave);
	c += lamp * tall * exp(-x * 22.0) * 0.07 * wave;
	ALBEDO = c;
}
