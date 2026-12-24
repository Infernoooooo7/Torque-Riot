// Crown City's towers by daylight, from the same instanced unit boxes as facade.gdshader: stone in panels with
// deep-set windows, curtain walls and ribbon windows. Glass mirrors the sky and the towers across the street;
// behind it are rooms with blinds, at street level lit shops. All of it is worked out per pixel: no geometry.
// INSTANCE_CUSTOM = (seed, style 0..1, unused, unused).
shader_type spatial;
render_mode cull_back;

uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float night = 0.0;  // 1: the rooms light the street
const float ACROSS = 42.0;  // m to the fronts on the other side
const float SHOP_TOP = 3.9;  // m
const float FASCIA_TOP = 5.0;
const float SHOP_BAY = 6.0;
varying vec3 local;
varying vec3 lnormal;
varying vec3 size;
varying flat vec4 inst;
varying vec3 ray;  // from the eye, in the box's own axes (metres)

void vertex() {
	inst = INSTANCE_CUSTOM;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local = VERTEX * size;
	lnormal = NORMAL;
	vec3 eye = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	ray = vec3(dot(eye, MODEL_MATRIX[0].xyz) / size.x, dot(eye, MODEL_MATRIX[1].xyz) / size.y, dot(eye, MODEL_MATRIX[2].xyz) / size.z);
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130) + inst.x * 7.13);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.3);
}

// What one sees through a window: a box of a room, brightest by the glass. `at` = m in the room's front, rd.z = inwards.
vec3 room(vec2 at, vec2 wide, float deep, vec3 rd, float luck, float lamps, vec3 wall) {
	vec2 way = (step(vec2(0.0), rd.xy) * wide - at) / (rd.xy + vec2(1e-4) * (step(vec2(0.0), rd.xy) * 2.0 - 1.0));
	float back = deep / rd.z;
	float go = min(min(way.x, way.y), back);
	vec3 p = vec3(at, 0.0) + rd * go;
	vec3 c = wall * 0.8;
	if (go == back) {
		c = wall * mix(0.45, 1.0, smoothstep(0.9, 1.0, p.y + 0.5 * step(0.5, fract(p.x * 0.6 + luck))));  // furniture along it
	} else if (go == way.y) {
		float tube = step(abs(fract(p.z * 0.45 + 0.2) - 0.5), 0.09) * step(0.2, fract(p.x * 0.4));
		c = rd.y > 0.0 ? wall + vec3(3.0, 2.8, 2.4) * tube * lamps : vec3(0.16, 0.13, 0.1);
	}
	return c * mix(0.14 + 0.315 * lamps + 0.55 * exp(-p.z * 0.7), 0.01 + 1.5 * lamps, night);
}

// A shop: goods on shelves along its walls, a pale ceiling with rows of lamps, a dark polished floor.
vec3 store(vec2 at, vec2 wide, float deep, vec3 rd, float luck, float blur) {
	vec2 way = (step(vec2(0.0), rd.xy) * wide - at) / (rd.xy + vec2(1e-4) * (step(vec2(0.0), rd.xy) * 2.0 - 1.0));
	float back = deep / rd.z;
	float go = min(min(way.x, way.y), back);
	vec3 p = vec3(at, 0.0) + rd * go;
	if (go == way.y) {
		float lamp = step(abs(fract(p.z * 0.6) - 0.5), 0.1) * step(abs(fract(p.x * 0.5) - 0.5), 0.32);
		return rd.y > 0.0 ? vec3(0.3, 0.29, 0.27) + vec3(1.5, 1.35, 1.1) * lamp : vec3(0.05, 0.045, 0.04);
	}
	float along = go == back ? p.x : p.z + 17.0;
	vec2 bin = vec2(along / 0.24, p.y / 0.48);
	vec2 id = floor(bin);
	float tall = 0.45 + 0.45 * hash(vec2(floor(along / 0.9), id.y + luck * 40.0));
	float goods = step(fract(bin.y), tall) * step(0.12, fract(bin.x)) * step(0.35, p.y) * step(p.y, 2.7);
	vec3 hue = 0.5 + 0.5 * cos(6.283 * (hash(vec2(floor(along / 0.9), id.y + luck * 9.0)) + vec3(0.0, 0.33, 0.67)));
	vec3 c = mix(vec3(0.2, 0.17, 0.14), mix(vec3(0.42, 0.38, 0.33), hue * 0.5, 0.5) * mix(0.6, 1.2, hash(id + luck)), mix(goods, 0.5, blur));
	return c * (go == back ? 1.0 : 0.7);
}

