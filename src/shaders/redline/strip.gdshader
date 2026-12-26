// Everything swept along a circuit (RedlineStrip): barriers, rails, tunnel walls, bridge decks.
// COLOR.rgb tint, COLOR.a = concrete texture amount (0 = smooth metal), UV2.y = glow, below 0 = laid stone.
shader_type spatial;
render_mode cull_back;
#include "light.gdshaderinc"
#include "res://src/shaders/lit.gdshaderinc"
#include "res://src/shaders/relief.gdshaderinc"
#include "res://src/shaders/noise.gdshaderinc"
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_orm : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float stone_gain = 2.4;
uniform float tex_gain = 1.6;
uniform float wetness = 0.0;
uniform float lamp_gain = 1.0;
uniform float glow_gain = 1.0;
global uniform vec4 road_dirt;  // colour of the dust here, how much
global uniform vec4 surf_detail;  // x: packed maps on
global uniform vec4 shade_open;  // x: how much baked shade counts (data/shade.tres)
const float RELIEF_FAR = 45.0;  // m: beyond, a pixel holds more than the relief shows
const float FOOT = 0.45;  // of its light a wall loses where it meets the ground

void fragment() {
	vec2 uv = UV * 0.32;
	vec3 pic = texture(albedo_tex, uv).rgb;
	vec3 t = min(mix(vec3(dot(pic, vec3(0.33))), pic, 0.45) * tex_gain, vec3(1.25));
	vec4 noise = noise_close(UV);
	float grime = clamp(noise.r * 0.7 + noise.b * 0.5, 0.0, 1.0);
	vec3 col = COLOR.rgb * mix(vec3(1.0), t * mix(0.72, 1.12, grime), COLOR.a);
	// Steel in the weather: dulled in patches, dust along the bottom of each beam, a lapped joint with a rust
	// run every four metres.
	float steel = (1.0 - COLOR.a) * (1.0 - min(UV2.y, 1.0));
	float aa = fwidth(UV.x) * 0.75;
	float at = abs(mod(UV.x, 4.0) - 2.0);
	float lap_joint = (1.0 - smoothstep(0.02, 0.035 + aa, at)) * (1.0 - smoothstep(0.1, 0.5, aa));
	float run = (1.0 - smoothstep(0.0, 0.3 + aa, at)) * smoothstep(0.35, 0.6, grime);
	vec3 weather = vec3(mix(0.55, 1.02, smoothstep(0.15, 0.75, grime))) * mix(0.86, 1.06, t.g);
	weather = mix(weather, weather * vec3(0.72, 0.5, 0.36), run * 0.6);
	col *= mix(vec3(1.0), weather * (1.0 - lap_joint * 0.6), steel);
	vec3 set = vec3(1.0, 0.86, 0.0);  // occlusion, roughness, metal
	float cap = 0.0;
	vec2 dx = dFdx(uv);
	vec2 dy = dFdy(uv);
	const vec2 STONE = vec2(0.42, 0.5);
	if (UV2.y < -0.5) {  // a park wall: courses of stone under a coping of slabs
		cap = step(0.8, UV.y) * step(UV.y, 1.62);
		vec3 laid = textureGrad(stone_tex, UV * STONE, dx * STONE / 0.32, dy * STONE / 0.32).rgb * stone_gain;
		float gapw = fwidth(UV.x);
		float slab = abs(mod(UV.x, 1.3) - 0.65);
		float seam = smoothstep(0.62 - gapw, 0.645, slab) * (1.0 - smoothstep(0.15, 0.5, gapw));
		float which = fract(sin(floor(UV.x / 1.3) * 12.9898) * 43758.5);
		vec3 top = t * mix(0.85, 1.1, which) * (1.0 - seam * 0.6);
		col = COLOR.rgb * mix(laid, top, cap) * mix(0.75, 1.1, grime);
	}
	bool laid_stone = UV2.y < -0.5 && cap < 0.5;
	if (surf_detail.x * COLOR.a > 0.0) {
		set = laid_stone ? textureGrad(stone_orm, UV * STONE, dx * STONE / 0.32, dy * STONE / 0.32).rgb : textureGrad(orm_tex, uv, dx, dy).rgb;
		set.r = mix(1.0, set.r, COLOR.a);
	}
	vec2 lean = vec2(0.0);
	float seen = surf_relief.x * COLOR.a * (1.0 - smoothstep(RELIEF_FAR * 0.5, RELIEF_FAR, length(VERTEX)));
	if (seen > 0.0) {
		lean = ((laid_stone ? textureGrad(stone_normal, UV * STONE, dx * STONE / 0.32, dy * STONE / 0.32).rg : textureGrad(normal_tex, uv, dx, dy).rg) * 2.0 - 1.0) * seen;
	}
	NORMAL = uv_normal(NORMAL, lean, VERTEX, uv);
	vec4 l = light_here(UV.x, UV2.x);
	float glow = max(UV2.y, 0.0);
	float crack = surf_noise.w * COLOR.a * (1.0 - smoothstep(0.17, 0.27, noise.a)) * smoothstep(0.5, 0.62, noise.g) * step(-0.5, UV2.y);
	col *= (1.0 + surf_noise.x * (noise.r * 2.0 - 1.0) * COLOR.a) * (1.0 - 0.6 * crack);
	float splashed = surf_noise.z * road_dirt.a * smoothstep(0.55, 0.0, UV.y + (noise.b - 0.5) * 0.9);
	col = mix(col, road_dirt.rgb, splashed * (1.0 - min(glow, 1.0)));
	col *= 1.0 - FOOT * shade_open.x * exp(-3.5 * max(UV.y, 0.0));
	ALBEDO = col * mix(0.12, 1.0, l.a) * (1.0 - min(glow, 1.0) * 0.8);
	EMISSION = lit_by(col, l.rgb * lamp_gain) + COLOR.rgb * glow * glow_gain;
	ROUGHNESS = clamp(mix(0.34 + 0.2 * steel, set.g, COLOR.a) + surf_noise.y * (noise.g - 0.5) * 1.5 + splashed * 0.2, 0.2, 1.0) * mix(1.0, 0.6, wetness);
	METALLIC = (1.0 - COLOR.a) * 0.55;
	SPECULAR = 0.5 * l.a * set.r;
	AO = l.a * set.r;
}
