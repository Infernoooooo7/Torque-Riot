class_name RaceTrack
extends GreyboxArena
## Race mode (0.12.0): a circuit from a TrackDef instead of the brawl yard. Built from the same
## named parts the map themes dress (Floor, Wall, Container, FloodPole), so all ten maps work as
## race venues. Adds the road ribbon (painted markings, rubbered line), kerbs in the bends, a start
## gantry with countdown lights, boost pads and crate rows on the road. Getters give the race grid,
## the bots' racing line and the crate spots.

const ROAD_SHADER := preload("res://src/shaders/race_road.gdshader")
const ROAD_Y := 0.02  ## the road ribbon sits just above the floor collision (visual only)
const ROAD_CHUNK := 24  ## centreline samples per road mesh (48 m at the default step)
const LAMP_EVERY := 32.0  ## m between lamp posts (night venues)
const LAMP_HEIGHT := 7.0
const LAMP_ARM := 2.6
const LAMP_SETBACK := 0.6  ## m behind the barrier
const NIGHT_ROAD := 2.4  ## how bright the tarmac is under the lamps, and by day
const DAY_ROAD := 1.15  ## at least: the sunny cities ask for more (road_gain)
const NIGHT_FILL := 1.7  ## x a night map's ambient light on a circuit
const NIGHT_EXPOSURE := 1.3
## Trackside (0.12.4): grandstand on the start straight, tyre walls outside tight bends, 3-2-1 boards.
const GRAND_STARTS: Array[float] = [8.0, 40.0, -60.0]  ## candidate track distances (m) for the stand
const GRAND_LENGTH := 30.0
const GRAND_TIERS := 5
const GRAND_TIER_H := 0.55
const GRAND_TIER_D := 1.3
const GRAND_SETBACK := 2.5  ## m behind the barrier
const GRAND_ROOF_CLEAR := 2.6
const CROWD_SPACING := 0.75
const CROWD_FILL := 0.8
const CROWD_COLORS: Array[Color] = [Color(0.85, 0.2, 0.15), Color(0.15, 0.35, 0.8), Color(0.95, 0.8, 0.2),
	Color(0.9, 0.9, 0.9), Color(0.15, 0.6, 0.3), Color(0.1, 0.1, 0.12), Color(0.95, 0.5, 0.1)]
const TYRE_SETBACK := 0.45
const TYRE_RADIUS := 20.0  ## m: tyre walls only in bends tighter than this (kerbs go wider)
const TYRE_SIDES := 10  ## a tyre is a short 10-sided cylinder (~40 triangles; hundreds of them)
const TYRE_STACK := 3
const TYRE_RING := 0.22  ## m tyre height in the stack
const TYRE_PATCH := 1.5  ## m contact-AO patch under a stack
const BOARD_DISTANCES: Array[float] = [75.0, 50.0, 25.0]  ## the 3, 2 and 1 boards before a bend
const BOARD_SETBACK := 0.9
const BOARD_MIN_GAP := 90.0  ## m between bends that get their own boards
const KERB_Y := 0.035
const BARRIER_THICKNESS := 0.5
const WAYPOINT_EVERY := 10.0  ## m between bot racing-line points
const SCENERY_COUNT := 10  ## trackside cover blocks (themes turn them into ruins, wrecks...)
const SCENERY_CLEAR := 9.0  ## m they keep from any part of the road edge
const GANTRY_HEIGHT := 6.5
const START_LIGHTS := 5
const KERB_RED := Color(0.75, 0.08, 0.06)
const KERB_WHITE := Color(0.92, 0.92, 0.9)
const LIGHT_OFF := Color(0.15, 0.02, 0.02)
const LIGHT_RED := Color(1.0, 0.1, 0.05)
const LIGHT_ENERGY := 3.0
const LIGHT_GREEN := Color(0.2, 1.0, 0.3)

@export var track_def: TrackDef
var path: TrackPath
var road: MeshInstance3D
var _road_mat: ShaderMaterial
var _lights: Array[MeshInstance3D] = []
var _light_mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	if track_def == null:
		track_def = load("res://data/tracks/riot_ring.tres")
	path = TrackPath.new(track_def)
	tiles = track_def.floor_tiles
	tile_size = track_def.floor_tile_size
	super._ready()
	if theme.night:  # a floodlit circuit: you see the cars and walls, not only the lamps
		_ambient *= NIGHT_FILL
		FilmTone.expose(_env, NIGHT_EXPOSURE)
		Bloom.apply(_env, GraphicsSettings.current)
		_apply_air()

