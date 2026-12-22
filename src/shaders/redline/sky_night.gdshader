// Night over a neon city: deep blue zenith, violet and amber glow at the horizon, low clouds lit from
// below, a few stars.
shader_type sky;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 zenith : source_color = vec3(0.05, 0.08, 0.2);
uniform vec3 mid : source_color = vec3(0.26, 0.17, 0.46);
uniform vec3 horizon : source_color = vec3(0.62, 0.2, 0.42);
uniform vec3 amber : source_color = vec3(0.95, 0.45, 0.18);

void sky() {
	float y = max(EYEDIR.y, 0.0);
	vec3 c = mix(mid, zenith, smoothstep(0.05, 0.55, y));
	float az = atan(EYEDIR.x, -EYEDIR.z);
	vec3 glow = mix(horizon, amber, 0.5 + 0.5 * sin(az * 2.0 + 0.8));
	c += glow * exp(-y * 6.0) * 0.8;
	vec2 p = EYEDIR.xz / (y + 0.16);
	float n = texture(noise_tex, p * 0.07).r * 0.6 + texture(noise_tex, p * 0.19 + 0.3).g * 0.4;
	float cloud = smoothstep(0.48, 0.72, n) * smoothstep(0.0, 0.1, y);
	c = mix(c, mix(zenith * 2.6, glow * 0.55, exp(-y * 2.6)), cloud * 0.85);
	vec3 st = floor(EYEDIR * 170.0);
	float h = fract(sin(dot(st, vec3(12.98, 78.23, 37.72))) * 43758.5);
	c += vec3(0.8, 0.9, 1.0) * step(0.9985, h) * smoothstep(0.2, 0.6, y) * (1.0 - cloud) * 0.8;
	COLOR = c;
}
