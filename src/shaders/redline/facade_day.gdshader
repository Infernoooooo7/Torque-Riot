// Crown City's towers by daylight, from the same instanced unit boxes as facade.gdshader: pale stone with
// deep windows, curtain walls that mirror the sky and the towers across the street, and white bands.
// INSTANCE_CUSTOM = (seed, style 0..1, unused, unused).
shader_type spatial;
render_mode cull_back;
const float ACROSS = 42.0;  // m to the fronts on the other side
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

void fragment() {
	if (lnormal.y > 0.5) {
		ALBEDO = mix(vec3(0.42, 0.42, 0.41), vec3(0.2, 0.32, 0.13), step(0.62, inst.x));
		ROUGHNESS = 0.9;
	} else {
		bool on_x = abs(lnormal.x) > 0.5;
		float u = on_x ? local.z : local.x;
		float w = on_x ? size.z : size.x;
		float side = on_x ? sign(lnormal.x) : 2.0 + sign(lnormal.z);
		float y = local.y;
		float style = inst.y;
		vec2 cell = style < 0.4 ? vec2(3.0, 3.4) : (style < 0.72 ? vec2(1.5, 3.8) : vec2(5.0, 3.6));
		vec2 frame = style < 0.4 ? vec2(0.22, 0.2) : (style < 0.72 ? vec2(0.03, 0.035) : vec2(0.015, 0.24));
		cell.x = w / max(1.0, floor(w / cell.x));
		vec2 g = vec2((u + w * 0.5) / cell.x, y / cell.y);
		vec2 id = floor(g);
		vec2 f = fract(g);
		vec2 aa = clamp(fwidth(g), 0.001, 1.0);
		vec2 edge = smoothstep(frame - aa * 0.5, frame + aa * 0.5, f) * smoothstep(frame - aa * 0.5, frame + aa * 0.5, 1.0 - f);
		float far = smoothstep(0.35, 0.9, max(aa.x, aa.y));
		float win = mix(edge.x * edge.y, (1.0 - 2.0 * frame.x) * (1.0 - 2.0 * frame.y), far);
		vec3 rd = on_x ? vec3(ray.z, ray.y, -ray.x * sign(lnormal.x)) : vec3(ray.x, ray.y, -ray.z * sign(lnormal.z));
		rd = normalize(rd);
		// No two panes sit quite flat: each mirrors its own bit of sky.
		vec2 tilt = (vec2(hash(id + side), hash(id * 1.7 + 9.0 + side)) - 0.5) * 0.05 * (1.0 - far);
		vec2 seen = vec2(u, y) + (rd.xy + tilt * 2.0) * ACROSS / max(rd.z, 0.1);
		float lot = floor(seen.x / 27.0);
		float roof = 24.0 + 85.0 * hash(vec2(lot, side * 3.0));
		float street = 1.0 - smoothstep(roof - 0.6, roof + 0.6, seen.y);
		float rows = smoothstep(0.22, 0.34, abs(fract(seen.y / 3.7) - 0.5));
		vec3 mirrored = mix(vec3(0.16, 0.22, 0.29), vec3(0.4, 0.43, 0.46), rows * step(0.4, hash(vec2(lot, 5.0)))) * mix(0.75, 1.15, hash(vec2(lot, 8.0)));
		vec3 glass = mix(vec3(0.7, 0.78, 0.84), vec3(0.5, 0.68, 0.66), fract(inst.x * 3.3));
		glass = mix(glass, vec3(0.92, 0.7, 0.42), step(0.74, fract(inst.x * 11.0)));  // a few golden towers
		glass = mix(glass, mirrored, street * 0.8);
		vec3 stone = mix(vec3(0.74, 0.62, 0.47), vec3(0.82, 0.78, 0.7), fract(inst.x * 5.7));
		stone = mix(stone, vec3(0.56, 0.31, 0.2), step(0.78, fract(inst.x * 9.1)) * step(style, 0.4));
		if (style >= 0.4 && style < 0.72) {
			stone = vec3(0.45, 0.48, 0.5);
		}
		stone *= mix(0.82, 1.0, smoothstep(0.0, 14.0, y));
		// Street level: tall shop windows under a dark band.
		float shop = 1.0 - smoothstep(5.0, 5.3, y);
		if (shop > 0.0) {
			float sf = fract((u + w * 0.5) / 6.0);
			float pane = step(0.05, sf) * step(sf, 0.95) * step(0.4, y) * step(y, 3.9);
			win = mix(win, pane, shop);
			glass = mix(glass, vec3(0.2, 0.25, 0.29), shop);
			stone = mix(stone, stone * (0.35 + 0.65 * step(y, 4.0)), shop);
		}
		ALBEDO = mix(stone, glass, win);
		METALLIC = win * 0.92;
		ROUGHNESS = mix(0.75, 0.07, win);
		SPECULAR = 0.5;
		vec3 t = on_x ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		vec3 bent = normalize(lnormal + (t * tilt.x + vec3(0.0, 1.0, 0.0) * tilt.y) * win);
		NORMAL = normalize((VIEW_MATRIX * vec4(normalize(MODEL_NORMAL_MATRIX * (bent * size)), 0.0)).xyz);
	}
}
