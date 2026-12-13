// Harbor water: dark, glossy, two scrolling normal layers; cheap on mobile.
shader_type spatial;
uniform sampler2D wave_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform vec3 deep_color : source_color = vec3(0.01, 0.025, 0.04);
uniform float speed = 0.04;
varying vec3 world_pos;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += sin(world_pos.x * 0.15 + TIME * 0.8) * 0.12 + cos(world_pos.z * 0.12 + TIME * 0.6) * 0.1;
}
void fragment() {
	vec3 a = texture(wave_normal, world_pos.xz * 0.05 + vec2(TIME * speed, 0.0)).rgb;
	vec3 b = texture(wave_normal, world_pos.xz * 0.08 - vec2(0.0, TIME * speed * 1.3)).rgb;
	NORMAL_MAP = normalize(a + b - 1.0) * 0.5 + 0.5;
	ALBEDO = deep_color;
	ROUGHNESS = 0.08;
	SPECULAR = 0.9;
	METALLIC = 0.0;
}
