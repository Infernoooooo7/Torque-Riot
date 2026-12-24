class_name RedlineTrack
extends RaceTrack
## The world a REDLINE race runs through (docs/redline/CONTRACT.md, "Track"). A def with `points3` is a
## real 3D circuit: one smooth collision surface, solid barriers that cars slide along, and (with a
## screen) a dressed world from src/redline/world/<environment>.gd. A flat def (proving_ground) stays a
## RaceTrack.

const GRID_ROW_S := 9.0  ## m the front row stands behind the line
const WALL_HEIGHT := 9.0  ## m: far taller than what you see, so nobody jumps out
const WALL_THICK := 2.0
const WALL_OVERLAP := 0.03  ## m the blocks run into each other
const WALL_STEP := 4  ## samples per wall block; half of it in tight bends
const WALL_BREATH := 6  ## blocks per frame when built while you drive (RedlineWorldAhead)
const WALL_TIGHT := 130.0  ## m radius below which blocks are halved
const SURFACE_CHUNK := 128  ## samples per collision shape
const LANES := 8  ## strips across the collision surface: a road that twists into its banking stays smooth
const SHOULDER := 1.2  ## m the driving surface runs on under the barrier
const OUT_BELOW := 4.0  ## m under the road = fell out of the world
const OUT_BEYOND := 3.0  ## m past the barrier line
const TV_EVERY := 85.0  ## m of circuit per replay camera
const PROBE_BOX := Vector3(60, 24, 60)
const SHADOW_NEAR := 0.27  ## share of that reach with the sharp half of the shadow map: past the car and the road just ahead
const SHADOW_BLUR := 0.9  ## more shows the filter's dots on the road
const SHADOW_REACH := 1.7  ## the preset's shadow distance is tuned for karts; cars see further
const SPAWN_CLEAR := 30.0  ## m before a ramp nobody starts in
const RAIN_BOX := Vector3(13, 1, 13)
const RAIN_AHEAD := 11.0
const RAIN_UP := 8.0
const RAIN_FALL := 24.0

var def3: RedlineTrackDef
var world: RedlineWorld  ## null without dressing and on flat tracks
var build_ms: float = 0.0
var assembled: bool = false
var scatter: int = 0  ## Free Ride: this many cars start all round the lap instead of on the grid
var grid_from: float = NAN  ## m from the line the first car starts at; NAN = the front row
var time: String = RedlineTime.OWN  ## the hour it is raced at; set before it is built
var _line: RacingLine
var _tv3 := PackedVector3Array()
var _tunnel_hint: int = -1

func _ready() -> void:
	def3 = track_def as RedlineTrackDef
	if def3 == null or def3.points3.is_empty():
		super._ready()
		return
	if not assembled:
		assemble()
	theme_id = theme.id
	if world != null:
		world.go_live()
	set_start_lights(0, false)
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

## Everything that takes time, and nothing that needs the scene: Free Ride runs this on another thread
## while the player drives somewhere else.
func assemble() -> void:
	var t0 := Time.get_ticks_usec()
	def3 = track_def as RedlineTrackDef
	path = TrackPath.new(track_def)
	tiles = def3.floor_tiles
	tile_size = def3.floor_tile_size
	theme = _world_theme()
	theme_id = theme.id
	for step: Callable in [_build_surface, _build_walls, RedlineRamps.build.bind(self), _build_lighting, _build_weather]:
		step.call()
		if RedlineWorldAhead.given_up():
			return
	if wants_dressing():
		world = RedlineWorld.create(self)
		world.build()
		if RedlineWorldAhead.given_up():
			return
		_build_probes3()
	else:
		_build_lamps_only()
	_add_air()
	assembled = true
	build_ms = (Time.get_ticks_usec() - t0) / 1000.0

func is_3d() -> bool:
	return path != null and path.is_3d

func _world_theme() -> MapTheme:
	var file := "res://data/redline/worlds/%s.tres" % def3.environment
	if not ResourceLoader.exists(file):
		return load_theme("harbor")
	var own := load(file) as MapTheme
	return RedlineTime.apply(own as RedlineWorldLook, time) if own is RedlineWorldLook else own

# ------------------------------------------------------------------ what cars touch

## Distance from the centre to the barrier's face at a sample.
func wall_line(i: int) -> float:
	return path.width_at(i) * 0.5 + def3.runoff

