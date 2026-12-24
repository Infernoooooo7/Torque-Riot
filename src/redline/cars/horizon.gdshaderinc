// What a car mirrors below the horizon is road, not sky: sky panoramas have no ground, and without that dark
// lower half every flank looks like pale plastic. Returns a RADIANCE value (rgb, share).
const vec3 ROAD_MIRROR = vec3(0.018, 0.018, 0.019);  // linear; the road as a car door sees it

// Under a roof there is no sky to mirror, and far less light from all round: 1 = well inside a tunnel or gallery.
instance uniform float roof : instance_index(12) = 0.0;
const vec3 ROOF_MIRROR = vec3(0.075, 0.07, 0.064);  // linear; lit concrete as the lacquer sees it
const float ROOF_SHADE = 0.65;  // share of the light from all round that is gone (the road there keeps about as little)

vec4 road_in_mirror(vec3 normal, vec3 view, mat4 inv_view, float blur) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	float sky = smoothstep(-0.10 - blur, 0.03 + blur, up);
	return vec4(mix(ROAD_MIRROR, ROOF_MIRROR, sky * roof), max(1.0 - sky, roof * 0.92));
}

// The world a car mirrors as it drives: what stands along the road and what hangs over it slides through the
// lacquer at road speed. A sky panorama is infinitely far away, so on its own it gives a car the same still,
// milky sheen wherever it is. Two flat walls and a ceiling stand in for the street; `travel` is the car's
// odometer (RedlineCarVisual), the globals come from the world's look (RedlineMaterials.mirror_world).
global uniform vec4 mirror_over;  // light of a lamp bar over the road (rgb), metres between two (0 = none)
global uniform vec4 mirror_side;  // light of what stands beside the road (rgb), its mean height in m (0 = none)
global uniform vec4 mirror_dark;  // colour of the unlit things there (rgb), how solid they are (0..1)
const float CEILING = 8.5;  // m
const float WALLS = 13.0;  // m from the car's middle
const float CALM = 0.55;  // share of the open sky's mirror image held back head-on, so a red car stays red from behind; towards
                          // the edges lacquer is a mirror and all of it comes through
const float BLOCK = 9.0;  // m along the road of one thing standing there

float mirror_hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

// Light added (rgb) and how much of the sky is hidden by dark things (a), for a car-space point and mirror ray.
vec4 street_in_mirror(vec3 at, vec3 ray, float travel) {
	vec4 seen = vec4(0.0);
	float ahead = travel - at.z;
	float side = ray.x < 0.0 ? -1.0 : 1.0;
	float t = (WALLS - side * at.x) / max(abs(ray.x), 0.02);
	float s = ahead - ray.z * t;
	float h = at.y + ray.y * t;
	float far = smoothstep(150.0, 40.0, t);
	float id = floor(s / BLOCK) + side * 57.0;
	float f = fract(s / BLOCK);
	float tall = mirror_side.w * mix(0.35, 1.9, mix(mirror_hash(id), mirror_hash(id + 1.0), smoothstep(0.86, 1.0, f)));
	float stands = (1.0 - smoothstep(tall - 0.8, tall + 0.8, h)) * smoothstep(-0.5, 0.6, h) * far * step(0.01, mirror_side.w);
	// rows of windows, melting into their mean where a bent panel squeezes many into a pixel
	float px = max(fwidth(h) / 3.6, fwidth(s) / 4.5);
	vec2 cell = vec2(fract(s / 4.5), fract(h / 3.6));
	vec2 pane = smoothstep(vec2(0.10), vec2(0.3), 0.5 - abs(cell - 0.5));
	float lit = pane.x * pane.y * step(0.45, mirror_hash(floor(s / 4.5) * 3.0 + floor(h / 3.6) * 7.0 + side)) * 1.5;
	seen.rgb += mirror_side.rgb * stands * mix(lit, 0.3, smoothstep(0.12, 0.45, px)) * mix(0.5, 1.2, mirror_hash(id * 3.0));
	seen.a = stands * mirror_dark.a;
	if (mirror_over.w > 0.0) {
		float up = (CEILING - at.y) / max(ray.y, 0.02);
		vec2 c = vec2(at.x + ray.x * up, ahead - ray.z * up);
		float along = (fract(c.y / mirror_over.w) - 0.5) * mirror_over.w;
		float bar = exp(-along * along * 0.12) * (1.0 - smoothstep(3.0, 7.5, abs(c.x)));
		seen.rgb += mirror_over.rgb * bar * smoothstep(110.0, 30.0, up);
	}
	return seen;
}

// The lit strip just above the horizon: street lamps, windows, the last light of the sky. Reflection probes and
// sky panoramas are too coarse to hold it, and a dark car at night has no shape without it; by day the sun and
// sky drown it. Returns light to add (EMISSION), for a surface with this much reflection head-on (f0).
const vec3 SKYLINE = vec3(0.62, 0.58, 0.72);

vec3 skyline_in_mirror(vec3 normal, vec3 view, mat4 inv_view, float f0) {
	float up = (inv_view * vec4(reflect(-view, normal), 0.0)).y;
	float band = smoothstep(0.02, 0.09, up) * (1.0 - smoothstep(0.20, 0.62, up));
	float g = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	return SKYLINE * band * (f0 + (0.7 - f0) * g * g * g * g);
}

// All of the above for a car's paint or glass: RADIANCE (rgb, share) and light to add.
void car_mirror(vec3 normal, vec3 view, mat4 inv_view, mat4 model, vec3 at, float travel, float f0, out vec4 radiance, out vec3 light) {
	vec3 ray = (inv_view * vec4(reflect(-view, normal), 0.0)).xyz;
	float g = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float fresnel = f0 + (0.7 - f0) * g * g * g * g;
	radiance = road_in_mirror(normal, view, inv_view, 0.02);
	vec4 street = street_in_mirror(at, vec3(dot(ray, model[0].xyz), dot(ray, model[1].xyz), dot(ray, model[2].xyz)), travel);
	radiance.rgb = mix(mirror_dark.rgb, radiance.rgb, radiance.a);
	light = street.rgb * fresnel * (1.0 - radiance.a) * (1.0 - roof);
	radiance.a = max(radiance.a, max(street.a, CALM * (1.0 - g * g) * step(0.01, mirror_side.w)));
	if (mirror_side.w <= 0.0) {  // no world round it: the showroom's own soft horizon
		light += skyline_in_mirror(normal, view, inv_view, f0);
	}
}

// Light the street lamps throw on the car from above as it passes under them (times the paint's colour).
vec3 lamps_overhead(vec3 normal, mat4 inv_view, vec3 at, float travel) {
	if (mirror_over.w <= 0.0) {
		return vec3(0.0);
	}
	float along = (fract((travel - at.z) / mirror_over.w) - 0.5) * mirror_over.w;
	float up = max((inv_view * vec4(normal, 0.0)).y, 0.0);
	return mirror_over.rgb * up * (0.012 + 0.04 * exp(-along * along * 0.012));
}
