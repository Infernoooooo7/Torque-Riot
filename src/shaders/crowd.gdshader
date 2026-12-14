// Grandstand crowd (0.12.4): one MultiMesh of figures, each in its own shirt colour (instance colour),
// bobbing out of step (INSTANCE_ID) as if cheering. Vertex-only motion: no extra pass on mobile.
shader_type spatial;
render_mode cull_back;

uniform float bob_height = 0.08;
uniform float bob_rate = 3.0;

void vertex() {
	float phase = float(INSTANCE_ID) * 1.7;
	VERTEX.y += max(0.0, sin(TIME * bob_rate + phase)) * bob_height;
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.8;
}
