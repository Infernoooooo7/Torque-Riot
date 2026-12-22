shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A soft pool of light on the road (nitro) or a hot brake disc: no real light needed.

instance uniform vec4 tint : source_color = vec4(0.1, 0.45, 1.0, 1.0);
instance uniform float power = 0.0;
instance uniform float ring = 0.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float pool = smoothstep(1.0, 0.0, r);
	float disc = smoothstep(1.0, 0.9, r) * smoothstep(0.42, 0.52, r);
	ALBEDO = tint.rgb * power * mix(pool * pool, disc, ring);
}
