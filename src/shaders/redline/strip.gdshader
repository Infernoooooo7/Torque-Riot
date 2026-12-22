// Everything swept along a circuit (RedlineStrip): barriers, rails, tunnel walls, bridge decks.
// COLOR.rgb tint, COLOR.a = concrete texture amount (0 = smooth metal), UV2.y = glow.
shader_type spatial;
render_mode cull_back;
#include "light.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float tex_gain = 1.6;
uniform float wetness = 0.0;
uniform float lamp_gain = 1.0;
uniform float glow_gain = 1.0;

void fragment() {
	vec2 uv = UV * 0.32;
	vec3 t = texture(albedo_tex, uv).rgb * tex_gain;
	float grime = texture(albedo_tex, UV * vec2(0.021, 0.09)).g * tex_gain;
	vec3 col = COLOR.rgb * mix(vec3(1.0), t * mix(0.72, 1.12, grime), COLOR.a);
	vec4 l = light_here(UV.x, UV2.x);
	float glow = UV2.y;
	ALBEDO = col * mix(0.12, 1.0, l.a) * (1.0 - min(glow, 1.0) * 0.8);
	EMISSION = col * l.rgb * lamp_gain + COLOR.rgb * glow * glow_gain;
	ROUGHNESS = mix(0.34, 0.86, COLOR.a) * mix(1.0, 0.6, wetness);
	METALLIC = (1.0 - COLOR.a) * 0.55;
	SPECULAR = 0.5 * l.a;
	AO = l.a;
}
