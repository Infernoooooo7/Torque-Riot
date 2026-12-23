shader_type canvas_item;
render_mode unshaded, blend_mix;
// The edges of the screen rushing past: radial streaks out of the vanishing point and a slight darkening.
// One pass, no screen read; drawn on a ring so the middle of the screen costs nothing.

uniform float strength = 0.0;
uniform float phase = 0.0;
uniform float nitro = 0.0;
uniform vec2 aspect = vec2(1.78, 1.0);
const vec2 CENTER = vec2(0.5, 0.42);

float hash(float n) {
	return fract(sin(n * 91.345) * 47453.547);
}

void fragment() {
	vec2 p = (UV - CENTER) * aspect;
	float r = length(p) / length(aspect * 0.5);
	float edge = smoothstep(0.5, 1.15, r);
	if (edge * strength < 0.004) {
		discard;  // nothing to see here yet
	}
	float a = atan(p.y, p.x) / TAU + 0.5;
	float lit = 0.0;
	for (int k = 0; k < 2; k++) {
		float n = k == 0 ? 90.0 : 150.0;
		float cell = floor(a * n);
		float h = hash(cell + float(k) * 200.0);
		float across = 1.0 - abs(fract(a * n) - 0.5) * 2.0;
		float run = fract(r * 0.9 - phase * (0.7 + h * 0.6) + h * 7.0);
		lit += step(0.62, h) * across * smoothstep(0.0, 0.5, run) * smoothstep(1.0, 0.8, run);
	}
	vec3 tint = mix(vec3(0.92, 0.96, 1.0), vec3(0.45, 0.85, 1.0), nitro);
	float streak = lit * edge * strength;
	float dark = edge * strength * 0.35;
	COLOR = vec4(tint * streak / max(streak + dark, 0.001), clamp(streak * 0.75 + dark, 0.0, 0.85));
}
