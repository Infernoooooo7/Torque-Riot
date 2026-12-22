// Neon signs and LED boards from the atlas. INSTANCE_CUSTOM = (u0, v0, width, height of the cell);
// COLOR.r = brightness, COLOR.g = flicker seed (0 = steady).
shader_type spatial;
render_mode unshaded, cull_back;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform float gain = 1.7;
varying flat vec4 cell;
varying flat vec2 kind;

void vertex() {
	cell = INSTANCE_CUSTOM;
	kind = COLOR.rg;
}

void fragment() {
	vec3 c = texture(atlas, cell.xy + clamp(UV, 0.004, 0.996) * cell.zw).rgb;
	float flick = kind.y > 0.0 ? 0.55 + 0.45 * step(0.12, fract(sin(floor(TIME * 13.0) * 12.9 + kind.y * 78.0) * 437.5)) : 1.0;
	ALBEDO = c * c * gain * kind.x * flick * 1.4 + c * 0.12;
}