## One body for the whole road: Jolt smooths the edges between triangles of one body, and the spline
## behind it has no kinks, so there is nothing to feel at 110 m/s.
func _build_surface() -> void:
	var body := StaticBody3D.new()
	body.name = "RoadBody"
	body.collision_layer = ArenaBuilder.WORLD_LAYER
	body.collision_mask = 0
	add_child(body)
	var n := path.count()
	var grid := PackedVector3Array()  # LANES + 1 points across per sample
	for i in n:
		var out := path.across_at(i) * (wall_line(i) + SHOULDER)
		for k in LANES + 1:
			grid.append(path.positions[i] + out * (float(k) / LANES * 2.0 - 1.0))
	var w := LANES + 1
	var from := 0
	while from < n:
		var to := mini(from + SURFACE_CHUNK, n)
		var f := PackedVector3Array()
		for i in range(from, to):
			var a := i * w
			var b := ((i + 1) % n) * w
			for k in LANES:
				f.append_array([grid[a + k], grid[b + k], grid[a + k + 1], grid[a + k + 1], grid[b + k], grid[b + k + 1]])
		var shape := ConcavePolygonShape3D.new()
		shape.backface_collision = true
		shape.set_faces(f)
		var o := body.create_shape_owner(body)
		body.shape_owner_add_shape(o, shape)
		from = to
		RedlineWorldAhead.breathe()

## Solid blocks end to end behind each barrier line, faces flush, so a car scrapes along them.
func _build_walls() -> void:
	var n := path.count()
	var blocks := 0
	for side: float in [-1.0, 1.0]:
		var body := StaticBody3D.new()
		body.name = "WallL" if side < 0.0 else "WallR"
		body.collision_layer = ArenaBuilder.WORLD_LAYER
		body.collision_mask = 0
		var pm := PhysicsMaterial.new()
		pm.friction = 0.0
		body.physics_material_override = pm
		add_child(body)
		var i := 0
		while i < n:
			var j := i + (WALL_STEP if path.radius_at(i) > WALL_TIGHT else WALL_STEP / 2)
			j = mini(j, n)
			var pts := PackedVector3Array()
			for k: int in [i, j % n]:
				var level := path.right_at(k) * side
				var lap_over := path.dirs[k] * (WALL_OVERLAP if k == j % n else -WALL_OVERLAP)
				var foot := path.positions[k] + path.across_at(k) * side * wall_line(k) - Vector3.UP + lap_over
				pts.append_array([foot, foot + level * WALL_THICK, foot + Vector3.UP * WALL_HEIGHT,
					foot + level * WALL_THICK + Vector3.UP * WALL_HEIGHT])
			var shape := ConvexPolygonShape3D.new()
			shape.points = pts
			var o := body.create_shape_owner(body)
			body.shape_owner_add_shape(o, shape)
			i = j
			blocks += 1
			if blocks % WALL_BREATH == 0:
				RedlineWorldAhead.breathe()

func surface_at(p: Vector3, i: int) -> int:
	if not is_3d():
		return super.surface_at(p, i)
	var half := path.width_at(i) * 0.5
	var lat := path.lateral(p, i)
	if absf(lat) > half:
		return SURFACE_OFF
	if absf(lat) > half - def3.kerb_width and kerb_at(i, signf(lat)) > 0.5:
		return SURFACE_KERB
	return SURFACE_ROAD

func wall_gap(p: Vector3, i: int) -> float:
	return wall_line(i) - absf(path.lateral(p, i)) if is_3d() else super.wall_gap(p, i)

## Kerbs on the inside of every bend, and on the outside of the tighter ones: 1 = there is one.
func kerb_at(i: int, side: float) -> float:
	var r := path.radius_at(i)
	if r > def3.kerb_radius:
		return 0.0
	var inside := signf(path.curvatures[posmod(i, path.count())]) == side
	return 1.0 if inside or r < def3.kerb_radius * 0.65 else 0.0

# ------------------------------------------------------------------ off the road

## Has a car at `p` left the world: fallen below the road or got beyond the barriers? `i` = its nearest
## sample. The race rules set it back on the road.
func is_out(p: Vector3, i: int) -> bool:
	return absf(path.lateral(p, i)) > wall_line(i) + OUT_BEYOND or p.y < path.positions[posmod(i, path.count())].y - OUT_BELOW

# ------------------------------------------------------------------ getters for the other modules

func _racing() -> RacingLine:
	if _line == null:
		_line = RacingLine.new(path, def3.line_margin if def3 != null else 2.2)
	return _line

## One point per path sample: the fast way round, inside the road edges.
func racing_line() -> PackedVector3Array:
	return _racing().points

## m right of the centreline where the racing line runs at sample i.
func line_offset(i: int) -> float:
	return _racing().offsets[posmod(i, path.count())]

