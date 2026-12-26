shader_type spatial;
// REDLINE car paint: a deep base colour under one sharp lacquer reflection. The lacquer is the surface's
// own specular layer (F0 about 0.1, almost no roughness), so there is no separate clear-coat lobe to
// pay for; the metal of the base shows as a colour that deepens towards grazing angles and as fine
// flakes that sparkle only up close. COLOR.r = ambient occlusion baked per vertex (tools/blender/build.py).
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/redline/cars/horizon.gdshaderinc"
#include "res://src/redline/cars/wear.gdshaderinc"
#include "res://src/shaders/relief.gdshaderinc"
#include "res://src/shaders/edge.gdshaderinc"
global uniform vec4 road_dirt;  // colour of the dirt here (rgb), how much of it there is
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
uniform sampler2D wear_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;  // peel and wave of the lacquer (tools/textures/car_sets.py)
uniform sampler2D paint_orm : hint_default_black, filter_linear_mipmap, repeat_enable;  // g: the film on it, r: shade in the dust

uniform vec3 paint : source_color = vec3(0.7, 0.05, 0.04);
uniform float metal : hint_range(0.0, 1.0) = 0.2;
uniform float gloss_rough : hint_range(0.0, 1.0) = 0.05;
uniform float lacquer : hint_range(0.0, 1.0) = 0.8;  // specular: F0 = 0.16 * lacquer^2
uniform float depth : hint_range(0.0, 1.0) = 0.6;  // how much deeper the colour gets at the edges
uniform float rich : hint_range(1.0, 2.0) = 1.12;  // pigment: >1 deepens and saturates
uniform float pigment : hint_range(0.0, 1.0) = 0.6;  // share of light the base gives back (lacquered paint is dark)
uniform float flake : hint_range(0.0, 1.0) = 0.22;
uniform float flake_cell = 0.0014;  // m
uniform int livery = 0;  // 1 = racing stripes, 2 = hazard chevrons, 3 = patrol car; REDLINE: 4 = centre band, 5 = two-tone, 6 = flash, 7 = fade, 8 = splinter
uniform float pearl : hint_range(0.0, 1.0) = 0.0;  // livery_a showing where the panel turns away
uniform float matte : hint_range(0.0, 1.0) = 0.0;  // no sharp mirror image of the street
uniform vec3 livery_a : source_color = vec3(0.93, 0.93, 0.9);
uniform vec3 livery_b : source_color = vec3(0.02);
uniform float ground_shade : hint_range(0.0, 1.0) = 0.6;  // panels that face the road get that much less sky
uniform vec3 flash = vec3(0.0);  // light of a boost or a shield, fading (EdgeFlash)
uniform float flake_far = 3.5;  // m: flakes fade out here (they would only shimmer)

instance uniform float travel : instance_index(6) = 0.0;  // m driven: what stands by the road slides through the lacquer

const float PEEL_STORED = 0.4;  // the picture holds the lean this much too strong, for precision

varying vec3 v_pos;
varying vec3 v_up;  // the panel's own normal, car space
varying float v_crush;

