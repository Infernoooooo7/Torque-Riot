class_name GreyboxArena
extends Node3D
## Greybox harbor yard for M1 driving: tiled asphalt floor (separate tiles), perimeter walls,
## container stacks, two ramps, a boost strip, moonlight + sodium floodlight placeholders.
## Replaced by the full harbor arena in M5. Layout values are exported scene data.

@export var tiles: int = 13
@export var tile_size: float = 8.0
## Hand-placed layout below (cover, ramps, pad, spawns, lap, crates, beacon, poles) is authored for a
## yard of this width and scaled on X/Z to the real yard (play-test 2026-12-14: bigger maps).
@export var layout_base: float = 80.0
@export var wall_height: float = 2.5
## Lap that crosses the west ramp (heading -Z at x=-20) and the boost strip (heading +X at z=-20).
@export var bot_waypoints: PackedVector3Array = PackedVector3Array([
	Vector3(-20, 0, 16), Vector3(-20, 0, 2), Vector3(-20, 0, -24), Vector3(-6, 0, -20), Vector3(8, 0, -20),
	Vector3(28, 0, -26), Vector3(30, 0, 14), Vector3(16, 0, 28), Vector3(-6, 0, 30), Vector3(-26, 0, 26)])
@export var spawn_points: PackedVector3Array = PackedVector3Array([
	Vector3(0, 0, 18), Vector3(-6, 0, 18), Vector3(6, 0, 18), Vector3(-12, 0, 18),
	Vector3(12, 0, 18), Vector3(0, 0, 24), Vector3(-6, 0, 24), Vector3(6, 0, 24)])

const ASPHALT := "res://assets/textures/asphalt_track/asphalt_track_"
const HARBOR_WISPS := 9  ## banks of thin mist on the quay's own floor
const METAL := "res://assets/textures/rusty_metal_02/rusty_metal_02_"

const BLACKOUT_DIM := 0.15
## Headless runs (dedicated host, LAN harness, tests) skip the purely visual harbor dressing; tests
## that check it set this.
static var force_dressing: bool = false

static func wants_dressing() -> bool:
	return force_dressing or DisplayServer.get_name() != "headless"
var _env: Environment
var _moon: DirectionalLight3D
var _moon_energy: float = 1.0
var _ambient: float = 1.0
var _floodlights: Array[Light3D] = []
var _cones: Array[Node3D] = []
var water_light: WaterLight  ## the net of light on a map under water
var _fog_cards: Array[Node3D] = []
var _floor_mat: ShaderMaterial
var _grade_lut: ImageTexture3D
var _grade_kind := Vector2i(-1, -1)  ## what it was made for: graded, ACES
const LENS_DIRT_STRENGTH := 0.55
const VOLUMETRIC_FOG_MULT := 6.0  ## volumetric fog density per unit of the map's distance fog (cinematic)
const COVER := Vector3(6.1, 2.6, 2.44)  ## m, a cover box (a standard 20 ft container)
const RAMP_REACH := 4.0  ## m, from the middle of a ramp to its side
const DRY_WETNESS := 0.35  ## the yard is always damp at night
var _base_fog: float = 0.0
var _rain: CPUParticles3D
var wetness: float = 0.0  ## read by the wet-asphalt shader (M5)

## Map theme (lobby "map" / Practice): same layout and collision everywhere, different look.
const MAPS: PackedStringArray = ["harbor", "jungle", "winter", "underwater", "galactic", "desert", "volcano", "neon", "sakura", "scrapyard", "neon_bay", "costa_alta", "glacier_pass", "crown_city"]  ## built maps only; each new map adds its id
@export var theme_id: String = "harbor"
var theme: MapTheme
var lights_out: bool = false  ## Blackout shift (every map: kart headlights come on)

const RANDOM := "random"  ## lobby / practice choice: a map picked from the match seed

