// Light slanting through leaves: a cone that is thickest through its middle and thins out to nothing at
// its edge and both ends, streaked by what it fell through. Additive, no real light.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;
global uniform float air_thick;  // 1/m, set by GreyboxArena in fog
uniform vec3 tint : source_color = vec3(1.0, 0.9, 0.6);
uniform float gain = 0.1;
uniform float height = 24.0;  // m, the mesh's own
uniform float lamp : hint_range(0.0, 1.0) = 0.0;  // 1 = a searchlight: brightest at its foot, lost far up
uniform float streaky = 0.35;
uniform float near_clear = 3.0;  // m from the eye with no haze
varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
}

void fragment() {
	float through = abs(dot(normalize(NORMAL), VIEW));  // how far the eye looks through the cone here
	float up = v_pos.y / height + 0.5;
	float ends = smoothstep(0.0, 0.4, up) * smoothstep(1.0, 0.75, up);
	ends = mix(ends, (1.0 - up) * (1.0 - up), lamp);
	float around = atan(v_pos.x, v_pos.z);
	float streaks = 1.0 - streaky + streaky * sin(around * 5.0 + sin(TIME * 0.21) * 0.8) * sin(around * 3.0 - TIME * 0.13);
	ALBEDO = tint * gain * through * through * ends * streaks;
	ALBEDO *= smoothstep(near_clear, near_clear * 4.0, length(VERTEX));
	FOG = vec4(0.0);
	ALBEDO *= exp(length(VERTEX) * -air_thick);
}
