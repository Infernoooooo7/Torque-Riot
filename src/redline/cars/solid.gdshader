shader_type spatial;
// Every plain car surface (plastic, rubber, metal, trim): one colour, with the occlusion baked into
// COLOR.r also hiding reflections, so that intakes and wheel wells stay dark under a bright sky.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"

uniform vec3 albedo : source_color = vec3(0.02);
uniform float metal : hint_range(0.0, 1.0) = 0.0;
uniform float rough : hint_range(0.0, 1.0) = 0.5;
uniform float spec : hint_range(0.0, 1.0) = 0.4;
uniform bool vertex_color = false;  // LOD2: the vertices carry colour and occlusion together; alpha 0 glows
uniform float glow = 3.0;

void fragment() {
	float ao = vertex_color ? 1.0 : COLOR.r;
	ALBEDO = vertex_color ? COLOR.rgb : albedo * ao;
	RADIANCE = road_in_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, rough * 0.6);
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = spec * ao;
	EMISSION = vertex_color ? COLOR.rgb * (1.0 - COLOR.a) * glow : vec3(0.0);
	AO = ao * ao;
	AO_LIGHT_AFFECT = 0.5;
}
