// Tall bamboo (Sakura Heights): jointed stems and cards of leaf sprays (assets/textures/redline/bamboo.png)
// in one mesh. UV2.x = 1 on the leaves; UV.y of a stem = m above its foot.
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
#include "res://src/shaders/leaf.gdshaderinc"
uniform sampler2D leaves : source_color, filter_linear_mipmap;
uniform vec3 stem_low : source_color = vec3(0.42, 0.44, 0.19);
uniform vec3 stem_high : source_color = vec3(0.24, 0.40, 0.13);
uniform float joint_every = 0.42;  // m
uniform float gain = 1.0;
varying float leaf;
varying float high;  // m above the foot
varying float own;  // 0..1, this stem's own shade
varying float broad;  // how much of its face a card turns to the eye

void vertex() {
	leaf = UV2.x;
	high = VERTEX.y;
	vec3 foot = MODEL_MATRIX[3].xyz;
	own = fract(sin(dot(foot.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float sway = high * high * 0.0011;
	VERTEX.xz += vec2(sin(TIME * 0.9 + foot.x * 0.13), cos(TIME * 0.7 + foot.z * 0.13)) * sway;
	VERTEX.y += leaf * sin(TIME * 2.3 + foot.x + high) * 0.05 * UV.x;
	vec3 face = normalize(mat3(MODEL_MATRIX) * NORMAL);
	broad = mix(1.0, abs(dot(face, normalize((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD))), leaf);
	NORMAL = mix(NORMAL, normalize(vec3(VERTEX.x * 0.3, 1.0, VERTEX.z * 0.3)), leaf * 0.7);
}

void fragment() {
	float dim = mix(0.4, 1.0, smoothstep(0.0, 10.0, high));  // little sky reaches the foot of a grove
	vec3 col;
	if (leaf > 0.5) {
		vec4 c = texture(leaves, UV);
		ALPHA = c.a * smoothstep(0.1, 0.3, broad);
		col = c.rgb * mix(0.8, 1.15, own);
		BACKLIGHT = through_leaf(col, 0.45, smoothstep(0.1, 0.4, c.g), VIEW, VIEW_MATRIX) * dim;
		ROUGHNESS = 0.45;
		SPECULAR = 0.25;
	} else {
		ALPHA = 1.0;
		float j = high / (joint_every * mix(0.85, 1.2, own));
		float at = abs(fract(j) - 0.5) * 2.0;  // 1 on a joint
		float px = fwidth(j) * 2.0;
		float ring = smoothstep(0.90 - px, 0.95, at) * clamp(1.0 - px * 2.0, 0.0, 1.0);
		float line = smoothstep(0.975 - px, 0.99, at) * clamp(1.0 - px * 2.0, 0.0, 1.0);
		col = mix(stem_low, stem_high, smoothstep(0.0, 9.0, high + own * 3.0)) * mix(0.75, 1.15, own);
		col = mix(col, vec3(0.62, 0.63, 0.50), ring * 0.5);
		col *= 1.0 - 0.65 * line;
		ROUGHNESS = 0.42;
		SPECULAR = 0.4;
	}
	ALPHA_SCISSOR_THRESHOLD = 0.4;
	ALBEDO = col * dim * gain;
	AO = dim;
	AO_LIGHT_AFFECT = 0.5;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}
