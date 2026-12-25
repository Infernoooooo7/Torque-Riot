// Race road (0.12.0): world-space PBR asphalt (same maps as the harbor yard) with painted track
// markings from the ribbon's UV (x across 0..1, y = metres from the start line): white edge lines,
// a dashed centre line, a chequered start/finish band, and a darker rubbered-in racing line.
// `wetness` darkens it and lowers roughness (rain shifts). Mobile friendly: 3 texture samples.
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
#include "res://src/shaders/relief.gdshaderinc"
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;  // AO, roughness, metal
global uniform vec4 surf_road;  // dry asphalt from .. to, wet film, puddle (data/surfaces.tres)
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
uniform float uv_scale = 0.25;
#include "res://src/shaders/flat.gdshaderinc"
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float road_width = 14.0;  // m, to keep painted lines a fixed width in metres
uniform float lap_length = 760.0;
uniform float edge_line = 0.25;  // m
uniform float edge_inset = 0.35;  // m from the road edge
uniform float dash = 3.0;  // m dash, same gap
uniform float start_band = 2.0;  // m of chequers at s = 0
uniform float rubber = 0.25;  // how much darker the racing line is
// 2.1: REDLINE's wet road without its baked maps: pools, and a mirror of the sky, of what stands beside
// the road (lit windows by night) and of the street lamps, all worked out from where they are known to be.
#include "res://src/shaders/noise.gdshaderinc"
#include "res://src/shaders/lit.gdshaderinc"
uniform vec3 tint : source_color = vec3(1.0);
uniform float gain = 1.0;
uniform vec3 sky_low : source_color = vec3(0.0);
uniform vec3 side_light : source_color = vec3(0.0);
uniform vec4 side_dark : source_color = vec4(0.0);
uniform float side_height = 0.0;  // m
uniform vec3 lamp_color : source_color = vec3(0.0);  // black: no street lamps
uniform float lamp_every = 30.0;  // m between lamps, which stand left and right in turn
uniform float lamp_out = 10.0;  // m from the road's middle to a lamp's head
uniform float lamp_high = 7.0;  // m
uniform float city_glow = 4.0;  // the lit sky and streets falling on the tarmac, times sky_low
uniform float lamp_gain = 1.0;  // a power cut turns this down

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float hash(vec2 p) {
	p = fract(p * vec2(127.31, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Metres along the road from `s` to the nearest lamp on `side` (+1 right, -1 left; they alternate).
float to_lamp(float s, float side) {
	float k = s / lamp_every - 0.5 - (side > 0.0 ? 0.0 : 1.0);
	return (k * 0.5 - floor(k * 0.5 + 0.5)) * 2.0 * lamp_every;
}

void fragment() {
	vec2 uv = world_pos.xz * uv_scale;
	vec4 stain = noise_broad(world_pos.xz);
	vec4 mid = noise_close(world_pos.xz);
	vec2 swing = noise_swing(stain, mid);
	float over = 0.0;
	vec4 shift = vec4(0.0);  // LOW saves the second look
	vec3 base;
	if (surf_noise.y > 0.0) {
		shift = noise_shift(stain, mid, over);
		base = mix(texture(albedo_tex, uv + shift.xy).rgb, texture(albedo_tex, uv + shift.zw).rgb, over);
	} else {
		base = texture(albedo_tex, uv).rgb;
	}
	vec2 here = over < 0.5 ? shift.xy : shift.zw;
	vec3 orm = surf_detail.x > 0.5 ? texture(orm_tex, uv + here).rgb : vec3(1.0, 0.78, 0.0);
	float rough = mix(surf_road.x, surf_road.y, smoothstep(0.6, 0.9, orm.g));
	float across = UV.x * road_width;  // m from the left edge
	float s = UV.y;
	float from_edge = min(across, road_width - across);
	float paint = step(edge_inset, from_edge) * step(from_edge, edge_inset + edge_line);
	float centre = step(abs(across - road_width * 0.5), edge_line * 0.5) * step(0.5, fract(s / (dash * 2.0)));
	paint = max(paint, centre * 0.85);
	float rubbered = 1.0 - rubber * smoothstep(road_width * 0.32, 0.0, abs(across - road_width * 0.5));
	vec3 col = base * rubbered * tint * gain * (0.99 + surf_noise.x * swing.x) * (1.0 - 0.7 * noise_crack(stain, mid));
	col = mix(col, vec3(0.92), paint);
	// Chequered start/finish band (both ends of the ribbon meet at s = 0 / lap_length).
	float sb = min(s, lap_length - s);
	if (sb < start_band) {
		float c = mod(floor(across / 1.0) + floor(s / 1.0), 2.0);
		col = mix(vec3(0.05), vec3(0.95), c);
		paint = 1.0;
	}
	float damp = clamp(wetness, 0.0, 1.0);
	vec2 lean = ground_lean(normal_tex, uv, here, VERTEX);
	float field = stain.b * 0.5 + mid.b * 0.3 + mid.g * 0.12 + smoothstep(2.0, 0.0, from_edge) * 0.08;
	float depth_w = smoothstep(0.62 - damp * 0.14, 0.86 - damp * 0.1, field) * damp * (1.0 - paint * 0.3);
	float puddle = depth_w * depth_w * (3.0 - 2.0 * depth_w);
	float deep = smoothstep(0.55, 0.95, depth_w);
	vec3 lamps = vec3(0.0);
	float x = across - road_width * 0.5;
	if (lamp_color.r + lamp_color.g + lamp_color.b > 0.0) {
		for (float side = -1.0; side < 2.0; side += 2.0) {
			vec2 off = vec2(to_lamp(s, side) / 9.0, (x - side * lamp_out) / 11.0);
			lamps += lamp_color * exp(-dot(off, off) * 1.6);
		}
	}
	vec3 mirrored = vec3(0.0);
	if (damp > 0.01) {
		// The road's own right and forward in the world, from how its UV runs over it.
		vec3 px = dFdx(world_pos);
		vec3 py = dFdy(world_pos);
		vec3 wright = normalize(px * dFdy(UV.y) - py * dFdx(UV.y));
		wright.y = 0.0;
		wright = normalize(wright) * sign(dot(px, wright) * dFdx(UV.x) + dot(py, wright) * dFdy(UV.x));
		vec3 wfwd = vec3(wright.z, 0.0, -wright.x);
		wfwd *= sign(dot(px, wfwd) * dFdx(UV.y) + dot(py, wfwd) * dFdy(UV.y));
		vec3 view = normalize(world_pos - CAMERA_POSITION_WORLD);
		vec2 rip = vec2(mid.g - 0.5, mid.r - 0.5) + lean * 0.35;
		vec2 wob = rip * mix(0.2, 0.02, deep);
		vec3 ray = reflect(view, normalize(vec3(0.0, 1.0, 0.0) + wright * wob.x + wfwd * wob.y));
		float rx = dot(ray, wright);
		float side = rx < 0.0 ? -1.0 : 1.0;
		float t = (road_width * 0.5 + 8.0 - side * x) / max(abs(rx), 0.012);
		float height = max(ray.y, 0.0) * t;
		float hs = s + dot(ray, wfwd) * t;
		float blur = smoothstep(260.0, 60.0, t);
		float front = floor(hs / 11.0);
		float tall = side_height * (0.6 + 0.8 * hash(vec2(front, side)));
		float seen = smoothstep(tall + 0.6, tall - 0.6, height) * side_dark.a;
		float lit = step(0.72, hash(vec2(floor(hs / 1.9), floor(height / 1.7) + side * 31.0)));
		vec3 beside = side_dark.rgb + side_light * mix(0.28, lit, blur) * lamp_gain;
		vec3 m = mix(sky_low, beside, seen);
		float tl = (lamp_out - side * x) / max(abs(rx), 0.012);
		vec2 at = vec2(to_lamp(s + dot(ray, wfwd) * tl, side), max(ray.y, 0.0) * tl - lamp_high);
		m += lamp_color * lamp_gain * 5.0 * exp(-dot(at * vec2(0.9, 0.45), at * vec2(0.9, 0.45)));
		if (flat_on > 0.0) {
			vec4 f = flat_mirror(SCREEN_UV, wob * 0.2, mix(0.022, 0.004, deep));
			m = m * (1.0 - f.a) + f.rgb;
		}
		float fres = 0.04 + 0.96 * pow(1.0 - clamp(-view.y, 0.0, 1.0), 5.0);
		float broken_up = mix(0.55 + 0.9 * base.g * mid.r * 2.0, 1.0, puddle);
		mirrored = m * mix(mix(0.03, 0.75, fres) * damp * broken_up, mix(0.1, 1.0, fres), puddle) * (1.0 - paint * 0.4) * mix(0.7, 1.0, deep);
	}
	ALBEDO = col * mix(1.0, 0.5, max(damp * 0.7, puddle) * (1.0 - paint * 0.5));
	EMISSION = lit_by(col, (lamps * 6.0 + (sky_low + side_light * 0.35) * city_glow) * lamp_gain) + mirrored;
	ROUGHNESS = mix(mix(mix(rough, 0.62, paint), surf_road.z, damp) + surf_noise.y * 0.5 * swing.y, surf_road.w, puddle * mix(0.6, 1.0, deep));
	SPECULAR = mix(0.2, 0.5, damp);
	AO = mix(orm.r, 1.0, puddle);
	NORMAL = ground_normal(NORMAL, lean * mix(mix(1.0, 0.4, max(damp, paint)), 0.06, puddle), VIEW_MATRIX);
}
