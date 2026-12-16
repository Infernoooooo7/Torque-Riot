shader_type spatial;
// 1.0.27: the far level of detail of every car and roof turret (CarLod): every surface but the paint
// merged into one mesh, one shared material. Per vertex: COLOR = albedo (sRGB) + roughness,
// UV = (metallic, glow), UV2.x = flags. Per car, as instance uniforms (no extra draw, the material
// stays shared): the paint the hull plates wear, the Garage rim and caliper colours (alpha 0 = the
// model's own), the tail-lamp glow (brighter while braking) and which hull plates are still on.
render_mode cull_back, depth_draw_opaque, diffuse_burley, specular_schlick_ggx;

// Flags: CarLod.PLATE_BITS, PAINTED, RIM, CALIPER, TAIL.
const int F_PLATE_BITS = 3;
const int F_PAINTED = 4;
const int F_RIM = 8;
const int F_CALIPER = 16;
const int F_TAIL = 32;

instance uniform vec4 paint = vec4(1.0);
instance uniform vec4 rim = vec4(0.0);
instance uniform vec4 caliper = vec4(0.0);
instance uniform float tail_glow = 1.0;
instance uniform int plates = 3;

varying vec3 v_albedo;
varying vec3 v_surface;  // metallic, roughness, glow

vec3 to_linear(vec3 c) {
	return mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	int flags = int(UV2.x + 0.5);
	int plate = flags & F_PLATE_BITS;
	if (plate != 0 && (plate & plates) == 0) {
		VERTEX = vec3(0.0);  // this hull plate came off: its triangles collapse to nothing
	}
	vec3 c = COLOR.rgb;
	if ((flags & F_PAINTED) != 0) {
		c *= paint.rgb;
	}
	if ((flags & F_RIM) != 0 && rim.a > 0.5) {
		c = rim.rgb;
	}
	if ((flags & F_CALIPER) != 0 && caliper.a > 0.5) {
		c = caliper.rgb;
	}
	v_albedo = to_linear(c);
	v_surface = vec3(UV.x, COLOR.a, (flags & F_TAIL) != 0 ? UV.y * tail_glow : UV.y);
}

void fragment() {
	ALBEDO = v_albedo;
	METALLIC = v_surface.x;
	ROUGHNESS = v_surface.y;
	EMISSION = v_albedo * v_surface.z;
}
