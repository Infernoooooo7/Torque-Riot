shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, vertex_lighting, specular_disabled, shadows_disabled;
// Smoke, spray and dust: every puff is one MultiMesh instance written once when it is born; this moves it.
// Instance transform = data, not a transform: x axis = velocity, y = (birth, life, drag),
// z = (first size, last size, gravity), origin = start.

uniform float clock = 0.0;
uniform sampler2D puff_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float glow = 0.07;
varying float v_alpha;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 t1 = MODEL_MATRIX[1].xyz;
	vec3 t2 = MODEL_MATRIX[2].xyz;
	float age = clock - t1.x;
	float f = age / max(t1.y, 0.001);
	float alive = step(0.0, age) * step(f, 1.0);
	float drag = max(t1.z, 0.01);
	vec3 world = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-drag * age)) / drag + vec3(0.0, 0.5 * t2.z * age * age, 0.0);
	float size = mix(t2.x, t2.y, sqrt(clamp(f, 0.0, 1.0))) * alive;
	world.y += size * 0.38; // sits on the road instead of being cut by it
	float a = INSTANCE_CUSTOM.x * TAU + INSTANCE_CUSTOM.y * age;
	vec3 view = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	view.xy += mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * size;
	VERTEX = view;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + vec3(0.0, 0.0, 0.6));
	// thin out right in front of the lens (overdraw, and it would hide the road)
	v_alpha = (1.0 - f) * (1.0 - f) * smoothstep(0.0, 0.08, f) * smoothstep(0.8, 3.0, -view.z);
}

void fragment() {
	ALBEDO = COLOR.rgb;
	EMISSION = COLOR.rgb * glow; // never quite black at night: street light is baked, not real
	ALPHA = texture(puff_tex, UV).a * COLOR.a * v_alpha;
}
