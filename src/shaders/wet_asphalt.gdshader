// Wet asphalt (ART_DIRECTION.md): world-space PBR asphalt that darkens and turns glossy with
// `wetness`, standing puddles from a noise mask, and animated raindrop ripples inside puddles.
// Mobile-renderer friendly: 6 texture samples, no screen-space reads.
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap, repeat_enable;  // AO, roughness, metal
global uniform vec4 surf_road;  // dry asphalt from .. to, wet film, puddle (data/surfaces.tres)
global uniform vec4 surf_detail;  // packed maps on, smudges, smudge scale, roughest clear coat
uniform sampler2D puddle_noise : hint_default_black, filter_linear_mipmap, repeat_enable;
uniform sampler2D ripple_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float uv_scale = 0.25;
uniform float puddle_scale = 0.035;
uniform float wetness : hint_range(0.0, 1.0) = 0.35;
uniform float ripple_speed = 0.35;
uniform float ripple_strength : hint_range(0.0, 1.0) = 0.6;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz * uv_scale;
	vec3 base = texture(albedo_tex, uv).rgb;
	vec3 orm = surf_detail.x > 0.5 ? texture(orm_tex, uv).rgb : vec3(1.0, 0.78, 0.0);
	float rough = mix(surf_road.x, surf_road.y, smoothstep(0.6, 0.9, orm.g));
	float n = texture(puddle_noise, world_pos.xz * puddle_scale).r;
	// More water -> lower threshold -> bigger puddles.
	float thr = mix(0.78, 0.45, wetness);
	float puddle = smoothstep(thr, thr + 0.12, n) * step(0.05, wetness);
	float damp = clamp(wetness * 0.75 + puddle, 0.0, 1.0);
	ALBEDO = base * mix(1.0, 0.42, damp);
	ROUGHNESS = mix(mix(rough, surf_road.z, wetness), surf_road.w, puddle);
	SPECULAR = mix(0.5, 0.85, damp);
	METALLIC = 0.0;
	AO = orm.r;
	vec3 surf = texture(normal_tex, uv).rgb;
	vec3 rip = texture(ripple_normal, world_pos.xz * 0.9 + vec2(TIME * ripple_speed, TIME * ripple_speed * 0.7)).rgb;
	vec3 rip2 = texture(ripple_normal, world_pos.xz * 1.3 - vec2(TIME * ripple_speed * 0.8, -TIME * ripple_speed * 0.5)).rgb;
	vec3 ripples = normalize(rip + rip2 - 1.0) * 0.5 + 0.5;
	// Puddles are flat water: surface detail fades, ripples appear (stronger when it rains).
	NORMAL_MAP = mix(surf, mix(vec3(0.5, 0.5, 1.0), ripples, ripple_strength * wetness), smoothstep(0.0, 0.4, puddle));
	// Water fills the grain: weaker surface bumps where it's wet (no sparkly rims).
	NORMAL_MAP_DEPTH = mix(1.0, 0.35, damp);
}
