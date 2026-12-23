shader_type canvas_item;
render_mode unshaded;
// REDLINE's arc gauges (rev counter, nitro tank): one quad, no redraw; the HUD only sets uniforms.

uniform float fill : hint_range(0.0, 1.0) = 0.0;
uniform float hot : hint_range(0.0, 2.0) = 0.0; // active nitro / limiter: brighter, flickering
uniform float mark : hint_range(0.0, 1.0) = 1.0; // from here on the scale is the warning colour
uniform vec2 zone = vec2(0.0); // a stretch of the scale drawn white and wider (from, to); equal = none
uniform float start_angle = 2.4;
uniform float sweep = 4.6;
uniform float radius = 0.44;
uniform float width = 0.06;
uniform float segments = 0.0;
uniform vec4 low_color : source_color = vec4(1.0);
uniform vec4 high_color : source_color = vec4(1.0);
uniform vec4 warn_color : source_color = vec4(1.0, 0.2, 0.12, 1.0);
uniform vec4 back_color : source_color = vec4(0.02, 0.03, 0.05, 0.55);

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float px = fwidth(r);
	float a = mod(atan(p.y, p.x) - start_angle, TAU);
	float t = a / sweep;
	float inside = step(a, sweep);
	float in_zone = step(zone.x, t) * step(t, zone.y) * step(zone.x + 0.001, zone.y);
	float half_w = width * 0.5 * (1.0 + 0.35 * in_zone);
	float band = smoothstep(half_w + px, half_w, abs(r - radius)) * inside;
	float gap = 1.0;
	if (segments > 0.5) {
		float s = abs(fract(t * segments) - 0.5);
		gap = smoothstep(0.5, 0.5 - max(px * segments / (sweep * r) * 1.5, 0.04) - 0.03, s);
	}
	float on = smoothstep(fill + 0.004, fill - 0.004, t) * step(0.002, fill);
	vec4 lit = mix(low_color, high_color, clamp(t / max(mark, 0.001), 0.0, 1.0));
	lit = mix(lit, warn_color, step(mark, t));
	vec4 off = mix(back_color, vec4(warn_color.rgb, back_color.a), step(mark, t) * 0.45);
	float flick = 1.0 + hot * (0.35 + 0.25 * sin(TIME * 38.0 + t * 20.0));
	// a bright tip where the scale ends
	float tip = smoothstep(0.03, 0.0, abs(t - fill)) * on;
	vec3 rgb = mix(off.rgb, lit.rgb * flick + tip * 0.5, on);
	rgb = mix(rgb, vec3(1.0), in_zone * 0.9);
	float alpha = band * gap * max(mix(off.a, lit.a, on), in_zone * 0.95);
	// a soft glow just outside the band while hot
	float halo = hot * on * inside * smoothstep(width * 1.25, width * 0.5, abs(r - radius)) * 0.3;
	// a dark plate behind the whole band: the scale also reads against a sunlit road
	float plate = smoothstep(width * 0.5 + 0.016 + px, width * 0.5 + 0.016, abs(r - radius)) * inside * back_color.a;
	float top = max(alpha, halo);
	float a_out = top + plate * (1.0 - top);
	COLOR = vec4(mix(back_color.rgb, rgb, top / max(a_out, 0.001)), a_out * COLOR.a);
}
