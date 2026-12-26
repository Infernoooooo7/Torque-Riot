shader_type spatial;
// Everything on a REDLINE car except the paint and the glass: plastic, rubber, rims, brakes, chrome, cabin,
// grilles, lamps. One shared material and one surface, so a whole car is a handful of draws. What a vertex is
// comes with it (tools/blender/build.py):
//   COLOR.r = baked occlusion (it also hides reflections, so intakes and wheel wells stay dark)
//   COLOR.g = kind, an index into the look_* tables (RedlineMaterials.KINDS)
//   COLOR.b = the hub it hangs on: 0 none, 1-4 wheel FL FR RL RR (rolls), 5-8 its brake (doesn't)
// Wheels roll and steer here, in the vertex shader: all four and their brakes are one mesh.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"
#include "res://src/redline/cars/wear.gdshaderinc"
#include "res://src/shaders/relief.gdshaderinc"

const int MAX_KINDS = 16;
// RedlineMaterials.KINDS: the ones whose colour belongs to the car
const int KIND_TAIL = 9;
const int KIND_TYRE = 10;
const int KIND_RIM = 11;
const int KIND_CALIPER = 13;
// look_pattern.x
const int HONEYCOMB = 1;
const int TWILL = 2;
const int DRILLED = 3;
const float TREAD = 0.1;  // m one picture of tread covers (tools/textures/car_sets.py)
const float TREADS = 22.0;  // pictures round a tyre: whole, so they meet

uniform sampler2D tread_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D tread_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 look_color[MAX_KINDS] : source_color;
uniform vec3 look_dark[MAX_KINDS] : source_color;  // a pattern's second colour
uniform vec3 look_glow[MAX_KINDS];  // light it gives off (linear, with its energy)
uniform vec4 look_surface[MAX_KINDS];  // metal, roughness, specular, 0
uniform vec4 look_pattern[MAX_KINDS];  // pattern, cell (m), mean, 0
uniform vec3 brake_glow = vec3(5.0, 0.0, 0.0);

instance uniform vec3 rim_color : source_color = vec3(0.3);
instance uniform vec3 caliper_color : source_color = vec3(0.4);
instance uniform float braking = 0.0;
instance uniform vec3 hub_front = vec3(0.8, 0.35, -1.35);
instance uniform vec3 hub_rear = vec3(0.8, 0.35, 1.35);
instance uniform vec3 wheel_turn = vec3(0.0);  // steering, front roll, rear roll (rad)

varying vec3 v_pos;  // the car's own space, or the wheel's
varying vec3 v_nor;
varying flat vec3 v_color;
varying flat vec3 v_glow;
varying flat vec4 v_surface;
varying flat int v_kind;
varying flat vec3 v_axle;  // view space

vec3 roll(vec3 p, float a) {
	return vec3(p.x, p.y * cos(a) - p.z * sin(a), p.y * sin(a) + p.z * cos(a));
}

vec3 steer(vec3 p, float a) {
	return vec3(p.x * cos(a) + p.z * sin(a), p.y, p.z * cos(a) - p.x * sin(a));
}

void vertex() {
	int k = min(int(COLOR.g * 255.0 + 0.5), MAX_KINDS - 1);
	int hub = int(COLOR.b * 255.0 + 0.5);
	v_kind = k;
	v_color = k == KIND_RIM ? rim_color : (k == KIND_CALIPER ? caliper_color : look_color[k]);
	v_glow = k == KIND_TAIL ? mix(look_glow[k], brake_glow, braking) : look_glow[k];
	v_surface = look_surface[k];
	v_nor = NORMAL;
	v_axle = vec3(0.0);
	if (hub > 0) {
		int w = (hub - 1) % 4;  // FL FR RL RR
		bool front = w < 2;
		vec3 at = front ? hub_front : hub_rear;
		at.x = (w % 2 == 0) ? -at.x : at.x;
		vec3 p = VERTEX - at;
		v_pos = p;
		if (hub <= 4) {
			float a = front ? wheel_turn.y : wheel_turn.z;
			p = roll(p, a);
			NORMAL = roll(NORMAL, a);
		}
		if (front) {
			p = steer(p, wheel_turn.x);
			NORMAL = steer(NORMAL, wheel_turn.x);
		}
		VERTEX = at + p;
		v_axle = normalize((MODELVIEW_MATRIX * vec4(front ? steer(vec3(1.0, 0.0, 0.0), wheel_turn.x) : vec3(1.0, 0.0, 0.0), 0.0)).xyz);
	} else {
		v_pos = VERTEX;
		bend(VERTEX, NORMAL);
	}
}

