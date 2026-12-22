shader_type spatial;
// Polished dark floor: the mirrored car and lights below it, seen through a blur that grows with
// distance (Mobile has no screen-space reflections), a contact shadow, and a fade into the dark.
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec3 base_color : source_color = vec3(0.012, 0.013, 0.018);
uniform vec3 pool_color : source_color = vec3(0.16, 0.165, 0.19);  // the light standing on the floor
uniform float mirror = 0.62;
uniform float blur = 1.6;
uniform vec2 car_half = vec2(1.0, 2.35);
uniform float fade_start = 7.0;
uniform float fade_end = 15.0;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float r = length(world.xz);
	vec3 below = textureLod(screen, SCREEN_UV, blur + r * 0.12).rgb;
	float facing = clamp(dot(normalize(VIEW), normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz)), 0.0, 1.0);
	float fresnel = mix(0.95, 0.4, facing);
	vec3 c = base_color + pool_color * exp(-r * r * 0.05) + below * mirror * fresnel;
	vec2 q = abs(world.xz) - car_half;  // soft shadow where the car stands
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
	c *= mix(0.25, 1.0, smoothstep(-0.25, 0.45, d));
	vec2 seam = abs(fract(world.xz / 2.4) - 0.5);  // large tiles, just visible
	c *= 1.0 - 0.35 * smoothstep(0.494, 0.499, max(seam.x, seam.y));
	ALBEDO = c;
	ALPHA = 1.0 - smoothstep(fade_start, fade_end, r);
}
