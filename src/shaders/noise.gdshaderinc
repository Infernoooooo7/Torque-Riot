// The one noise picture of both games (graphics brief, effect 6; tools/textures/bake_noise.py), read in world space at
// two scales. r, g, b = Perlin noise with 4, 6 and 3 lumps across the picture; a = Voronoi, how far the nearest border
// between two cells is. All four have the same bell curve round 0.5: a twentieth of the ground lies below 0.22.
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 surf_noise;  // swing of colour, of roughness, dirt, cracks (data/surfaces.tres; only colour on LOW)

vec4 noise_broad(vec2 m) {  // m: metres; repeats after 74
	return texture(noise_tex, m * 0.0135);
}

// Repeats after 12 m, but turned by an angle that never meets the broad one's grid, nor a wall or a road along an axis.
vec4 noise_close(vec2 m) {
	return texture(noise_tex, vec2(m.x * 0.8507 + m.y * 0.5257, m.y * 0.8507 - m.x * 0.5257) * 0.083 + 0.2);
}

// Metres on a flat sheet for any side of a thing, without a seam where the sides meet.
vec2 noise_sheet(vec3 m) {
	return vec2(m.x - 0.5 * (m.y + m.z), 0.866 * (m.y - m.z));
}

// -1 .. 1. x: darker .. lighter, y: smoother .. rougher.
vec2 noise_swing(vec4 broad, vec4 close) {
	return clamp(vec2(broad.r + close.r, broad.g + close.b) * 2.1 - 2.1, -1.0, 1.0);
}

// A picture that repeats every few metres never shows its grid if it is shifted from patch to patch (1-2 m each).
// xy, zw: the two shifts that meet here, `over`: how much of the second is seen. A shift only jumps where its picture
// isn't seen at all, so both can be read the plain way without a line where patches meet.
vec4 noise_shift(vec4 broad, vec4 close, out float over) {
	float k = broad.g * 9.0 + close.b * 3.0;
	over = smoothstep(0.35, 0.65, 1.0 - abs(fract(k * 0.5) * 2.0 - 1.0));
	const vec2 SPREAD = vec2(0.75488, 0.56984);  // multiples of it fill a square evenly
	return fract(vec4(SPREAD * 2.0 * floor(k * 0.5 + 0.5), SPREAD * (2.0 * floor(k * 0.5) + 1.0)));
}

// A net of thin cracks where the ground is worn, broken off here and there.
float noise_crack(vec4 broad, vec4 close) {
	return surf_noise.w * (1.0 - smoothstep(0.17, 0.27, close.a)) * smoothstep(0.52, 0.64, broad.g) * smoothstep(0.42, 0.55, close.r);
}
