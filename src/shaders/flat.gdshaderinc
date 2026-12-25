// What a second camera under a flat surface sees of the cars and the large scenery (graphics brief, effect 12;
// FlatMirror). rgb is premultiplied: a = 0 where it saw nothing, and the surface keeps its cheaper mirror there.
uniform sampler2D flat_tex : source_color, hint_default_transparent, filter_linear, repeat_disable;
uniform float flat_gain = 1.0;  // lights in it end at 1, on a car they don't
uniform float flat_on = 0.0;  // how much of it is shown; 0 below HIGH, when dry and out of sight

// push: how ripples bend it, spread: how far rough water draws it out upright (both in screens).
vec4 flat_mirror(vec2 screen_uv, vec2 push, float spread) {
	vec2 uv = vec2(screen_uv.x, 1.0 - screen_uv.y) + push;
	vec2 up = vec2(0.0, spread);
	vec4 c = textureLod(flat_tex, uv, 0.0) * 0.4 + textureLod(flat_tex, uv + up, 0.0) * 0.3 + textureLod(flat_tex, uv - up, 0.0) * 0.3;
	return vec4(c.rgb * flat_gain, c.a) * flat_on;
}
