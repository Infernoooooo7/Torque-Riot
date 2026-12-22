// Plastered houses from instanced unit boxes (base at y = 0): walls with soft staining, shuttered
// windows and doors laid out from the real size. INSTANCE_CUSTOM = (seed, shutter hue, lit share, 0),
// COLOR = plaster.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float lamp_gain = 1.0;
varying vec3 local;
varying vec3 ln;
varying vec3 size;
varying flat vec4 inst;

void vertex() {
	inst = INSTANCE_CUSTOM;
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	local = VERTEX * size;
	ln = NORMAL;
}

float hash(vec2 p) {
	return fract(sin(dot(p + inst.x * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
}

float box(vec2 p, vec2 b, float aa) {
	vec2 d = abs(p) - b;
	return 1.0 - smoothstep(-aa, aa, max(d.x, d.y));
}

void fragment() {
	bool on_x = abs(ln.x) > 0.5;
	float u = on_x ? local.z : local.x;
	float w = on_x ? size.z : size.x;
	float side = on_x ? ln.x : 3.0 + ln.z;
	float y = local.y;
	vec3 col = COLOR.rgb;
	float n = texture(noise_tex, vec2(u + local.x + inst.x * 9.0, y) * 0.09).r;
	float streak = texture(noise_tex, vec2(u * 0.35 + inst.x, y * 0.03)).a;
	col *= mix(0.86, 1.05, n) * mix(1.0, 0.86, smoothstep(0.55, 0.8, streak));
	col *= mix(0.8, 1.0, smoothstep(0.0, 1.2, y));
	float rough = 0.92;
	vec3 emit = vec3(0.0);
	if (abs(ln.y) < 0.5) {
		float cols = max(1.0, floor(w / 3.1));
		vec2 cell = vec2(w / cols, 3.1);
		vec2 g = vec2((u + w * 0.5) / cell.x, y / cell.y);
		vec2 id = floor(g);
		vec2 p = (fract(g) - vec2(0.5, 0.56)) * cell;
		float aa = clamp(fwidth(u) * 0.7, 0.004, 0.4);
		float there = step(0.24, hash(id + side)) * step(id.y * cell.y + 2.6, size.y);
		float door = step(id.y, 0.5) * step(hash(vec2(id.x, side) + 4.0), 0.3);
		vec2 half_win = mix(vec2(0.5, 0.72), vec2(0.55, 1.12), door);
		p.y += door * 0.55;
		float trim = box(p, half_win + 0.12, aa) * there;
		float open = box(p, half_win, aa) * there;
		vec3 hue = mix(vec3(0.03, 0.16, 0.34), vec3(0.05, 0.22, 0.16), step(0.5, inst.y));
		hue = mix(hue, vec3(0.3, 0.12, 0.05), step(0.8, inst.y));
		float shut = step(hash(id * 1.3 + side), 0.55) * (1.0 - door);
		float wings = (box(vec2(abs(p.x) - 0.82, p.y), vec2(0.27, 0.74), aa)) * there * (1.0 - door);
		col = mix(col, COLOR.rgb * 1.08, trim);
		col = mix(col, hue * (0.8 + 0.4 * step(0.5, fract(p.y * 9.0))), max(wings, max(open * shut, open * door)));
		float glass = open * (1.0 - shut) * (1.0 - door) * step(0.03, abs(p.x));
		col = mix(col, vec3(0.03, 0.045, 0.06), glass);
		rough = mix(rough, 0.08, glass);
		emit = vec3(1.0, 0.62, 0.28) * glass * step(hash(id + 31.0 + side), inst.z) * lamp_gain;
		col *= 1.0 - 0.35 * box(p - vec2(0.0, half_win.y + 0.2), vec2(half_win.x + 0.1, 0.07), aa) * there;
	}
	ALBEDO = col;
	EMISSION = emit;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.7, 1.0 - rough);
}
