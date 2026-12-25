// Skyscrapers from instanced unit boxes (base at y = 0): window grid, floors with the lights on,
// curtain-wall glass, shopfronts at street level and LED edges, all from the box's real size.
// INSTANCE_CUSTOM = (seed, style 0..1, share of lit windows, accent hue; hue < 0 = no accent).
shader_type spatial;
render_mode cull_back;
uniform float window_gain = 1.0;
uniform float accent_gain = 1.0;
uniform vec3 wall_tint : source_color = vec3(0.2, 0.21, 0.25);
const float ACROSS = 34.0;  // m to the fronts on the other side
const float SPILL = 1.1;  // m the light of an LED line reaches over the wall beside it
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

// A lit room behind the glass: which wall the sight line meets first. Returns light on it (rgb) for a
// room `room` m (width, height, depth) entered at `p`.
vec3 inside(vec2 p, vec3 room, vec3 d, vec3 lamp, float seed) {
	vec3 to = vec3((step(0.0, d.x) * room.x - p.x) / (abs(d.x) < 0.001 ? 0.001 : d.x), (step(0.0, d.y) * room.y - p.y) / (abs(d.y) < 0.001 ? 0.001 : d.y), room.z / max(d.z, 0.01));
	float near = min(to.x, min(to.y, to.z));
	vec3 at = vec3(p, 0.0) + d * near;
	float depth = at.z / room.z;
	vec3 c;
	if (near == to.y) {
		c = d.y > 0.0 ? lamp * (0.75 + 2.2 * step(abs(fract(at.x / 1.5) - 0.5), 0.17) * step(0.25, fract(at.z / 1.6))) : lamp * vec3(0.3, 0.26, 0.24);
	} else if (near == to.z) {
		float shelf = step(0.12, fract(at.y / 0.7)) * (0.35 + 0.65 * step(0.4, fract(sin(floor(at.x / 0.45) * 12.9 + floor(at.y / 0.7) * 78.2 + seed * 40.0) * 437.5)));
		c = lamp * mix(0.62, shelf, step(0.4, seed)) * mix(vec3(1.0), vec3(1.0, 0.8, 0.65), seed);
	} else {
		c = lamp * vec3(0.6, 0.56, 0.52);
	}
	return c * mix(1.0, 0.55, depth);
}

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1130) + inst.x * 7.13);
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 57.3);
}

