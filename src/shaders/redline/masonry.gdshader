// Cut stone for REDLINE's arches, piers, portals and gates (RedlineKit meshes): COLOR.rgb = the stone,
// laid in courses along whatever way the wall faces; each block has its own tone, its edges are worn
// round and catch the light, rain has run down the face and the foot is damp and dark.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D chip_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D chip_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 surf_detail;  // x: packed maps on
uniform vec2 block = vec2(1.25, 0.56);  // m
uniform float joint = 0.022;  // m
uniform vec3 mortar : source_color = vec3(0.42, 0.38, 0.33);
uniform vec3 damp : source_color = vec3(0.5, 0.52, 0.4);
uniform float wetness = 0.0;
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 n = normalize(wnormal);
	float flat_top = step(0.75, abs(n.y));
	vec3 across = flat_top > 0.5 ? vec3(1.0, 0.0, 0.0) : normalize(vec3(n.z, 0.0, -n.x));
	vec3 up = normalize(cross(n, across));
	up *= up.y < 0.0 ? -1.0 : 1.0;
	vec2 p = vec2(dot(wpos, across), flat_top > 0.5 ? wpos.z : wpos.y);
	float aa = max(fwidth(p.x), fwidth(p.y));
	float close = 1.0 - smoothstep(0.05, 0.22, aa);
	// courses of two heights, blocks of three lengths, half a block of overlap
	float row = floor(p.y / block.y);
	float len = block.x * (0.8 + 0.4 * hash(vec2(row, 3.0)));
	vec2 g = vec2(p.x / len + 0.5 * mod(row, 2.0) + 0.2 * hash(vec2(row, 9.0)), p.y / block.y);
	vec2 id = floor(g);
	vec2 f = (fract(g) - 0.5) * vec2(len, block.y);
	vec2 to = vec2(len, block.y) * 0.5 - abs(f);
	float edge = min(to.x, to.y);
	float gap = 1.0 - smoothstep(joint * 0.5, joint + aa, edge);
	float round_off = 1.0 - smoothstep(joint, joint + 0.05 + aa, edge);
	vec2 lean = to.x < to.y ? vec2(sign(f.x), 0.0) : vec2(0.0, sign(f.y));
	float big = texture(noise_tex, p * 0.045).r;
	float fine = texture(noise_tex, p * 0.5 + hash(id)).r;
	float streak = texture(noise_tex, vec2(p.x * 0.48, p.y * 0.038)).g;
	vec2 px = dFdx(p) * 0.4;
	vec2 py = dFdy(p) * 0.4;
	vec3 chip = textureGrad(chip_tex, p * 0.4 + hash(id) * 0.7, px, py).xyz * 2.0 - 1.0;  // by hand: at a joint the picture jumps
	vec3 set = vec3(1.0, 0.93, 0.0);
	if (surf_detail.x > 0.0) {
		set = textureGrad(chip_orm, p * 0.4 + hash(id) * 0.7, px, py).rgb;
	}
	float tone = mix(1.0, 0.6 + 0.5 * hash(id), 0.35 + 0.65 * close);
	vec3 col = COLOR.rgb * tone * mix(0.6, 1.06, big) * mix(0.8, 1.08, fine);
	col = mix(col, col * vec3(1.06, 0.96, 0.84), hash(id + 5.0) * 0.8);  // some stones are warmer
	col *= mix(1.0, 0.62, smoothstep(0.5, 0.82, streak) * (1.0 - flat_top));
	col = mix(col, mix(col * 0.55, mortar * mix(0.55, 0.95, fine), 0.5), gap * close * mix(0.45, 1.0, smoothstep(0.3, 0.6, big)));
	col = mix(col, col * damp, smoothstep(0.52, 0.72, big + 0.16 * n.y) * 0.55);
	ALBEDO = col;
	vec3 bent = n + (across * lean.x + up * lean.y) * round_off * 0.55 * close + (across * chip.x + up * chip.y) * 0.45 * close;
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
	ROUGHNESS = mix(set.g, 0.5, wetness);
	SPECULAR = mix(0.25, 0.5, wetness);
	AO = (1.0 - 0.5 * gap * close) * set.r;
}
