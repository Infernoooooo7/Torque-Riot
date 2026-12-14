// Race road (0.12.0): world-space PBR asphalt (same maps as the harbor yard) with painted track
// markings from the ribbon's UV (x across 0..1, y = metres from the start line): white edge lines,
// a dashed centre line, a chequered start/finish band, and a darker rubbered-in racing line.
// `wetness` darkens it and lowers roughness (rain shifts). Mobile friendly: 3 texture samples.
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.25;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float road_width = 14.0;  // m, to keep painted lines a fixed width in metres
uniform float lap_length = 760.0;
uniform float edge_line = 0.25;  // m
uniform float edge_inset = 0.35;  // m from the road edge
uniform float dash = 3.0;  // m dash, same gap
uniform float start_band = 2.0;  // m of chequers at s = 0
uniform float rubber = 0.25;  // how much darker the racing line is

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * uv_scale;
	vec3 base = texture(albedo_tex, uv).rgb;
	float rough = texture(rough_tex, uv).g;
	float across = UV.x * road_width;  // m from the left edge
	float s = UV.y;
	float from_edge = min(across, road_width - across);
	float paint = step(edge_inset, from_edge) * step(from_edge, edge_inset + edge_line);
	float centre = step(abs(across - road_width * 0.5), edge_line * 0.5) * step(0.5, fract(s / (dash * 2.0)));
	paint = max(paint, centre * 0.85);
	float rubbered = 1.0 - rubber * smoothstep(road_width * 0.32, 0.0, abs(across - road_width * 0.5));
	vec3 col = base * rubbered;
	col = mix(col, vec3(0.92), paint);
	// Chequered start/finish band (both ends of the ribbon meet at s = 0 / lap_length).
	float sb = min(s, lap_length - s);
	if (sb < start_band) {
		float c = mod(floor(across / 1.0) + floor(s / 1.0), 2.0);
		col = mix(vec3(0.05), vec3(0.95), c);
		paint = 1.0;
	}
	float damp = clamp(wetness, 0.0, 1.0);
	ALBEDO = col * mix(1.0, 0.5, damp * (1.0 - paint * 0.5));
	ROUGHNESS = mix(mix(rough, 0.55, paint), 0.18, damp);
	SPECULAR = mix(0.5, 0.8, damp);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.4, max(damp, paint));
}
