// A blast (Fireball, 2.8): puffs of burning fuel that swell, roll upwards and cool to black smoke. One mesh
// of quads, one draw; every puff is placed here from its own numbers. COLOR = (way x, way y, way z, luck).
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_premul_alpha, fog_disabled;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
instance uniform float age : instance_index(0) = 0.0;  // 0..1
instance uniform float reach : instance_index(1) = 2.5;  // m
instance uniform float smoke : instance_index(2) = 1.0;  // how much black smoke stays
varying float v_luck;
varying float v_age;

void vertex() {
	vec3 way = COLOR.rgb * 2.0 - 1.0;
	float luck = COLOR.a;
	float t = clamp(age * (1.0 + 0.35 * luck), 0.0, 1.0);
	float burst = 1.0 - pow(1.0 - t, 5.0);
	vec3 at = way * reach * 0.62 * burst + vec3(0.0, reach * (0.35 * burst + 1.5 * t * t * (0.6 + luck)), 0.0);
	float size = reach * (0.18 + 0.52 * burst + 0.35 * t) * (0.7 + 0.5 * luck);
	float turn = (luck - 0.5) * 5.0 + t * (luck - 0.5) * 3.0;
	vec2 corner = UV * 2.0 - 1.0;
	corner = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * corner;
	vec4 eye = MODELVIEW_MATRIX * vec4(at, 1.0);
	eye.xy += corner * size;
	eye.z += size * 0.4;  // towards the camera, so the ground does not cut it in a line
	POSITION = PROJECTION_MATRIX * eye;
	v_luck = luck;
	v_age = t;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float d = length(c);
	vec2 q = UV * 0.42 + vec2(v_luck * 7.3, v_luck * 3.1 - v_age * 0.12);
	float n = texture(noise_tex, q).r * 0.6 + texture(noise_tex, q * 2.7 + 0.3).g * 0.4;
	float body = smoothstep(0.98, 0.35, d + (0.5 - n) * 1.1);
	body *= 1.0 - smoothstep(0.45, 1.0, v_age + (0.5 - n) * 0.35);
	float heat = clamp(1.35 - v_age * 3.4 - d * 0.55 + (n - 0.5) * 1.6, 0.0, 1.0);
	vec3 fire = mix(vec3(0.55, 0.05, 0.0), vec3(2.2, 0.75, 0.12), smoothstep(0.1, 0.6, heat));
	fire = mix(fire, vec3(3.0, 2.2, 1.1), smoothstep(0.65, 1.0, heat));
	vec3 soot = vec3(0.035, 0.032, 0.03) * (0.5 + 1.1 * n) + vec3(0.03, 0.028, 0.026) * v_age;
	float hot = smoothstep(0.02, 0.35, heat);
	float cover = body * mix(0.78 * smoke * (1.0 - v_age * 0.6), 0.85, hot);
	ALBEDO = mix(soot, fire, hot) * cover;
	ALPHA = cover * mix(1.0, 0.7, hot);
}
