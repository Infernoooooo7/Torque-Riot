// Banners in the wind.
shader_type spatial;
render_mode cull_disabled;

void vertex() {
	float k = UV.x;
	float w = sin(TIME * 6.0 - VERTEX.x * 3.0 + VERTEX.y * 1.2 + float(INSTANCE_ID)) * 0.16 * k;
	VERTEX.z += w;
	VERTEX.y -= k * k * 0.12;
}

void fragment() {
	float stripe = step(0.72, UV.y) * step(UV.y, 0.84);
	ALBEDO = mix(COLOR.rgb, vec3(0.92), stripe);
	ROUGHNESS = 0.85;
	BACKLIGHT = COLOR.rgb * 0.5;
}
