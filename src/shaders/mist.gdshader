// A bank of mist: an upright card that turns to the eye, foot and edges soft so it never ends in a line on the
// ground. `across`: a thin sheet across a tunnel instead, from wall to wall, in the light of its lamps.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled, skip_vertex_transform;
#include "res://src/shaders/mist.gdshaderinc"
uniform float thick : hint_range(0.0, 1.0) = 0.55;
uniform float across : hint_range(0.0, 1.0) = 0.0;
uniform vec3 lamps : source_color = vec3(1.0);
varying vec2 v_m;  // m on the card

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec2 size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 right = normalize(vec3(CAMERA_POSITION_WORLD.z - at.z, 0.0001, at.x - CAMERA_POSITION_WORLD.x));
	vec3 card = at + right * VERTEX.x * size.x + vec3(0.0, VERTEX.y * size.y, 0.0);
	vec3 p = mix(card, (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, across);
	v_m = VERTEX.xy * size + vec2(at.x + at.z, at.x * 0.37 - at.z * 0.61);
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float up = 1.0 - UV.y;
	float x = UV.x * 2.0 - 1.0;
	float shape = (1.0 - x * x) * smoothstep(0.0, 0.3, up) * (1.0 - smoothstep(0.35, 1.0, up));
	shape = mix(shape, 0.55 + 0.45 * up, across);  // warm air under a tunnel's roof holds more of it
	float body = mist_body(v_m * vec2(1.0, 1.7));
	float a = smoothstep(0.05, 0.85, shape + body * mix(0.34, 0.5, across)) * mix(shape, 1.0, across);
	ALPHA = a * thick * mist_air.a * smoothstep(near_clear.x, near_clear.y, length(VERTEX));
	ALBEDO = mix(mist_light(VERTEX, INV_VIEW_MATRIX), lamps, across);
}
