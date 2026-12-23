shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The arena's giant air bubble. From inside, view rays hit the wall square-on, so a rim term alone is
// invisible: slow swirling soap-film bands give the wall a visible, shimmering skin, brighter at
// grazing angles and near the water line. It wobbles gently.

uniform float wobble = 0.35;
uniform float film_alpha = 0.035;  // a hint: stronger, the bands read as giant waves in the sky

void vertex() {
	float w = sin(VERTEX.y * 0.15 + TIME * 0.7) * sin(VERTEX.x * 0.12 - TIME * 0.5);
	VERTEX += NORMAL * w * wobble;
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float swirl = sin(wp.y * 0.11 + sin(wp.x * 0.05 + TIME * 0.2) * 2.0 + sin(wp.z * 0.06 - TIME * 0.15) * 2.0 - TIME * 0.25);
	float band = 0.5 + 0.5 * swirl;
	float f = pow(1.0 - abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float low = 1.0 - smoothstep(0.0, 10.0, wp.y);
	vec3 film = 0.5 + 0.5 * cos(6.2831 * (swirl * 0.35 + TIME * 0.03 + vec3(0.0, 0.33, 0.67)));
	ALBEDO = mix(vec3(0.8, 0.95, 1.0), film, 0.3);
	ALPHA = clamp(0.05 + band * film_alpha + f * 0.6 + low * 0.18, 0.0, 0.75);
}