func _build_layout(asphalt: Material, metal: Material, concrete: Material) -> void:
	ArenaBuilder.floor_grid(self, tiles, tiles, tile_size, Vector3.ZERO, asphalt)
	_build_road()
	_build_rubber()
	_build_kerbs()
	for side: float in [-1.0, 1.0]:
		_build_barrier(side, concrete)
	_build_scenery(metal)
	_build_gantry()
	_build_grandstand()
	_build_tyre_walls()
	_build_brake_boards()
	if theme.night:
		_build_lamps()
	for s: float in track_def.boost_at:
		var pad := BoostPad.new()
		pad.tier = 2
		pad.position = path.pos_at(s)
		pad.rotation.y = path.heading_at(s)
		add_child(pad)

## 1.0.11: a circuit that has been raced on: black brake streaks before every tight bend, one
## ribbon mesh laid over it (BakedAO's material). (The rubbered-in racing line is the road shader's.)
const MARKS_Y := 0.028
const MARK_W := 0.2  ## m: one tyre's streak
const MARK_DARK := 0.72  ## the light left at a streak's darkest: dark grey rubber, not paint
const MARK_TRACK := 0.62  ## m either side of the line: a car's wheel track
const MARK_SETS := 3  ## overlapping pairs per bend
const MARK_FROM := 34.0  ## m before the bend the streaks can start
const MARK_TO := 3.0  ## m before the bend they end
const MARK_BEND := 20.0  ## m: bends tighter than this
const MARK_GAP := 40.0  ## m between bends that get their own streaks

const SURFACE_ROAD := 0
const SURFACE_KERB := 1
const SURFACE_OFF := 2

## What a wheel at `p` runs on (1.0.13 tyre sounds): the road, a kerb (in the bends that have them,
## as _build_kerbs lays them) or the run-off past the road edge. `i` = the nearest centreline sample.
func surface_at(p: Vector3, i: int) -> int:
	var half_w := track_def.road_width * 0.5
	var lat := absf(path.lateral(p, i))
	if lat > half_w:
		return SURFACE_OFF
	if lat > half_w - track_def.kerb_width and (_kerbed(i) or _kerbed(i - 1)):
		return SURFACE_KERB
	return SURFACE_ROAD

## Metres from `p` to the face of the barrier on its side of the road (1.0.19 scrapes).
func wall_gap(p: Vector3, i: int) -> float:
	return track_def.road_width * 0.5 + track_def.runoff - absf(path.lateral(p, i))

## Segment i..i+1 has kerbs (the rule _build_kerbs uses).
func _kerbed(i: int) -> bool:
	var n := path.count()
	return path.radius_at(posmod(i, n)) <= track_def.kerb_radius or path.radius_at(posmod(i + 1, n)) <= track_def.kerb_radius

## Track distances where a bend tighter than `radius` begins (at least MARK_GAP apart).
func tight_bend_starts(radius: float) -> Array[float]:
	var out: Array[float] = []
	var n := path.count()
	for i in n:
		if path.radius_at(i) <= radius and path.radius_at(posmod(i - 1, n)) > radius:
			if out.is_empty() or path.dists[i] - out[-1] >= MARK_GAP:
				out.append(path.dists[i])
	return out

func _build_rubber() -> void:
	var marks := SurfaceTool.new()
	marks.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track_def.resource_path)  # the same streaks every time on this circuit
	var half := track_def.road_width * 0.5 - MARK_W
	for s0 in tight_bend_starts(MARK_BEND):
		for k in MARK_SETS:
			var from := s0 - rng.randf_range(MARK_FROM * 0.6, MARK_FROM)
			var to := s0 - rng.randf_range(MARK_TO, MARK_TO * 3.0)
			var line := rng.randf_range(-1.2, 1.2)  # where this car was on the road
			for side in [-1.0, 1.0]:
				var x := clampf(line + side * MARK_TRACK, -half, half)
				_streak(marks, from, to, x)
	add_child(_ribbon_mesh("BrakeMarks", marks))

## One tyre streak from track distance `from` to `to`, `x` m right of the centre line: dark in the
## middle of its length, fading in and out.
func _streak(st: SurfaceTool, from: float, to: float, x: float) -> void:
	var steps := maxi(2, int((to - from) / track_def.sample_step))
	for k in steps:
		var a := lerpf(from, to, float(k) / steps)
		var b := lerpf(from, to, float(k + 1) / steps)
		var ka := sin(PI * float(k) / steps)
		var kb := sin(PI * float(k + 1) / steps)
		var ca := Color(0, 0, 0, (1.0 - MARK_DARK) * ka)
		var cb := Color(0, 0, 0, (1.0 - MARK_DARK) * kb)
		var ia := path.index_at(a)
		var ib := path.index_at(b)
		var pa := path.pos_at(a)
		var pb := path.pos_at(b)
		var ra := path.right_at(ia)
		var rb := path.right_at(ib)
		var up := Vector3.UP * MARKS_Y
		var v := [pa + ra * (x - MARK_W * 0.5) + up, pa + ra * (x + MARK_W * 0.5) + up,
			pb + rb * (x + MARK_W * 0.5) + up, pb + rb * (x - MARK_W * 0.5) + up]
		var c := [ca, ca, cb, cb]
		for idx in [0, 1, 2, 0, 2, 3]:
			st.set_color(c[idx])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[idx])

