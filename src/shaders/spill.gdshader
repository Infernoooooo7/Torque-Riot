// Oil, tar and boost gel lying on the ground (2.2): a pool with an uneven, wet edge.
shader_type spatial;
render_mode depth_draw_never, shadows_disabled;

uniform int look = 0; // 0 oil, 1 tar, 2 boost
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying vec2 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xz * 0.137;
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float lobes = texture(noise_tex, p * 0.21 + spot).r;
	float fine = texture(noise_tex, p * 0.8 - spot).r;
	float rim = 0.8 + (lobes - 0.5) * 0.55 + (fine - 0.5) * 0.12;
	float in_pool = smoothstep(rim, rim - 0.05, r) * smoothstep(1.0, 0.96, r);
	float lip = smoothstep(rim - 0.16, rim, r); // surface tension: the edge turns down
	vec2 slope = p / max(r, 0.001) * lip * 0.55 + (vec2(fine, lobes) - 0.5) * 0.12;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(slope.x, 1.0, slope.y)), 0.0)).xyz);
	if (look == 0) {
		float film = dot(NORMAL, VIEW) * 5.0 + lobes * 7.0;
		ALBEDO = vec3(0.012, 0.012, 0.016) + (0.5 + 0.5 * cos(film + vec3(0.0, 2.1, 4.2))) * 0.045 * (0.35 + lip);
		EMISSION = (0.5 + 0.5 * cos(film + vec3(0.0, 2.1, 4.2))) * (0.015 + lip * 0.09); // seen on the darkest maps too
		ROUGHNESS = 0.14 + fine * 0.12;
		SPECULAR = 0.55;
	} else if (look == 1) {
		ALBEDO = vec3(0.035, 0.024, 0.016) * (0.7 + fine * 0.6);
		EMISSION = vec3(0.16, 0.08, 0.03) * lip * 0.6;
		ROUGHNESS = 0.62 + fine * 0.2;
		SPECULAR = 0.25;
	} else {
		float wave = pow(0.5 + 0.5 * sin(r * 22.0 - TIME * 9.0), 4.0);
		ALBEDO = vec3(0.01, 0.12, 0.15);
		EMISSION = vec3(0.05, 0.85, 1.0) * (0.35 + wave * 0.9 + lip * 1.4);
		ROUGHNESS = 0.25;
	}
	ALPHA = in_pool * (look == 2 ? 0.85 : 0.96);
}
