shader_type spatial;
// Ordinary traffic: every car of a kind is one instance of a MultiMesh, body, glass, lamps and wheels in one
// surface (tools/blender/civilians.py). COLOR.r = baked shade, COLOR.g = kind (RedlineCivilianView.KINDS),
// COLOR.b = wheel (1-4, front pair first). INSTANCE_CUSTOM = paint (rgb, linear), turns of the wheels.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"

const int MAX_KINDS = 17;
const int KIND_PAINT = 15;
uniform vec3 look_color[MAX_KINDS] : source_color;
uniform vec3 look_glow[MAX_KINDS];
uniform vec4 look_surface[MAX_KINDS];  // metal, roughness, specular, 0
uniform vec3 axles = vec3(-1.35, 1.35, 0.35);  // z of the front and rear one, height
uniform float wetness = 0.0;
varying flat vec3 v_color;
varying flat vec3 v_glow;
varying flat vec4 v_surface;

void vertex() {
	int k = min(int(COLOR.g * 255.0 + 0.5), MAX_KINDS - 1);
	int wheel = int(COLOR.b * 255.0 + 0.5);
	v_color = k == KIND_PAINT ? INSTANCE_CUSTOM.rgb : look_color[k];
	v_glow = look_glow[k];
	v_surface = look_surface[k];
	if (wheel > 0) {
		vec2 at = vec2(axles.z, wheel < 3 ? axles.x : axles.y);
		float a = -INSTANCE_CUSTOM.a * TAU;
		mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.yz = at + turn * (VERTEX.yz - at);
		NORMAL.yz = turn * NORMAL.yz;
	}
}

void fragment() {
	float ao = COLOR.r;
	ALBEDO = v_color * ao;
	METALLIC = v_surface.x;
	ROUGHNESS = v_surface.y * mix(1.0, 0.6, wetness);
	SPECULAR = v_surface.z * ao;
	RADIANCE = road_in_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, v_surface.y * 0.6);
	EMISSION = v_glow;
	AO = ao * ao;
	AO_LIGHT_AFFECT = 0.5;
}
