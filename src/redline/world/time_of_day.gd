class_name RedlineTime
extends Resource
## An hour of the day laid over a REDLINE circuit's own look (2.9): sky, sun, air and grade, and at night
## the lamps. Values in data/redline/times/<id>.tres. Only what you see changes, never how the cars drive.

const KEY := "time"  ## settings: one of ids()
const OWN := "own"  ## the hour the circuit was made for
const IDS: Array[String] = ["day", "sunset", "night"]

@export var id: String = ""
@export var display_name: String = ""
@export var night: bool = false
@export_group("Sky")
@export var hdri: String = ""  ## empty: the night sky
@export var sun_in_sky: float = 0.0  ## turn that brings this panorama's sun to a sun light at yaw 0
@export var sky_energy: float = 1.0
@export var sky_tint: Color = Color.WHITE
@export var sun_bloom: Color = Color.BLACK
@export var haze: float = 0.5
@export var sky_colors: Array[Color] = []  ## the night sky's zenith, middle, horizon and second glow
@export var sky_low: Color = Color.BLACK
@export_group("Light")
@export var sun_color: Color = Color.WHITE
@export var sun_energy: float = 1.0
@export var sun_pitch: float = -45.0  ## deg; its compass direction stays the circuit's own
@export var ambient_energy: float = 1.0
@export var exposure: float = 1.0
@export var road_bounce: Color = Color.BLACK
@export var road_lamps: float = 0.32
@export var lamp_gain: float = 1.0
@export var glow_gain: float = 1.0
@export_group("Air")
@export var fog_color: Color = Color.WHITE
@export var fog_own: float = 0.25  ## how much of the circuit's own haze colour stays
@export var fog_density_max: float = 0.001
@export var grade_shadows: Color = Color.WHITE
@export var grade_highlights: Color = Color.WHITE
@export var grade_contrast: float = 1.05
@export var grade_saturation: float = 1.1
@export_group("In the cars' lacquer")
@export var mirror_over: Color = Color.BLACK
@export var mirror_over_every: float = 0.0
@export var mirror_side: Color = Color.BLACK
@export var mirror_dark: float = 1.0  ## how bright what stands beside the road is, against the circuit's own hour

static func ids() -> Array:
	return [OWN] + IDS

static func names() -> Array:
	return ["Its own"] + IDS.map(func(x: String) -> String: return of(x).display_name)

static func of(time: String) -> RedlineTime:
	return load("res://data/redline/times/%s.tres" % time) as RedlineTime if IDS.has(time) else null

## The look of a circuit at an hour. The circuit's own look is never changed; where the hour is the one
## the circuit was made for, it is handed back as it is.
static func apply(own: RedlineWorldLook, time: String) -> RedlineWorldLook:
	var h := of(time)
	if h == null or own == null or (h.night and own.night):
		return own
	var l := own.duplicate() as RedlineWorldLook
	l.sky_mode = "night" if h.hdri.is_empty() else "hdri"
	l.hdri = h.hdri
	var yaw := own.sun_rotation_deg.y
	l.sun_rotation_deg = Vector3(h.sun_pitch, yaw, 0.0)
	l.sky_turn = h.sun_in_sky + yaw / 360.0
	for k: String in ["night", "sky_energy", "sky_tint", "sun_bloom", "haze", "sky_low", "sun_color", "sun_energy", "ambient_energy",
			"exposure", "road_bounce", "road_lamps", "lamp_gain", "glow_gain", "grade_shadows", "grade_highlights", "grade_contrast",
			"grade_saturation", "mirror_over", "mirror_over_every", "mirror_side"]:
		l.set(k, h.get(k))
	if not h.sky_colors.is_empty():  # a town lights its sky from below
		var glow: Array[Color] = []
		for k in h.sky_colors.size():
			glow.append(h.sky_colors[k].lerp(own.lamp_color, own.town * [0.0, 0.05, 0.22, 0.4][k]))
		l.sky_colors = glow
	l.fog_color = h.fog_color.lerp(own.fog_color, 0.0 if own.night else h.fog_own)
	l.fog_density = minf(own.fog_density, h.fog_density_max)
	l.fog_sky_affect = 0.0
	l.mirror_dark = Color(own.mirror_dark.r * h.mirror_dark, own.mirror_dark.g * h.mirror_dark, own.mirror_dark.b * h.mirror_dark, own.mirror_dark.a)
	if own.night:  # its streets are wet and black for the neon's sake
		l.base_wetness = 0.0
		l.asphalt = own.day_asphalt
		l.mirror_dark = Color(own.day_asphalt, own.mirror_dark.a)
	return l
