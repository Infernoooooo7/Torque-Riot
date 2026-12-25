// Rim light (graphics brief, effect 8; data/edge_light.tres, EdgeLight): light where a thing turns away from the eye.
global uniform vec4 edge_sky;  // the sky's light there (rgb, linear, with its strength), power
global uniform vec4 edge_lamp;  // pickups: strength, power; flash of a boost or a shield: power, 0

float edge_at(float facing, float power) {
	return pow(1.0 - clamp(facing, 0.0, 1.0), power);
}

// What the sky adds to a car. `up`: height of the panel's normal in the world, no sky below the sills; `skin`: its own
// colour, for a white car's edges are as bright as the sky already.
vec3 edge_of_sky(float facing, float up, vec3 skin) {
	float own = max(skin.r, max(skin.g, skin.b));
	return edge_sky.rgb * edge_at(facing, edge_sky.w) * smoothstep(-0.45, 0.35, up) * (1.0 - 0.85 * clamp(own, 0.0, 1.0));
}

// `flash`: its colour with what is left of its strength
vec3 edge_of_flash(float facing, vec3 flash) {
	return flash * edge_at(facing, edge_lamp.z);
}
