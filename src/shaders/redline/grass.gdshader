// Grass beside the road: solid blades (no see-through pixels, which a phone pays dearly for). Each takes the
// colour of the ground it grows from (the same pictures and sums as terrain.gdshader), so a lawn has no edge:
// the blades shrink into it with distance. UV = (side of the blade -1..1, height 0..1), NORMAL = the way it is
// wide, COLOR.r = its own number.
shader_type spatial;
render_mode cull_disabled, specular_disabled, diffuse_lambert_wrap;
#include "res://src/shaders/leaf.gdshaderinc"
uniform sampler2D ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 ground_a : source_color = vec3(1.0);
uniform vec3 ground_b : source_color = vec3(1.0);
uniform float ground_gain = 1.0;
uniform vec3 tip : source_color = vec3(1.0);  // times the ground's colour
uniform float tip_gain = 2.1;
uniform float wetness = 0.0;
uniform float wind = 0.16;  // m a tip moves
uniform float fade_from = 38.0;  // m
uniform float fade_to = 80.0;
const float WIDE = 0.028;  // m, half a blade close by
const float WIDER = 0.0016;  // per m away, so a blade never gets thinner than a pixel
varying vec3 tone;

void vertex() {
	vec3 root = (MODEL_MATRIX * vec4(VERTEX.x, 0.0, VERTEX.z, 1.0)).xyz;
	float away = distance(root, CAMERA_POSITION_WORLD);
	float here = 1.0 - smoothstep(fade_from, fade_to, away + COLOR.r * 14.0);
	VERTEX.y *= here;
	VERTEX += NORMAL * UV.x * (WIDE + WIDER * away) * here * (1.0 - UV.y);
	float gust = sin(TIME * 1.7 + root.x * 0.21 + root.z * 0.13) * 0.6 + sin(TIME * 4.3 + root.x * 0.9 + COLOR.r * 6.0) * 0.4;
	VERTEX.xz += vec2(0.8, 0.6) * gust * wind * UV.y * UV.y * here;
	vec4 big = textureLod(noise_tex, root.xz * 0.0031, 0.0);
	vec4 mid = textureLod(noise_tex, root.xz * 0.021, 0.0);
	vec3 ground = textureLod(ground_tex, root.xz * 0.085, 4.0).rgb * (0.6 + 0.9 * textureLod(ground_tex, root.zx * 0.017, 2.0).g);
	ground *= mix(ground_a, ground_b, smoothstep(0.35, 0.65, big.r * 0.6 + mid.g * 0.4)) * ground_gain;
	tone = ground * mix(vec3(0.8), tip * tip_gain * mix(0.75, 1.25, COLOR.r), UV.y) * mix(1.0, 0.7, wetness);
	NORMAL = vec3(0.0, 1.0, 0.0);  // lit like the slope it stands on (the clump's own up)
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 0.4;  // how far the light wraps round
	BACKLIGHT = through_leaf(tone, 0.8, UV.y, VIEW, VIEW_MATRIX);  // blades are thin at the tip
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
