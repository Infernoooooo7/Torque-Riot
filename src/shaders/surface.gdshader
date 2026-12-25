// Stone, concrete, earth, snow and painted steel (ThemeKit.pbr, HarborDressing): a scanned texture laid on from
// three sides, no UVs needed. AO, roughness and metal come packed in one picture (tools/textures/pack_orm.py).
// A side that hardly faces the eye's pixel isn't read at all, so flat ground and boxes cost a third.
shader_type spatial;
render_mode cull_back;
#include "res://src/shaders/relief.gdshaderinc"
uniform sampler2D albedo_tex : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 1.0;  // times the picture's
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
uniform float specular : hint_range(0.0, 1.0) = 0.3;
uniform float bump : hint_range(0.0, 1.0) = 1.0;  // times data/surfaces.tres
uniform float uv_scale = 0.5;  // tiles per metre
uniform bool in_world = true;  // false: the texture moves with the thing
uniform bool shade = false;  // vertex colours darken it (BakedAO)
uniform float cracked : hint_range(0.0, 1.0) = 0.0;  // how much of the cracks this stuff shows
uniform float dirty : hint_range(0.0, 1.0) = 1.0;  // and of the dirt that splashes up its foot
const vec3 DIRT = vec3(0.6, 0.53, 0.45);  // what it leaves of the colour
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
#include "res://src/shaders/noise.gdshaderinc"

varying vec3 at;
varying vec3 side;

void vertex() {
	at = (in_world ? (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz : VERTEX) * uv_scale;
	side = normalize(in_world ? mat3(MODEL_MATRIX) * NORMAL : NORMAL);
}

void look(vec2 uv, vec2 dx, vec2 dy, float w, bool maps, inout vec3 col, inout vec2 lean, inout vec3 orm) {
	col += textureGrad(albedo_tex, uv, dx, dy).rgb * w;
	if (surf_relief.x > 0.0) {
		lean = (textureGrad(normal_tex, uv, dx, dy).rg * 2.0 - 1.0) * w * surf_relief.x;
	}
	if (maps) {
		orm += textureGrad(orm_tex, uv, dx, dy).rgb * w;
	}
}

void fragment() {
	vec3 n = normalize(side);
	vec3 w = pow(abs(n), vec3(6.0));
	w /= w.x + w.y + w.z;
	w *= step(vec3(0.04), w);
	w /= w.x + w.y + w.z;
	vec3 dx = dFdx(at);
	vec3 dy = dFdy(at);
	bool maps = surf_detail.x > 0.5;
	vec3 col = vec3(0.0);
	vec3 orm = maps ? vec3(0.0) : vec3(1.0, 0.85, 0.5);
	vec2 a = vec2(0.0);
	vec2 b = vec2(0.0);
	vec2 c = vec2(0.0);
	if (w.x > 0.0) {
		look(at.zy, dx.zy, dy.zy, w.x, maps, col, a, orm);
	}
	if (w.y > 0.0) {
		look(at.xz, dx.xz, dy.xz, w.y, maps, col, b, orm);
	}
	if (w.z > 0.0) {
		look(at.xy, dx.xy, dy.xy, w.z, maps, col, c, orm);
	}
	// u and v run along the world's axes on each side; on the ground the picture's up is north (-z)
	vec3 tilted = normalize(n + (vec3(0.0, a.y, a.x) + vec3(b.x, 0.0, -b.y) + vec3(c.x, c.y, 0.0)) * bump);
	NORMAL = normalize((VIEW_MATRIX * vec4(in_world ? tilted : mat3(MODEL_MATRIX) * tilted, 0.0)).xyz);
	float rough = orm.g * roughness;
	if (surf_noise.y > 0.0) {
		vec3 m = at / uv_scale;
		vec2 sheet = noise_sheet(m);
		vec4 broad = noise_broad(sheet);
		vec4 close = noise_close(sheet);
		vec2 swing = noise_swing(broad, close);
		col *= (1.0 + surf_noise.x * swing.x) * (1.0 - cracked * 0.6 * noise_crack(broad, close));
		float splashed = in_world ? smoothstep(1.0, 0.0, m.y + (close.b - 0.5) * 1.3) * (1.0 - w.y) * dirty * surf_noise.z : 0.0;
		col *= mix(vec3(1.0), DIRT, splashed);
		rough += surf_noise.y * 0.5 * swing.y + splashed * 0.15;
	}
	ALBEDO = col * tint * (shade ? COLOR.rgb : vec3(1.0));
	ROUGHNESS = clamp(rough, 0.05, 1.0);
	METALLIC = orm.b * metallic;
	AO = orm.r;
	SPECULAR = specular;
}
