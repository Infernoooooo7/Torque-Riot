// A panorama turned to meet the sun light, with coloured haze at the horizon and a warm bloom round
// the sun.
shader_type sky;
uniform sampler2D pano : source_color, filter_linear, repeat_enable;
uniform float energy = 1.0;
uniform float turn = 0.0;  // rotation about Y, 0..1
uniform vec3 haze : source_color = vec3(0.7);
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 bloom : source_color = vec3(0.0);
uniform float haze_amount = 0.6;
uniform float storm : hint_range(0.0, 1.0) = 0.0;  // the sky closes

void sky() {
	vec2 uv = vec2(atan(EYEDIR.x, -EYEDIR.z) / TAU + 0.5 + turn, acos(clamp(EYEDIR.y, -1.0, 1.0)) / PI);
	vec3 c = min(texture(pano, vec2(uv.x, min(uv.y, 0.497))).rgb, vec3(30.0)) * tint * energy;
	float low = exp(-max(EYEDIR.y, 0.0) * 9.0);
	c = mix(c, haze, low * haze_amount);
	float near = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
	c += bloom * (pow(near, 6.0) * 0.55 + pow(near, 60.0) * 0.9) * (0.35 + 0.65 * low);
	float cloud = 0.75 + 0.35 * min(dot(texture(pano, uv * vec2(1.0, 0.8) + vec2(0.13, 0.0)).rgb, vec3(0.33)), 2.0);
	vec3 grey = mix(haze, vec3(dot(haze, vec3(0.33))), 0.65) * min(cloud, 1.3) * mix(0.42, 0.75, low);
	c = mix(c, grey, storm * 0.93);
	COLOR = mix(c, haze * mix(1.0, 0.6, storm), smoothstep(0.0, -0.04, EYEDIR.y));
}