func _ribbon_mesh(node_name: String, st: SurfaceTool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = st.commit()
	mi.material_override = BakedAO.material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Floor decorations (ice sheets, lava veins) keep off the road.
func keeps_clear(p: Vector3, radius: float) -> bool:
	var q := Vector3(p.x, 0.0, p.z)
	return path.positions[path.closest(q)].distance_to(q) <= track_def.road_width * 0.5 + radius

## Reflection probes every PROBE_EVERY m along the road (0.14.1): paint and wet asphalt reflect the
## stretch they're on, not one far-away average. Rendered once; toggled with the preset.
const PROBE_EVERY := 150.0
const PROBE_SIZE := Vector3(150, 30, 150)
var _road_probes: Array[ReflectionProbe] = []
var roadside: Roadside  ## plants, stones and clutter behind the walls (graphics brief 2, effect 1)

func _lay_roadside() -> void:
	var frame := get_meta(&"city", null) as YardFrame  # a map with buildings knows where they stand
	var place := RaceRoadside.new(self, frame.world.built_on if frame != null else Callable())
	var what := place.look()
	if what != null:
		roadside = Roadside.new(place, what, self)

func _build_road_probes() -> void:
	var n := maxi(1, int(round(path.length / PROBE_EVERY)))
	for i in n:
		var p := ReflectionProbe.new()
		p.name = "RoadProbe%d" % i
		p.size = PROBE_SIZE
		p.position = path.pos_at(float(i) * path.length / n) + Vector3.UP * PROBE_SIZE.y * 0.2
		p.box_projection = true
		p.update_mode = ReflectionProbe.UPDATE_ONCE
		p.ambient_mode = ReflectionProbe.AMBIENT_DISABLED  # shadows are lit by the sky, not by this (often dark) picture
		add_child(p)
		_road_probes.append(p)

func _on_graphics(p: GraphicsPreset) -> void:
	super._on_graphics(p)
	if p == null:
		return
	if roadside != null:
		roadside.apply(p)
	if p.reflection_probes and _road_probes.is_empty() and GreyboxArena.wants_dressing():
		_build_road_probes()
	for rp in _road_probes:
		rp.visible = p.reflection_probes

func layout_scale() -> float:
	return 1.0  ## ranges tuned for the 80 m yard read fine on a 14 m wide road

func set_rain(on: bool, p_wetness: float) -> void:
	super.set_rain(on, p_wetness)
	var look := theme as RedlineWorldLook
	if _road_mat != null:
		_road_mat.set_shader_parameter("wetness", maxf(look.base_wetness if look != null else 0.0, p_wetness if on else 0.0))
	if roadside != null:
		roadside.wet(p_wetness if on else 0.0)

# ------------------------------------------------------------------ layout getters

func get_spawn_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in NetConstants.MAX_KARTS:
		out.append(_grid_pos(i))
	return out

func spawn_heading(i: int) -> float:
	return path.heading_at(_grid_s(i))

func _grid_s(i: int) -> float:
	return path.length - track_def.grid_rows_gap * float(i / 2 + 1)

func _grid_pos(i: int) -> Vector3:
	var s := _grid_s(i)
	var lane := track_def.grid_lane_offset * (-1.0 if i % 2 == 0 else 1.0)
	return path.pos_at(s) + path.right_at(path.index_at(s)) * lane

func get_waypoints() -> PackedVector3Array:
	var out := PackedVector3Array()
	var n := int(path.length / WAYPOINT_EVERY)
	for i in n:
		out.append(path.pos_at(float(i) * path.length / n))
	return out

func get_crate_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	var spread := track_def.road_width * 0.3
	for s: float in track_def.crate_rows:
		var r := path.right_at(path.index_at(s))
		for k in track_def.crate_row_count:
			var t := 0.0 if track_def.crate_row_count == 1 else float(k) / (track_def.crate_row_count - 1) * 2.0 - 1.0
			out.append(path.pos_at(s) + r * spread * t)
	return out

func get_beacon_point() -> Vector3:
	return path.pos_at(path.length * 0.5)

## The winner crossed the line: fireworks over the gantry and a cheer from the stand (1.0.17).
func celebrate() -> void:
	var fw := find_child("Fireworks", true, false) as Fireworks
	if fw != null:
		fw.launch()
	var crowd := find_child("CrowdSound", true, false) as CrowdSound
	if crowd != null:
		crowd.cheer()

## Countdown lamps on the gantry: `red` lit red, or all green when `go`.
func set_start_lights(red: int, go: bool) -> void:
	for i in _light_mats.size():
		var c := LIGHT_GREEN if go else (LIGHT_RED if i < red else LIGHT_OFF)
		_light_mats[i].albedo_color = c
		_light_mats[i].emission = c
		_light_mats[i].emission_energy_multiplier = LIGHT_ENERGY if (go or i < red) else 0.2

# ------------------------------------------------------------------ builders

## What the road mirrors when it is wet, and the street lamps on it (2.1; see race_road.gdshader).
func _wet_road(look: RedlineWorldLook) -> void:
	if look == null:
		return
	var out := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + LAMP_SETBACK - LAMP_ARM
	var lamp := look.lamp_color if look.night else Color.BLACK
	var set_to := {"noise_tex": SurfaceValues.NOISE, "tint": look.road_tint if look.night else Color.WHITE,
		"gain": NIGHT_ROAD if look.night else maxf(DAY_ROAD, look.road_gain), "sky_low": look.sky_low * (1.0 if look.night else 0.3),
		"side_light": look.mirror_side, "side_dark": look.mirror_dark, "side_height": look.mirror_side_height,
		"lamp_color": lamp, "lamp_every": path.length / int(path.length / LAMP_EVERY), "lamp_out": out, "lamp_high": LAMP_HEIGHT,
		"lamp_gain": 1.0, "wetness": look.base_wetness}
	for k: String in set_to:
		_road_mat.set_shader_parameter(k, set_to[k])

## The road ribbon in chunks of ROAD_CHUNK samples: the Mobile renderer caps the lights per mesh, so
## a lamp lights the stretch it stands by, not one lap-long mesh. All chunks share one material.
func _build_road() -> void:
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = ROAD_SHADER
	_road_mat.set_shader_parameter("albedo_tex", load(ASPHALT + "albedo.jpg"))
	_road_mat.set_shader_parameter("normal_tex", load(ASPHALT + "normal.jpg"))
	_road_mat.set_shader_parameter("orm_tex", load(ASPHALT + "orm.jpg"))
	_road_mat.set_shader_parameter("road_width", track_def.road_width)
	_road_mat.set_shader_parameter("lap_length", path.length)
	_wet_road(theme as RedlineWorldLook)
	road = MeshInstance3D.new()  # parent of the chunks (tests and themes find "Road")
	road.name = "Road"
	add_child(road)
	var n := path.count()
	var start := 0
	while start < n:
		var end := mini(start + ROAD_CHUNK, n)
		var mi := MeshInstance3D.new()
		mi.name = "RoadChunk%d" % (start / ROAD_CHUNK)
		mi.mesh = _ribbon(start, end)
		mi.material_override = _road_mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		road.add_child(mi)
		start = end

func _ribbon(from: int, to: int) -> ArrayMesh:
	var half_w := track_def.road_width * 0.5
	var n := path.count()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(from, to + 1):
		var k := i % n
		var p := path.positions[k]
		var r := path.right_at(k)
		var s := path.length if i == n else path.dists[k]
		st.set_uv(Vector2(0.0, s))
		st.set_normal(Vector3.UP)
		st.add_vertex(p - r * half_w + Vector3.UP * ROAD_Y)
		st.set_uv(Vector2(1.0, s))
		st.set_normal(Vector3.UP)
		st.add_vertex(p + r * half_w + Vector3.UP * ROAD_Y)
	for i in to - from:
		var a := i * 2
		st.add_index(a)
		st.add_index(a + 2)
		st.add_index(a + 1)
		st.add_index(a + 1)
		st.add_index(a + 2)
		st.add_index(a + 3)
	st.generate_tangents()
	return st.commit()

## Night venues: lamp posts outside the barriers, alternating sides. Heads glow; the light on the
## road is a painted pool (one additive MultiMesh), not a real light: no per-pixel lighting cost.
func _build_lamps() -> void:
	var n := int(path.length / LAMP_EVERY)
	var post_xf: Array = []
	var head_off := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + LAMP_SETBACK
	for i in n:
		var s := (float(i) + 0.5) * path.length / n
		var side := 1.0 if i % 2 == 0 else -1.0
		var idx := path.index_at(s)
		var r := path.right_at(idx)
		var base := path.pos_at(s) + r * side * head_off
		var face := Basis(Vector3.UP, path.heading_at(s) + (PI * 0.5 if side > 0.0 else -PI * 0.5))
		post_xf.append(Transform3D(face, base))
	var steel := ThemeKit.flat(Color(0.18, 0.19, 0.2), 0.5, 0.6)
	var glow := ThemeKit.flat(theme.lamp_color, 0.3, 0.0, 6.0)
	var post := ThemeKit.compose([
		[ThemeKit.cone(0.12, 0.09, LAMP_HEIGHT, 8), ThemeKit.xf(Vector3(0, LAMP_HEIGHT * 0.5, 0)), steel],
		[ThemeKit.box(Vector3(0.12, 0.12, LAMP_ARM)), ThemeKit.xf(Vector3(0, LAMP_HEIGHT, -LAMP_ARM * 0.5)), steel],
		[ThemeKit.box(Vector3(0.5, 0.14, 0.9)), ThemeKit.xf(Vector3(0, LAMP_HEIGHT - 0.1, -LAMP_ARM)), glow]])
	ThemeKit.scatter(self, "LampPosts", post, post_xf)

func _build_kerbs() -> void:
	var half_w := track_def.road_width * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := path.count()
	var quads := 0
	for i in n:
		if not _kerbed(i):
			continue
		var c := KERB_RED if i % 2 == 0 else KERB_WHITE
		for side: float in [-1.0, 1.0]:
			var outer := half_w * side
			var inner := (half_w - track_def.kerb_width) * side
			var p0 := path.positions[i]
			var p1 := path.positions[(i + 1) % n]
			var r0 := path.right_at(i)
			var r1 := path.right_at((i + 1) % n)
			var v := [p0 + r0 * inner, p0 + r0 * outer, p1 + r1 * outer, p1 + r1 * inner]
			for idx: int in [0, 1, 2, 0, 2, 3] if side > 0.0 else [0, 2, 1, 0, 3, 2]:
				st.set_color(c)
				st.set_normal(Vector3.UP)
				st.add_vertex((v[idx] as Vector3) + Vector3.UP * KERB_Y)
			quads += 1
	if quads == 0:
		return
	var mi := MeshInstance3D.new()
	mi.name = "Kerbs"
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.55
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## One barrier body per side: a box shape every `barrier_segment` metres, drawn as ONE merged mesh.
## On the inside of a hairpin the offset line folds back on itself; those points are skipped.
func _build_barrier(side: float, mat: Material) -> void:
	var off := (track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS * 0.5) * side
	var body := StaticBody3D.new()
	body.name = "WallL" if side < 0.0 else "WallR"
	body.collision_layer = ArenaBuilder.WORLD_LAYER
	body.collision_mask = 0
	add_child(body)
	var pts: Array[Vector3] = []
	var inward: Array[Vector3] = []  # towards the road (1.0.1 baked AO strip)
	var n := path.count()
	for i in n:
		var p := path.positions[i] + path.right_at(i) * off
		if not pts.is_empty():
			var step := p - pts[-1]
			if step.dot(path.dirs[i]) <= 0.0:
				continue  # folded inside a tight bend
		pts.append(p)
		inward.append(-path.right_at(i) * side)
	var ao: Array = []
	for i in pts.size():
		var j := (i + 1) % pts.size()
		ao.append([pts[i] + inward[i] * BARRIER_THICKNESS * 0.5, pts[j] + inward[j] * BARRIER_THICKNESS * 0.5, inward[i], inward[j]])
	add_child(BakedAO.ground_strip("WallAO" + ("L" if side < 0.0 else "R"), ao))
	var segs: Array[Vector3] = []
	var acc := 0.0
	segs.append(pts[0])
	for i in range(1, pts.size()):
		acc += pts[i].distance_to(pts[i - 1])
		if acc >= track_def.barrier_segment:
			segs.append(pts[i])
			acc = 0.0
	segs.append(pts[0])
	var h := track_def.barrier_height
	var wall := MeshJoin.new()
	for i in range(segs.size() - 1):
		var a := segs[i]
		var b := segs[i + 1]
		var len := a.distance_to(b)
		if len < 0.05:
			continue
		var mid := (a + b) * 0.5 + Vector3.UP * h * 0.5
		var basis := Basis.looking_at((b - a).normalized(), Vector3.UP)
		var box := BoxShape3D.new()
		box.size = Vector3(BARRIER_THICKNESS, h, len + BARRIER_THICKNESS)  # overlap: no gaps at joints
		var cs := CollisionShape3D.new()
		cs.shape = box
		cs.transform = Transform3D(basis, mid)
		body.add_child(cs)
		var bm := BoxMesh.new()
		bm.size = box.size
		wall.add(bm, Transform3D(basis, mid))
	var mi := MeshInstance3D.new()
	mi.name = "BarrierMesh"
	mi.mesh = BakedAO.shade_by_height(wall.arrays(), h)  # darker towards its foot (1.0.1)
	if mat != null:
		mi.material_override = BakedAO.with_vertex_ao(mat)
	body.add_child(mi)

## Trackside blocks and corner poles, far enough from every part of the road that themes can turn
## them into anything without touching the racing surface.
func _build_scenery(metal: Material) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track_def.id)
	var half := tiles * tile_size * 0.5
	var placed := 0
	var tries := 0
	var clear := track_def.road_width * 0.5 + track_def.runoff + SCENERY_CLEAR
	while placed < SCENERY_COUNT and tries < 400:
		tries += 1
		var s := rng.randf() * path.length
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var p := path.pos_at(s) + path.right_at(path.index_at(s)) * side * (clear + rng.randf_range(0.0, 8.0))
		if maxf(absf(p.x), absf(p.z)) > half - 8.0:
			continue
		if path.positions[path.closest(p)].distance_to(p) < clear:
			continue
		ArenaBuilder.box(self, Vector3(6.1, 2.6, 2.44),
			Transform3D(Basis(Vector3.UP, path.heading_at(s)), p + Vector3.UP * 1.3), metal, "Container")
		placed += 1
	for corner: Vector3 in [Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)]:
		var c := corner * (half - 6.0)
		var pole := ArenaBuilder.box(self, Vector3(0.4, 9.0, 0.4), Transform3D(Basis(), c + Vector3(0, 4.5, 0)),
			null, "FloodPole")
		pole.collision_layer = ArenaBuilder.WORLD_LAYER

