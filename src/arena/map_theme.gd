class_name MapTheme
extends Resource
## One arena theme (0.8.2+, owner request). Every map shares the yard's layout and collision (so
## bots, spawns and modes work everywhere); the theme swaps everything you see and hear, plus a
## floor grip (ice). Values in data/maps/*.tres; the dressing code is src/arena/themes/<id>.gd.

@export var id: String = "harbor"
@export var display_name: String = "Harbor Yard"
@export var tagline: String = ""
@export_group("Sky and light")
@export var sky_mode: String = "hdri"  ## hdri | space | underwater | volcano (procedural: src/shaders/<mode>_sky.gdshader)
@export var hdri: String = ""
@export var sky_energy: float = 1.0
@export var ambient_energy: float = 1.0
@export var ambient_color := Color(0, 0, 0, 0)  ## alpha 1: light the shadows with this, not the sky (a black sky lights nothing)
@export var exposure: float = 1.0
@export_range(0.1, 1.0, 0.05) var white: float = 0.85  ## how much light the whitest thing here gives back (walls, snow, paint): it never glows (Bloom)
@export var sun_color: Color = Color(1, 1, 1)
@export var sun_energy: float = 1.0
@export var sun_rotation_deg: Vector3 = Vector3(-50, -35, 0)
@export var fog_color: Color = Color(0.5, 0.55, 0.6)
@export var fog_density: float = 0.004
@export var fog_height_density: float = 0.0
@export var fog_sky_affect: float = 0.3
@export_range(0.0, 1.0, 0.05) var mist: float = 0.0  ## banks of mist round the arena, times data/mist.tres (0 = none)
@export_group("Grade (0.14.1)")
@export var grade_shadows: Color = Color.WHITE  ## tint in the darks
@export var grade_highlights: Color = Color.WHITE  ## tint in the lights
@export var grade_contrast: float = 1.0
@export var grade_saturation: float = 1.0
@export_group("Race venue")
@export var night: bool = false  ## race tracks get lamp posts with light pools (harbor, neon)
@export var lamp_color: Color = Color(1.0, 0.62, 0.25)  ## sodium orange  ## how much fog veils the sky (1 = sky hidden at any density)
@export_group("Ground")
@export var floor_texture: String = ""  ## Poly Haven slug under assets/textures/
@export var floor_uv_scale: float = 0.25
@export var floor_tint: Color = Color(1, 1, 1)
@export var floor_roughness: float = 0.8
@export var grip_mult: float = 1.0  ## < 1 = slippery (ice)
@export var kick_up: String = ""  ## what wheels throw up at speed: "dust", "snow" or "" (rain: spray, any map)
@export var kick_color: Color = Color(0.8, 0.7, 0.55, 0.5)
@export_group("Play")
@export var shifts: Array[String] = ["fog", "rain", "crane", "blackout"]  ## Harbor Shifts that suit this map
@export var weather_name: String = "RAIN SQUALL"  ## what the "rain" shift is called here
@export var wet_weather: bool = true  ## the weather shift wets the road (tyres hiss); false: sand, snow, ash...
@export var weather_fog_mult: float = 1.0  ## fog thickening during the weather shift (sandstorm, blizzard)
@export var fog_name: String = "FOG BANK"  ## what the "fog" shift is called here
@export var blackout_name: String = "BLACKOUT"  ## what the "blackout" shift is called here
@export var drop_name: String = "CRANE DROP"  ## what the "crane" (falling hazard) shift is called here
@export var shift_title: String = "HARBOR SHIFT"  ## banner prefix: "<title>: <shift> in N"

## On-screen name of a shift on this map (rain → this map's weather, crane → its falling hazard).
func shift_label(kind: String) -> String:
	match kind:
		"rain":
			return weather_name
		"crane":
			return drop_name
		"fog":
			return fog_name
		"blackout":
			return blackout_name
	return str(HarborShifts.DISPLAY.get(kind, kind.to_upper()))
