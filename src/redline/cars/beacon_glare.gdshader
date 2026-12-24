shader_type spatial;
// What a patrol car's lamps do to the air and the road: a glare that faces the eye, a pool of light below.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
#include "res://src/redline/cars/beacon_flash.gdshaderinc"

const float GLARE_M = 1.5;
instance uniform float height = 1.3;

varying flat vec3 v_light;
varying flat float v_road;

void vertex() {
	v_road = UV2.y;
	float f = beacon(UV2.x);
	v_light = beacon_color(UV2.x) * f;
	if (UV2.y < 0.5) {
		vec4 mid = MODELVIEW_MATRIX * vec4(VERTEX.x, height, 0.0, 1.0);
		float far = clamp(-mid.z / 90.0, 0.0, 1.0);  // seen from far away it stays a point of light
		mid.xy += UV * GLARE_M * mix(1.0, 2.6, far) * step(0.01, f);
		mid.z += 0.25;
		POSITION = PROJECTION_MATRIX * mid;
	} else {
		VERTEX.y = 0.05;
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX * vec3(step(0.01, f), 1.0, 1.0), 1.0);
	}
}

void fragment() {
	float r = length(UV);
	float soft = max(0.0, 1.0 - r);
	float card = soft * soft * 0.35 + pow(soft, 9.0) * 2.2 + max(0.0, 1.0 - abs(UV.y) * 26.0) * soft * soft * 0.6;
	float pool = soft * soft * 0.3;
	ALBEDO = v_light * mix(card, pool, v_road);
}