## Start/finish gantry over s = 0: two pillars outside the barriers, a beam, five countdown lamps.
func _build_gantry() -> void:
	var g := Node3D.new()
	g.name = "StartGantry"
	add_child(g)
	g.position = path.pos_at(0.0)
	g.rotation.y = path.heading_at(0.0)
	var span := track_def.road_width + (track_def.runoff + BARRIER_THICKNESS) * 2.0 + 1.0
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.2, 0.21, 0.23)
	steel.metallic = 0.7
	steel.roughness = 0.4
	for side: float in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		pillar.mesh = ThemeKit.box(Vector3(0.6, GANTRY_HEIGHT, 0.6))
		pillar.position = Vector3(side * span * 0.5, GANTRY_HEIGHT * 0.5, 0)
		pillar.material_override = steel
		g.add_child(pillar)
	var beam := MeshInstance3D.new()
	beam.mesh = ThemeKit.box(Vector3(span + 0.6, 1.2, 0.6))
	beam.position = Vector3(0, GANTRY_HEIGHT, 0)
	var fw := Fireworks.new()  # 1.0.17: for the winner
	fw.name = "Fireworks"
	fw.position = Vector3(0, GANTRY_HEIGHT, 0)
	g.add_child(fw)
	beam.material_override = steel
	g.add_child(beam)
	for i in START_LIGHTS:
		var lamp := MeshInstance3D.new()
		lamp.mesh = ThemeKit.sphere(0.32)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lamp.material_override = m
		lamp.position = Vector3((float(i) - (START_LIGHTS - 1) * 0.5) * 0.9, GANTRY_HEIGHT, 0.35)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(lamp)
		_lights.append(lamp)
		_light_mats.append(m)
	set_start_lights(0, false)

