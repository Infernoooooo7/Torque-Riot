shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
// Sparks: streaks along their flight that fall, bounce once on the road and cool from white to red.
// Instance data as puff.gdshader; INSTANCE_CUSTOM.y = height of the start above the road.

uniform float clock = 0.0;
varying float v_f;

vec3 place(vec3 p, vec3 vel, float drag, float g, float age, float up) {
	vec3 w = p + vel * (1.0 - exp(-drag * age)) / drag + vec3(0.0, 0.5 * g * age * age, 0.0);
	float floor_y = p.y - up;
	w.y = w.y < floor_y ? floor_y + (floor_y - w.y) * 0.3 : w.y;
	return w;
}

void vertex() {
	vec3 vel = MODEL_MATRIX[0].xyz;
	vec3 t1 = MODEL_MATRIX[1].xyz;
	vec3 t2 = MODEL_MATRIX[2].xyz;
	float age = clock - t1.x;
	v_f = age / max(t1.y, 0.001);
	float alive = step(0.0, age) * step(v_f, 1.0);
	float drag = max(t1.z, 0.01);
	vec3 head = (VIEW_MATRIX * vec4(place(MODEL_MATRIX[3].xyz, vel, drag, t2.z, age, INSTANCE_CUSTOM.y), 1.0)).xyz;
	vec3 tail = (VIEW_MATRIX * vec4(place(MODEL_MATRIX[3].xyz, vel, drag, t2.z, max(age - t2.y, 0.0), INSTANCE_CUSTOM.y), 1.0)).xyz;
	vec2 along = head.xy - tail.xy;
	vec2 side = length(along) > 0.0001 ? normalize(vec2(-along.y, along.x)) : vec2(1.0, 0.0);
	float w = t2.x * alive * (1.0 - v_f * 0.7) * (1.0 + 0.02 * -head.z);
	VERTEX = mix(tail, head, UV.y) + vec3(side * (UV.x - 0.5) * w, 0.0);
	VERTEX = mix(vec3(0.0, 0.0, 1.0), VERTEX, alive);
}

void fragment() {
	vec3 heat = mix(vec3(2.6, 2.2, 1.5), vec3(1.6, 0.35, 0.05), clamp(v_f * 1.3, 0.0, 1.0));
	float core = 1.0 - abs(UV.x - 0.5) * 2.0;
	ALBEDO = heat * COLOR.rgb;
	ALPHA = core * UV.y * (1.0 - v_f) * COLOR.a;
}
