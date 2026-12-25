shader_type spatial;
// Things to pick up (PickupLook): a body with a lamp in it, and light of its own colour wherever it turns away from the
// eye, brighter than any car's, so it gleams as it spins.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
#include "res://src/shaders/edge.gdshaderinc"

uniform vec3 body : source_color = vec3(0.1);
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float roughness : hint_range(0.0, 1.0) = 0.5;
uniform float gloss : hint_range(0.0, 1.0) = 0.2;
uniform vec3 lamp : source_color = vec3(0.0);
uniform float energy = 1.0;
uniform vec3 edge : source_color = vec3(0.0);

void fragment() {
	ALBEDO = body;
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = gloss;
	EMISSION = lamp * energy + edge * edge_lamp.x * edge_at(dot(NORMAL, VIEW), edge_lamp.y);
}
