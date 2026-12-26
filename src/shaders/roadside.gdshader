// The solid things beside the road (Roadside): one set of pictures for the whole kit, the instance colour tints.
// They shrink away with distance instead of fading: nothing see-through, nothing dithered, no pixel drawn twice.
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D orm_tex : hint_default_white, filter_linear_mipmap;  // occlusion, roughness, metal
uniform float snow : hint_range(0.0, 1.0) = 0.0;
uniform float snow_line = 10000.0;  // m: above it there is snow on everything
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float shine : hint_range(0.0, 1.0) = 0.0;
uniform float foot_dark : hint_range(0.0, 1.0) = 0.5;  // the light left where it meets the ground
global uniform float prop_reach;  // GraphicsPreset.prop_reach
global uniform vec4 surf_relief;  // x: strength of normal maps, 0 on LOW
global uniform vec4 surf_detail;  // x: packed maps on
varying float high;  // m above its own foot
varying float snowy;

void vertex() {
	float reach = INSTANCE_CUSTOM.a * prop_reach;
	VERTEX *= 1.0 - smoothstep(reach * 0.75, max(reach, 0.01), distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD));
	snowy = max(snow, 0.9 * smoothstep(snow_line - 7.0, snow_line + 5.0, MODEL_MATRIX[3].y));
	high = VERTEX.y * length(MODEL_MATRIX[1].xyz);
}

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb * COLOR.rgb;
	vec3 orm = vec3(1.0, 0.85, 0.0);
	if (surf_detail.x > 0.5) {
		orm = texture(orm_tex, UV).rgb;
	}
	if (surf_relief.x > 0.0) {
		NORMAL_MAP = texture(normal_tex, UV).rgb;
		NORMAL_MAP_DEPTH = surf_relief.x;
	}
	float up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y;
	float white = snowy * smoothstep(0.35, 0.75, up + (orm.r - 0.7) * 0.5);
	col = mix(col * mix(1.0, 0.62, wetness * (1.0 - orm.b)), vec3(0.86, 0.91, 1.0), white);
	float foot = mix(foot_dark, 1.0, smoothstep(0.0, 0.32, high));
	ALBEDO = col * foot;
	EMISSION = col * shine;
	AO = orm.r * foot;
	AO_LIGHT_AFFECT = 0.25;
	ROUGHNESS = mix(orm.g, 0.9, white) * mix(1.0, 0.45, wetness);
	METALLIC = orm.b * (1.0 - white);
	SPECULAR = 0.4;
}
