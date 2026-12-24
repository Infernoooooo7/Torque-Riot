shader_type spatial;
// REDLINE car paint: a deep base colour under one sharp lacquer reflection. The lacquer is the surface's
// own specular layer (F0 about 0.1, almost no roughness), so there is no separate clear-coat lobe to
// pay for; the metal of the base shows as a colour that deepens towards grazing angles and as fine
// flakes that sparkle only up close. COLOR.r = ambient occlusion baked per vertex (tools/blender/build.py).
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"

uniform vec3 paint : source_color = vec3(0.7, 0.05, 0.04);
uniform float metal : hint_range(0.0, 1.0) = 0.2;
uniform float gloss_rough : hint_range(0.0, 1.0) = 0.05;
uniform float lacquer : hint_range(0.0, 1.0) = 0.8;  // specular: F0 = 0.16 * lacquer^2
uniform float depth : hint_range(0.0, 1.0) = 0.6;  // how much deeper the colour gets at the edges
uniform float rich : hint_range(1.0, 2.0) = 1.12;  // pigment: >1 deepens and saturates
uniform float pigment : hint_range(0.0, 1.0) = 0.6;  // share of light the base gives back (lacquered paint is dark)
uniform float flake : hint_range(0.0, 1.0) = 0.22;
uniform float flake_cell = 0.0014;  // m
uniform int livery = 0;  // RIOT: 1 = racing stripes, 2 = hazard chevrons, 3 = patrol car
uniform vec3 livery_a : source_color = vec3(0.93, 0.93, 0.9);
uniform vec3 livery_b : source_color = vec3(0.02);
uniform float ground_shade : hint_range(0.0, 1.0) = 0.6;  // panels that face the road get that much less sky
uniform float flake_far = 3.5;  // m: flakes fade out here (they would only shimmer)

instance uniform float travel : instance_index(6) = 0.0;  // m driven: what stands by the road slides through the lacquer

varying vec3 v_pos;
varying vec3 v_up;  // the panel's own normal, car space

void vertex() {
	v_pos = VERTEX;
	v_up = NORMAL;
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	float facing = dot(NORMAL, VIEW);
	float ndv = clamp(facing, 0.0, 1.0);
	float g = 1.0 - ndv;
	float peak = max(paint.r, max(paint.g, max(paint.b, 0.001)));
	vec3 base = peak * pow(paint / peak, vec3(rich));
	if (livery == 1) {  // two stripes, nose to tail
		float x = abs(v_pos.x);
		float w = fwidth(x) + 0.002;
		float on = smoothstep(0.09 - w, 0.09 + w, x) * (1.0 - smoothstep(0.36 - w, 0.36 + w, x)) * smoothstep(0.05, 0.25, v_up.y);
		base = mix(base, livery_a, on);
	} else if (livery == 2) {  // chevrons along the sills
		float c = (v_pos.z + abs(v_pos.y - 0.42) * 1.2) / 0.36;
		float w = fwidth(c) + 0.01;
		float bars = smoothstep(0.25 - w, 0.25 + w, abs(fract(c) - 0.5));
		float on = smoothstep(0.3, 0.6, abs(v_up.x)) * smoothstep(0.18, 0.2, v_pos.y) * (1.0 - smoothstep(0.62, 0.64, v_pos.y));
		base = mix(base, mix(livery_b, vec3(1.0, 0.55, 0.01), bars), on);
	}
	else if (livery == 3) {  // two rows of squares along the sides, a dark bonnet and boot
		vec2 q = vec2(v_pos.z / 0.46, (v_pos.y - 0.42) / 0.2);
		vec2 w = fwidth(q) + 0.004;
		vec2 f = abs(fract(q * 0.5) - 0.5) * 2.0;
		vec2 sq = smoothstep(0.5 - w, 0.5 + w, f);
		float on = smoothstep(0.35, 0.6, abs(v_up.x)) * smoothstep(0.0, w.y, q.y) * (1.0 - smoothstep(2.0 - w.y, 2.0, q.y));
		base = mix(base, mix(vec3(0.01, 0.06, 0.42), vec3(0.95, 0.72, 0.02), abs(sq.x - sq.y)), on);
		base = mix(base, livery_b, smoothstep(0.55, 0.8, v_up.y) * smoothstep(0.85, 0.9, abs(v_pos.z)) * (1.0 - smoothstep(0.95, 1.05, v_pos.y)));
	}
	base *= mix(1.0, 1.0 - depth, g * g);
	float near = flake * clamp(1.0 - length(VERTEX) / flake_far, 0.0, 1.0);
	if (near > 0.0) {
		float h = hash(floor(v_pos / flake_cell) + 64.0);
		base *= 1.0 + near * (h * h * h * 2.4 - 0.55);
	}
	// where the paint rolls into an opening its normal turns away from the eye: no mirror there, or
	// the full grazing reflection glitters in the few pixels it covers
	float seen = smoothstep(-0.2, 0.0, facing);
	float ao = COLOR.r;
	ALBEDO = base * pigment * mix(0.6, 1.0, ao);
	vec4 radiance;
	vec3 light;
	car_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, MODEL_MATRIX, v_pos, travel, 0.10, radiance, light);
	RADIANCE = radiance;
	EMISSION = (light * seen + base * lamps_overhead(NORMAL, INV_VIEW_MATRIX, v_pos, travel)) * ao;
	METALLIC = metal;
	ROUGHNESS = gloss_rough;
	SPECULAR = lacquer * mix(0.4, 1.0, ao) * seen;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	AO = ao * seen * (1.0 - ground_shade * (1.0 - smoothstep(-0.4, 0.9, up)) * mix(1.0, 0.6, smoothstep(0.25, 0.95, v_pos.y)));
	AO_LIGHT_AFFECT = 0.4;
}
