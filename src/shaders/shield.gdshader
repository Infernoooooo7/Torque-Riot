shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
// Shield bubble: only the rim glows (clear in the middle, so the car stays readable), front faces only
// (a camera inside or close to the bubble is not washed over), with a slow shimmer.

uniform vec3 color : source_color = vec3(0.35, 0.85, 1.0);
uniform float strength = 0.9;

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.5);
	float shimmer = 0.85 + 0.15 * sin(TIME * 6.0 + UV.y * 30.0);
	ALBEDO = color * rim * strength * shimmer;
}