float honeycomb(vec2 p) {  // 1 on the web between the holes
	vec2 r = vec2(1.0, 1.7320508);
	vec2 a = mod(p, r) - r * 0.5;
	vec2 b = mod(p - r * 0.5, r) - r * 0.5;
	vec2 q = abs(dot(a, a) < dot(b, b) ? a : b);
	return smoothstep(0.37, 0.41, max(q.x, dot(q, vec2(0.5, 0.8660254))));
}

// How much of look_color (1) or look_dark (0) shows here. Patterns melt into their mean near a pixel's size.
float pattern(vec4 look, vec3 pos, vec3 n) {
	int which = int(look.x + 0.5);
	vec2 uv = n.z > max(n.x, n.y) ? pos.xy : (n.x > n.y ? pos.zy : pos.xz);
	float amount;
	if (which == HONEYCOMB) {
		amount = honeycomb(uv / look.y);
	} else if (which == TWILL) {
		vec2 p = uv / look.y * 4.0;
		amount = fract((floor(p.x) + floor(p.y)) * 0.25) < 0.5 ? 0.25 + 0.75 * abs(sin(p.x * PI)) : 0.12 + 0.35 * abs(sin(p.y * PI));
	} else {  // rows of holes spiralling out over the disc
		if (n.x < 0.7) {
			return 0.35;
		}
		float r = length(pos.yz);
		float ang = atan(pos.z, pos.y) * 36.0 / TAU;
		float row = floor((r - 0.1) / look.y);
		vec2 c = vec2((fract(ang + row * 0.34) - 0.5) * r * TAU / 36.0, (fract((r - 0.1) / look.y) - 0.5) * look.y);
		amount = smoothstep(0.0030, 0.0042, length(c));
	}
	return amount;
}

void fragment() {
	float ao = COLOR.r;
	vec3 color = v_color;
	vec4 look = look_pattern[v_kind];
	float px = max(fwidth(v_pos.x), max(fwidth(v_pos.y), fwidth(v_pos.z)));  // outside the branch: derivatives
	if (look.x > 0.5) {
		float cell = look.y * (look.x > 1.5 ? 0.3 : 1.0);
		float amount = mix(pattern(look, v_pos, abs(v_nor)), look.z, smoothstep(0.35, 0.9, px / cell));
		color = mix(look_dark[v_kind], color, amount);
	}
	float rough = v_surface.y;
	vec3 dx = dFdx(v_pos);
	vec3 dy = dFdy(v_pos);
	if (v_kind == KIND_TYRE) {  // the tread is laid round the tyre: across by the axle, along by the angle
		float shows = smoothstep(0.75, 0.9, sqrt(max(1.0 - v_nor.x * v_nor.x, 0.0)));
		float r = max(length(v_pos.yz), 0.05);
		vec2 round_ = vec2(-v_pos.z, v_pos.y) / r;
		vec2 uv = vec2(v_pos.x / TREAD, atan(v_pos.z, v_pos.y) / TAU * TREADS);
		float per_m = TREADS / (TAU * r);
		vec2 ux = vec2(dx.x / TREAD, dot(dx.yz, round_) * per_m);
		vec2 uy = vec2(dy.x / TREAD, dot(dy.yz, round_) * per_m);
		vec3 set = textureGrad(tread_orm, uv, ux, uy).rgb;
		vec2 lean = (textureGrad(tread_normal, uv, ux, uy).rg * 2.0 - 1.0) * shows * surf_relief.x;
		color *= mix(1.0, set.r, shows);
		rough = mix(rough, set.g, shows);
		vec3 along = normalize(cross(v_axle, NORMAL) + vec3(0.0, 1e-5, 0.0));
		NORMAL = normalize(NORMAL + v_axle * lean.x - along * lean.y);
	}
	ALBEDO = color * ao;
	RADIANCE = road_in_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, rough * 0.6);
	METALLIC = v_surface.x;
	ROUGHNESS = rough;
	SPECULAR = v_surface.z * ao;
	EMISSION = v_glow;
	AO = ao * ao * (1.0 - ROOF_SHADE * roof);
	AO_LIGHT_AFFECT = 0.5;
}
