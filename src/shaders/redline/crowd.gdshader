// People in the stands: one MultiMesh, clothes from the instance colour, skin and hair from UV2.x,
// bobbing out of step (walkers don't). Light wraps softly round them, and skin has a warm edge to its shade: what
// went in on the sunny side and came out red (SoftLight). CrowdSound drives bob_height / bob_rate with the noise it makes.
shader_type spatial;
render_mode diffuse_lambert_wrap;
uniform float bob_height = 0.08;
uniform float bob_rate = 3.0;
uniform float lift = 0.0;  // self light: stands are floodlit at night
uniform vec3 warm : source_color = vec3(0.34, 0.1, 0.05);
varying flat float id;

void vertex() {
	id = fract(float(INSTANCE_ID) * 0.61803);
	VERTEX.y += max(0.0, sin(TIME * bob_rate + float(INSTANCE_ID) * 1.7)) * bob_height;
	VERTEX.x += sin(TIME * bob_rate * 0.5 + float(INSTANCE_ID)) * bob_height * 0.6 * step(0.9, VERTEX.y);
}

void fragment() {
	vec3 skin = mix(vec3(0.62, 0.4, 0.28), vec3(0.2, 0.11, 0.07), id);
	vec3 hair = mix(vec3(0.02), vec3(0.22, 0.12, 0.05), fract(id * 7.0));
	vec3 c = UV2.x > 1.5 ? hair : (UV2.x > 0.5 ? skin : COLOR.rgb);
	ALBEDO = c;
	EMISSION = c * lift;
	bool bare = UV2.x > 0.5 && UV2.x < 1.5;
	ROUGHNESS = 0.5;
	SPECULAR = bare ? 0.4 : 0.15;
	BACKLIGHT = bare ? warm : vec3(0.0);
}