void fragment() {
	if (lnormal.y > 0.5) {
		ALBEDO = mix(vec3(0.42, 0.42, 0.41), vec3(0.2, 0.32, 0.13), step(0.62, inst.x)) * mix(0.7, 1.15, texture(noise_tex, local.xz * 0.03).g);
		ROUGHNESS = 0.9;
	} else {
		bool on_x = abs(lnormal.x) > 0.5;
		float u = on_x ? local.z : local.x;
		float w = on_x ? size.z : size.x;
		float side = on_x ? sign(lnormal.x) : 2.0 + sign(lnormal.z);
		float y = local.y;
		float across = u + w * 0.5;
		float style = inst.y;
		bool masonry = style < 0.4;
		bool curtain = !masonry && style < 0.72;
		bool shop = y < FASCIA_TOP && w > 4.0;
		vec3 rd = on_x ? vec3(ray.z, ray.y, -ray.x * sign(lnormal.x)) : vec3(ray.x, ray.y, -ray.z * sign(lnormal.z));
		rd = normalize(rd);
		rd.z = max(rd.z, 0.06);

		// The grid of windows: cell size, the wall round an opening (share of the cell), how deep the glass sits (m).
		vec2 cell = masonry ? vec2(3.0, 3.4) : (curtain ? vec2(1.5, 3.8) : vec2(5.0, 3.6));
		vec2 frame = masonry ? vec2(0.22, 0.2) : (curtain ? vec2(0.025, 0.012) : vec2(0.012, 0.24));
		float inset = masonry ? 0.34 : (curtain ? 0.05 : 0.22);
		cell.x = w / max(1.0, floor(w / cell.x));
		if (shop) {
			cell = vec2(w / max(1.0, floor(w / SHOP_BAY)), SHOP_TOP);
			frame = vec2(0.05, 0.1);
			inset = 0.45;
		}
		vec2 g = vec2(across, y) / cell;
		vec2 id = floor(g) + (shop ? vec2(0.0, 71.0) : vec2(0.0));
		vec2 f = fract(g);
		vec2 aa = clamp(fwidth(vec2(across, y)) / cell, 0.001, 1.0);
		float far = smoothstep(0.3, 0.85, max(aa.x, aa.y));
		vec2 hole = smoothstep(frame - aa * 0.5, frame + aa * 0.5, f) * smoothstep(frame - aa * 0.5, frame + aa * 0.5, 1.0 - f);
		float open = hole.x * hole.y;
		if (shop) {
			open *= step(y, SHOP_TOP);
		}
		// Where the line of sight meets the glass; before that it may meet the side of the opening.
		vec2 deep_f = f + rd.xy / rd.z * inset / cell;
		vec2 pane = smoothstep(frame - aa * 0.5, frame + aa * 0.5, deep_f) * smoothstep(frame - aa * 0.5, frame + aa * 0.5, 1.0 - deep_f);
		vec2 bar = vec2(0.055, 0.06) / cell;
		vec2 sash = smoothstep(frame + bar, frame + bar + aa, deep_f) * smoothstep(frame + bar, frame + bar + aa, 1.0 - deep_f);
		float split = curtain ? 1.0 : smoothstep(bar.x * 0.4, bar.x * 0.4 + aa.x, abs(fract(deep_f.x * (masonry ? 2.0 : 4.0) - 0.5 * float(masonry) + 0.5) - 0.5) / (masonry ? 2.0 : 4.0));
		float glazed = pane.x * pane.y * sash.x * sash.y * mix(split, 1.0, far);
		float reveal = open * (1.0 - pane.x * pane.y);

		// Stone: panels with joints, each its own shade, rain streaks from the sills, soot low down.
		vec3 stone = mix(vec3(0.6, 0.49, 0.36), vec3(0.7, 0.66, 0.58), fract(inst.x * 5.7));
		stone = mix(stone, vec3(0.42, 0.21, 0.13), step(0.78, fract(inst.x * 9.1)) * float(masonry));
		stone = curtain ? vec3(0.2, 0.22, 0.24) : stone;
		vec4 broad = texture(noise_tex, vec2(across, y) * 0.021 + inst.x);
		float streak = texture(noise_tex, vec2(across * 0.42, y * 0.018) + inst.x * 3.0).a;
		vec2 slab = vec2(across / (cell.x * 0.5), y / (cell.y * 0.25));
		vec2 slab_aa = clamp(fwidth(vec2(across, y)) / vec2(cell.x * 0.5, cell.y * 0.25), 0.001, 1.0);
		vec2 joint = smoothstep(vec2(0.008, 0.016), vec2(0.008, 0.016) + slab_aa, 0.5 - abs(fract(slab) - 0.5));
		float close = 1.0 - smoothstep(0.2, 0.6, max(slab_aa.x, slab_aa.y));
		stone *= mix(1.0, mix(0.55, 1.0, joint.x * joint.y) * mix(0.9, 1.08, hash(floor(slab) + 31.0)), close * (curtain ? 0.0 : 1.0));
		float below_sill = (1.0 - smoothstep(0.0, frame.y, frame.y - f.y)) * hole.x * step(f.y, frame.y);
		stone *= mix(0.72, 1.12, broad.r) * mix(1.0, 0.62, clamp(streak * 1.5 - 0.35, 0.0, 1.0) * (0.35 + 0.65 * below_sill));
		stone *= mix(0.62, 1.0, smoothstep(0.0, 18.0, y));
		vec3 jamb = stone * mix(0.35, 0.8, step(deep_f.y, frame.y));  // the sill catches the light, the head none

		// Glass: a coated pane mirrors part of the light; no two sit quite flat, so each has its own bit of sky.
		vec2 tilt = (vec2(hash(id + side), hash(id * 1.7 + 9.0 + side)) - 0.5) * 0.035 * (1.0 - far);
		vec2 seen = vec2(u, y) + (rd.xy + tilt * 2.0) * ACROSS / rd.z;
		float lot = floor(seen.x / 27.0);
		float roof = 24.0 + 85.0 * hash(vec2(lot, side * 3.0));
		float street = 1.0 - smoothstep(roof - 0.6, roof + 0.6, seen.y);
		float rows = smoothstep(0.22, 0.34, abs(fract(seen.y / 3.7) - 0.5)) * mix(1.0, smoothstep(0.1, 0.2, abs(fract(seen.x / 3.1) - 0.5)), step(0.5, hash(vec2(lot, 2.0))));
		vec3 mirrored = mix(vec3(0.1, 0.13, 0.17), mix(vec3(0.5, 0.45, 0.38), vec3(0.42, 0.45, 0.48), hash(vec2(lot, 4.0))), rows) * mix(0.5, 1.2, hash(vec2(lot, 8.0)));
		float kind = fract(inst.x * 11.0);
		vec3 coat = masonry || shop ? vec3(0.09, 0.1, 0.1) : mix(vec3(0.2, 0.25, 0.29), vec3(0.17, 0.25, 0.24), fract(inst.x * 3.3));
		coat = !masonry && !shop && kind > 0.8 ? vec3(0.52, 0.36, 0.18) : coat;  // a few golden towers
		float graze = pow(1.0 - clamp(rd.z, 0.0, 1.0), 5.0);
		vec3 shine = coat + (vec3(1.0) - coat) * graze;

		// Behind it.
		float luck = hash(id + 3.0 + side * 5.0);
		vec3 inside;
		if (shop) {
			inside = store(deep_f * cell, cell, 4.6, rd, luck, smoothstep(0.03, 0.12, aa.x * cell.x)) * mix(0.35, 0.8, hash(vec2(id.x, 43.0 + side))) * (1.0 + 1.1 * night);
		} else {
			vec3 wall = mix(vec3(0.5, 0.47, 0.42), vec3(0.42, 0.45, 0.47), luck);
			float on = step(mix(0.72, 0.6, night), hash(id + 13.0));
			inside = far < 0.9 ? room(fract(deep_f) * cell, cell, 4.5, rd, luck, on, wall) * 0.55 : vec3(0.05);
			inside = mix(inside, mix(vec3(0.06, 0.062, 0.065), vec3(0.2, 0.16, 0.11) * mix(0.3, 1.5, hash(vec2(floor(id.y * 0.5), side))), night), far);
			inside *= mix(vec3(1.0), mix(vec3(1.15, 0.86, 0.55), vec3(0.85, 0.95, 1.1), step(0.7, fract(luck * 7.0))), night);
			float blind = 1.0 - (frame.y + (1.0 - 2.0 * frame.y) * floor(hash(id + 21.0 + side) * 5.0) / 5.0 * step(0.45, luck));
			float slats = 0.8 + 0.2 * sin(deep_f.y * cell.y * 75.0) * (1.0 - smoothstep(0.02, 0.06, aa.y * cell.y));
			inside = mix(inside, vec3(0.34, 0.33, 0.3) * slats * mix(1.0, on * 1.3 + 0.02, night), step(blind, deep_f.y) * (1.0 - far * 0.6));
			if (curtain) {  // the floor slab behind a curtain wall is hidden by painted glass
				inside = mix(inside, coat * 0.25, smoothstep(0.24, 0.24 + aa.y, 1.0 - abs(f.y - 0.12) * 4.0 + 0.24 - 0.52) * step(f.y, 0.26));
			}
		}

		float mean = (1.0 - 2.0 * frame.x) * (1.0 - 2.0 * frame.y) * 0.82;
		float win = mix(open * glazed, shop ? open * glazed : mean, far);
		reveal = mix(reveal, 0.0, far);
		vec3 bars = masonry ? mix(vec3(0.62, 0.6, 0.56), vec3(0.1, 0.11, 0.12), step(0.45, fract(inst.x * 17.0))) : vec3(0.16, 0.17, 0.18);
		vec3 solid = mix(stone, jamb, reveal);
		solid = mix(solid, bars, clamp(open - reveal, 0.0, 1.0) * (1.0 - far));
		if (shop && y > SHOP_TOP) {  // the name over the shop
			float trade = hash(vec2(id.x, 55.0 + side));
			vec3 board = mix(vec3(0.03, 0.032, 0.035), vec3(0.5, 0.47, 0.4), step(0.55, trade));  // black, cream, now and then a colour
			board = mix(board, 0.1 + 0.09 * cos(6.283 * (trade * 7.0 + vec3(0.0, 0.33, 0.67))), step(0.72, trade));
			vec3 ink = trade > 0.55 && trade < 0.72 ? vec3(0.06, 0.06, 0.07) : vec3(0.8, 0.77, 0.7);
			vec2 l = vec2(across / 0.42, (y - 4.2) / 0.5);
			float letter = step(0.3, hash(vec2(floor(l.x), id.x + 61.0))) * step(0.18, fract(l.x)) * step(0.0, l.y) * step(l.y, 1.0) * step(abs(f.x - 0.5), 0.3);
			letter *= step(0.24, abs(fract(l.y * (1.0 + floor(hash(vec2(floor(l.x), 77.0)) * 2.0)) + 0.5) - 0.5) + step(fract(l.x), 0.42));
			solid = mix(board, ink, mix(letter, 0.2, smoothstep(0.1, 0.35, aa.x * cell.x)));
		}
		ALBEDO = mix(solid, coat * (1.0 - street * 0.85), win);
		METALLIC = win;
		ROUGHNESS = mix(mix(0.92, 0.7, broad.g), mix(0.05, 0.16, far), win);
		SPECULAR = 0.35;
		EMISSION = win * (inside * (vec3(1.0) - shine) + mirrored * shine * street * 0.85 * (1.0 - night * 0.93));
		vec3 t = on_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 bent = normalize(lnormal + (t * tilt.x + vec3(0.0, 1.0, 0.0) * tilt.y) * win);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(MODEL_NORMAL_MATRIX * (bent * size)), 0.0)).xyz);
	}
}
