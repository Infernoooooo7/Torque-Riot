shader_type spatial;
// Skyscraper facade at night: a grid of windows, about a third lit (warm or cool), the rest dark glass;
// world-space so every tower in the MultiMesh differs. `power` dims the city (power-cut shift).

uniform vec3 wall : source_color = vec3(0.04, 0.045, 0.06);
uniform vec3 warm : source_color = vec3(1.0, 0.78, 0.45);
uniform vec3 cool : source_color = vec3(0.55, 0.75, 1.0);
uniform float power = 1.0;
uniform vec2 cell = vec2(1.7, 2.6);  // m per window horizontally, per floor vertically

varying vec3 wp;
varying vec3 wn;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453); }
void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float u = abs(wn.x) > abs(wn.z) ? wp.z : wp.x;
	vec2 g = vec2(u / cell.x, wp.y / cell.y);
	vec2 id = floor(g);
	vec2 f = fract(g);
	float frame = step(0.15, f.x) * step(f.x, 0.85) * step(0.2, f.y) * step(f.y, 0.8);
	float r = h(id + floor(wp.xz / 40.0));
	float lit = step(0.66, r) * frame * (abs(wn.y) < 0.5 ? 1.0 : 0.0);
	vec3 lamp = mix(warm, cool, step(0.85, r));
	ALBEDO = wall + vec3(0.02, 0.025, 0.04) * frame;
	ROUGHNESS = mix(0.8, 0.15, frame);
	METALLIC = 0.4 * frame;
	EMISSION = lamp * lit * 1.8 * power;
}
