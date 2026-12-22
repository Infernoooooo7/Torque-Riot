shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Your own headlights on the road: a strip laid ahead of the car (UV.y 0 at the bumper .. 1 far out) that
// follows the road up and down (`rise`), with two lobes that meet. No real light.

uniform float power = 0.0;
uniform float rise = 0.0; // height of the road ahead over the car's own plane, per m^2
uniform float reach = 36.0;
uniform vec4 tint : source_color = vec4(1.0, 0.94, 0.82, 1.0);

void vertex() {
	float d = 0.4 + UV.y * reach;
	VERTEX = vec3((UV.x - 0.5) * mix(3.2, 15.0, UV.y), 0.05 + 0.005 * d + rise * d * d, -d);
}

void fragment() {
	float x = (UV.x - 0.5) * 2.0;
	float t = UV.y;
	float apart = mix(0.42, 0.12, smoothstep(0.0, 0.45, t));
	float wide = mix(0.34, 0.55, t);
	float lobes = exp(-pow((x - apart) / wide, 2.0)) + exp(-pow((x + apart) / wide, 2.0));
	float along = smoothstep(0.0, 0.12, t) * pow(1.0 - t, 1.6);
	float edge = smoothstep(1.0, 0.7, abs(x));
	ALBEDO = tint.rgb * lobes * along * edge * power;
}