void vertex() {
	v_pos = VERTEX;
	v_up = NORMAL;
	v_crush = bend(VERTEX, NORMAL);
}

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.11369, 0.13787));
	p += dot(p, p.yzx + 19.19);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	// marks of the race: creased panels, paint scraped to the primer and the metal, dirt
	float bare = 0.0;
	float metal_bare = 0.0;
	float scuff = 0.0;
	float dirty = 0.0;
	if (v_crush + wear.x + wear.y + wear.z > 0.01) {
		vec2 uv = abs(v_up.x) > 0.5 ? v_pos.zy : (abs(v_up.y) > 0.6 ? v_pos.xz : v_pos.xy);
		vec4 blotch = texture(wear_noise, uv * 0.42);
		vec4 crease = texture(wear_noise, uv * 0.9 + 0.31);
		// long thin lines along the car, bunched where it leaned on the wall, in a dull scuff
		float line = texture(wear_noise, vec2(uv.x * 0.09, uv.y * 4.7)).g * 0.6 + texture(wear_noise, vec2(uv.x * 0.17 + 0.4, uv.y * 11.0)).b * 0.4;
		float bunch = smoothstep(0.38, 0.62, texture(wear_noise, vec2(uv.x * 0.13, uv.y * 0.9)).r);
		float side = v_pos.x < 0.0 ? wear.x : wear.y;
		float band = smoothstep(0.35, 0.75, abs(v_up.x)) * smoothstep(0.24, 0.4, v_pos.y) * (1.0 - smoothstep(0.55, 0.8, v_pos.y));
		float worn = side * band * bunch;
		float cut = 0.72 - 0.17 * worn;
		scuff = worn * 0.55 * smoothstep(0.35, 0.6, line);
		bare = smoothstep(cut, cut + 0.05, line) * step(0.02, worn);
		metal_bare = smoothstep(cut + 0.05, cut + 0.09, line) * bare;
		// crushed panels: the lacquer cracks along the folds
		float ridge = 1.0 - smoothstep(0.0, 0.05, abs(crease.r - 0.5));
		float torn = ridge * smoothstep(0.3, 0.9, v_crush);
		bare = max(bare, torn);
		metal_bare = max(metal_bare, torn * smoothstep(0.5, 0.65, crease.b));
		scuff = max(scuff, 0.5 * smoothstep(0.2, 0.9, v_crush) * smoothstep(0.35, 0.6, blotch.r));
		vec3 fold = (crease.rgb - 0.5) * 2.2 * smoothstep(0.08, 0.8, v_crush);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(fold, 0.0)).xyz);
		dirty = dirt_at(v_pos, blotch.g) * road_dirt.a;
	}
	// Nobody's car is spotless: a film of dust and wiped-over patches, hairlines and specks, seen only where something shines.
	bool on_side = abs(v_up.x) > 0.5;
	bool on_top = !on_side && abs(v_up.y) > 0.6;
	vec2 coat_uv = (on_side ? v_pos.zy : (on_top ? v_pos.xz : v_pos.xy)) * max(surf_detail.z, 0.1);
	vec2 ux = dFdx(coat_uv);
	vec2 uy = dFdy(coat_uv);
	float smudge = 0.0;
	if (surf_detail.y > 0.0) {
		smudge = textureGrad(paint_orm, coat_uv, ux, uy).g * surf_detail.y;
	}
	// Real panels are never glass-flat: a fine peel in the lacquer and a slow wave in the metal bend what they mirror.
	if (surf_relief.w > 0.0) {
		vec2 l = (textureGrad(paint_normal, coat_uv, ux, uy).rg * 2.0 - 1.0) * PEEL_STORED * surf_relief.w;
		vec3 lean = on_side ? vec3(0.0, l.y, l.x) : (on_top ? vec3(l.x, 0.0, -l.y) : vec3(l, 0.0));
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(lean, 0.0)).xyz);
	}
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
	else if (livery == 4) {  // one broad band down the middle between two fine lines
		float x = abs(v_pos.x);
		float w = fwidth(x) + 0.002;
		float on = 1.0 - smoothstep(0.25 - w, 0.25 + w, x) + smoothstep(0.3 - w, 0.3 + w, x) * (1.0 - smoothstep(0.33 - w, 0.33 + w, x));
		base = mix(base, livery_a, on * smoothstep(0.05, 0.25, v_up.y));
	} else if (livery == 5) {  // the second colour below a line that climbs to the tail, a gap, a fine line
		float y = v_pos.y - (0.5 + 0.06 * v_pos.z + 0.012 * v_pos.z * v_pos.z);
		float w = fwidth(y) + 0.002;
		float on = 1.0 - smoothstep(-w, w, y) + smoothstep(0.022 - w, 0.022 + w, y) * (1.0 - smoothstep(0.036 - w, 0.036 + w, y));
		base = mix(base, livery_a, on);
	} else if (livery == 6) {  // a wedge along the flank, opening to the tail, sliced at its point
		float along = clamp((v_pos.z + 1.7) / 3.6, 0.0, 1.0);
		float y = abs(v_pos.y - 0.56 - 0.07 * v_pos.z) - mix(0.012, 0.17, along);
		float w = fwidth(y) + 0.002;
		float c = (v_pos.z - v_pos.y * 0.8) / 0.3;
		float cw = fwidth(c) + 0.01;
		float slice = smoothstep(0.12 - cw, 0.12 + cw, abs(fract(c) - 0.5));
		float on = (1.0 - smoothstep(-w, w, y)) * mix(slice, 1.0, smoothstep(0.42, 0.44, along)) * step(0.001, along);
		base = mix(base, livery_a, on * smoothstep(0.35, 0.55, abs(v_up.x)));
	} else if (livery == 7) {  // from one colour at the nose to the other at the tail
		base = mix(base, livery_a, smoothstep(-1.0, 1.7, v_pos.z + (v_pos.y - 0.6) * 0.7));
	} else if (livery == 8) {  // shards
		vec2 q = vec2(v_pos.z * 1.25 + v_pos.y * 0.9 + abs(v_pos.x) * 0.5, v_pos.y * 1.9 - v_pos.z * 0.55 + abs(v_pos.x) * 1.3) + 40.0;
		vec2 f = fract(q);
		float shard = fract(sin(dot(floor(q) + step(f.y, f.x) * 0.5, vec2(12.9898, 78.233))) * 43758.5453);
		base = mix(base, mix(livery_a, base * 0.35, step(0.36, shard)), mix(step(shard, 0.6), 0.6, smoothstep(0.1, 0.4, max(fwidth(q.x), fwidth(q.y)) * 0.5)));
	}
	base = mix(base, livery_a, pearl * smoothstep(0.3, 0.95, g));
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
	vec3 skin = mix(base * pigment, mix(vec3(0.11, 0.11, 0.115), vec3(0.42), metal_bare), bare);
	skin = mix(skin, skin * 0.6 + 0.035, scuff);
	skin = mix(skin, road_dirt.rgb, dirty);
	float dull = clamp(max(bare, scuff) + dirty * 1.15, 0.0, 1.0);
	ALBEDO = skin * mix(0.6, 1.0, ao);
	vec4 radiance;
	vec3 light;
	car_mirror(NORMAL, VIEW, INV_VIEW_MATRIX, MODEL_MATRIX, v_pos, travel, 0.10, radiance, light);
	light *= (1.0 - matte) * (1.0 - 0.35 * smudge);
	RADIANCE = radiance;
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	EMISSION = (light * seen * (1.0 - dull) + base * lamps_overhead(NORMAL, INV_VIEW_MATRIX, v_pos, travel)
		+ (edge_of_sky(facing, up, skin) * (1.0 - roof) + edge_of_flash(facing, flash)) * seen) * ao;
	METALLIC = mix(metal * (1.0 - dirty), 0.9, metal_bare * (1.0 - dirty));
	float coat = max(gloss_rough, mix(gloss_rough, surf_detail.w, smudge));
	ROUGHNESS = mix(coat, mix(0.75, 0.38, metal_bare), dull);
	SPECULAR = mix(lacquer, 0.35, dull) * mix(0.4, 1.0, ao) * seen;
	AO = ao * seen * (1.0 - ground_shade * (1.0 - smoothstep(-0.4, 0.9, up)) * mix(1.0, 0.6, smoothstep(0.25, 0.95, v_pos.y))) * (1.0 - ROOF_SHADE * roof);
	AO_LIGHT_AFFECT = 0.4;
}
