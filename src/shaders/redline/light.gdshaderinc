// The light baked along the lap (RoadLight): rgb lamp and neon light, a = open sky.
uniform sampler2D road_light : hint_default_white, filter_linear, repeat_enable;
uniform float lap = 3000.0;

vec4 light_here(float s, float v) {
	return texture(road_light, vec2(s / lap, clamp(v, 0.04, 0.96)));
}
