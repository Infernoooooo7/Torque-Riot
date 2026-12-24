class_name FilmTone
extends Resource
## The film curve every 3D view of both games goes through, once: after the glow, before the 2D interface
## (the engine draws the HUD on top of the finished picture). Values in data/film_tone.tres.
## Exposure is fixed per map (MapTheme.exposure, RedlineTime.exposure); nothing adapts while you drive.

const RANGE := 2.0  ## the brightest the Mobile renderer's 10-bit linear buffer holds

@export_group("ACES, against the picture the maps were graded on")
@export_range(0.5, 2.0, 0.01) var gain: float = 1.0  ## ACES darkens the middle greys: this brings them back
@export_range(0.5, 1.2, 0.01) var contrast: float = 1.0  ## ACES adds its own: this times the scene's
@export_range(0.5, 1.5, 0.01) var saturation: float = 1.0
@export_range(0.0, 0.2, 0.005) var toe: float = 0.0  ## lift in the darkest quarter, so tunnels and tyres keep their shape

static var _values: FilmTone

static func values() -> FilmTone:
	if _values == null:
		_values = load("res://data/film_tone.tres")
	return _values

## Every environment is dressed once with its own exposure and grade...
static func dress(env: Environment, exposure: float, contrast_: float = 1.0, saturation_: float = 1.0) -> void:
	env.set_meta(&"film", Vector3(exposure, contrast_, saturation_))
	apply(env, GraphicsSettings.current)

static func expose(env: Environment, times: float) -> void:
	var own: Vector3 = env.get_meta(&"film")
	dress(env, own.x * times, own.y, own.z)

## ...and again whenever the player changes the graphics.
static func apply(env: Environment, p: GraphicsPreset) -> void:
	if not env.has_meta(&"film"):
		return
	var own: Vector3 = env.get_meta(&"film")
	var aces := p == null or p.aces
	env.tonemap_mode = Environment.TONE_MAPPER_ACES if aces else Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = own.x * (values().gain if aces else 1.0)
	env.tonemap_white = env.tonemap_exposure * RANGE  # the brightest sky the buffer holds is white, nothing below it
	env.adjustment_enabled = true
	env.adjustment_contrast = own.y * (values().contrast if aces else 1.0)
	env.adjustment_saturation = own.z * (values().saturation if aces else 1.0)
