shader_type spatial;
render_mode unshaded, depth_draw_never, cull_disabled, shadows_disabled;
// Hot air behind the exhaust: bends what is behind it. HIGH and up only (it reads the screen back).

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
instance uniform float power = 0.0;

void fragment() {
	vec2 n = vec2(texture(noise_tex, UV * vec2(0.8, 0.5) + vec2(0.0, TIME * 0.9)).r, texture(noise_tex, UV * vec2(0.6, 0.7) + vec2(0.37, TIME * 1.2)).r) - 0.5;
	float edge = smoothstep(1.0, 0.3, length((UV - 0.5) * 2.0));
	ALBEDO = textureLod(screen_tex, SCREEN_UV + n * 0.005 * power * edge, 0.0).rgb;
	ALPHA = edge * clamp(power * 2.0, 0.0, 1.0);
}
