// What RIOT's cover is made of (CoverKit, 2.8): scanned stone laid on from three sides over a sculpted
// mesh. COLOR.rgb = the piece's own colour, COLOR.a = how much light reaches it (hollows, feet);
// UV.x = glow, UV.y = 0 plain, 1 scanned stone, 2 brain coral; UV2 = (gloss, metal).
shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.5;
uniform float bump = 1.0;
uniform sampler2D crease_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float crease = 0.0;  // sheet metal out of a press: folds far bigger than the texture's grain
uniform float gain = 2.0;  // the scans are dark: brought back to the colour of the piece
uniform float rough = 0.9;
uniform vec3 growth : source_color = vec3(0.2, 0.28, 0.08);  // moss, snow, sand or dust that settles on top
uniform float growth_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec3 glow : source_color = vec3(1.0, 0.35, 0.06);
uniform float glow_gain = 2.0;
uniform float ice : hint_range(0.0, 1.0) = 0.0;  // light goes in and comes back blue
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(mat3(MODEL_MATRIX) * NORMAL);
}

void fragment() {
	vec3 n = normalize(wnormal);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos * uv_scale;
	vec3 stone = texture(albedo_tex, p.zy).rgb * w.x + texture(albedo_tex, p.xz).rgb * w.y + texture(albedo_tex, p.xy).rgb * w.z;
	vec2 nx = texture(normal_tex, p.zy).rg * 2.0 - 1.0;
	vec2 ny = texture(normal_tex, p.xz).rg * 2.0 - 1.0;
	vec2 nz = texture(normal_tex, p.xy).rg * 2.0 - 1.0;
	float laid = clamp(UV.y, 0.0, 1.0);
	float brain = clamp(UV.y - 1.0, 0.0, 1.0);
	vec4 cloud = texture(noise_tex, vec2(wpos.x + wpos.z * 0.7, wpos.y + wpos.z * 0.4) * 0.21);
	vec3 col = COLOR.rgb * mix(vec3(0.86 + 0.28 * cloud.r), stone * gain, laid * (1.0 - brain * 0.6));
	vec3 tilt = (vec3(0.0, nx.y, nx.x) * w.x + vec3(ny.x, 0.0, ny.y) * w.y + vec3(nz.x, nz.y, 0.0) * w.z) * bump * laid;

	if (crease > 0.0) {
		vec3 q = wpos * 0.62;
		vec2 fx = texture(crease_tex, q.zy).rg * 2.0 - 1.0;
		vec2 fy = texture(crease_tex, q.xz).rg * 2.0 - 1.0;
		vec2 fz = texture(crease_tex, q.xy).rg * 2.0 - 1.0;
		vec3 fold = vec3(0.0, fx.y, fx.x) * w.x + vec3(fy.x, 0.0, fy.y) * w.y + vec3(fz.x, fz.y, 0.0) * w.z;
		tilt += fold * crease * step(0.01, UV.y);
		col *= 1.0 - 0.6 * smoothstep(0.25, 0.75, length(fold)) * step(0.01, UV.y);  // dirt lies in the folds
	}

	// Brain coral: the winding valleys are the level lines of a slow noise.
	float maze = texture(noise_tex, vec2(atan(n.z, n.x) * 0.16, n.y * 0.21) + wpos.xz * 0.02).r;
	float valley = 1.0 - smoothstep(0.04, 0.22, abs(fract(maze * 7.0) - 0.5));
	col *= 1.0 - valley * 0.55 * brain;

	float top = smoothstep(0.45, 0.85, n.y + (cloud.g - 0.5) * 0.7 + tilt.y * 0.3);
	float grown = top * growth_amount * (1.0 - step(0.001, UV2.y));
	col = mix(col, growth * (0.75 + 0.5 * cloud.b), grown);
	n = normalize(n + tilt * (1.0 - grown * 0.6));

	vec3 view_n = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float rim = pow(1.0 - clamp(dot(view_n, VIEW), 0.0, 1.0), 3.0);
	float solid = 1.0 - grown;
	ALBEDO = col * COLOR.a * (1.0 - 0.3 * wetness * laid);
	EMISSION = glow * COLOR.rgb * UV.x * glow_gain * solid
		+ COLOR.rgb * vec3(0.10, 0.24, 0.34) * ice * solid * (0.35 + rim);
	NORMAL = view_n;
	ROUGHNESS = mix(mix(rough, mix(0.8, 0.12, UV2.x), step(0.001, UV2.x)), 0.35, wetness * 0.6) * solid + 0.92 * grown;
	METALLIC = UV2.y;
	SPECULAR = 0.35;
	AO = COLOR.a;
}