## Speed (m/s) a car with this `grip` (RedlineStats.grip; 0 = the circuit's default) can carry along the
## racing line at sample i, downforce included. Braking for the bend ahead is the driver's business.
func line_speed(i: int, grip: float = 0.0) -> float:
	return _racing().speed(i, grip if grip > 0.0 else (def3.line_grip if def3 != null else 1.0))

func get_waypoints() -> PackedVector3Array:
	if not is_3d():
		return super.get_waypoints()
	var out := PackedVector3Array()
	var line := racing_line()
	var n := int(path.length / WAYPOINT_EVERY)
	for i in n:
		out.append(line[path.index_at(float(i) * path.length / n)])
	return out

func get_crate_points() -> PackedVector3Array:
	return PackedVector3Array() if is_3d() else super.get_crate_points()

func _grid_s(i: int) -> float:
	if i == 0 and not is_nan(grid_from):
		return fposmod(grid_from, path.length)
	if scatter > 0 and i > 0:
		var s := fposmod((0.0 if is_nan(grid_from) else grid_from) + path.length * float(i) / scatter, path.length)
		for r in RedlineRamps.spots(self, true):
			if fposmod(s - float(r["from"]) + SPAWN_CLEAR, path.length) < SPAWN_CLEAR + RedlineRamps.RULES.length:
				s += SPAWN_CLEAR + RedlineRamps.RULES.length
		return fposmod(s, path.length)
	return path.length - GRID_ROW_S - track_def.grid_rows_gap * float(i / 2)

func _grid_pos(i: int) -> Vector3:
	var lane := track_def.grid_lane_offset * (-1.0 if i % 2 == 0 else 1.0)
	return path.surface_point(_grid_s(i), lane)

## Replay cameras: on the barrier line, alternating sides, low in tunnels, higher outside.
func tv_points() -> PackedVector3Array:
	if not is_3d():
		return tv_camera_points()
	if _tv3.is_empty():
		var n := int(path.length / TV_EVERY)
		for k in n:
			var s := path.length * k / n
			var i := path.index_at(s)
			var side := _outer_side(i) if path.radius_at(i) < 260.0 else (1.0 if k % 2 == 0 else -1.0)
			var up := 3.4 if covered_at(i) else 2.6 + 4.0 * float(k % 3)
			_tv3.append(path.positions[i] + path.right_at(i) * side * (wall_line(i) - 0.6) + Vector3.UP * up)
	return _tv3

func tv_camera_points() -> PackedVector3Array:
	return tv_points() if is_3d() else super.tv_camera_points()

## Is there a roof over the road here? (Tunnel sound, camera, headlights.)
func in_tunnel(p: Vector3) -> bool:
	if not is_3d():
		return false
	_tunnel_hint = path.closest(p, _tunnel_hint)
	if absf(path.lateral(p, _tunnel_hint)) > wall_line(_tunnel_hint) + 4.0 or path.positions[_tunnel_hint].distance_to(p) > 40.0:
		_tunnel_hint = path.closest(p)  # a camera cut
	return covered_at(_tunnel_hint) and p.y < path.positions[_tunnel_hint].y + WALL_HEIGHT

func covered_at(i: int) -> bool:
	return is_3d() and (in_piece(i, "tunnel") or in_piece(i, "gallery"))

func in_piece(i: int, kind: String, grow: float = 0.0) -> bool:
	var s := path.dist_of(i)
	for q in def3.set_pieces:
		if str(q["kind"]) == kind and fposmod(s - float(q["from"]) + grow, path.length) <= \
				fposmod(float(q["to"]) - float(q["from"]), path.length) + grow * 2.0:
			return true
	return false

## The baked light at a point (neon, lamps; a = open sky): cars and effects may tint with it.
func light_at(p: Vector3, i: int) -> Color:
	if world == null:
		return Color(0, 0, 0, 0.0 if covered_at(i) else 1.0)
	return world.light.at(path.dist_of(i), 0.5 + 0.5 * path.lateral(p, i) / wall_line(i))

# ------------------------------------------------------------------ light and weather

