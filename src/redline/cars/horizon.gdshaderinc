// What a car mirrors below the horizon is road, not sky: sky panoramas have no ground, and without that dark
// lower half every flank looks like pale plastic. Returns a RADIANCE value (rgb, share).
const vec3 ROAD_MIRROR = vec3(0.018, 0.018, 0.019);  // linear; the road as a car door sees it

vec4 road_in_mirror(vec3 normal, vec3 view, mat4 inv_view, float blur) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	return vec4(ROAD_MIRROR, 1.0 - smoothstep(-0.10 - blur, 0.03 + blur, up));
}
