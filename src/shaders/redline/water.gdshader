// Sea and harbour water: two scrolling ripple layers, sky reflection from the renderer, a sun glitter
// path by day (sun_dir) and city lights drawn out as streaks by night (city).
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D noise_tex : hint_default_white, filter_linear_mipmap, repeat_enable;
#include "res://src/shaders/flat.gdshaderinc"
uniform vec3 deep : source_color = vec3(0.01, 0.03, 0.05);
uniform vec3 shallow : source_color = vec3(0.04, 0.2, 0.24);
uniform float ripple = 0.35;
uniform float scale = 0.02;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);  // towards the sun
uniform vec3 sun_color : source_color = vec3(1.0, 0.7, 0.4);
uniform float glitter = 0.0;
uniform float city = 0.0;
const float CALM = 0.3;  // of the ripples where the water really mirrors: chop would only shred the picture
varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float h(vec2 p) {
	return texture(noise_tex, p * scale + TIME * vec2(0.004, 0.0025)).r + texture(noise_tex, p.yx * scale * 2.7 - TIME * vec2(0.006, 0.004)).g * 0.5;
}

void fragment() {
	vec3 view = normalize(wpos - CAMERA_POSITION_WORLD);
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	float e = max(1.2, dist * 0.02);
	float a = h(wpos.xz);
	vec2 d = vec2(h(wpos.xz + vec2(e, 0.0)) - a, h(wpos.xz + vec2(0.0, e)) - a) / e * 9.0 * ripple;
	d *= mix(1.0, CALM, flat_on);
	vec3 n = normalize(vec3(-d.x, 1.0, -d.y));
	float fres = 0.02 + 0.98 * pow(1.0 - clamp(dot(-view, n), 0.0, 1.0), 5.0);
	ALBEDO = mix(shallow, deep, clamp(-view.y * 1.4 + 0.2, 0.0, 1.0));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
	if (flat_on > 0.0) {  // the shore and the peaks; the engine mirrors the sky
		vec4 f = flat_mirror(SCREEN_UV, vec2(n.x, n.z * 2.0) * 0.12, 0.006);
		RADIANCE = vec4(f.rgb / max(f.a, 0.001), f.a);
	}
	vec3 r = reflect(view, n);
	float spark = pow(max(dot(r, sun_dir), 0.0), 220.0) + 0.12 * pow(max(dot(r, sun_dir), 0.0), 24.0);
	vec3 emit = sun_color * spark * glitter;
	if (city > 0.0) {  // lights of the far shore, smeared towards the viewer
		float az = atan(view.x, view.z);
		float col = texture(noise_tex, vec2(az * 6.5, 0.13)).g;
		float col2 = texture(noise_tex, vec2(az * 16.2, 0.61)).g;
		vec3 c = mix(vec3(1.0, 0.35, 0.6), vec3(0.2, 0.75, 1.0), smoothstep(0.35, 0.65, col2));
		float reach = smoothstep(0.32, 0.03, -view.y) * smoothstep(0.42, 0.8, col);
		emit += c * reach * (0.35 + 1.3 * smoothstep(0.6, 1.0, a)) * city * fres * 2.2;
	}
	EMISSION = emit;
}
