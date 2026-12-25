// Sunlight inside a leaf (graphics brief, effect 10): no screen-space pass, only what comes out on the eye's side.
// Plants use it with render_mode diffuse_lambert_wrap, where ROUGHNESS says how far the light wraps round.
global uniform vec4 leaf_sun;  // xyz: towards the sun (world), w: how strongly it comes through (0: off, SoftLight)

// For BACKLIGHT. even: the little that reaches the shaded side from anywhere; thin: 1 a leaf's edge .. 0 so thick
// that nothing gets through; to_eye: VIEW.
vec3 through_leaf(vec3 col, float even, float thin, vec3 to_eye, mat4 view) {
	vec3 light = col * even;
	if (leaf_sun.w > 0.0) {
		float behind = max(dot(to_eye, (view * vec4(-leaf_sun.xyz, 0.0)).xyz), 0.0);  // the sun right behind it: 1
		behind *= behind;
		light += col / max(max(col.r, col.g), max(col.b, 0.02)) * (behind * behind * thin * leaf_sun.w);
	}
	return light;
}
