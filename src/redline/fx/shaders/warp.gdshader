shader_type canvas_item;
render_mode unshaded, blend_mix;
// Between two worlds (Free Ride): a tunnel of light, the next world growing in the middle of it.
// `cover` 0..1 closes it from the rim inwards; `open` 0..1 opens it from the middle out.

uniform sampler2D picture : source_color, filter_linear;
uniform vec3 glow : source_color = vec3(0.25, 0.8, 1.0);
uniform float cover = 0.0;
uniform float open = 0.0;
uniform float age = 0.0;
uniform vec2 aspect = vec2(1.78, 1.0);

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.547);
}

void fragment() {
	vec2 p = (UV - 0.5) * aspect * 2.0;
	float r = length(p);
	float far = length(aspect);
	float a = atan(p.y, p.x) / TAU + 0.5;
	float depth = 1.0 / max(r, 0.04);
	float lit = 0.0;
	for (int k = 0; k < 3; k++) {
		float n = 40.0 + float(k) * 34.0;
		float turn = a + depth * 0.03 * (float(k) - 1.0);
		float cell = floor(fract(turn) * n);
		float h = hash(cell + float(k) * 131.0);
		float across = 1.0 - abs(fract(turn * n) - 0.5) * 2.0;
		float run = fract(depth * 0.35 + age * (0.9 + h) + h * 9.0);
		lit += step(0.55, h) * pow(across, 2.0) * smoothstep(0.0, 0.15, run) * smoothstep(1.0, 0.2, run);
	}
	float size = 0.34 + 0.75 * smoothstep(0.0, 1.0, age * 0.6);
	float ring = 6.283 * a + (1.0 - r / size) * 0.8;
	vec2 q = vec2(cos(ring), sin(ring)) * r / size;
	vec3 pic = texture(picture, clamp(0.5 - q * vec2(0.36, 0.5), 0.0, 1.0)).rgb;
	float mid = 1.0 - smoothstep(size * 0.86, size, r);
	float rim = exp(-abs(r - size) * 14.0);
	vec3 c = mix(vec3(0.008, 0.012, 0.03) + glow * 0.1 / max(r, 0.2), pic, mid);
	c += glow * lit * (1.0 - mid) * smoothstep(0.1, 0.9, r) * 1.3 + mix(glow, vec3(1.0), 0.45) * rim;
	float shut = smoothstep(far * (1.0 - cover) - 0.25, far * (1.0 - cover) + 0.05, r);
	float hole = far * open * 1.1;
	float edge = exp(-abs(r - hole) * 9.0) * step(0.001, open);
	float keep = open <= 0.0 ? 1.0 : smoothstep(hole - 0.03, hole + 0.03, r);
	COLOR = vec4(c + glow * edge, max(max(shut, step(0.999, cover)) * keep, edge * (1.0 - open)));
}