## "random" → one of MAPS, the same on every peer (they share the seed); any other id is kept.
static func resolve_map(id: String, seed_value: int) -> String:
	if id != RANDOM:
		return id
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return MAPS[rng.randi_range(0, MAPS.size() - 1)]

static func load_theme(id: String) -> MapTheme:
	var path := "res://data/maps/%s.tres" % id
	if not MAPS.has(id) or not ResourceLoader.exists(path):
		path = "res://data/maps/harbor.tres"
	return load(path) as MapTheme

func floodlights_on() -> bool:
	return not lights_out

signal floodlights_changed(on: bool)

func set_floodlights(on: bool) -> void:
	lights_out = not on
	for f in _floodlights:
		f.visible = on
	floodlights_changed.emit(on)
	_apply_air()

func set_fog_mult(mult: float) -> void:
	_fog_mult = mult
	_apply_air()

const WEATHER: WeatherLook = preload("res://data/weather.tres")
const RAIN_NEAR := Vector2(2.5, 8.0)  ## m: drops fade in over this distance from the lens
const FOG_GONE := 3.0  ## optical depth at the stated sight distance: 5 % of a thing still shows

const LIGHT_CARRIES := 0.6  ## lamps and signs show further into fog than walls do

var air: WeatherAir  ## fog banks, lightning, drops on the lens; null without dressing
var _fog_mult: float = 1.0
var _fog_sight: float = 0.0  ## m; 0 = no fog bank
var _storm: bool = false

## A real fog bank (2.2): you see `sight` metres, the sun is a pale patch and the sky is gone. 0 = none.
func set_fog_bank(sight: float) -> void:
	_fog_sight = sight
	_apply_air()

func is_foggy() -> bool:
	return _fog_sight > 0.0

## 1: the map's own haze .. 0: weather so thick that nothing far away is left.
func _clear() -> float:
	return clampf(_base_fog / maxf(_env.fog_density, 0.00001), 0.0, 1.0)

## Lamps throw their cones in any weather, the sun its shafts only out of a clear sky.
func _show_cones() -> void:
	for c in _cones:
		c.visible = _cones_enabled and floodlights_on() and (theme.night or not (_storm or is_foggy()))
	if water_light != null:
		water_light.show(_graphics if _graphics != null else GraphicsSettings.current, not (_storm or is_foggy() or lights_out))

## The one place that sets sun, ambient light, sky and haze from fog, storm and Blackout together.
func _apply_air() -> void:
	var w := WEATHER
	var thick := _base_fog * _fog_mult
	var haze := theme.fog_color
	var sky_gone := theme.fog_sky_affect
	var sun := 1.0
	var ambient := 1.0
	var sky := 1.0
	if _storm:
		thick = maxf(thick, FOG_GONE / (w.storm_sight if theme.wet_weather else w.blizzard_sight))
		if not theme.wet_weather:
			sky_gone = maxf(sky_gone, w.fog_sky)
		if not theme.night:
			sun *= w.storm_sun
			ambient *= w.storm_ambient
			sky *= w.storm_sky
			if theme.wet_weather:
				haze = haze.lerp(w.storm_fog, w.storm_grey)
	if _fog_sight > 0.0:
		thick = maxf(thick, FOG_GONE / _fog_sight)
		var level := haze.get_luminance() * (w.fog_night if theme.night else w.fog_day)
		haze = haze.lerp(Color(level, level * 1.02, level * 1.06), w.fog_grey)
		sky_gone = w.fog_sky
		sun *= w.fog_sun
		ambient *= w.fog_ambient
	if lights_out:  # moon and sky dim too: only headlights and muzzle flashes light the yard
		sun *= BLACKOUT_DIM
		ambient *= BLACKOUT_DIM
	var flash := air.flash if air != null else 0.0
	_env.fog_density = thick
	_env.fog_light_color = haze
	_env.fog_light_energy = 1.0 + flash * (w.strike_ambient - 1.0)
	Mist.apply(_env, theme, GraphicsSettings.current, _clear())
	_show_cones()
	if is_inside_tree():
		Bloom.live(_env)
		EdgeLight.live(_env)
		Mist.live(_env)
	RenderingServer.global_shader_parameter_set(&"air_thick", (thick - _base_fog) * LIGHT_CARRIES if _fog_sight > 0.0 else 0.0)
	_env.fog_sky_affect = sky_gone
	_env.ambient_light_energy = _ambient * ambient * (1.0 + flash * (w.strike_ambient - 1.0))
	_env.background_energy_multiplier = (sky if _sky_dims() else 1.0) * (1.0 + flash * (w.strike_sky - 1.0))
	if _moon != null:
		_moon.light_energy = _moon_energy * sun
		_moon.light_specular = w.cloud_glint if _storm or is_foggy() else 1.0
	if air != null:
		air.set_air(haze, _fog_sight > 0.0, _storm)

