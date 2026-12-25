// REDLINE road. UV = (metres right of centre, metres from the line), UV2 = (half width, racing line
// offset), COLOR.r / .g = kerb on the left / right. World-space asphalt with patches, seams, cracks
// and rubber; paint that is worn; a wet version whose puddles mirror what stands beside the road
// (RoadLight.mirror), so neon runs down the tarmac without one real reflection pass.
shader_type spatial;
render_mode cull_back;
#include "light.gdshaderinc"
#include "res://src/shaders/lit.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
#include "res://src/shaders/relief.gdshaderinc"
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;  // AO, roughness, metal
global uniform vec4 surf_road;  // dry asphalt from .. to, wet film, puddle (data/surfaces.tres)
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
#include "res://src/shaders/noise.gdshaderinc"
global uniform vec4 road_dirt;  // colour of the dust here, how much
uniform sampler2D mirror_tex : hint_default_black, filter_linear_mipmap, repeat_enable;
global uniform vec4 shade_open;  // x: how much the sky hidden by what stands around counts (data/shade.tres)
global uniform vec2 sun_far;  // m from the eye where real shadows start to fade, and end (SunShadow)
uniform sampler2D sun_tex : hint_default_white, filter_linear, repeat_enable;  // the lap: r = sun, a = open sky
uniform vec3 sky_low : source_color = vec3(0.0);  // what a wet road mirrors where nothing stands
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform vec3 asphalt : source_color = vec3(0.37);  // the road's own colour, on average
uniform vec3 bounce : source_color = vec3(0.0);  // light thrown back by sunlit ground
uniform vec3 kerb_a : source_color = vec3(0.75, 0.05, 0.04);
uniform vec3 kerb_b : source_color = vec3(0.9);
uniform vec3 line_color : source_color = vec3(0.78);
uniform float mirror_top = 48.0;
uniform float mirror_gain = 1.0;
uniform float lamp_gain = 1.0;
uniform float lamps = 1.0;  // how strongly this road takes the baked lamp light
uniform float snow = 0.0;  // drifted at the edges
uniform int lanes = 4;

const float GRAIN = 0.6;

