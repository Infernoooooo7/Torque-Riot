// What a car mirrors below the horizon is road, not sky: sky panoramas have no ground, and without that dark
// lower half every flank looks like pale plastic. Returns a RADIANCE value (rgb, share).
const vec3 ROAD_MIRROR = vec3(0.018, 0.018, 0.019);  // linear; the road as a car door sees it

vec4 road_in_mirror(vec3 normal, vec3 view, mat4 inv_view, float blur) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	return vec4(ROAD_MIRROR, 1.0 - smoothstep(-0.10 - blur, 0.03 + blur, up));
}

// The lit strip just above the horizon: street lamps, windows, the last light of the sky. Reflection probes and
// sky panoramas are too coarse to hold it, and a dark car at night has no shape without it; by day the sun and
// sky drown it. Returns light to add (EMISSION), for a surface with this much reflection head-on (f0).
const vec3 SKYLINE = vec3(0.62, 0.58, 0.72);

vec3 skyline_in_mirror(vec3 normal, vec3 view, mat4 inv_view, float f0) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	float band = smoothstep(0.02, 0.09, up) * (1.0 - smoothstep(0.20, 0.62, up));
	float g = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	return SKYLINE * band * (f0 + (0.7 - f0) * g * g * g * g);
}
