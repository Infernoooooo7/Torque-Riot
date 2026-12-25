// Mist and haze without ray marching (graphics brief, effect 9): soft sheets that drift, in the colour of the haze.
#include "res://src/shaders/noise.gdshaderinc"
global uniform vec4 mist_air;  // the haze's colour now, weather and all (Mist.live); a: how much mist there is
uniform vec3 to_sun = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_tint : source_color = vec3(0.0);  // times how strongly the mist lights up towards the sun
uniform vec3 lamp_light : source_color = vec3(0.0);  // what lamps give it at night
uniform float drift = 1.3;  // m/s
uniform float grain = 46.0;  // m until the picture repeats
uniform vec2 near_clear = vec2(16.0, 46.0);  // m from the eye: none .. all of it

// -1 .. 1, two sheets of cloud sliding over each other. m: metres.
float mist_body(vec2 m) {
	vec2 p = m / grain;
	float t = TIME * drift / grain;
	return (texture(noise_tex, p + vec2(t, 0.0)).b * 0.6 + texture(noise_tex, p * 2.3 - vec2(t * 0.8, t * 0.3)).r * 0.4) * 3.6 - 1.8;
}

// v: from the eye to the mist, m, in the eye's own directions.
vec3 mist_light(vec3 v, mat4 to_world) {
	float at_sun = max(dot(normalize(mat3(to_world) * v), to_sun), 0.0);
	at_sun *= at_sun;
	return mist_air.rgb + lamp_light + sun_tint * at_sun * at_sun * at_sun;
}
