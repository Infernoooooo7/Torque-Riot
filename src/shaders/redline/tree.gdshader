// Tree cards: crossed pictures of real trees (assets/textures/redline/trees.png), lit as one round
// crown and letting low sun through. Instance colour tints; `snow` whitens what faces up.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://src/shaders/leaf.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float gain = 1.0;
uniform float snow = 0.0;
uniform float glow_through = 0.35;
uniform float clumps = 0.7;  // how much tufts of leaves catch the light one by one
uniform float dye = 0.0;  // 1: the instance colour replaces the leaf's own (blossom)
uniform bool joined = false;  // all kinds in one draw: a unit card, stretched; INSTANCE_CUSTOM = its part of the picture
const float WRAP = 0.45;
varying vec3 wpos;
varying vec3 trunk;  // the trunk's axis beside this point, as the camera sees it
varying vec2 crown;  // half the crown's width (m), and how high up the card (0..1)
varying float broad;  // how much of its face a card turns to the eye

void vertex() {
	vec3 lp = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float tall = joined ? length(MODEL_MATRIX[1].xyz) : 1.0;
	float wide = joined ? length(MODEL_MATRIX[0].xyz) : 1.0;
	VERTEX.xz += vec2(sin(TIME * 1.3 + wpos.x * 0.2), cos(TIME * 1.1 + wpos.z * 0.2)) * 0.018 * max(lp.y, 0.0) * step(0.2, lp.y * tall) * tall / wide;
	if (joined) {
		UV = INSTANCE_CUSTOM.xy + UV * INSTANCE_CUSTOM.zw;
	}
	// Seen from its edge a card is a pale streak hanging in the tree: the other cards stand for it then.
	vec3 across = mat3(MODEL_MATRIX) * vec3(-lp.z, 0.0, lp.x);
	vec3 mid = (MODEL_MATRIX * vec4(0.0, lp.y, 0.0, 1.0)).xyz;
	broad = abs(dot(normalize(across.xz + vec2(1e-5)), normalize(mid.xz - CAMERA_POSITION_WORLD.xz)));
	trunk = (VIEW_MATRIX * vec4(mid, 1.0)).xyz;
	crown = vec2(length(mat3(MODEL_MATRIX) * vec3(lp.x, 0.0, lp.z)), step(0.0, lp.y));
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALPHA = c.a * smoothstep(0.2, 0.5, broad);
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 leaf = mix(c.rgb, vec3(0.25 + dot(c.rgb, vec3(0.9))), dye);
	vec3 col = leaf * COLOR.rgb * gain;
	float lum = dot(c.rgb, vec3(0.33));
	float n = texture(noise_tex, UV * vec2(9.0, 5.0) + wpos.xz * 0.013).a;
	col = mix(col, vec3(0.84, 0.9, 1.0), snow * smoothstep(0.42, 0.62, n * 0.7 + lum * 1.4));
	ALBEDO = col;
	ROUGHNESS = WRAP;
	SPECULAR = 0.15;
	// Lit as one ball of leaves turned to the eye, whichever card is in front: no seam where the cards cross.
	vec2 ball = clamp(vec2((VERTEX.x - trunk.x) / crown.x, (crown.y - 0.52) * 1.5), vec2(-0.95), vec2(0.95));
	// a crown is thick in the middle: the sun behind it comes through its edge, and between the tufts
	float thin = smoothstep(0.15, 1.0, dot(ball, ball)) * mix(0.5, 1.2, smoothstep(0.1, 0.45, lum));
	BACKLIGHT = through_leaf(col, glow_through, thin, VIEW, VIEW_MATRIX);
	ball += (vec2(n, lum * 1.6) - 0.5) * clumps;
	NORMAL = normalize(vec3(ball, sqrt(max(0.12, 1.0 - dot(ball, ball)))));
}