# ------------------------------------------------------------------ trackside (0.12.4)

## Is `p` at least `margin` beyond the barrier line of every part of the road?
func _clear_of_road(p: Vector3, margin: float) -> bool:
	var q := Vector3(p.x, 0.0, p.z)
	var half := tiles * tile_size * 0.5
	if maxf(absf(q.x), absf(q.z)) > half - 2.0:
		return false
	return path.positions[path.closest(q)].distance_to(q) > track_def.road_width * 0.5 + track_def.runoff + margin

## Outer side of the bend at sample i: +1 = right of the driving direction.
const TV_SPACING := 55.0  ## m of circuit per TV camera (1.0.22 victory lap)
const TV_SETBACK := 7.0  ## m outside the barrier
const TV_HEIGHT := 4.5  ## m above the road
var _tv: PackedVector3Array = PackedVector3Array()

## Where the TV cameras stand: around the circuit, outside the barriers (on the outside of bends),
## clear of any other stretch of road.
func tv_camera_points() -> PackedVector3Array:
	if not _tv.is_empty():
		return _tv
	var count := maxi(4, int(path.length / TV_SPACING))
	var off := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + TV_SETBACK
	for k in count:
		var s := path.length * k / count
		var i := path.index_at(s)
		var first := _outer_side(i) if path.radius_at(i) < TYRE_RADIUS * 4.0 else (1.0 if k % 2 == 0 else -1.0)
		for side: float in [first, -first]:
			var p := path.pos_at(s) + path.right_at(i) * side * off
			if _clear_of_road(p, TV_SETBACK * 0.5):
				_tv.append(p + Vector3.UP * TV_HEIGHT)
				break
	return _tv

