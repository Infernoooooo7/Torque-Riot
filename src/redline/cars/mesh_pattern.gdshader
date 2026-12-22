shader_type spatial;
// Fine car patterns drawn in the mesh's own space, no textures: honeycomb grille, carbon twill,
// drilled brake disc. They melt into their mean colour when a cell gets close to a pixel.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"

uniform int kind = 0;  // 0 honeycomb, 1 twill, 2 disc
uniform vec3 bright : source_color = vec3(0.12, 0.12, 0.125);
uniform vec3 dark : source_color = vec3(0.004, 0.004, 0.005);
uniform float cell = 0.026;  // m
uniform float metal = 0.0;
uniform float rough = 0.45;
uniform float coat = 0.0;

varying vec3 v_pos;
varying vec3 v_nor;

void vertex() {
	v_pos = VERTEX;
	v_nor = NORMAL;
}

float honeycomb(vec2 p) {  // 1 on the web between the holes
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 q = abs(dot(a, a) < dot(b, b) ? a : b);
	float d = max(q.x, dot(q, vec2(0.5, 0.8660254)));
	return smoothstep(0.37, 0.41, d);
}

void fragment() {
	vec3 n = abs(v_nor);
	vec2 uv = n.z > max(n.x, n.y) ? v_pos.xy : (n.x > n.y ? v_pos.zy : v_pos.xz);
	float ao = COLOR.r;
	float amount = 0.0;
	float mean = 0.4;
	if (kind == 2) {
		float r = length(v_pos.yz);
		float ang = atan(v_pos.z, v_pos.y) * 36.0 / TAU;
		float row = floor((r - 0.1) / 0.017);
		vec2 c = vec2((fract(ang + row * 0.34) - 0.5) * r * TAU / 36.0, (fract((r - 0.1) / 0.017) - 0.5) * 0.017);
		amount = smoothstep(0.0030, 0.0042, length(c));
		amount *= mix(0.86, 1.0, 0.5 + 0.5 * sin(r * 2600.0) * clamp(1.0 - fwidth(r) * 700.0, 0.0, 1.0));
		mean = 0.85;
		amount = n.x > 0.7 ? amount : 0.35;
	} else if (kind == 1) {
		vec2 p = uv / cell;
		float twill = fract((floor(p.x * 4.0) + floor(p.y * 4.0)) * 0.25);
		amount = twill < 0.5 ? 0.25 + 0.75 * abs(sin(p.x * 4.0 * PI)) : 0.12 + 0.35 * abs(sin(p.y * 4.0 * PI));
	} else {
		amount = honeycomb(uv / cell);
	}
	float size = kind == 2 ? 0.006 : (kind == 1 ? cell * 0.25 : cell);
	float px = max(fwidth(v_pos.x), max(fwidth(v_pos.y), fwidth(v_pos.z))) / size;
	amount = mix(amount, mean, smoothstep(0.35, 0.9, px));
	ALBEDO = mix(dark, bright, amount) * ao;
	RADIANCE = road_in_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, rough * 0.6);
	METALLIC = metal;
	ROUGHNESS = rough;
	CLEARCOAT = coat * ao;
	CLEARCOAT_ROUGHNESS = 0.08;
	SPECULAR = 0.4 * ao;
	AO = ao * ao;
	AO_LIGHT_AFFECT = 0.5;
}
