shader_type spatial;
// REDLINE car paint: metallic base that deepens towards grazing angles, fine flakes, clear coat.
// COLOR.r = ambient occlusion baked per vertex (tools/blender/build.py).
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

uniform vec3 paint : source_color = vec3(0.7, 0.05, 0.04);
uniform float metal : hint_range(0.0, 1.0) = 0.45;
uniform float rough : hint_range(0.0, 1.0) = 0.36;
uniform float edge_dark : hint_range(0.0, 1.0) = 0.55;  // how much deeper the colour gets at the edges
uniform float flake : hint_range(0.0, 1.0) = 0.35;
uniform float flake_cell = 0.0016;  // m
uniform float flake_far = 7.0;  // m: flakes fade out here (they would only shimmer)

varying vec3 v_pos;

void vertex() {
	v_pos = VERTEX;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float grazing = 1.0 - ndv;
	vec3 base = paint * mix(1.0, 1.0 - edge_dark, grazing * grazing);
	float near = flake * clamp(1.0 - length(VERTEX) / flake_far, 0.0, 1.0);
	if (near > 0.0) {
		float h = hash(floor(v_pos / flake_cell) + 64.0);
		base *= 1.0 + near * (h * h * h * 2.4 - 0.55);
	}
	float ao = COLOR.r;
	ALBEDO = base * mix(0.55, 1.0, ao);
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	CLEARCOAT = 1.0;
	CLEARCOAT_ROUGHNESS = 0.05;
	AO = ao;
	AO_LIGHT_AFFECT = 0.45;
}