func _outer_side(i: int) -> float:
	var n := path.count()
	return 1.0 if path.dirs[posmod(i - 2, n)].cross(path.dirs[(i + 2) % n]).y > 0.0 else -1.0

func _build_grandstand() -> void:
	var base_off := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + GRAND_SETBACK
	var depth := GRAND_TIERS * GRAND_TIER_D
	for s0: float in GRAND_STARTS:
		for side: float in [1.0, -1.0]:
			var a := path.pos_at(s0)
			var b := path.pos_at(s0 + GRAND_LENGTH)
			var along := (b - a).normalized()
			var away := along.cross(Vector3.UP).normalized() * side
			var origin := (a if side > 0.0 else b) + away * base_off
			var x_axis := Vector3.UP.cross(away)  # right-handed: x along the stand, z away from the road
			var footprint: Array[Vector3] = []
			var ok := true
			for k in 7:
				for d: float in [0.0, depth]:
					var c := origin + x_axis * (GRAND_LENGTH * k / 6.0) + away * d
					footprint.append(c)
					ok = ok and _clear_of_road(c, GRAND_SETBACK * 0.5)
			if ok:
				_make_grandstand(Transform3D(Basis(x_axis, Vector3.UP, away), origin), footprint)
				return

## How one spectator stands: turned a little, slim or broad, tall or short. Never mirrored (inside out).
static func spectator_turn(rng: RandomNumberGenerator) -> Basis:
	var turn := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5))
	return turn * Basis.from_scale(Vector3(0.93 if rng.randf() < 0.5 else 1.07, rng.randf_range(0.92, 1.08), 1.0))

