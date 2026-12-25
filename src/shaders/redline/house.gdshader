// Plastered houses from instanced unit boxes (base at y = 0), laid out from the box's real size: walls with
// soft staining and patches where the brick shows, a stone foot and corner stones, windows and doors that
// sit back in the wall (you see the reveal and the shaded lintel as you drive past), louvred shutters.
// INSTANCE_CUSTOM = (seed, shutter hue, lit share, 1 = plaster and stone, 0 = a log chalet),
// COLOR = plaster.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float lamp_gain = 1.0;
uniform float night = 0.0;  // 1: people are home
uniform vec3 stone : source_color = vec3(0.47, 0.4, 0.32);
const float STOREY = 3.1;  // m
const float REVEAL = 0.28;  // m the panes sit back
varying vec3 local;
varying vec3 ln;
varying vec3 size;
varying vec3 ray;  // from the eye, in the box's own axes (metres)
varying flat vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local = VERTEX * size;
	ln = NORMAL;
	vec3 eye = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
	ray = vec3(dot(eye, MODEL_MATRIX[0].xyz) / size.x, dot(eye, MODEL_MATRIX[1].xyz) / size.y, dot(eye, MODEL_MATRIX[2].xyz) / size.z);
}

float hash(vec2 p) {
	return fract(sin(dot(p + inst.x * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
}

float box(vec2 p, vec2 b, float aa) {
	vec2 d = abs(p) - b;
	return 1.0 - smoothstep(-aa, aa, max(d.x, d.y));
}

// Rough blocks `c` m big, laid in a running bond: brightness of the block (x) and its joint (y).
vec2 blocks(vec2 p, vec2 c, float aa) {
	vec2 g = p / c;
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec2 f = abs(fract(g) - 0.5) * c;
	vec2 to = c * 0.5 - f;
	return vec2(0.78 + 0.4 * hash(floor(g)), 1.0 - smoothstep(0.012, 0.03 + aa, min(to.x, to.y)));
}

void fragment() {
	bool on_x = abs(ln.x) > 0.5;
	float u = on_x ? local.z : local.x;
	float w = on_x ? size.z : size.x;
	float side = on_x ? ln.x : 3.0 + ln.z;
	float y = local.y;
	float aa = clamp(max(fwidth(u), fwidth(y)) * 0.7, 0.004, 0.4);
	float close = 1.0 - smoothstep(0.02, 0.09, aa);
	vec3 col = COLOR.rgb;
	float n = texture(noise_tex, vec2(u + local.x + inst.x * 9.0, y) * 0.09).r;
	float fine = texture(noise_tex, vec2(u, y) * 0.42 + inst.x).r;
	float streak = texture(noise_tex, vec2(u * 0.74 + inst.x, y * 0.063)).g;
	col *= mix(0.8, 1.06, n) * mix(0.92, 1.06, fine) * mix(1.0, 0.84, smoothstep(0.55, 0.8, streak));
	float rough = 0.92;
	vec3 emit = vec3(0.0);
	if (abs(ln.y) < 0.5) {
		if (inst.w > 0.5) {
			// where the plaster fell off: warm brick, most of it low down
			float bare = smoothstep(0.66, 0.69, n + 0.1 * fine - 0.05 * y / STOREY + 0.05);
			if (bare > 0.0) {
				vec2 br = blocks(vec2(u, y), vec2(0.34, 0.13), aa);
				col = mix(col, mix(vec3(0.42, 0.2, 0.12) * br.x, vec3(0.5, 0.43, 0.35), br.y * close), bare * 0.85);
			}
			// stone foot and corner stones
			float quoin = step(w * 0.5 - abs(u), mix(0.34, 0.58, step(0.5, fract(y / 0.84))));
			float foot = max(step(y, 1.26), quoin * step(0.35, hash(vec2(2.0, 7.0))));
			if (foot > 0.0) {
				vec2 st = blocks(vec2(u, y), vec2(0.95, 0.42), aa);
				col = mix(col, stone * st.x * mix(0.85, 1.1, fine) * mix(1.0, 0.55, st.y * close), foot);
			}
		} else {
			// timber: squared logs with dark seams and grain, crossed ends at the corners, on a stone foot
			float log_y = y / 0.32;
			float seam = smoothstep(0.5, 0.36, abs(fract(log_y) - 0.5));
			float grain = texture(noise_tex, vec2(u * 0.12, y * 2.6) + floor(log_y) * 0.37).r;
			float board = 0.72 + 0.5 * hash(vec2(floor(log_y), side));
			col *= mix(1.0, board * mix(0.3, 1.0, seam) * mix(0.65, 1.2, grain), max(close, 0.35));
			float ends = step(w * 0.5 - abs(u), 0.3);
			col *= mix(1.0, mix(0.45, 1.25, step(0.5, fract(log_y * 0.5))), ends * close);
			vec2 st = blocks(vec2(u, y), vec2(0.8, 0.45), aa);
			col = mix(col, stone * 0.8 * st.x * mix(1.0, 0.5, st.y * close), step(y, 3.0));
		}
		col *= 1.0 - 0.45 * smoothstep(size.y - 0.55, size.y, y) * step(0.5, inst.w);  // under the eaves
		float cols = max(1.0, floor(w / 3.1));
		vec2 cell = vec2(w / cols, STOREY);
		vec2 g = vec2((u + w * 0.5) / cell.x, y / cell.y);
		vec2 id = floor(g);
		vec2 p = (fract(g) - vec2(0.5, 0.56)) * cell;
		float there = step(0.2, hash(id + side)) * step(id.y * cell.y + 2.6, size.y);
		float door = step(id.y, 0.5) * step(hash(vec2(id.x, side) + 4.0), 0.34);
		vec2 half_win = mix(vec2(0.5, 0.74), vec2(0.62, 1.12), door);
		p.y += door * 0.55;
		if (there > 0.0 && abs(p.x) < 1.25 && abs(p.y) < 1.4) {  // the rest is bare wall
			// a door or a shop front ends in a round arch
			vec2 hw = half_win;
			hw.y -= door * (hw.x - sqrt(max(hw.x * hw.x - p.x * p.x, 0.0))) * step(0.0, p.y);
			float trim = box(p, hw + vec2(0.13), aa) * there;
			float open = box(p, hw, aa) * there;
			vec3 hue = mix(vec3(0.03, 0.16, 0.34), vec3(0.05, 0.22, 0.16), step(0.5, inst.y));
			hue = mix(hue, vec3(0.3, 0.12, 0.05), step(0.8, inst.y));
			float shut = step(hash(id * 1.3 + side), 0.4) * (1.0 - door);
			float wings = box(vec2(abs(p.x) - 0.8, p.y), vec2(0.27, 0.76), aa) * there * (1.0 - door);
			// the sun is high: shutters, frames and sills throw a soft line of shade on the wall below
			col *= 1.0 - 0.3 * box(p + vec2(-0.05, 0.1), vec2(1.1, 0.8), 0.06 + aa) * there * (1.0 - door);
			col = mix(col, mix(stone * 1.35, COLOR.rgb * 1.12, step(0.5, hash(vec2(5.0, 3.0)))), trim);
			float slat = fract(p.y * 9.0);
			vec3 wood = hue * mix(1.0, mix(0.45, 1.25, slat), close) * mix(0.8, 1.15, fine);
			float leaf = step(0.02, abs(p.x));
			col = mix(col, wood * mix(0.5, 1.0, leaf), max(wings, open * shut));
			// through the opening: the pane, shifted by the depth it sits at
			vec3 rd = on_x ? vec3(ray.z, ray.y, -ray.x * sign(ln.x)) : vec3(ray.x, ray.y, -ray.z * sign(ln.z));
			vec2 q = p + rd.xy / max(rd.z, 0.12 * length(rd)) * REVEAL;
			float hole = open * (1.0 - shut);
			float pane = hole * box(q, hw, aa);
			vec3 jamb = COLOR.rgb * mix(0.62, 0.3, smoothstep(0.0, 0.4, q.y - hw.y + 0.2));
			col = mix(col, jamb, hole);
			if (door > 0.5) {
				float plank = smoothstep(0.02, 0.05, abs(fract(q.x * 5.0) - 0.5));
				col = mix(col, hue * 1.2 * mix(0.55, 1.0, plank) * mix(0.8, 1.1, fine), pane);
			} else {
				float bar = max(1.0 - smoothstep(0.03, 0.03 + aa, abs(q.x)), 1.0 - smoothstep(0.025, 0.025 + aa, abs(q.y - 0.2)));
				bar = max(bar, 1.0 - box(q, hw - 0.06, aa));
				float curtain = step(hash(id + 47.0), 0.6) * smoothstep(0.2, 0.42, abs(q.x) + 0.06 * sin(q.y * 7.0));
				vec3 room = mix(vec3(0.02, 0.028, 0.036), vec3(0.42, 0.38, 0.33), curtain * 0.7);
				col = mix(col, mix(room, vec3(0.62, 0.58, 0.5), bar), pane);
				float glass = pane * (1.0 - bar);
				rough = mix(rough, 0.07, glass);
				emit = vec3(1.0, 0.62, 0.28) * glass * (1.0 - curtain * 0.5) * step(hash(id + 31.0 + side), max(inst.z, night * 0.55)) * lamp_gain;
			}
		}
		// the sill and its shade
		float sill = box(p + vec2(0.0, half_win.y + 0.11), vec2(half_win.x + 0.16, 0.055), aa) * there * (1.0 - door);
		col = mix(col, stone * 1.5, sill);
		col *= 1.0 - 0.4 * box(p + vec2(0.0, half_win.y + 0.27), vec2(half_win.x + 0.13, 0.09), aa + 0.03) * there * (1.0 - door);
	}
	ALBEDO = col;
	EMISSION = emit;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.7, 1.0 - rough);
}
