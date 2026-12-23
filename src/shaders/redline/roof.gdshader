// Clay roofs: rows of half-round tiles down the slope, each its own shade, with moss and a pale ridge.
// UV = (m along the eaves, m up the slope), COLOR = clay, INSTANCE colour multiplies it.
shader_type spatial;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
const vec2 TILE = vec2(0.26, 0.42);  // m
varying vec3 along;  // the eaves, in view space
varying vec2 at;

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	bool gable = UV2.x > 0.5;  // the short, steep ends
	at = vec2((gable ? VERTEX.z * size.z : VERTEX.x * size.x), VERTEX.y * length(vec2(size.y, gable ? size.x * 0.08 : size.z * 0.5)));
	along = (MODELVIEW_MATRIX * vec4(gable ? vec3(0.0, 0.0, 1.0 / size.z) : vec3(1.0 / size.x, 0.0, 0.0), 0.0)).xyz;
}

void fragment() {
	vec2 g = at / TILE;
	vec2 f = fract(g);
	float aa = max(fwidth(g.x), fwidth(g.y));
	float close = 1.0 - smoothstep(0.35, 0.9, aa);
	float shade = fract(sin(dot(floor(g), vec2(12.9898, 78.233))) * 43758.5453);
	float n = texture(noise_tex, at * 0.08).r;
	float fine = texture(noise_tex, at * 0.5).a;
	vec3 col = COLOR.rgb * mix(0.92, mix(0.62, 1.4, shade), close) * mix(0.7, 1.2, n);
	float hump = cos((f.x - 0.5) * 3.14159);
	col *= mix(0.8, mix(0.42, 1.12, hump) * mix(0.55, 1.0, smoothstep(0.0, 0.16, f.y)), close);
	col = mix(col, vec3(0.16, 0.17, 0.08), 0.45 * smoothstep(0.55, 0.75, fine) * smoothstep(0.5, 0.7, n));
	NORMAL = normalize(NORMAL + along * (f.x - 0.5) * 1.5 * close);
	ALBEDO = col;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
