// Ground of the open worlds: grass or earth on the flats, rock where it is steep, snow above and on
// ledges. Two scales of each picture so nothing repeats; rock is projected from the side it faces.
shader_type spatial;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ground_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 surf_detail;  // x: packed maps on
global uniform vec4 surf_relief;  // x: strength of the bumps
const float SET_FAR = 90.0;  // m: beyond, a pixel holds more than the sets show
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 ground_a : source_color = vec3(1.0);
uniform vec3 ground_b : source_color = vec3(1.0);
uniform vec3 rock_tint : source_color = vec3(1.0);
uniform float ground_gain = 1.0;
uniform float rock_gain = 1.0;
uniform vec3 snow_tint : source_color = vec3(0.86, 0.91, 1.0);
uniform float snow_line = 10000.0;  // m
uniform float snow_soft = 25.0;
uniform float big_rock = 1.0;  // under 1 the rock picture is stretched: relief for mountains kilometres away
uniform float snow_holds = 0.62;  // how level the ground must be before snow stays on it
uniform float snow_drifts = 0.0;  // how much the relief of the rock decides that
uniform float bands = 1.0;  // how strongly the rock is layered
uniform float moss = 0.0;  // how much of the steep ground is held by plants
uniform float beach = -10000.0;  // m: wet stone and sand below this height
uniform float wetness = 0.0;
varying vec3 wpos;
varying vec3 wn;

global uniform float flat_y;  // the water that mirrors (FlatMirror)

void vertex() {
	if (CAMERA_VISIBLE_LAYERS == 2048u) {  // only FlatMirror's camera, under the water: the bed is laid flat, and from below it is gone
		VERTEX.y = max(VERTEX.y, flat_y);
	}
	wpos = VERTEX;
	wn = NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	vec4 big = texture(noise_tex, wpos.xz * 0.0031);
	vec4 mid = texture(noise_tex, wpos.xz * 0.021);
	vec2 side = abs(n.x) > abs(n.z) ? wpos.zy : wpos.xy;
	vec3 rock = texture(rock_tex, side * vec2(0.055, 0.075) * big_rock).rgb * rock_tint * rock_gain;
	rock *= 0.55 + 0.9 * texture(rock_tex, side * vec2(0.011, 0.019) + 0.4).g / max(0.2, 0.45);
	float strata = texture(noise_tex, vec2(wpos.y * 0.021 + mid.r * 0.06 + big.b * 0.35, big.g * 0.2)).b;
	rock *= mix(1.0, mix(0.55, 1.3, smoothstep(0.25, 0.75, strata)), bands) * mix(0.7, 1.15, mid.b);
	vec3 ground = texture(ground_tex, wpos.xz * 0.085).rgb * (0.6 + 0.9 * texture(ground_tex, wpos.zx * 0.017).g);
	ground *= mix(ground_a, ground_b, smoothstep(0.35, 0.65, big.r * 0.6 + mid.g * 0.4)) * ground_gain;
	float steep = smoothstep(0.86, 0.68, n.y + (mid.r - 0.5) * 0.28);
	float held = moss * smoothstep(0.3, 0.62, mid.b * 0.5 + texture(noise_tex, wpos.xy * 0.06 + wpos.zz * 0.045).g * 0.5) * smoothstep(0.12, 0.45, n.y);
	steep *= 1.0 - held;
	vec3 col = mix(ground, rock, steep);
	vec3 bump = texture(rock_normal, side * vec2(0.055, 0.075) * big_rock).rgb * 2.0 - 1.0;
	float snow = smoothstep(snow_line - snow_soft, snow_line + snow_soft, wpos.y + (mid.r - 0.5) * 40.0) * smoothstep(snow_holds, snow_holds + 0.18, n.y + (mid.g - 0.5) * 0.35 + bump.y * snow_drifts);
	vec3 white = snow_tint * mix(0.86, 1.0, mid.b);
	col = mix(col, white, snow);
	col = mix(col, col * vec3(0.55, 0.5, 0.45), smoothstep(beach + 1.5, beach - 0.5, wpos.y));
	ALBEDO = col * COLOR.r * mix(1.0, 0.6, wetness * (1.0 - snow));  // COLOR: the light a carved tower's gullies get
	// The full sets, near the road only: from further off neither the bumps nor the shade between the tufts can be seen.
	float near = 1.0 - smoothstep(SET_FAR * 0.5, SET_FAR, length(VERTEX));
	vec2 set = vec2(1.0, mix(0.95, 0.85, steep));
	vec2 tuft = vec2(0.0);
	if (near > 0.0 && surf_detail.x > 0.0) {
		vec2 g = wpos.xz * 0.085;
		vec2 r = side * vec2(0.055, 0.075) * big_rock;
		vec2 own = steep > 0.5 ? textureLod(rock_orm, r, log2(max(length(fwidth(r)) * 1024.0, 1.0))).rg : textureLod(ground_orm, g, log2(max(length(fwidth(g)) * 1024.0, 1.0))).rg;
		set = mix(set, own, near * (1.0 - snow));
		tuft = (textureLod(ground_normal, g, log2(max(length(fwidth(g)) * 2048.0, 1.0))).rg * 2.0 - 1.0) * near * (1.0 - steep) * (1.0 - snow) * surf_relief.x;
	}
	ROUGHNESS = mix(set.y, 0.6, max(snow, wetness * 0.7));
	AO = set.x;
	SPECULAR = 0.3;
	vec3 t = abs(n.x) > abs(n.z) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	vec3 bent = normalize(n + (t * bump.x + vec3(0.0, 1.0, 0.0) * bump.y) * mix(0.12, 0.8, steep) * (1.0 - snow * 0.8) + vec3(tuft.x, 0.0, -tuft.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(bent, 0.0)).xyz);
}
