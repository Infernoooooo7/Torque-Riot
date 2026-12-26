// The plants beside the road (Roadside): two crossed cards each, cut from one atlas (INSTANCE_CUSTOM: where in it, how
// far the tip sways, how far away it is gone). Lit like the grass they stand in, from above, with the sun through them.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://src/shaders/leaf.gdshaderinc"
uniform sampler2D atlas : source_color, filter_linear_mipmap;
uniform float gain = 1.0;
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float snow_line = 10000.0;  // m: above it there is snow on everything
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float glow_through : hint_range(0.0, 1.0) = 0.35;
uniform float shine : hint_range(0.0, 1.0) = 0.0;
global uniform float prop_reach;  // GraphicsPreset.prop_reach
const vec2 CELL = vec2(0.5, 0.25);
const float WRAP = 0.5;
varying float high;  // 0 foot .. 1 tip
varying float snowy;
varying float broad;  // how much of its face a card turns to the eye

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	high = 1.0 - UV.y;
	float reach = INSTANCE_CUSTOM.a * prop_reach;
	vec3 across = normalize(mat3(MODEL_MATRIX) * vec3(-VERTEX.z, 0.0, VERTEX.x) + vec3(1e-5, 0.0, 0.0));
	broad = abs(dot(across.xz, normalize(at.xz - CAMERA_POSITION_WORLD.xz + vec2(1e-4))));
	VERTEX *= 1.0 - smoothstep(reach * 0.75, max(reach, 0.01), distance(at, CAMERA_POSITION_WORLD));
	snowy = max(snow, 0.9 * smoothstep(snow_line - 7.0, snow_line + 5.0, at.y));
	vec2 wind = vec2(sin(TIME * 1.7 + at.x * 0.31 + at.z * 0.17), cos(TIME * 1.3 + at.z * 0.27));
	VERTEX.xz += wind * INSTANCE_CUSTOM.b * high * high;
	UV = INSTANCE_CUSTOM.xy + UV * CELL;
}

void fragment() {
	vec4 c = texture(atlas, UV);
	ALPHA = c.a * smoothstep(0.12, 0.4, broad);
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	vec3 col = c.rgb * COLOR.rgb * gain;
	col = mix(col, vec3(0.86, 0.91, 1.0), snowy * smoothstep(0.35, 0.95, high + dot(c.rgb, vec3(0.5)) - 0.2));
	float foot = mix(0.45, 1.0, smoothstep(0.0, 0.45, high));  // light hardly gets down between the stems
	ALBEDO = col * foot * mix(1.0, 0.72, wetness);
	EMISSION = col * shine;
	ROUGHNESS = WRAP;
	SPECULAR = 0.12;
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(up + vec3(0.0, 0.0, 0.45));
	BACKLIGHT = through_leaf(col, glow_through, high, VIEW, VIEW_MATRIX) * foot;
}