varying vec3 wpos;
varying vec3 wright;
varying vec3 wfwd;
varying vec2 sunned;  // for light(): share of the sun that gets here past the real shadows, mirror strength

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wright = TANGENT;
	wfwd = BINORMAL;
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
	float x = UV.x;
	float s = UV.y;
	float hw = UV2.x;
	float edge = hw - abs(x);  // m in from the road edge (negative = run-off)
	vec2 p = vec2(x, s);
	float aax = fwidth(x) * 0.75 + 0.003;
	float aas = fwidth(s) * 0.75 + 0.003;

	// Asphalt shifted from patch to patch plus two scales of noise: nothing repeats visibly at speed.
	vec2 uv = wpos.xz * 0.36;
	vec4 stain = noise_broad(wpos.xz);
	vec4 mid = noise_close(wpos.xz);
	vec2 swing = noise_swing(stain, mid);
	float over;
	vec4 shift = noise_shift(stain, mid, over);
	vec2 here = over < 0.5 ? shift.xy : shift.zw;
	vec3 fine = mix(texture(albedo_tex, uv + shift.xy).rgb, texture(albedo_tex, uv + shift.zw).rgb, over);
	vec3 mean = textureLod(albedo_tex, uv, 9.0).rgb;
	float stones = max(1.0 + (dot(fine, vec3(0.33)) / dot(mean, vec3(0.33)) - 1.0) * (1.0 + GRAIN), 0.12);  // they stand out of the tar
	vec3 col = asphalt * stones * (0.96 + surf_noise.x * swing.x);
	col *= mix(vec3(1.03, 1.0, 0.95), vec3(0.96, 1.0, 1.04), mid.g);
	vec3 orm = surf_detail.x > 0.5 ? texture(orm_tex, uv + here).rgb : vec3(1.0, 0.78, 0.0);
	float rough = mix(surf_road.x, surf_road.y, smoothstep(0.6, 0.9, orm.g));

	// Paving lanes, repair patches with tar edges, and cracks.
	float lane_w = hw * 2.0 / float(lanes);
	float lane = floor((x + hw) / lane_w);
	col *= mix(0.9, 1.08, hash(vec2(lane, floor(s / 137.0))));
	vec2 cell = vec2(floor((x + hw) / 3.6), floor(s / 11.0));
	float h = hash(cell + 3.1);
	float in_lane = mod(x + hw, lane_w) - lane_w * 0.5;  // m from the lane's middle
	vec2 in_cell = vec2(mod(x + hw, 3.6), mod(s, 11.0));
	vec2 size = vec2(1.3 + h * 1.4, 2.5 + hash(cell) * 7.0);
	vec2 away = abs(in_cell - vec2(1.8, 5.5)) - size * 0.5;
	float box = max(away.x, away.y);
	float is_patch = step(0.86, h) * step(0.0, edge);
	float patch_in = is_patch * (1.0 - smoothstep(-0.03, 0.03 + aas * 0.5, box));
	float tar = 0.55 * is_patch * (1.0 - smoothstep(0.03, 0.09 + aas * 0.4, abs(box)));
	float how = hash(cell + 9.0);  // new tar is black, an old repair has gone pale
	col = mix(col, col * mix(0.42, how > 0.75 ? 1.28 : 0.8, how), patch_in);
	// Traffic polishes two tracks in every lane; between them oil has dripped for years.
	float worn = smoothstep(0.5, 0.1, abs(abs(in_lane) - 0.82)) * step(0.0, edge);
	float oil = smoothstep(0.55, 0.0, abs(in_lane)) * smoothstep(0.3, 0.75, mid.r) * step(0.0, edge);
	col *= 1.0 + worn * 0.13 - oil * 0.3;
	rough = mix(rough, surf_road.x - 0.06, worn * 0.7);
	float crack = noise_crack(stain, mid) * step(0.0, edge);
	float seam = band(mod(x + hw, lane_w), lane_w, 0.03, aax) * 0.6;
	float dark = max(max(tar, crack), seam);
	col *= 1.0 - dark * 0.72;
	rough = mix(rough, 0.6, tar * 0.7);  // cracks stay dull: in a low sun they would glint like worms
	// Somebody braked hard here: a pair of black streaks, now and then, that fade in and end short.
	float zone = floor(s / 46.0);
	float zs = fract(s / 46.0);
	float luck = hash(vec2(zone, 17.0));
	float skid_x = (hash(vec2(zone, 4.0)) - 0.5) * (hw * 2.0 - 5.0) + (zs - 0.5) * (hash(vec2(zone, 6.0)) - 0.5) * 3.0;
	float streak = band(abs(x - skid_x), 0.78, 0.11, aax) * smoothstep(0.08, 0.45, zs) * smoothstep(0.92, 0.86, zs) * step(0.45, luck) * step(0.0, edge);
	col *= 1.0 - streak * mix(0.45, 0.85, mid.b);

	// Rubber along the racing line: two tyre tracks, smooth and dark.
	float dl = abs(x - UV2.y);
	float rubber = (0.55 * smoothstep(3.2, 0.4, dl) + 0.45 * band(dl, 0.85, 0.36, 0.2)) * mix(0.6, 1.0, mid.b);
	col *= 1.0 - rubber * 0.42;
	rough = mix(rough, surf_road.x - 0.1, rubber * 0.6);

	// Paint: solid edges, broken lane lines, the start line and grid.
	float wear = smoothstep(0.2, 0.62, mid.r + (stones - 1.0) * 0.12) * (1.0 - streak * 0.7);
	float lines = band(edge, 0.55, 0.11, aax);
	float broken = step(0.0, edge - 1.5) * (1.0 - smoothstep(6.0 - aas, 6.0 + aas, mod(s, 15.0)));
	lines = max(lines, band(mod(x + hw + lane_w * 0.5, lane_w), lane_w * 0.5, 0.075, aax) * broken * 0.9);
	float to_line = min(s, lap - s);
	if (s > lap - 42.0 && s < lap - 3.0) {
		float grid_s = mod(lap - s + 4.5, 9.0);
		lines = max(lines, step(abs(abs(x) - 4.0), 1.5) * band(grid_s, 1.6, 0.12, aas));
		lines = max(lines, band(abs(abs(x) - 4.0), 1.45, 0.06, aax) * step(1.6, grid_s) * step(grid_s, 4.6));
	}
	float paint = lines * mix(0.35, 1.0, wear);
	vec3 paint_col = line_color;
	if (to_line < 1.6 && edge > 0.0) {
		float c = mod(floor(x / 0.8) + floor(s / 0.8 + 100.0), 2.0);
		paint_col = mix(vec3(0.03), line_color, c);
		paint = 0.9;
	}
	float kerb = mix(COLOR.r, COLOR.g, step(0.0, x)) * step(edge, 1.15) * step(-0.05, edge);
	float stripe = smoothstep(-aas, aas, abs(mod(s, 5.0) - 2.5) - 1.25);
	float on_kerb = step(0.5, kerb);
	// Kerbs are cast concrete, painted: ribbed across, a joint in every block, the paint rubbed off to the
	// concrete in places, tyres dragged black over the side the cars use, dust in the grooves.
	float rib_close = 1.0 - smoothstep(0.05, 0.2, aas);
	float rib = abs(fract(s / 0.42) - 0.5) * 2.0;
	float drag = textureLod(noise_tex, vec2(x * 0.42, s * 0.021), 0.5).r;
	float marks = smoothstep(0.4, 0.68, drag + 0.22 * smoothstep(0.1, 1.1, edge)) * on_kerb;
	float bare = smoothstep(0.62, 0.8, mid.b * 0.6 + fine.g * 0.5 + (1.0 - wear) * 0.35);
	vec3 kerb_col = mix(kerb_a, kerb_b, stripe) * mix(0.68, 0.98, wear) * mix(0.8, 1.05, stain.g);
	kerb_col = mix(kerb_col, vec3(0.3, 0.29, 0.27) * (0.6 + fine.g * 2.0), bare * 0.8);
	kerb_col = mix(kerb_col, vec3(0.035, 0.034, 0.036), marks * 0.72);
	kerb_col *= mix(1.0, mix(0.62, 1.06, smoothstep(0.0, 0.45, rib)), rib_close);
	kerb_col *= 1.0 - 0.55 * band(mod(s, 1.25), 0.625, 0.018, aas) * rib_close;
	kerb_col *= mix(0.55, 1.0, smoothstep(0.0, 0.12 + aax, edge) * smoothstep(1.15, 1.06 - aax, edge));
	paint_col = mix(paint_col, kerb_col, on_kerb);
	paint = max(paint, on_kerb);
	col = mix(col, paint_col, paint);
	rough = mix(rough, mix(0.5, 0.74, on_kerb), paint);

	// Run-off: paler, dusty, with grit gathered against the wall.
	float off = smoothstep(0.0, -0.3, edge);
	col = mix(col, col * 1.25, off * 0.5);
	float grit = smoothstep(0.6, -1.6, edge + (mid.r - 0.5) * 1.6);
	col = mix(col, vec3(0.8, 0.86, 0.95), grit * snow);
	float dust = surf_noise.z * smoothstep(1.9, -0.6, edge + (mid.b - 0.5) * 3.2) * smoothstep(0.32, 0.62, stain.b * 0.4 + mid.g * 0.6) * (1.0 - on_kerb * 0.6);
	col = mix(col, road_dirt.rgb, dust * road_dirt.a * (1.0 - wetness * 0.7));

	vec4 l = light_here(s, 0.5 + 0.5 * x / (hw + 1.0));
	vec2 lean = ground_lean(normal_tex, uv, here, VERTEX);
	float depth = mix(1.0, 0.3, max(paint, rubber * 0.5));

	// Water by depth: a film everywhere, shallow pools with feathered edges where two scales of noise
	// dip, a little more in the wheel ruts and gutters. Only the deepest part is a clean mirror.
	float field = stain.b * 0.5 + mid.b * 0.3 + mid.g * 0.12 + band(dl, 0.85, 0.3, 0.45) * 0.07 + smoothstep(2.5, 0.0, edge) * 0.08;
	float depth_w = smoothstep(0.62 - wetness * 0.14, 0.86 - wetness * 0.1, field) * wetness * step(0.2, l.a) * (1.0 - paint * 0.3);
	float puddle = depth_w * depth_w * (3.0 - 2.0 * depth_w);
	float deep = smoothstep(0.55, 0.95, depth_w);
	float damp = wetness * mix(0.35, 1.0, l.a);
	col *= mix(1.0, 0.5, max(damp * 0.7, puddle));
	rough = mix(mix(rough, surf_road.z, damp) + surf_noise.y * 0.5 * swing.y, surf_road.w, puddle * mix(0.6, 1.0, deep));
	depth *= mix(mix(1.0, 0.55, damp), 0.06, puddle);

	vec3 mirrored = vec3(0.0);
	if (damp > 0.01) {
		vec3 view = normalize(wpos - CAMERA_POSITION_WORLD);
		vec3 up = normalize(cross(wright, wfwd));
		vec2 rip = vec2(mid.g - 0.5, mid.r - 0.5) + lean * 0.35;
		vec2 wob = rip * mix(0.2, 0.02, deep);
		vec3 nrm = normalize(up + wright * wob.x + wfwd * wob.y);
		vec3 r = reflect(view, nrm);
		float rx = dot(r, wright);
		float side = sign(rx);
		float t = (hw + 5.0 - side * x) / max(abs(rx), 0.012);
		float height = max(dot(r, up), 0.0) * t;
		float hs = s + dot(r, wfwd) * t;
		float row = clamp(height / mirror_top, 0.02, 0.98) * 0.5 + (side > 0.0 ? 0.5 : 0.0);
		vec4 beside = textureLod(mirror_tex, vec2(hs / lap, row), mix(1.8, 0.0, deep));
		float seen = smoothstep(1.0, 0.75, height / mirror_top) * smoothstep(460.0, 120.0, t);
		seen *= clamp(beside.a, 0.0, 1.0);
		vec3 m = mix(sky_low * l.a, beside.rgb + sky_low * 0.12 * l.a, seen);
		float fres = 0.04 + 0.96 * pow(1.0 - clamp(dot(-view, up), 0.0, 1.0), 5.0);
		float broken_up = mix(0.55 + 0.9 * fine.g * mid.r * 2.0, 1.0, puddle);
		mirrored = m * mix(mix(0.03, 0.75, fres) * damp * broken_up, mix(0.1, 1.0, fres), puddle) * (1.0 - paint * 0.4) * mirror_gain;
	}
	// Beyond the real shadows, the baked shade of what stands still; everywhere, how much of the sky it hides.
	vec4 baked = textureLod(sun_tex, vec2(s / lap, clamp(0.5 + 0.5 * x / (hw + 1.0), 0.04, 0.96)), 0.0);
	float shade = smoothstep(sun_far.x, sun_far.y, -VERTEX.z) * (1.0 - baked.r);
	float open = min(smoothstep(0.0, 0.5, l.a), mix(1.0, baked.a, shade_open.x));
	ALBEDO = col * mix(0.1, 1.0, l.a);
	EMISSION = lit_by(col, l.rgb * lamp_gain * lamps * 2.2) + col * bounce * l.a + mirrored;
	ROUGHNESS = rough;
	SPECULAR = mix(0.4, 0.6, damp) * mix(0.15, 1.0, l.a);
	sunned = vec2(1.0 - shade, SPECULAR);
	AO = mix(0.2, 1.0, open) * mix(1.0, orm.r, 1.0 - puddle);
	NORMAL = ground_normal(NORMAL, lean * depth, VIEW_MATRIX);
}

// The engine's own light (Lambert, as project.godot asks, and GGX), but the sun is also held off by the baked
// shade: exactly what a real shadow does.
void light() {
	float nl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float nv = max(dot(NORMAL, VIEW), 0.0001);
	vec3 h = normalize(VIEW + LIGHT);
	float nh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float lh = clamp(dot(LIGHT, h), 0.0, 1.0);
	vec3 got = LIGHT_COLOR * ATTENUATION * nl * (LIGHT_IS_DIRECTIONAL ? sunned.x : 1.0);
	DIFFUSE_LIGHT += got / PI;
	float a = ROUGHNESS * ROUGHNESS;
	float k = a / (1.0 - nh * nh + a * a * nh * nh);
	float f0 = 0.16 * sunned.y * sunned.y;
	float f = f0 + (min(49.5 * f0, 1.0) - f0) * pow(1.0 - lh, 5.0);  // little mirror in the shade, none at its rim either
	SPECULAR_LIGHT += got * SPECULAR_AMOUNT * k * k / PI * f * 0.5 / mix(2.0 * nl * nv, nl + nv, a);
}
