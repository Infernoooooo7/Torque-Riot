shader_type spatial;
// The bar on the roof: a red half, a dark middle, a blue half; clear plastic over bright lamps.
render_mode cull_back, specular_schlick_ggx;
#include "res://src/redline/cars/beacon_flash.gdshaderinc"

varying float v_x;
varying float v_flash;

void vertex() {
	v_x = VERTEX.x;
	v_flash = beacon(sign(VERTEX.x));
}

void fragment() {
	float side = sign(v_x);
	float lens = smoothstep(0.1, 0.11, abs(v_x));
	float ribs = 0.75 + 0.25 * step(0.5, fract(abs(v_x) * 14.0));
	vec3 c = beacon_color(side);
	ALBEDO = mix(vec3(0.02), c * 0.35, lens);
	ROUGHNESS = 0.15;
	EMISSION = lens * ribs * (c * 0.25 + (c + 0.12) * v_flash * 7.0);
}