func _build_lighting() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = RedlineSky.material(theme)
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = theme.ambient_energy
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = theme.exposure
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.18
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_light_color = theme.fog_color
	env.fog_density = theme.fog_density
	env.fog_sky_affect = theme.fog_sky_affect
	env.fog_sun_scatter = 0.12 if not theme.night else 0.0
	env.fog_aerial_perspective = 0.35 if not theme.night else 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_env = env
	_base_fog = env.fog_density
	_ambient = env.ambient_light_energy
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = theme.sun_color
	sun.light_energy = theme.sun_energy
	sun.rotation_degrees = theme.sun_rotation_deg
	sun.shadow_enabled = true
	sun.shadow_bias = 0.06
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_split_1 = SHADOW_NEAR
	sun.directional_shadow_blend_splits = true
	sun.shadow_blur = SHADOW_BLUR
	_moon = sun
	_moon_energy = sun.light_energy
	add_child(sun)

func _build_weather() -> void:
	_rain = CPUParticles3D.new()
	_rain.name = "Rain"
	_rain.amount = 600
	_rain.lifetime = 0.5
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = RAIN_BOX
	_rain.direction = Vector3.DOWN
	_rain.spread = 2.0
	_rain.initial_velocity_min = RAIN_FALL * 0.9
	_rain.initial_velocity_max = RAIN_FALL * 1.1
	_rain.gravity = Vector3.ZERO
	_rain.local_coords = true  # it falls round the camera, wherever that is on the lap
	var snowy := not theme.wet_weather
	var drop := QuadMesh.new()
	drop.size = Vector2(0.07, 0.07) if snowy else Vector2(0.022, 1.1)
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(1, 1, 1, 0.75) if snowy else Color(0.82, 0.87, 0.95, 0.2)
	if theme.kick_up == "dust":  # a sandstorm
		dm.albedo_color = Color(theme.kick_color, 0.6)
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED if snowy else BaseMaterial3D.BILLBOARD_FIXED_Y
	dm.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA  # none right in front of the lens
	dm.distance_fade_min_distance = 2.5
	dm.distance_fade_max_distance = 7.0
	if snowy:
		dm.albedo_texture = _flake()
	drop.material = dm
	_rain.mesh = drop
	_rain.emitting = false
	_rain.visible = false
	add_child(_rain)

## A soft round snowflake. (A GradientTexture2D would redraw itself on the main thread while this is built.)
static func _flake() -> ImageTexture:
	const PX := 16
	var img := Image.create_empty(PX, PX, false, Image.FORMAT_RGBA8)
	for y in PX:
		for x in PX:
			img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - Vector2(x + 0.5, y + 0.5).distance_to(Vector2.ONE * PX * 0.5) / (PX * 0.5), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

func _process(_delta: float) -> void:
	if not is_3d() or world == null and not is_raining():
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null and world != null and world.drift != null:
		var ahead := -cam.global_basis.z
		world.drift.global_position = cam.global_position + Vector3(ahead.x, 0.0, ahead.z).normalized() * RedlineWorld.DRIFT_AHEAD + Vector3.UP * 4.0
	if cam != null and is_raining():
		_rain.visible = not in_tunnel(cam.global_position)  # dry under a roof
		_rain.global_position = cam.global_position - cam.global_basis.z * RAIN_AHEAD + Vector3.UP * RAIN_UP

func set_rain(on: bool, p_wetness: float) -> void:
	if not is_3d():
		super.set_rain(on, p_wetness)
		return
	wetness = p_wetness if on else 0.0
	_rain.emitting = on
	_rain.visible = on
	_storm = on
	_set_sky_storm(on)
	_apply_air()
	if world != null:
		world.set_storm(on, wetness)

func _build_probes3() -> void:
	for s: float in world.probe_spots():
		var i := path.index_at(s)
		var roof := covered_at(i)
		var closed := roof and not def3.pieces("tunnel").is_empty() and str(def3.piece("tunnel").get("style", "")) == "strobe"
		var p := ReflectionProbe.new()
		p.name = "RoadProbe%d" % _road_probes.size()
		p.size = PROBE_BOX if not roof else Vector3(26, 12, 90)
		p.position = path.positions[i] + Vector3.UP * (3.0 if roof else 5.0)
		p.rotation.y = path.heading_at(path.dists[i])
		p.box_projection = roof
		p.interior = closed  # galleries open to one side keep the sky's light
		p.max_distance = 260.0
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		add_child(p)
		_road_probes.append(p)

func _on_graphics(p: GraphicsPreset) -> void:
	if not is_3d():
		super._on_graphics(p)
		return
	if p == null:
		return
	apply_preset(p)
	_moon.directional_shadow_max_distance = p.shadow_distance * SHADOW_REACH
	for rp in _road_probes:
		rp.visible = p.reflection_probes
	if world != null:
		world.apply_graphics(p)

func _build_lamps_only() -> void:
	for i in START_LIGHTS:
		_light_mats.append(StandardMaterial3D.new())