func _make_grandstand(xform: Transform3D, footprint: Array[Vector3]) -> void:
	var g := Node3D.new()
	g.name = "Grandstand"
	g.transform = xform
	g.set_meta("footprint", footprint)
	add_child(g)
	var night := theme is RedlineWorldLook and (theme as RedlineWorldLook).night
	var con := Color(0.3, 0.3, 0.32, 0.9)
	var steel := Color(0.12, 0.13, 0.15, 0.45)
	var depth := GRAND_TIERS * GRAND_TIER_D
	var top := GRAND_TIERS * GRAND_TIER_H + GRAND_ROOF_CLEAR
	var mid := GRAND_LENGTH * 0.5
	var parts: Array = []  # REDLINE's stand (2.1), at this one's size
	for t in GRAND_TIERS:
		var h := GRAND_TIER_H * (t + 1)
		parts.append([RedlineKit.box(Vector3(GRAND_LENGTH, h, GRAND_TIER_D)), RedlineKit.at(mid, h * 0.5, GRAND_TIER_D * (t + 0.5)), con])
	parts.append([RedlineKit.box(Vector3(GRAND_LENGTH, top, 0.3)), RedlineKit.at(mid, top * 0.5, depth + 0.15), con])
	parts.append([RedlineKit.box(Vector3(GRAND_LENGTH + 1.0, 0.18, depth + 2.0)), RedlineKit.at(mid, top, depth * 0.5 - 0.5, Basis(Vector3.RIGHT, -0.105)), steel, 0.0, 0.5])
	parts.append([RedlineKit.box(Vector3(GRAND_LENGTH + 1.0, 0.26, 0.1)), RedlineKit.at(mid, top - 0.34, -1.5), Color(1.0, 0.08, 0.08, 0.4), 2.2 if night else 0.25])
	parts.append([RedlineKit.box(Vector3(GRAND_LENGTH, 0.8, 0.1)), RedlineKit.at(mid, 0.6, -0.08), Color(0.5, 0.03, 0.04, 0.5)])
	for k in 5:
		var x := GRAND_LENGTH * k / 4.0
		parts.append([RedlineKit.box(Vector3(0.2, top, 0.2)), RedlineKit.at(x, top * 0.5, depth - 0.1), steel, 0.0, 0.5])
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(x, top - 1.6, depth), Vector3(x, top - 0.2, -1.0), 0.16), steel, 0.0, 0.5])
		if night:
			parts.append([RedlineKit.box(Vector3(1.8, 0.08, 0.26)), RedlineKit.at(clampf(x, 1.2, GRAND_LENGTH - 1.2), top - 0.3, 1.4), Color(1, 0.95, 0.85, 0.3), 3.0])
	var mi := MeshInstance3D.new()
	mi.name = "Stand"
	mi.mesh = RedlineKit.build(parts)
	g.add_child(mi)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(track_def.id) + 7
	var xforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	for t in GRAND_TIERS:
		var x := CROWD_SPACING * 0.5
		while x < GRAND_LENGTH:
			if rng.randf() < CROWD_FILL:
				xforms.append(Transform3D(spectator_turn(rng), Vector3(x + rng.randf_range(-0.1, 0.1),
					GRAND_TIER_H * (t + 1) - 0.05, GRAND_TIER_D * (t + 0.55))))
				colors.append(RedlineWorld.CLOTHES[rng.randi() % RedlineWorld.CLOTHES.size()])
			x += CROWD_SPACING
	var mat := SoftLight.people({"lift": 0.35 if night else 0.0})
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = RedlineWorld.person_mesh(mat)
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "Crowd"
	crowd.multimesh = mm
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(crowd)
	if MatchSession.force_audio or DisplayServer.get_name() != "headless":  # 1.0.17: a crowd you hear
		var voice := CrowdSound.new()
		g.add_child(voice)
		voice.position = Vector3(GRAND_LENGTH * 0.5, GRAND_TIER_H * 2.0, GRAND_TIER_D)
		voice.setup(self, mat, path.dist_of(path.closest(g.transform * voice.position)))