## REDLINE's panoramas close by themselves (their "storm" value); any other photographed sky is dimmed.
func _sky_dims() -> bool:
	return not (_env.sky != null and _env.sky.sky_material is ShaderMaterial)

func _set_sky_storm(on: bool) -> void:
	var m := _env.sky.sky_material as ShaderMaterial if _env.sky != null else null
	if m != null and not theme.night:
		m.set_shader_parameter("storm", 1.0 if on else 0.0)

func _add_air() -> void:
	if wants_dressing():
		air = WeatherAir.new()
		air.setup(self)
		add_child(air)

func fog_density() -> float:
	return _env.fog_density

func set_rain(on: bool, p_wetness: float) -> void:
	wetness = p_wetness
	_storm = on
	_set_sky_storm(on)
	_apply_air()
	_rain.emitting = on
	_rain.visible = on
	if _floor_mat != null:
		_floor_mat.set_shader_parameter("wetness", maxf((theme as RedlineWorldLook).base_wetness if theme is RedlineWorldLook else DRY_WETNESS, p_wetness))

func is_raining() -> bool:
	return _rain.emitting

var _cones_enabled: bool = true
var _graphics: GraphicsPreset  ## as last applied here
var probe: ReflectionProbe  ## null when headless (no dressing)

## Preset-driven parts of the yard (SPEC §8.2).
func _on_graphics(p: GraphicsPreset) -> void:
	if p != null:
		apply_preset(p)

func apply_preset(p: GraphicsPreset) -> void:
	_graphics = p
	_cones_enabled = p.light_cones
	_show_cones()
	for f in _floodlights:
		f.shadow_enabled = p.floodlight_shadows
	_rain.amount = maxi(50, p.rain_amount)
	for fc in _fog_cards:
		fc.visible = p.fog_cards
	if _moon != null:
		SunShadow.apply(_moon, p, false)
	FilmTone.apply(_env, p)
	Bloom.apply(_env, p)
	Mist.apply(_env, theme, p, _clear())
	if air != null:
		air.set_detail(p.fog_cards)
	if probe != null:
		probe.visible = p.reflection_probes
	# Light and lens (0.14.1): the map's colour grade and a dirty lens in the bloom.
	var kind := Vector2i(int(p.grading), int(p.aces))
	if _grade_lut == null or kind != _grade_kind:
		_grade_kind = kind
		_grade_lut = LookDev.grading_lut(theme if p.grading else null, FilmTone.values().toe if p.aces else 0.0)
	_env.adjustment_color_correction = _grade_lut
	_env.glow_map = LookDev.lens_dirt() if p.lens_dirt and _env.glow_enabled else null
	_env.glow_map_strength = LENS_DIRT_STRENGTH
	# Cinematic build (0.14.4, Forward+): real reflections, contact shadows, bounce light, lit fog.
	_env.ssr_enabled = p.ssr
	_env.ssao_enabled = p.ssao
	_env.ssil_enabled = p.ssil
	_env.sdfgi_enabled = p.sdfgi
	_env.volumetric_fog_enabled = p.volumetric_fog
	if p.volumetric_fog:
		_env.volumetric_fog_density = theme.fog_density * VOLUMETRIC_FOG_MULT
		_env.volumetric_fog_albedo = theme.fog_color

