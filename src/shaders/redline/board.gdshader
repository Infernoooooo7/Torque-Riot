// A printed board from the atlas, in daylight.
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 cell = vec4(0.0, 0.0, 0.25, 0.25);
uniform float lift = 0.35;

void fragment() {
	vec3 c = texture(atlas, cell.xy + clamp(UV, 0.004, 0.996) * cell.zw).rgb;
	ALBEDO = c;
	EMISSION = c * lift;
	ROUGHNESS = 0.6;
}
