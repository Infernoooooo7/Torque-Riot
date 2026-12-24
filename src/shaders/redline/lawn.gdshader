// A city park's lawn: the ground pictures of the open worlds gone green, mown in stripes, worn along the
// gravel paths that wander through it. The paths are the curves of CrownCity.on_path().
shader_type spatial;
render_mode specular_disabled;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 ground_a : source_color = vec3(1.0);
uniform vec3 ground_b : source_color = vec3(1.0);
uniform float ground_gain = 1.0;
uniform vec3 gravel : source_color = vec3(0.62, 0.55, 0.44);
uniform vec2 plan_origin;
uniform float path_half = 1.7;  // m
uniform float wetness = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float to_path(vec2 p) {  // m to the middle of the nearest path
	float a = 24.0 * sin(p.x * 0.022) + 9.0 * sin(p.x * 0.051 + 1.0) - 40.0;
	float b = 30.0 * sin(p.y * 0.026 + 2.0) - 495.0;
	return min(abs(p.y - a) * 0.88, abs(p.x - b) * 0.84);
}

void fragment() {
	vec2 p = wpos.xz;
	vec4 big = texture(noise_tex, p * 0.0031);
	vec4 mid = texture(noise_tex, p * 0.021);
	vec4 fine = texture(noise_tex, p * 0.19);
	vec3 pic = texture(ground_tex, p * 0.085).rgb * (0.6 + 0.9 * texture(ground_tex, p.yx * 0.017).g);
	vec3 grass = mix(pic, vec3(0.75, 1.0, 0.5) * dot(pic, vec3(0.3, 0.6, 0.1)), 0.55);
	grass *= mix(ground_a, ground_b, smoothstep(0.35, 0.65, big.r * 0.6 + mid.g * 0.4)) * ground_gain;
	float across = (p.x * 0.8 + p.y * 0.6) / 5.0;  // the mower went up and down
	float aa = fwidth(across) * 1.5;
	float stripe = smoothstep(-aa, aa, abs(fract(across) - 0.5) - 0.25);
	grass *= mix(1.0, mix(0.86, 1.13, stripe), 1.0 - smoothstep(0.2, 0.6, aa));
	grass *= 0.82 + 0.36 * fine.g;
	float d = to_path(p + plan_origin) + (mid.b - 0.5) * 1.2;
	float edge = max(fwidth(d), 0.12);
	float trod = smoothstep(path_half + 1.5, path_half, d + (fine.r - 0.5) * 1.6);
	grass = mix(grass, grass * vec3(1.15, 0.85, 0.6), trod * 0.7);
	vec3 stones = gravel * (0.62 + 0.55 * fine.b + 0.3 * (mid.r - 0.5));
	float walk = 1.0 - smoothstep(path_half - edge, path_half + edge, d);
	ALBEDO = mix(grass, stones, walk) * mix(1.0, 0.62, wetness);
	ROUGHNESS = mix(0.95, 0.6, wetness * walk);
}