func _ready() -> void:
	theme = load_theme(theme_id)
	var asphalt := _pbr(ASPHALT, 0.25)
	var metal := _pbr(METAL, 0.5)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.32, 0.32, 0.34)
	concrete.roughness = 0.85
	var size := tiles * tile_size
	_build_layout(asphalt, metal, concrete)
	_add_feet()
	_add_map_lighting()
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.amount = 600
	_rain.lifetime = 0.5  # it falls round the camera (WeatherAir), from 9 m up
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = WEATHER.rain_box
	_rain.local_coords = true
	_rain.direction = Vector3(0.1, -1, 0)
	_rain.spread = 2.0
	_rain.initial_velocity_min = 22.0
	_rain.initial_velocity_max = 26.0
	_rain.gravity = Vector3.ZERO
	var drop := QuadMesh.new()
	drop.size = Vector2(0.024, 0.95)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.75, 0.82, 0.95, 0.34)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	dm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # none right in front of the lens
	dm.distance_fade_min_distance = RAIN_NEAR.x
	dm.distance_fade_max_distance = RAIN_NEAR.y
	drop.material = dm
	_rain.mesh = drop
	_rain.position.y = 18.0
	_rain.emitting = false
	_rain.visible = false
	add_child(_rain)
	if wants_dressing() and theme.id != "harbor":
		var themed := ThemeKit.dress(self, theme)
		_floor_mat = themed.get("floor_mat")
		probe = themed.get("probe")
	elif wants_dressing():
		var dressed := HarborDressing.dress(self)
		for f: Light3D in dressed["floodlights"]:
			_floodlights.append(f)
		for c: Node3D in dressed["cones"]:
			_cones.append(c)
		_floor_mat = dressed["floor_mat"]
		probe = dressed.get("probe")
	else:
		for p: Vector3 in [Vector3(-34, 12, -34), Vector3(34, 12, -34), Vector3(34, 12, 34), Vector3(-34, 12, 34)]:
			var l := OmniLight3D.new()  # cheap stand-ins so Blackout etc. still have lights to switch
			l.position = _s(p)
			add_child(l)
			_floodlights.append(l)
	_add_air()
	if wants_dressing():  # realism stage 1: photo-scanned props (visual only)
		ScannedProps.place(self)
		_lay_roadside()
		if theme.mist > 0.0:
			_fog_cards = Mist.ring(self, tiles * tile_size * 0.5, HARBOR_WISPS if theme.id == "harbor" else 0)
	Bloom.live(_env)
	EdgeLight.live(_env)
	Mist.live(_env)
	SoftLight.live(_moon)
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)
	if wants_dressing():
		FlatMirror.lay(self)

## Plants and clutter beside a road: a circuit has one, the yard has not.
func _lay_roadside() -> void:
	pass

## Scrap Crate spots: inner ring between the container stacks and on the lap.
## Outer four (2026-12-14) fill the corners and flanks of the bigger yard.
@export var crate_points: PackedVector3Array = PackedVector3Array([
	Vector3(0, 0, -12), Vector3(0, 0, 12), Vector3(-16, 0, 0), Vector3(16, 0, 0),
	Vector3(-20, 0, -24), Vector3(28, 0, -20), Vector3(28, 0, 20), Vector3(-24, 0, 26),
	Vector3(-30, 0, -6), Vector3(30, 0, 4), Vector3(8, 0, -30), Vector3(-8, 0, 32)])

