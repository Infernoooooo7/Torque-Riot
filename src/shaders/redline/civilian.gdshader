shader_type spatial;
// Ordinary traffic: every car of a kind is one instance of a MultiMesh, body, glass, lamps and wheels in one
// surface (tools/blender/civilians.py). COLOR.r = baked shade, COLOR.g = kind (RedlineCivilianView.KINDS),
// COLOR.b = wheel (1-4, front pair first). INSTANCE_CUSTOM = paint (rgb, linear), turns of the wheels.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"
#include "res://src/shaders/edge.gdshaderinc"

const int MAX_KINDS = 18;
const int KIND_PAINT = 15;
const int KIND_BELLY = 17;
uniform vec3 look_color[MAX_KINDS] : source_color;
uniform vec3 look_glow[MAX_KINDS];
uniform vec4 look_surface[MAX_KINDS];  // metal, roughness, specular, 0
uniform vec3 axles = vec3(-1.35, 1.35, 0.35);  // z of the front and rear one, height
uniform float wetness = 0.0;
varying flat vec3 v_color;
varying flat vec3 v_glow;
varying flat vec4 v_surface;
varying flat float v_paint;
varying vec3 v_belly;  // place on the underside (x, z), 1 = it is that

void vertex() {
	int k = min(int(COLOR.g * 255.0 + 0.5), MAX_KINDS - 1);
	int wheel = int(COLOR.b * 255.0 + 0.5);
	v_color = k == KIND_PAINT ? INSTANCE_CUSTOM.rgb : look_color[k];
	v_glow = look_glow[k];
	v_paint = k == KIND_PAINT ? 1.0 : 0.0;
	v_surface = look_surface[k];
	v_belly = vec3(VERTEX.xz, k == KIND_BELLY ? 1.0 : 0.0);
	if (wheel > 0) {
		vec2 at = vec2(axles.z, wheel < 3 ? axles.x : axles.y);
		float a = -INSTANCE_CUSTOM.a * TAU;
		mat2 turn = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		VERTEX.yz = at + turn * (VERTEX.yz - at);
		NORMAL.yz = turn * NORMAL.yz;
	}
}

// Exhaust, axles, tank and the ribs of the floor, for a car that lies on its side.
float underside(vec2 at) {
	float shade = 0.35 + 0.25 * step(0.5, fract(at.y * 2.2)) * step(abs(at.x), 0.62);
	float axle = min(abs(at.y - axles.x), abs(at.y - axles.y));
	shade = mix(shade, 0.12, step(axle, 0.16) * step(abs(at.x), 0.70));
	shade = mix(shade, 0.75, step(axle, 0.045) * step(abs(at.x), 0.70));
	shade = mix(shade, 0.18, step(abs(at.y - 0.55), 0.33) * step(abs(at.x + 0.30), 0.26));
	float pipe = abs(at.x - 0.24) / 0.055;
	shade = mix(shade, 1.0 - 0.6 * pipe * pipe, step(pipe, 1.0) * step(axles.x + 0.3, at.y));
	return shade;
}

void fragment() {
	float ao = COLOR.r;
	ALBEDO = v_color * ao;
	if (v_belly.z > 0.5) {
		ALBEDO *= underside(v_belly.xy);
	}
	METALLIC = v_surface.x;
	ROUGHNESS = v_surface.y * mix(1.0, 0.6, wetness);
	SPECULAR = v_surface.z * ao;
	RADIANCE = road_in_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, v_surface.y * 0.6);
	EMISSION = v_glow;
	if (v_paint > 0.5) {
		float facing = dot(NORMAL, VIEW);
		EMISSION += edge_of_sky(facing, (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y, ALBEDO) * smoothstep(-0.2, 0.0, facing) * ao;
	}
	AO = ao * ao;
	AO_LIGHT_AFFECT = 0.5;
}
