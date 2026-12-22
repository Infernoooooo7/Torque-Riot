// Shared material of every REDLINE prop (RedlineKit): COLOR.rgb paint, COLOR.a roughness,
// UV2 = (glow, metal). INSTANCE colour multiplies the paint.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float glow_gain = 1.0;
uniform float grime = 0.35;
uniform float wetness = 0.0;
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n = texture(noise_tex, vec2(wpos.x + wpos.z, wpos.y * 0.6) * 0.11).r;
	float g = min(UV2.x, 1.0);
	ALBEDO = COLOR.rgb * mix(1.0, 0.55 + 0.9 * n, grime) * (1.0 - g * 0.8);
	EMISSION = COLOR.rgb * UV2.x * glow_gain;
	ROUGHNESS = COLOR.a * mix(1.0, 0.55, wetness);
	METALLIC = UV2.y;
}
