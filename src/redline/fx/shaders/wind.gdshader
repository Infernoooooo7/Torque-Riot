shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
// Air streaming past the lens: thin lines that stand still in the world while the camera flies through
// them (`travel` = metres flown). In the rain the same lines are the drops.

uniform float travel = 0.0;
uniform float stretch = 1.0; // m a line is smeared over
uniform float alpha = 0.0;
uniform float rain = 0.0;
uniform vec3 box = vec3(9.0, 4.5, 46.0);
varying float v_a;

void vertex() {
	vec4 s = INSTANCE_CUSTOM;
	vec3 p = vec3((s.x - 0.5) * 2.0 * box.x, (s.y - 0.42) * 2.0 * box.y, 0.0);
	float hole = 2.6; // nothing right in front of the lens
	p.xy += normalize(p.xy + vec2(0.001)) * max(0.0, hole - length(p.xy)) ;
	float z = mod(s.z * box.z + travel * (0.85 + 0.3 * s.w), box.z);
	p.z = z - box.z;
	float wide = mix(0.012, 0.007, rain);
	float len = stretch * (0.6 + 0.8 * s.w);
	vec3 a = p;
	vec3 b = p + vec3(0.0, rain * len * 0.35, -len);
	vec3 at = mix(a, b, UV.y);
	vec2 side = normalize(vec2(-p.y, p.x) + vec2(0.0001));
	at.xy += side * (UV.x - 0.5) * wide * (1.0 + 0.09 * -at.z);
	VERTEX = at;
	v_a = smoothstep(0.0, 9.0, -at.z) * smoothstep(box.z, box.z * 0.55, -at.z);
}

void fragment() {
	ALBEDO = vec3(0.86, 0.93, 1.0);
	ALPHA = alpha * v_a * (1.0 - abs(UV.x - 0.5) * 2.0) * smoothstep(0.0, 0.25, UV.y) * smoothstep(1.0, 0.6, UV.y);
}
