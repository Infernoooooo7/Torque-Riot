shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_disabled, skip_vertex_transform, shadows_disabled;
// Paper confetti: tumbles, drifts down. Instance data as puff.gdshader.

uniform float clock = 0.0;
varying float v_shade;

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 t1 = MODEL_MATRIX[1].xyz;
	vec3 t2 = MODEL_MATRIX[2].xyz;
	float age = clock - t1.x;
	float f = age / max(t1.y, 0.001);
	float alive = step(0.0, age) * step(f, 1.0) * (1.0 - smoothstep(0.85, 1.0, f));
	float drag = max(t1.z, 0.01);
	vec3 w = MODEL_MATRIX[3].xyz + vel * (1.0 - exp(-drag * age)) / drag + vec3(0.0, t2.z * age, 0.0);
	float s = INSTANCE_CUSTOM.x * TAU;
	float spin = s + age * (4.0 + INSTANCE_CUSTOM.y * 6.0);
	w += vec3(sin(age * 2.1 + s), 0.0, cos(age * 1.7 + s)) * 0.35 * min(age, 1.0);
	vec3 u = vec3(cos(s), sin(spin) * 0.8, sin(s));
	vec3 v = vec3(-sin(s) * cos(spin), sin(spin), cos(s) * cos(spin));
	w += (u * VERTEX.x + v * VERTEX.y * 0.6) * t2.x * alive;
	VERTEX = (VIEW_MATRIX * vec4(w, 1.0)).xyz;
	v_shade = 0.65 + 0.35 * abs(cos(spin));
}

void fragment() {
	ALBEDO = COLOR.rgb * v_shade;
}
