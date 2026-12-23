shader_type canvas_item;
render_mode unshaded;
// Radial blur at the screen's edges (HIGH and up): five taps towards the vanishing point.

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float reach = 0.0;
const vec2 CENTER = vec2(0.5, 0.42);

void fragment() {
	vec2 to = CENTER - SCREEN_UV;
	float edge = smoothstep(0.27, 0.62, length(to));
	if (edge * reach < 0.0008) {
		discard;  // less than a pixel of smear
	}
	vec2 stride = to * reach * edge * 0.4;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 5; i++) {
		c += textureLod(screen_tex, SCREEN_UV + stride * float(i), 0.0).rgb;
	}
	COLOR = vec4(c * 0.2, smoothstep(0.0, 0.15, edge));
}