## Container stacks: [base position, yaw deg]. Outer four (2026-12-14) are cover for the wider yard.
@export var container_specs: Array = [[Vector3(-10, 1.3, -6), 0.0], [Vector3(10, 1.3, 6), 0.0],
	[Vector3(-10, 1.3, 8), 90.0], [Vector3(12, 1.3, -10), 90.0], [Vector3(0, 1.3, 0), 45.0],
	[Vector3(0, 3.9, 0), 45.0], [Vector3(-28, 1.3, 12), 90.0], [Vector3(20, 1.3, -14), 0.0],
	[Vector3(-8, 1.3, -28), 0.0], [Vector3(24, 1.3, 32), 0.0]]

## The playable layout (floor, walls, cover, ramps, pad). RaceTrack overrides it with a circuit; themes
## dress whatever bodies it names Floor / Wall / Container / Ramp / FloodPole.
func _build_layout(asphalt: Material, metal: Material, concrete: Material) -> void:
	var size := tiles * tile_size
	ArenaBuilder.floor_grid(self, tiles, tiles, tile_size, Vector3.ZERO, asphalt)
	ArenaBuilder.walls(self, size, wall_height, Vector3.ZERO, concrete)
	var h := size * 0.5  # baked AO along the inside of the yard walls (1.0.1)
	var c := [Vector3(-h, 0, -h), Vector3(h, 0, -h), Vector3(h, 0, h), Vector3(-h, 0, h)]
	var ins := [Vector3.BACK, Vector3.LEFT, Vector3.FORWARD, Vector3.RIGHT]
	var segs: Array = []
	for i in 4:
		segs.append([c[i], c[(i + 1) % 4], ins[i], ins[i]])
	add_child(BakedAO.ground_strip("YardWallAO", segs))
	# Container stacks (6.1 x 2.6 x 2.44 m, standard 20 ft box) as cover in the middle ring.
	for spec: Array in container_specs:
		ArenaBuilder.box(self, COVER,
			Transform3D(Basis(Vector3.UP, deg_to_rad(spec[1])), _s(spec[0])), metal, "Container")
	ArenaBuilder.ramp(self, _s(Vector3(-20, 0, -8)), 8.0, 8.0, 14.0, concrete)
	ArenaBuilder.ramp(self, _s(Vector3(20, 0, 8)), 8.0, 8.0, 14.0, concrete).rotate_y(PI)
	var pad := BoostPad.new()
	pad.tier = 2
	pad.position = _s(Vector3(0, 0, -20))
	pad.rotation.y = PI * 0.5
	add_child(pad)

## Soft shade round everything that stands on the ground (graphics brief, effect 5).
func _add_feet() -> void:
	var boxes: Array = []
	for kind: String in ["Container", "FloodPole"]:
		for b in ThemeKit.bodies(self, kind):
			var size := ThemeKit.box_size(b)
			if b.position.y - size.y * 0.5 < FOOT_GAP:
				boxes.append([b.transform, size])
	if not boxes.is_empty():
		add_child(BakedAO.feet("CoverAO", boxes))

const FOOT_GAP := 0.1  ## m: a box this near the ground stands on it

func layout_scale() -> float:
	return tiles * tile_size / layout_base

## Scales an authored layout point to the real yard (X/Z only; heights stay real).
func _s(p: Vector3) -> Vector3:
	var k := layout_scale()
	return Vector3(p.x * k, p.y, p.z * k)

