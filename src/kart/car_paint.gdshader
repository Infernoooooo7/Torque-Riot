shader_type spatial;
// Paint of the cars built for RIOT, in every finish the garage sells: the colour over the model's own shade (COLOR,
// tools/models/bake_shade.gd), metal flakes that show up close, or the scrap kart's rusty panels, a clear coat, and
// the sky's light along the edges. No UVs: pictures are laid on from the side a panel faces.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;
#include "res://src/shaders/edge.gdshaderinc"
#include "res://src/shaders/relief.gdshaderinc"
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat

uniform vec3 paint : source_color = vec3(0.55, 0.5, 0.45);
uniform float metallic : hint_range(0.0, 1.0) = 0.55;
uniform float roughness : hint_range(0.0, 1.0) = 0.28;
uniform float coat : hint_range(0.0, 1.0) = 0.8;
uniform float coat_rough : hint_range(0.0, 1.0) = 0.15;
uniform float flake : hint_range(0.0, 1.0) = 0.0;
uniform sampler2D flakes : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;  // peel and wave of the lacquer (tools/textures/car_sets.py)
uniform sampler2D paint_orm : hint_default_black, filter_linear_mipmap, repeat_enable;  // g: the film on it, r: shade in the dust
uniform bool panels = false;
uniform sampler2D panel_color : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D panel_bumps : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D panel_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec3 flash = vec3(0.0);  // light of a boost or a shield, fading (EdgeFlash)

const float FLAKE_TILE = 5.0;  // per metre
const float FLAKE_FAR = 9.0;  // m: they have melted into the paint by then
const float PANEL_TILE = 1.5;
const float PEEL_STORED = 0.4;  // as in REDLINE's paint

varying vec3 at;
varying vec3 side;

void vertex() {
	at = VERTEX;
	side = NORMAL;
}

void fragment() {
	vec3 n = normalize(side);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 col = paint * COLOR.rgb;
	float rough = roughness;
	vec3 lean = vec3(0.0);
	if (panels) {
		vec3 p = at * PANEL_TILE;
		vec3 dx = dFdx(p);
		vec3 dy = dFdy(p);
		vec3 own = vec3(0.0);
		float r = 0.0;
		if (w.x > 0.05) {
			own += textureGrad(panel_color, p.zy, dx.zy, dy.zy).rgb * w.x;
			r += textureGrad(panel_orm, p.zy, dx.zy, dy.zy).g * w.x;
			lean.zy += (textureGrad(panel_bumps, p.zy, dx.zy, dy.zy).rg * 2.0 - 1.0) * w.x;
		}
		if (w.y > 0.05) {
			own += textureGrad(panel_color, p.xz, dx.xz, dy.xz).rgb * w.y;
			r += textureGrad(panel_orm, p.xz, dx.xz, dy.xz).g * w.y;
			lean.xz += (textureGrad(panel_bumps, p.xz, dx.xz, dy.xz).rg * 2.0 - 1.0) * vec2(1.0, -1.0) * w.y;
		}
		if (w.z > 0.05) {
			own += textureGrad(panel_color, p.xy, dx.xy, dy.xy).rgb * w.z;
			r += textureGrad(panel_orm, p.xy, dx.xy, dy.xy).g * w.z;
			lean.xy += (textureGrad(panel_bumps, p.xy, dx.xy, dy.xy).rg * 2.0 - 1.0) * w.z;
		}
		float all = dot(w, step(vec3(0.05), w));
		col *= own / all;
		rough *= r / all;
	}
	float near = flake * (1.0 - smoothstep(FLAKE_FAR * 0.5, FLAKE_FAR, length(VERTEX)));
	if (near > 0.0) {
		vec2 uv = (abs(n.x) > max(abs(n.y), abs(n.z)) ? at.zy : (abs(n.y) > abs(n.z) ? at.xz : at.xy)) * FLAKE_TILE;
		vec2 d = (texture(flakes, uv).rg * 2.0 - 1.0) * near;
		lean += abs(n.x) > max(abs(n.y), abs(n.z)) ? d.xyx * vec3(0.0, 1.0, 1.0) : (abs(n.y) > abs(n.z) ? vec3(d.x, 0.0, d.y) : vec3(d, 0.0));
	}
	bool on_side = abs(n.x) > max(abs(n.y), abs(n.z));
	bool on_top = !on_side && abs(n.y) > abs(n.z);
	vec2 coat_uv = (on_side ? at.zy : (on_top ? at.xz : at.xy)) * max(surf_detail.z, 0.1);
	vec2 ux = dFdx(coat_uv);
	vec2 uy = dFdy(coat_uv);
	float film = 0.0;
	if (surf_detail.y > 0.0) {
		film = textureGrad(paint_orm, coat_uv, ux, uy).g * surf_detail.y;
	}
	if (surf_relief.w > 0.0) {
		vec2 l = (textureGrad(paint_normal, coat_uv, ux, uy).rg * 2.0 - 1.0) * PEEL_STORED * surf_relief.w;
		lean += on_side ? vec3(0.0, l.y, l.x) : (on_top ? vec3(l.x, 0.0, -l.y) : vec3(l, 0.0));
	}
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n + lean, 0.0)).xyz);
	ALBEDO = col;
	METALLIC = metallic;
	ROUGHNESS = rough;
	CLEARCOAT = coat;
	CLEARCOAT_ROUGHNESS = max(coat_rough, mix(coat_rough, surf_detail.w, film));
	float facing = dot(NORMAL, VIEW);
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float ao = min(COLOR.r, min(COLOR.g, COLOR.b)) * smoothstep(-0.2, 0.0, facing);
	EMISSION = (edge_of_sky(facing, up, col) + edge_of_flash(facing, flash)) * ao;
}