## Stacks of tyres just outside the barrier on the outer side of every tight bend (one MultiMesh).
func _build_tyre_walls() -> void:
	var off := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + TYRE_SETBACK
	var n := path.count()
	var xforms: Array = []
	var patches: Array = []  # contact AO under each stack (1.0.1)
	for i in n:
		if path.radius_at(i) > TYRE_RADIUS:
			continue
		var side := _outer_side(i)
		for half_step: float in [0.0, 0.5]:
			var s := path.dists[i] + half_step * track_def.sample_step
			var base := path.pos_at(s) + path.right_at(path.index_at(s)) * side * off
			if not _clear_of_road(base, 0.2):
				continue
			for k in TYRE_STACK:
				xforms.append(Transform3D(Basis(Vector3.UP, float(k) * 0.7), base + Vector3.UP * (TYRE_RING * (k + 0.5))))
			patches.append(Transform3D(Basis().scaled(Vector3(TYRE_PATCH, 1, TYRE_PATCH)), base + Vector3.UP * ScannedProps.CONTACT_Y))
	if xforms.is_empty():
		return
	var tyre := CylinderMesh.new()
	tyre.top_radius = 0.42
	tyre.bottom_radius = 0.42
	tyre.height = TYRE_RING * 0.95
	tyre.radial_segments = TYRE_SIDES
	tyre.rings = 0
	tyre.material = ThemeKit.flat(Color(0.08, 0.08, 0.09), 0.92)
	ThemeKit.scatter(self, "TyreWalls", tyre, xforms)
	BakedAO.switched(ThemeKit.scatter(self, "TyreWallsAO", ScannedProps._contact_quad(), patches))

## 3-2-1 braking boards on the outside before each tight bend (one MultiMesh per number).
func _build_brake_boards() -> void:
	var off := track_def.road_width * 0.5 + track_def.runoff + BARRIER_THICKNESS + BOARD_SETBACK
	var n := path.count()
	var by_num := {3: [], 2: [], 1: []}
	var last_entry := -INF
	for i in n:
		var entry := path.radius_at(i) <= track_def.kerb_radius and path.radius_at(posmod(i - 1, n)) > track_def.kerb_radius
		if not entry or path.dists[i] - last_entry < BOARD_MIN_GAP:
			continue
		last_entry = path.dists[i]
		var side := _outer_side(i)
		for k in BOARD_DISTANCES.size():
			var s := path.dists[i] - BOARD_DISTANCES[k]
			var idx := path.index_at(s)
			var p := path.pos_at(s) + path.right_at(idx) * side * off
			if not _clear_of_road(p, 0.3):
				continue
			var face := -path.dir_at(s)  # the board faces the cars coming towards it
			by_num[BOARD_DISTANCES.size() - k].append(Transform3D(Basis(Vector3.UP.cross(face), Vector3.UP, face), p))
	for num: int in by_num:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = _board_texture(num)
		mat.roughness = 0.6
		var post := ThemeKit.flat(Color(0.3, 0.3, 0.32), 0.6, 0.5)
		var board := QuadMesh.new()
		board.size = Vector2(0.9, 1.3)
		var mesh := ThemeKit.compose([[board, ThemeKit.xf(Vector3(0, 1.75, 0)), mat],
			[ThemeKit.cone(0.05, 0.05, 1.2, 6), ThemeKit.xf(Vector3(0, 0.6, -0.05)), post]])
		var mmi := ThemeKit.scatter(self, "BrakeBoards%d" % num, mesh, by_num[num])
		mmi.name = "BrakeBoards%d" % num

## White board with `n` black diagonal stripes (the 3-2-1 countdown to a braking point).
static func _board_texture(n: int) -> ImageTexture:
	var w := 48
	var h := 72
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.95, 0.95, 0.95))
	for y in h:
		for x in w:
			if x < 2 or y < 2 or x >= w - 2 or y >= h - 2:
				img.set_pixel(x, y, Color(0.05, 0.05, 0.05))
				continue
			var band := int(floor(float(y - x * 0.6 + w) / (float(h) / (n * 2 + 1)))) - 1
			if band >= 0 and band < n * 2 and band % 2 == 1:
				img.set_pixel(x, y, Color(0.05, 0.05, 0.05))
	return ImageTexture.create_from_image(img)