func _sa(pts: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p: Vector3 in pts:
		out.append(_s(p))
	return out

@export var beacon_point: Vector3 = Vector3(30, 0, -8)

func get_beacon_point() -> Vector3:
	return _s(beacon_point)

func get_crate_points() -> PackedVector3Array:
	return _sa(crate_points)

## Where fuel drums stand (2.8): against the cover, off the bots' way and clear of crates, spawns and ramps.
func get_drum_points(r: DrumRules) -> PackedVector3Array:
	var out := PackedVector3Array()
	var keep := get_crate_points() + get_spawn_points()
	keep.append(get_beacon_point())
	var way := get_waypoints()
	var ramps := ThemeKit.bodies(self, "Ramp")
	for spec: Array in container_specs:
		if out.size() >= r.count:
			break
		var at := _s(spec[0])
		if at.y > COVER.y:
			continue  # stands on another one
		var turn := Basis(Vector3.UP, deg_to_rad(spec[1]))
		for side: Vector3 in [Vector3(COVER.x * 0.5 + r.gap, 0, 0), Vector3(-COVER.x * 0.5 - r.gap, 0, 0), Vector3(1.6, 0, COVER.z * 0.5 + r.gap), Vector3(-1.6, 0, -COVER.z * 0.5 - r.gap)]:
			var p := Vector3(at.x, 0, at.z) + turn * side
			var fits := true
			for q in keep:
				fits = fits and p.distance_to(q) >= r.clear_of
			for q in out:
				fits = fits and p.distance_to(q) >= r.apart
			for i in way.size():
				fits = fits and p.distance_to(Geometry3D.get_closest_point_to_segment(p, way[i], way[(i + 1) % way.size()])) >= r.clear_of
			for b: Node3D in ramps:
				fits = fits and Vector2(p.x - b.global_position.x, p.z - b.global_position.z).length() >= r.clear_of + RAMP_REACH
			if fits:
				out.append(p)
				break
	return out

func get_waypoints() -> PackedVector3Array:
	return _sa(bot_waypoints)

## Should floor decorations of size `radius` stay away from `p`? (A race road: yes. The yard: no.)
func keeps_clear(_p: Vector3, _radius: float) -> bool:
	return false

## Heading (rotation.y) for grid slot i. The yard faces everyone the same way.
func spawn_heading(_i: int) -> float:
	return PI

func get_spawn_points() -> PackedVector3Array:
	return _sa(spawn_points)

## Sky, sun, ambient and fog from the map theme .
func _add_map_lighting() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var city := theme as RedlineWorldLook
	match "city" if city != null else theme.sky_mode:
		"city":
			sky.sky_material = RedlineSky.material(theme)
		"hdri":
			var pano := PanoramaSkyMaterial.new()
			pano.panorama = load(theme.hdri)
			pano.energy_multiplier = theme.sky_energy
			sky.sky_material = pano
		_:
			sky.sky_material = ThemeKit.procedural_sky(theme)
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	if theme.ambient_color.a > 0.0:
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = theme.ambient_color
	env.ambient_light_energy = theme.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	FilmTone.dress(env, theme.exposure, 1.1, 1.15)
	if city != null:  # REDLINE's own grade (2.1)
		FilmTone.dress(env, theme.exposure, 1.08, 1.18)
	Bloom.dress(env, Bloom.white_light(theme))
	env.fog_enabled = true
	env.fog_light_color = theme.fog_color
	env.fog_density = theme.fog_density
	env.fog_height = 2.0
	env.fog_height_density = theme.fog_height_density
	env.fog_sky_affect = theme.fog_sky_affect
	var we := WorldEnvironment.new()
	we.environment = env
	_env = env
	_base_fog = env.fog_density
	_ambient = env.ambient_light_energy
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = theme.sun_color
	sun.light_energy = theme.sun_energy
	sun.rotation_degrees = theme.sun_rotation_deg
	_moon = sun
	_moon_energy = sun.light_energy
	add_child(sun)
	for p: Vector3 in [Vector3(-34, 9, -34), Vector3(34, 9, -34), Vector3(34, 9, 34), Vector3(-34, 9, 34)]:
		var pole := ArenaBuilder.box(self, Vector3(0.4, 9.0, 0.4),
			Transform3D(Basis(), _s(p) - Vector3(0, 4.5, 0)), null, "FloodPole")
		pole.collision_layer = ArenaBuilder.WORLD_LAYER

func _pbr(prefix: String, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(prefix + "albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load(prefix + "normal.jpg")
	m.roughness_texture = load(prefix + "orm.jpg")
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.ao_enabled = true
	m.ao_texture = m.roughness_texture  # red
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale
	return m

