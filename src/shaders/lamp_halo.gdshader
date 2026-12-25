shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The light round lamps and pickups (graphics brief, effect 7; src/gfx/halo.gd): a card for each lamp of a car, turned
// to the eye, and behind the tail lamps the two ribbons of light a fast car draws, bent along the path it is turning on.
// All of a car's in one draw. The screen glow can't do this: it averages blocks of 4x4 pixels first, and by day its
// limit is as bright as a white wall.
// VERTEX = the lamp; NORMAL = the way it shines; COLOR = its colour (linear); UV2 = (radius in m, kind).
// Cards: UV = corner, -1..1. Ribbons: UV = (across -1..1, along 0..1).
// The traffic is one MultiMesh of every kind of car: COLOR.a = whose lamp it is, INSTANCE_CUSTOM.r = what this car is.
global uniform vec4 halo;  // strength of lamps that are on, of brake lamps and pickups; least radius per metre; fog per metre
instance uniform float braking = 0.0;
instance uniform vec4 trail = vec4(0.0);  // length in m, bend, strength, how far the body pitches (rad)

const float ROUND = 2.0;
const float TRAIL = 3.0;
const float PULL = 0.3;  // m towards the eye: out of the bodywork round the lamp
const float PULL_SHARE = 0.55;  // of the radius, where that is more: clear of a crate's corners
const float TAIL_SHARE = 0.6;  // of a lamp's strength, while nobody brakes
const float SWELL = 0.35;  // how much wider brake lamps flare
const float KINDS = 16.0;  // COLOR.a = kind / KINDS; 1 = a lamp of its own

varying flat vec3 v_light;
varying flat float v_ribbon;
varying float v_near;

void vertex() {
	float kind = UV2.y;
	v_ribbon = step(TRAIL - 0.5, kind);
	if (v_ribbon > 0.5) {
		float d = UV.y * trail.x;
		VERTEX += vec3(0.5 * trail.y * d * d, trail.w * d, d);
		vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
		v_near = smoothstep(1.5, 7.0, -view.z);
		v_light = COLOR.rgb * trail.z;
		POSITION = PROJECTION_MATRIX * view;
	} else {
		vec3 at = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float far = length(at);
		vec3 to_eye = -at / max(far, 0.01);
		float shows = smoothstep(0.0, 0.5, dot(normalize((MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), to_eye));
		float power = halo.x;
		float wide = UV2.x * length(MODEL_MATRIX[0].xyz);  // RIOT's cars are smaller
		if (kind > ROUND - 0.5) {
			power = halo.y;
			shows = 1.0;
		} else if (kind > 0.5) {
			power = mix(halo.x * TAIL_SHARE, halo.y, braking);
			wide *= 1.0 + SWELL * braking;
		}
		power *= step(0.99, COLOR.a) + step(abs(COLOR.a * KINDS - INSTANCE_CUSTOM.r), 0.5);
		power *= shows * exp(-far * halo.w);
		vec3 mid = at + to_eye * min(max(PULL, UV2.x * PULL_SHARE), far * 0.5);
		mid.xy += UV * max(wide, far * halo.z) * step(0.004, power);
		v_light = COLOR.rgb * power;
		v_near = 1.0;
		POSITION = PROJECTION_MATRIX * vec4(mid, 1.0);
	}
}

void fragment() {
	if (v_ribbon > 0.5) {
		float across = 1.0 - abs(UV.x);
		float along = 1.0 - UV.y;
		ALBEDO = v_light * (1.0 + 0.35 * across * along) * across * along * along * v_near;
	} else {
		float soft = max(0.0, 1.0 - length(UV));
		float near = soft * soft;
		ALBEDO = v_light * (near * near * near * 1.7 + near * 0.3);
	}
}
