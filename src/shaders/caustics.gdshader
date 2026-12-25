// Caustics (graphics brief, effect 11): the net of light that waves throw on what lies under water. One more pass over
// floor, coral and land that adds sunlight and nothing else, so it is gone wherever the sun's shadow falls.
// The net is the shared noise picture's Voronoi borders, read at two sizes and speeds: the darker look of both.
shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, ambient_light_disabled, fog_disabled;
uniform sampler2D noise_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
global uniform vec4 leaf_sun;  // xyz: towards the sun (SoftLight)
uniform vec3 tint : source_color = vec3(0.55, 0.9, 1.0);
uniform float strength = 4.0;
uniform vec2 size = vec2(26.0, 19.0);  // m the picture covers, first and second look
uniform vec2 speed = vec2(0.5, 0.37);  // m/s
uniform float thin = 5.0;  // how thin the lines are
uniform float surface = 60.0;  // m, where the water ends: above it there is no net
uniform float deep = 90.0;  // m under the surface where none is left
uniform float far = 110.0;  // m from the eye
uniform float split = 0.0;  // m between red, green and blue (HIGH)
varying vec3 at;  // xy: m on the surface the light came through, z: how much of the light is left down here

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float under = surface - w.y;
	at = vec3(w.xz + leaf_sun.xz / max(leaf_sun.y, 0.2) * under, under > 0.0 ? clamp(1.0 - under / deep, 0.0, 1.0) : 0.0);
}

float net(vec2 m) {
	float a = texture(noise_tex, (m + vec2(speed.x, speed.x * 0.6) * TIME) / size.x).a;
	float b = texture(noise_tex, (vec2(m.y, -m.x) + vec2(-speed.y * 0.4, speed.y) * TIME) / size.y).a;
	return pow(min(1.0 - a, 1.0 - b), thin);
}

void fragment() {
	vec3 lines;
	if (split > 0.0) {
		lines = vec3(net(at.xy + split), net(at.xy), net(at.xy - split));
	} else {
		lines = vec3(net(at.xy));
	}
	ALBEDO = tint * lines * (strength * at.z * smoothstep(far, far * 0.3, length(VERTEX)));
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	if (LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR * (max(dot(NORMAL, LIGHT), 0.0) * ATTENUATION / PI);
	}
}
