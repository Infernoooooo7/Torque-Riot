// The ground of a RIOT arena, in the manner of REDLINE's road: world-space tarmac (or stone paving) at
// two scales with patches, tar, cracks and paint, wet to the preset's taste. YardFrame bakes what falls
// on it (light_tex, seen from above) and what stands round it (mirror_tex: four sides, height upwards),
// so puddles carry the neon without one real light or reflection pass.
shader_type spatial;
render_mode cull_back;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://src/shaders/relief.gdshaderinc"
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;  // AO, roughness, metal
global uniform vec4 surf_road;  // dry asphalt from .. to, wet film, puddle (data/surfaces.tres)
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
global uniform vec4 shade_open;  // how much light_tex.a counts, share that sun and lamps lose too (data/shade.tres)
#include "res://src/shaders/noise.gdshaderinc"
#include "res://src/shaders/lit.gdshaderinc"
#include "res://src/shaders/flat.gdshaderinc"
uniform sampler2D light_tex : hint_default_black, filter_linear, repeat_disable;  // a = the sky seen from there
uniform sampler2D mirror_tex : hint_default_black, filter_linear_mipmap, repeat_disable;
uniform float half_size = 52.0;  // m, centre to wall
uniform float reach = 58.0;  // m, centre to the fronts the ground mirrors
uniform float mirror_top = 40.0;  // m of height in mirror_tex
uniform vec3 sky_low : source_color = vec3(0.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
uniform float uv_scale = 0.36;
uniform float bump = 1.0;  // how strongly the texture's relief shows
uniform float lamp_gain = 1.0;  // the lights are on (a power cut turns this down)
uniform float snow = 0.0;  // drifted along the walls
// 2.2 (owner: "shiny and kinda weird, make it smooth and silkier like redline"): a yard fills the screen where
// a road is a strip, so its water only glows softly; clean mirrors are kept for the deepest pools.
uniform float sheen : hint_range(0.0, 1.0) = 0.45;
uniform vec3 paint_a : source_color = vec3(0.78);
uniform vec3 paint_b : source_color = vec3(0.95, 0.6, 0.08);
uniform int marks = 0;  // 0 none, 1 a city crossing, 2 a paved square, 3 a mountain car park, 4 open ground

varying vec3 wpos;
varying flat float mean;  // how bright the picture is on the whole

void vertex() {
	mean = mix(0.72, 1.3, clamp(textureLod(albedo_tex, vec2(0.5), 12.0).g * 2.2, 0.0, 1.3));
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(127.31, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float band(float x, float at, float half_w, float aa) {
	return 1.0 - smoothstep(half_w - aa, half_w + aa, abs(x - at));
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 ap = abs(p);
	float edge = half_size - max(ap.x, ap.y);  // m in from the wall
	float along = ap.x > ap.y ? p.y : p.x;  // m along the nearest wall, 0 in the middle
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.75 + 0.003;
	float close = 1.0 - smoothstep(0.03, 0.16, aa);

	vec2 uv = p * uv_scale;
	vec4 stain = noise_broad(p);
	vec4 mid = noise_close(p);
	vec2 swing = noise_swing(stain, mid);
	float over;
	vec4 shift = noise_shift(stain, mid, over);
	vec2 here = over < 0.5 ? shift.xy : shift.zw;
	vec3 fine = mix(texture(albedo_tex, uv + shift.xy).rgb, texture(albedo_tex, uv + shift.zw).rgb, over);
	vec3 col = fine * mean * (0.98 + surf_noise.x * swing.x) * tint * gain;
	vec3 orm = surf_detail.x > 0.5 ? texture(orm_tex, uv + here).rgb : vec3(1.0, 0.78, 0.0);
	float rough = mix(surf_road.x, surf_road.y, smoothstep(0.55, 0.95, orm.g));
	float dark = 0.0;
	float flat_ground = 0.0;

	if (marks == 2) {
		// Dressed stone in a running bond, a border along the walls and a star in the middle.
		float r = length(p);
		float ring = step(r, 13.0);
		vec2 q = ring > 0.5 ? vec2(atan(p.y, p.x) * floor(r / 1.1 + 1.0) * 1.1, r) : (edge < 4.0 ? vec2(along, edge) : p);
		vec2 c = ring > 0.5 ? vec2(1.5, 1.1) : (edge < 4.0 ? vec2(1.9, 1.0) : vec2(1.5, 0.95));
		vec2 g = q / c;
		g.x += 0.5 * mod(floor(g.y), 2.0);
		vec2 to = (0.5 - abs(fract(g) - 0.5)) * c;
		float joint = 1.0 - smoothstep(0.015, 0.045 + aa, min(to.x, to.y));
		float tone = hash(floor(g));
		col *= mix(0.8, 1.16, tone) * mix(vec3(1.0), vec3(1.08, 0.97, 0.88), hash(floor(g) + 5.0));
		float ray = abs(fract(atan(p.y, p.x) / TAU * 8.0 + 0.5) - 0.5) * TAU / 8.0 * r;
		float star = ring * step(ray, (12.0 - r) * 0.16);
		col = mix(col, col * vec3(0.5, 0.55, 0.66), max(star, band(r, 12.6, 0.35, aa)) * 0.9);
		col = mix(col, col * vec3(0.72, 0.62, 0.55), band(edge, 4.0, 0.28, aa));
		dark = joint * mix(0.35, 0.8, close);
		rough = mix(rough, 0.6, tone * 0.5);
	} else if (marks != 4) {
		// Lanes of laying, repairs with tar edges, cracks.
		vec2 cell = floor(p / vec2(9.0, 13.0));
		float h = hash(cell + 3.1);
		vec2 in_cell = mod(p, vec2(9.0, 13.0)) - vec2(4.5, 6.5);
		vec2 size = vec2(1.6 + h * 2.4, 2.0 + hash(cell) * 5.0);
		vec2 away = abs(in_cell) - size * 0.5;
		float box = max(away.x, away.y);
		float is_patch = step(0.62, h);
		float patch_in = is_patch * (1.0 - smoothstep(-0.03, 0.03 + aa * 0.5, box));
		float tar = 0.55 * is_patch * (1.0 - smoothstep(0.03, 0.09 + aa * 0.4, abs(box)));
		col = mix(col, col * mix(0.62, 0.8, hash(cell + 9.0)), patch_in);
		float seam = band(mod(p.x, 6.5), 3.25, 0.03, aa) * 0.6;
		dark = max(max(tar, noise_crack(stain, mid)), seam);
		rough = mix(rough, 0.68, tar * 0.6);
		// Where cars slide and turn, the tarmac is black and smooth.
		float worn = smoothstep(0.52, 0.8, mid.r * 0.6 + stain.g * 0.5) * smoothstep(1.0, 7.0, edge);
		col *= 1.0 - worn * 0.34;
		rough = mix(rough, 0.68, worn * 0.5);
	}
	col *= 1.0 - dark * 0.55;

	float wear = smoothstep(0.2, 0.62, mid.r + fine.g * 0.35);
	float paint = 0.0;
	vec3 paint_col = paint_a;
	if (marks == 1 && edge > 0.0) {
		float dash = 1.0 - smoothstep(3.0 - aa, 3.0 + aa, abs(mod(along, 10.0) - 5.0) * 1.0 + 1.0);
		paint = band(edge, 1.3, 0.09, aa);
		paint = max(paint, band(edge, 11.0, 0.08, aa) * dash);
		float zebra = step(abs(along), 5.6) * step(2.2, edge) * step(edge, 10.0);
		paint = max(paint, zebra * band(mod(along + 0.7, 1.4), 0.7, 0.36, aa));
		paint = max(paint, step(5.6, abs(along)) * step(abs(along), 13.5) * step(edge, 10.6) * step(1.3, edge) * band(abs(along), 7.2, 0.22, aa));
		float two = max(band(edge, 20.2, 0.08, aa), band(edge, 20.6, 0.08, aa));
		paint_col = mix(paint_a, paint_b, step(16.0, edge));
		paint = max(paint, two);
		float box = max(ap.x, ap.y);
		if (box < 12.0) {  // the yellow box at the crossing
			float hatch = band(mod(p.x + p.y, 4.0), 2.0, 0.1, aa) + band(mod(p.x - p.y, 4.0), 2.0, 0.1, aa) + band(box, 11.7, 0.12, aa);
			paint = max(paint, min(hatch, 1.0) * 0.85);
		}
	} else if (marks == 3 && edge > 0.0) {
		paint = band(mod(along, 4.2), 2.1, 0.07, aa) * step(edge, 7.0) * step(1.2, edge) * step(abs(along), half_size - 9.0);
		paint = max(paint, band(edge, 7.0, 0.07, aa) * step(abs(along), half_size - 9.0));
		float r = length(p);
		float h_mark = max(step(abs(ap.x - 3.0), 0.55) * step(ap.y, 5.0), step(ap.y, 0.55) * step(ap.x, 3.0));
		float pad = max(band(r, 10.0, 0.3, aa), h_mark);
		paint_col = mix(paint_a, paint_b, step(r, 11.0));
		paint = max(paint, pad);
	}
	paint *= mix(0.35, 1.0, wear);
	col = mix(col, paint_col, paint);
	rough = mix(rough, 0.66, paint);

	float grit = smoothstep(2.6, -0.4, edge + (mid.r - 0.5) * 5.0) + smoothstep(0.66, 0.78, stain.b * 0.7 + mid.b * 0.35) * 0.75;
	float white = smoothstep(0.25, 0.6, clamp(grit, 0.0, 1.0) + (fine.g - 0.12) * 1.6 + (texture(noise_tex, p * 0.41).g - 0.5) * 0.5) * snow;
	col = mix(col, vec3(0.8, 0.86, 0.95) * mix(0.88, 1.0, mid.b), white);
	rough = mix(rough, 0.75, white);

	vec2 lean = ground_lean(normal_tex, uv, here, VERTEX);
	float depth = bump * mix(1.0, 0.35, paint) * (1.0 - white * 0.5);

	// Water: a film everywhere, pools with feathered edges where two scales of noise dip.
	float field = stain.b * 0.5 + mid.b * 0.3 + mid.g * 0.12 + smoothstep(3.0, 0.0, edge) * 0.1;
	float depth_w = smoothstep(0.66 - wetness * 0.2, 1.02 - wetness * 0.24, field) * wetness * (1.0 - paint * 0.3) * (1.0 - white);
	float puddle = depth_w * depth_w * (3.0 - 2.0 * depth_w);
	float deep = smoothstep(0.55, 0.95, depth_w);
	float damp = wetness * (1.0 - white * 0.6);
	col *= mix(1.0, 0.5, max(damp * 0.7, puddle));
	rough = mix(mix(rough, surf_road.z, damp) + surf_noise.y * 0.5 * swing.y, surf_road.w, puddle * mix(0.6, 1.0, deep));
	depth *= mix(mix(1.0, 0.55, damp), 0.06, puddle);

	vec3 mirrored = vec3(0.0);
	if (damp > 0.01) {
		vec3 view = normalize(wpos - CAMERA_POSITION_WORLD);
		vec2 rip = vec2(mid.g - 0.5, mid.r - 0.5) + lean * 0.35;
		vec2 wob = rip * mix(0.05, 0.015, deep);
		vec3 r = reflect(view, normalize(vec3(wob.x, 1.0, wob.y)));
		vec2 d = vec2(abs(r.x) < 0.001 ? 0.001 : r.x, abs(r.z) < 0.001 ? 0.001 : r.z);
		vec2 to = (sign(d) * reach - p) / d;
		float on_x = step(to.x, to.y);
		float t = min(to.x, to.y);
		vec2 hit = p + d * t;
		float side = on_x > 0.5 ? step(d.x, 0.0) : 2.0 + step(d.y, 0.0);
		float u = clamp((on_x > 0.5 ? hit.y : hit.x) / reach * 0.5 + 0.5, 0.01, 0.99);
		float height = max(r.y, 0.0) * t;
		// Rough water smears what it mirrors into long upright streaks: three looks up the front, blurred.
		float sharp = mix(3.4, 0.6, deep);
		float spread = mix(0.16, 0.02, deep);
		float hv = clamp(height / mirror_top, 0.02, 0.98);
		float su = (side + u) * 0.25;
		vec4 beside = textureLod(mirror_tex, vec2(su, hv), sharp) * 0.4
			+ textureLod(mirror_tex, vec2(su, min(hv + spread, 0.98)), sharp) * 0.3
			+ textureLod(mirror_tex, vec2(su, max(hv - spread, 0.02)), sharp) * 0.3;
		float seen = clamp(beside.a, 0.0, 1.0) * smoothstep(1.0, 0.75, height / mirror_top) * smoothstep(0.0, 0.09, min(u, 1.0 - u)) * step(max(ap.x, ap.y), reach);
		vec3 m = mix(sky_low, beside.rgb * lamp_gain + sky_low * 0.12, seen);
		if (flat_on > 0.0) {  // cars and cover before the fronts
			vec4 f = flat_mirror(SCREEN_UV, wob * 0.2, mix(0.022, 0.004, deep));
			m = m * (1.0 - f.a) + f.rgb;
		}
		float fres = 0.04 + 0.96 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 5.0);
		float broken_up = mix(0.55 + 0.9 * fine.g * mid.r * 2.0, 1.0, puddle);
		mirrored = m * mix(mix(0.03, 0.75, fres) * damp * broken_up, mix(0.1, 1.0, fres), puddle) * (1.0 - paint * 0.4) * mix(sheen, 1.0, deep * 0.5);
	}
	vec4 lit = texture(light_tex, p / half_size * 0.5 + 0.5);
	float open = mix(1.0, lit.a, shade_open.x);
	ALBEDO = col;
	EMISSION = lit_by(col, lit.rgb * lamp_gain * 3.2 * mix(1.0, open, shade_open.y)) + mirrored;
	ROUGHNESS = rough;
	AO = mix(orm.r, 1.0, puddle) * open;
	AO_LIGHT_AFFECT = shade_open.y;
	SPECULAR = mix(0.18, 0.45, damp);
	NORMAL = ground_normal(NORMAL, lean * depth, VIEW_MATRIX);
}
