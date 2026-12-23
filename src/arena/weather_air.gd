class_name WeatherAir
extends Node3D
## What fog and storms put in the air (2.2), on every map and circuit: soft banks drifting past the
## camera in fog, lightning with thunder a moment later in rain, and drops on the lens. Looks only, so
## each phone rolls its own strikes. Values: data/weather.tres.

const NEAR_FADE := Vector2(5.0, 16.0)  ## m: banks melt away in front of the lens
const LENS_LAYER := 0  ## under the HUD
const THUNDER := "thunder"

var flash: float = 0.0  ## 0..1, read by GreyboxArena._apply_air
var veil: CPUParticles3D
var lens: CPUParticles2D
var _arena: GreyboxArena
var _look: WeatherLook = GreyboxArena.WEATHER
var _storm: bool = false
var _foggy: bool = false
var _detail: bool = true
var _next: float = 0.0
var _again: float = 0.0  ## s until the second flicker of a strike
var _rumble: float = -1.0
var _thunder: AudioStreamPlayer
var _rng := RandomNumberGenerator.new()

func setup(arena: GreyboxArena) -> void:
	_arena = arena
	name = "WeatherAir"
	_rng.randomize()

func _ready() -> void:
	_make_veil()
	_make_lens()
	_thunder = AudioStreamPlayer.new()
	_thunder.bus = "Ambience"
	_thunder.volume_db = _look.thunder_db
	add_child(_thunder)
	_show()

func set_air(haze: Color, foggy: bool, storm: bool) -> void:
	if storm and not _storm:
		_next = _rng.randf_range(_look.strike_min, _look.strike_max) * 0.5
	_storm = storm
	_foggy = foggy
	if veil != null:
		var c := haze.lightened(0.12)
		c.a = _look.veil_alpha
		((veil.mesh as QuadMesh).material as StandardMaterial3D).albedo_color = c
		_show()

func set_detail(on: bool) -> void:
	_detail = on
	if veil != null:
		_show()

func _show() -> void:
	veil.visible = _foggy and _detail
	veil.emitting = veil.visible
	var wet := _storm and _arena.theme.wet_weather and _detail
	lens.visible = wet
	lens.emitting = wet
	set_process(_foggy or _storm)

func _process(delta: float) -> void:
	if _storm and _arena.theme.wet_weather:
		_strikes(delta)
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var ahead := -cam.global_basis.z
	if _foggy:
		veil.global_position = cam.global_position + ahead * (veil.emission_box_extents.z + NEAR_FADE.x) + Vector3.DOWN
	if not _storm:
		return
	if not _arena.has_method("is_3d") or not _arena.call("is_3d"):  # it falls where you look, not over the whole map
		_arena._rain.global_position = cam.global_position + ahead * _look.rain_ahead + Vector3.UP * _look.rain_up
	if lens.visible:
		var size := get_viewport().get_visible_rect().size
		lens.position = size * 0.5
		lens.emission_rect_extents = size * 0.5
		var roofed := _arena is RedlineTrack and (_arena as RedlineTrack).is_3d() and (_arena as RedlineTrack).in_tunnel(cam.global_position)
		lens.emitting = not roofed

func _strikes(delta: float) -> void:
	_next -= delta
	if _next <= 0.0:
		_next = _rng.randf_range(_look.strike_min, _look.strike_max)
		_again = _rng.randf_range(0.09, 0.18)
		_rumble = _rng.randf_range(_look.thunder_min, _look.thunder_max)
		_strike(1.0)
	if _again > 0.0:
		_again -= delta
		if _again <= 0.0:
			_strike(0.65)
	if _rumble > 0.0:
		_rumble -= delta
		if _rumble <= 0.0:
			_thunder.stream = SfxSynth.get_stream(THUNDER)
			_thunder.pitch_scale = _rng.randf_range(0.7, 1.05)
			_thunder.play()
	if flash > 0.0:
		flash = flash * exp(-_look.strike_fade * delta) if flash > 0.01 else 0.0
		_arena._apply_air()

func _strike(power: float) -> void:
	flash = 0.0 if Prefs.reduced_motion() else power * Prefs.flash_scale()
	_arena._apply_air()

func _make_veil() -> void:
	veil = CPUParticles3D.new()
	veil.name = "FogVeil"
	veil.amount = _look.veil_puffs
	veil.lifetime = _look.veil_life
	veil.preprocess = _look.veil_life
	veil.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	veil.emission_box_extents = Vector3(30, 1.5, 26)
	veil.direction = Vector3(1, 0, 0.3)
	veil.spread = 14.0
	veil.gravity = Vector3.ZERO
	veil.initial_velocity_min = _look.veil_wind * 0.5
	veil.initial_velocity_max = _look.veil_wind
	veil.scale_amount_min = 0.7
	veil.scale_amount_max = 1.4
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.7, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	veil.color_ramp = g
	var q := QuadMesh.new()
	q.size = _look.veil_size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = HarborLife._puff_texture()
	m.disable_fog = true
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = NEAR_FADE.x
	m.distance_fade_max_distance = NEAR_FADE.y
	q.material = m
	veil.mesh = q
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(veil)

func _make_lens() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Lens"
	layer.layer = LENS_LAYER
	add_child(layer)
	lens = CPUParticles2D.new()
	lens.name = "Drops"
	lens.amount = _look.lens_drops
	lens.lifetime = _look.lens_life
	lens.lifetime_randomness = 0.5
	lens.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	lens.direction = Vector2.DOWN
	lens.spread = 8.0
	lens.gravity = Vector2(0, 60)
	lens.initial_velocity_min = 0.0
	lens.initial_velocity_max = 12.0
	lens.texture = _drop()
	lens.scale_amount_min = _look.lens_size / DROP_PX * 0.4
	lens.scale_amount_max = _look.lens_size / DROP_PX
	lens.color = Color(1, 1, 1, _look.lens_alpha)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.06, 0.55, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color.WHITE, Color.WHITE, Color(1, 1, 1, 0)])
	lens.color_ramp = g
	layer.add_child(lens)

const DROP_PX := 48
static var _drop_tex: ImageTexture

## A bead of water: a dark top edge, the sky upside down in its lower half, a pin of light.
static func _drop() -> ImageTexture:
	if _drop_tex != null:
		return _drop_tex
	var img := Image.create(DROP_PX, DROP_PX, true, Image.FORMAT_RGBA8)
	for y in DROP_PX:
		for x in DROP_PX:
			var p := Vector2(x + 0.5, y + 0.5) / DROP_PX * 2.0 - Vector2.ONE
			var r := Vector2(p.x * (1.12 - 0.12 * p.y), p.y).length()
			var inside := smoothstep(0.96, 0.84, r)
			var rim := smoothstep(0.55, 0.92, r)
			var light := clampf(p.y * 0.6 + 0.35, 0.0, 1.0) * rim + smoothstep(0.24, 0.08, p.distance_to(Vector2(-0.32, -0.38)))
			var shade := rim * clampf(-p.y, 0.0, 1.0) * 0.6
			var a := inside * clampf(0.08 + light * 0.9 + shade, 0.0, 1.0)
			var v := clampf(0.25 + light, 0.0, 1.0)
			img.set_pixel(x, y, Color(v, v, v, a))
	img.generate_mipmaps()
	_drop_tex = ImageTexture.create_from_image(img)
	return _drop_tex