vec3 hue(float h) {
	return clamp(abs(fract(h + vec3(0.0, 0.667, 0.333)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
}

void fragment() {
	if (lnormal.y > 0.5) {
		ALBEDO = vec3(0.03, 0.032, 0.04);
		ROUGHNESS = 0.7;
	} else {
		bool on_x = abs(lnormal.x) > 0.5;
		float u = on_x ? local.z : local.x;
		float w = on_x ? size.z : size.x;
		float side = on_x ? sign(lnormal.x) : 2.0 + sign(lnormal.z);
		float y = local.y;
		float style = inst.y;
		vec2 cell = style < 0.4 ? vec2(3.0, 3.4) : (style < 0.72 ? vec2(1.5, 3.8) : vec2(5.0, 3.6));
		vec2 frame = style < 0.4 ? vec2(0.24, 0.26) : (style < 0.72 ? vec2(0.05, 0.2) : vec2(0.03, 0.34));
		float cols = max(1.0, floor(w / cell.x));
		cell.x = w / cols;
		vec2 g = vec2((u + w * 0.5) / cell.x, y / cell.y);
		vec2 id = floor(g);
		vec2 f = fract(g);
		vec2 aa = clamp(fwidth(g), 0.001, 1.0);
		vec2 edge = smoothstep(frame - aa * 0.5, frame + aa * 0.5, f) * smoothstep(frame - aa * 0.5, frame + aa * 0.5, 1.0 - f);
		float cover = (1.0 - 2.0 * frame.x) * (1.0 - 2.0 * frame.y);
		float far = smoothstep(0.35, 0.9, max(aa.x, aa.y));
		float win = mix(edge.x * edge.y, cover, far);
		float floor_on = step(hash(vec2(id.y * 3.1, side * 17.0)), inst.z * 0.55);
		float room = hash(vec2(floor(id.x / (style < 0.72 && style > 0.4 ? 3.0 : 1.0)) + side * 31.0, id.y));
		float lit = max(floor_on * step(0.12, room), step(room, inst.z * 0.6));
		lit = mix(lit, inst.z * 0.8, far * 0.75);
		float tone = hash(vec2(id.y + 5.0, id.x * floor(1.0 - floor_on) + side));
		vec3 lamp = mix(vec3(1.0, 0.62, 0.3), vec3(0.72, 0.86, 1.0), smoothstep(0.45, 0.75, tone));
		lamp *= mix(0.35, 1.3, hash(id * 1.7 + side)) * mix(0.75, 1.15, f.y);
		float blind = step(0.55, hash(id + 71.0)) * step(f.y, 0.75) * 0.5;
		// Sight line in the face's axes: along it, up, and into the building.
		vec3 rd = on_x ? vec3(ray.z, ray.y, -ray.x * sign(lnormal.x)) : vec3(ray.x, ray.y, -ray.z * sign(lnormal.z));
		rd = normalize(rd);
		if (far < 0.99 && win * lit > 0.004) {  // only rooms with the light on are worth looking into
			float rooms = style > 0.4 && style < 0.72 ? 3.0 : 1.0;
			vec2 rp = vec2((g.x / rooms - floor(g.x / rooms)) * cell.x * rooms, f.y * cell.y);
			vec3 deep = inside(rp, vec3(cell.x * rooms, cell.y, 4.5), rd, lamp, hash(id + 13.0));
			lamp = mix(deep, lamp * 0.62, far);
		}
		vec3 emit = lamp * lit * win * (1.0 - blind) * window_gain;
		// What the dark panes mirror: the signs and lit floors across the street, sliding past as you drive.
		if (far < 0.99 && win * (1.0 - lit) > 0.004) {
			float away = ACROSS / max(rd.z, 0.08);
			vec2 seen = vec2(u, y) + rd.xy * away;
			vec2 sign_at = vec2(floor(seen.x / 7.0), floor(seen.y / 11.0));
			float which = hash(sign_at + side * 5.0);
			vec2 sf = abs(vec2(fract(seen.x / 7.0), fract(seen.y / 11.0)) - 0.5);
			float glow = smoothstep(0.34, 0.12, sf.x) * smoothstep(0.5, 0.3, sf.y) * step(0.45, which) * smoothstep(-1.0, 2.0, seen.y) * smoothstep(60.0, 25.0, seen.y);
			float rows = 0.35 * smoothstep(0.2, 0.35, abs(fract(seen.y / 3.6) - 0.5)) * smoothstep(-1.0, 2.0, seen.y) * smoothstep(50.0, 20.0, seen.y);
			float grazing = 1.0 - rd.z;
			vec3 across = hue(which * 7.0) * glow * 1.5 + vec3(0.9, 0.6, 0.45) * rows;
			emit += across * (0.05 + 0.5 * grazing * grazing * grazing) * win * (1.0 - lit) * (1.0 - far) * window_gain;
		}
		vec3 wall = wall_tint * mix(0.5, 1.5, fract(inst.x * 5.7));
		vec3 glass = vec3(0.035, 0.05, 0.075);
		ALBEDO = mix(wall, glass, win);
		// Street level: shop windows and coloured light.
		float shop = 1.0 - smoothstep(5.0, 5.4, y);
		if (shop > 0.0) {
			vec2 sid = vec2(floor((u + w * 0.5) / 6.0), side);
			float sf = fract((u + w * 0.5) / 6.0);
			vec3 sc = mix(hue(hash(sid + 3.0)), vec3(1.0, 0.85, 0.65), 0.55);
			float pane = step(0.06, sf) * step(sf, 0.94) * step(0.5, y) * step(y, 3.6);
			float sign_band = step(3.9, y) * step(y, 4.8) * step(0.1, sf) * step(sf, 0.9);
			vec3 shop_in = vec3(0.0);
			if (pane > 0.0 && far < 0.99) {
				shop_in = inside(vec2(sf * 6.0, y), vec3(6.0, 3.8, 5.0), rd, sc * 1.15, 0.45 + 0.5 * hash(sid + 4.0));
			}
			pane *= 1.0 - 0.85 * step(abs(fract(sf * 3.0) - 0.5) * 2.0, 0.035);
			vec3 s = mix(shop_in, sc * 0.5, far) * pane + hue(hash(sid + 9.0)) * sign_band * 1.7;
			emit = mix(emit, s * step(0.22, hash(sid + 1.0)) * window_gain, shop);
		}
		// LED lines up the corners and round the crown.
		if (inst.w >= 0.0) {
			vec3 ac = hue(inst.w);
			float corner = w * 0.5 - abs(u);
			float led = 1.0 - smoothstep(0.18, 0.18 + fwidth(u) + 0.02, corner);
			led = max(led, 1.0 - smoothstep(0.3, 0.3 + fwidth(y) + 0.02, size.y - y));
			float spill = exp(-min(corner, size.y - y) / (SPILL + 1.5 * fwidth(u)));  // too thin for the screen's glow
			emit += ac * (led * 2.6 + spill * 0.45) * accent_gain;
		}
		EMISSION = emit;
		ROUGHNESS = mix(0.65, 0.12, win);
		METALLIC = win * 0.5;
		SPECULAR = 0.6;
	}
}
