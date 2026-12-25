// Normal maps for everything whose picture is laid by position, not by the mesh's own tangents (graphics brief,
// effect 3). The pictures are the OpenGL kind: red leans along +u, green up the picture, which is -v.
global uniform vec4 surf_relief;  // strength (0: none), of the fine layer, m where that is gone, of the lacquer's peel

const float FINE_TILE = 4.37;  // the fine layer is the same picture, this much smaller

// Ground laid by world x and z. `shift`: which part of the picture lies here (noise_shift), `there` = VERTEX (view
// space). Returns the lean along +u and up the picture.
vec2 ground_lean(sampler2D map, vec2 uv, vec2 shift, vec3 there) {
	vec2 lean = vec2(0.0);
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	if (surf_relief.x > 0.0) {
		lean = (textureGrad(map, uv + shift, dx, dy).rg * 2.0 - 1.0) * surf_relief.x;
		float near = surf_relief.y * (1.0 - smoothstep(surf_relief.z * 0.4, surf_relief.z, length(there)));
		if (near > 0.0) {
			lean += (textureGrad(map, uv * FINE_TILE + 0.37, dx * FINE_TILE, dy * FINE_TILE).rg * 2.0 - 1.0) * near;
		}
	}
	return lean;
}

// `n` (view space) leaned by a picture laid along world x and z.
vec3 ground_normal(vec3 n, vec2 lean, mat4 view) {
	return normalize(n + (view * vec4(lean.x, 0.0, -lean.y, 0.0)).xyz);
}

// `n` (view space) leaned by a picture laid by `uv` on a mesh without tangents: its directions come from how uv
// runs over the screen.
vec3 uv_normal(vec3 n, vec2 lean, vec3 there, vec2 uv) {
	vec3 px = dFdx(there);
	vec3 py = dFdy(there);
	vec2 ux = dFdx(uv);
	vec2 uy = dFdy(uv);
	float turn = ux.x * uy.y - uy.x * ux.y;
	vec3 u = (px * uy.y - py * ux.y) * sign(turn);
	vec3 v = (py * ux.x - px * uy.x) * sign(turn);
	return normalize(n + u / max(length(u), 1e-6) * lean.x - v / max(length(v), 1e-6) * lean.y);
}
