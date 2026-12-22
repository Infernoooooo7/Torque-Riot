shader_type sky;
uniform sampler2D pano : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform float turn = 0.0;  // rotation about Y, 0..1
uniform vec3 haze : source_color = vec3(0.7);

void sky() {
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5 + turn, acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI);
	vec3 c = texture(pano, vec2(uv.x, min(uv.y, 0.497))).rgb * energy;
	COLOR = mix(c, haze * energy, smoothstep(0.02, -0.12, EYEDIR.y));
}
