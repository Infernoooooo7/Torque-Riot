class_name RedlineWorld
extends RefCounted
## Builds what a REDLINE circuit looks like: road, barriers, start gantry and (per world, in a script
## named after the def's environment) everything round it. All geometry is generated, cut into chunks
## along the lap with visibility ranges, and shares a handful of materials.

const CONCRETE_DAY := 9.0  ## the picture is of dark, wet blocks: this makes it the grey of a road barrier
const CONCRETE_NIGHT := 3.6
const STONE_DAY := 2.4
const STONE_NIGHT := 1.4
const LAID := "res://assets/textures/castle_wall_slates/castle_wall_slates_albedo.jpg"
const LAID_STONE := -1.0  ## a glow below 0 tells strip.gdshader to lay courses of stone
const CHUNK := 96  ## path samples per road / barrier mesh
const ROAD_FAR := 900.0  ## m a road chunk stays drawn
const BARRIER_FAR := 560.0
const CELL := 220.0  ## m: scenery is grouped into squares this big
const ACROSS: Array[float] = [-1.0, -0.5, 0.0, 0.5, 1.0]
const ASPHALT := "res://assets/textures/asphalt_track/asphalt_track_"
const CONCRETE := "res://assets/textures/concrete_block_wall/concrete_block_wall_albedo.jpg"
const CHIPS := "res://assets/textures/sandstone_cracks/sandstone_cracks_normal.jpg"

var t: RedlineTrack
var path: TrackPath
var def: RedlineTrackDef
var look: RedlineWorldLook
var light: RoadLight
var root: Node3D
var rng := RandomNumberGenerator.new()
var road_mat: ShaderMaterial
var strip_mat: ShaderMaterial
var stone_mat: ShaderMaterial  ## cut stone for RedlineKit meshes: arches, piers, portals
var storm_mats: Array[ShaderMaterial] = []  ## get "wetness" with the weather
var timings: Dictionary = {}  ## step -> ms (tests and the report read it)
var _near: Dictionary = {}  ## Vector2i cell -> PackedInt32Array of path samples
var _halo_xf: Array[Transform3D] = []
var _halo_col := PackedColorArray()
var _halos: Array[Node3D] = []
var mist: Array[Node3D] = []  ## banks, valleys, tunnels (graphics brief, effect 9)
var beams: Array[Node3D] = []  ## sunlight through gaps
var _stormy: bool = false
var coarse: float = 0.0  ## m: smallest square scenery is grouped into (a RIOT yard sees it all at once)
var _grass: Array[Node] = []  ## not on LOW
var _scaled: Array = []  ## [MultiMesh, count]: scenery thinned by the preset
var roadside: Roadside  ## plants, stones and clutter behind the barriers (null: none, or a RIOT yard)
var drift: CPUParticles3D  ## petals, dust: always in the air ahead of the camera (null = clear air)

static func create(track: RedlineTrack) -> RedlineWorld:
	var file := "res://src/redline/world/%s.gd" % track.def3.environment
	var w: RedlineWorld = (load(file) as GDScript).new() if ResourceLoader.exists(file) else RedlineWorld.new()
	w.t = track
	w.path = track.path
	w.def = track.def3
	w.look = track.theme as RedlineWorldLook
	return w

func build() -> void:
	rng.seed = hash(def.id)
	root = Node3D.new()
	root.name = "World"
	t.add_child(root)
	root.tree_exiting.connect(RedlineMaterials.mirror_world.bind(null))
	light = RoadLight.new(path.length)
	if look.night:
		light.fill(night_glow())
	_index_path()
	_materials()
	for step: Array in [["road", _road], ["barriers", _barriers], ["scenery", dress], ["roadside", _roadside], ["mist", _mist], ["sunbeams", _sun_beams], ["street lamps", _street_lamps], ["trackside", _trackside], ["gantry", _gantry], ["light", _finish_light]]:
		if RedlineWorldAhead.given_up():
			break
		var t0 := Time.get_ticks_usec()
		(step[1] as Callable).call()
		timings[step[0]] = (Time.get_ticks_usec() - t0) / 1000.0
	finished()

## Built, or given up: nothing may hold on to this world any more, or it would never go.
func finished() -> void:
	pass

# ------------------------------------------------------------------ beside the road (Roadside)

func _roadside() -> void:
	var place := RedlineRoadside.new(self)
	var what := place.look()
	if what != null:
		roadside = Roadside.new(place, what, root)
		roadside.wet(look.base_wetness)

## Where something stands `out` m beyond the barrier at `s` m round the lap; INF where nothing can.
func stand_on(_s: float, _side: float, _out: float) -> Vector3:
	return Vector3.INF

func paved_at(_p: Vector3) -> bool:
	return false

const MOUTH := 6  ## samples of road kept clear before and after a roof

func under_roof(i: int) -> bool:
	return t.covered_at(i) or t.covered_at(posmod(i - MOUTH, path.count())) or t.covered_at(posmod(i + MOUTH, path.count()))

## A building (or whatever a world has put up) within `r` m.
func built_on(_p: Vector3, _r: float) -> bool:
	return false

# ------------------------------------------------------------------ for the world scripts to override

func dress() -> void:
	pass

## Barrier look at a sample: concrete, neon, rail, glass, railing or none.
func barrier(_i: int, _side: float) -> StringName:
	return &"concrete"

## Sunlight that finds its way to the road, by the hour: the moon's is a trace of it.
func sunlight(c: Color) -> Color:
	return c * MOONLIGHT if look.night else c

## The sun on the water (water.gdshader), or the moon's path across it.
func water_light(c: Color, glitter: float) -> Dictionary:
	return {"sun_dir": Basis.from_euler(look.sun_rotation_deg * (PI / 180.0)).z, "sun_color": look.sun_color if look.night else c.lerp(look.sun_color, 0.5), "glitter": glitter * (0.22 if look.night else 1.0)}

const MOONLIGHT := 0.05
const NIGHT_SKY := Color(0.09, 0.115, 0.18)  ## on the road where no lamp reaches
const GALLERY_NIGHT := 2.4  ## a gallery's own lamps count for more once the sun is gone
const LAMP_EVERY_NIGHT := 38.0  ## m
const LAMP_ARM := 2.9  ## m from the pole to the light

## What the night sky itself sheds on the road.
func night_glow() -> Color:
	return NIGHT_SKY.lerp(look.lamp_color * 0.22, look.town * 0.6)

## A circuit raced at night that has no lamps of its own gets a row of them.
func own_lamps() -> bool:
	return false

func _street_lamps() -> void:
	if not look.night or own_lamps():
		return
	var steel := Color(0.12, 0.13, 0.15, 0.5)
	var lamp := RedlineKit.build([
		[RedlineKit.tube(0.13, 0.07, 10.0, 6), RedlineKit.at(0, 3.6, 0), steel, 0.0, 0.5],
		[RedlineKit.box(Vector3(3.2, 0.09, 0.12)), RedlineKit.at(-1.5, 8.6, 0), steel, 0.0, 0.5],
		[RedlineKit.box(Vector3(1.1, 0.07, 0.34)), RedlineKit.at(-LAMP_ARM, 8.54, 0), RedlineKit.rough(look.lamp_color, 0.3), 6.0]])
	var xf: Array[Transform3D] = []
	var n := int(path.length / LAMP_EVERY_NIGHT)
	for k in n:
		var s := (k + 0.5) * path.length / n
		var i := path.index_at(s)
		if t.covered_at(i) or t.covered_at(posmod(i + 2, path.count())) or t.covered_at(posmod(i - 2, path.count())):
			continue
		var side := 1.0 if k % 2 == 0 else -1.0
		xf.append(Transform3D(facing(i) * Basis(Vector3.UP, 0.0 if side > 0.0 else PI), edge(i, side, 0.8)))
		lamp_glow(i, side, 0.8 - LAMP_ARM, 8.5)
	scatter("StreetLamps", lamp, xf, 420.0)

## What a lamp over the road does to the air, the road and what a wet road mirrors.
func lamp_glow(i: int, side: float, out: float, high: float) -> void:
	var c := look.lamp_color
	var s := path.dists[i]
	halo(edge(i, side, out, high), 6.0, 6.0, c * 0.7)
	light.pool(s, 0.5 + side * 0.24, 21.0, 0.95, c * 1.05)
	light.mirror(side, s - 0.8, s + 0.8, high - 2.0, high + 1.5, c * 2.4)

func probe_spots() -> PackedFloat32Array:
	return PackedFloat32Array()

# ------------------------------------------------------------------ mist and sunbeams (Mist, data/mist.tres)

const BANK_CLEAR := 55.0  ## m from any barrier: a bank never stands between you and a rival or the next corner
const TUNNEL_HIGH := 6.6  ## m

## Banks of mist in the open, by world.
func _banks() -> void:
	pass

## Light that hangs in the air of the tunnels.
func tunnel_air() -> Color:
	return look.lamp_color * 0.3 if look.night else look.fog_color * 0.5

func _mist() -> void:
	_banks()
	var v := Mist.values()
	var xf: Array[Transform3D] = []
	for q in def.pieces("tunnel") + def.pieces("gallery"):
		var s := float(q["from"]) + v.tunnel_every * 0.7
		while s < float(q["to"]) - 8.0:
			var i := path.index_at(s)
			xf.append(Transform3D(facing(i) * Basis.from_scale(Vector3(wall_wide(i), TUNNEL_HIGH, 1.0)), path.positions[i]))
			s += v.tunnel_every
	if not xf.is_empty():
		mist.append_array(spread("MistTunnel", Mist.card(Mist.tunnel_material(look, tunnel_air())), xf, 260.0, 160.0))

func wall_wide(i: int) -> float:
	return t.wall_line(i) * 2.0

## scatter(), and what it made.
func spread(node_name: String, mesh: Mesh, xforms: Array[Transform3D], far: float, cell: float = CELL) -> Array[Node3D]:
	var before := root.get_child_count()
	scatter(node_name, mesh, xforms, far, [], [], false, false, cell)
	var out: Array[Node3D] = []
	for k in range(before, root.get_child_count()):
		out.append(root.get_child(k) as Node3D)
	return out

## A shaft of light over every patch of sun between two shades (SunBeams).
func _sun_beams() -> void:
	if look.night:
		return
	var v := Mist.values()
	var to_sun := t._moon.basis.z.normalized()
	var xf: Array[Transform3D] = []
	for b in SunBeams.of(def.environment, SunShadow.hour_of(def.environment, t.time)):
		var i := path.index_at(fposmod((b.x + b.y) * 0.5, 1.0) * path.length)
		var long := (b.y - b.x) * path.length
		var down := v.beam_top / maxf(to_sun.y, 0.3)
		var side := path.right_at(i) * v.beam_wide
		if path.dirs[i].cross(side).dot(-to_sun) < 0.0:
			side = -side  # never inside out
		xf.append(Transform3D(Basis(path.dirs[i] * long, side, -to_sun * down), path.positions[i] + to_sun * down))
	if xf.is_empty():
		return
	var quad := shaft_mesh()
	quad.surface_set_material(0, shader("shaft", {"tint": look.sun_color, "gain": v.beam, "open_top": 0.35, "near_clear": 12.0}))
	beams = spread("SunBeams", quad, xf, 210.0, 160.0)

## Unit prism of light: x along the road, y up or across, z the way the sun shines (0..1). Three slices.
static func shaft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-0.4, 0.0, 0.4]:
		for q: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			st.set_uv(q)
			st.set_normal(Vector3.RIGHT)
			st.add_vertex(Vector3(x, q.y - 0.5, q.x))
	return st.commit()

func on_storm(_on: bool) -> void:
	pass

# ------------------------------------------------------------------ materials

func shader(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://src/shaders/redline/%s.gdshader" % file)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m

func _materials() -> void:
	road_mat = shader("road", {"albedo_tex": load(ASPHALT + "albedo.jpg"), "normal_tex": load(ASPHALT + "normal.jpg"),
		"orm_tex": load(ASPHALT + "orm.jpg"), "noise_tex": SurfaceValues.NOISE, "lap": path.length,
		"mirror_top": RoadLight.MIRROR_TOP, "wetness": look.base_wetness, "asphalt": look.asphalt, "lamps": look.road_lamps, "bounce": look.road_bounce,
		"kerb_a": look.kerb_a, "kerb_b": look.kerb_b, "lamp_gain": look.lamp_gain, "snow": look.road_snow, "sky_low": look.sky_low * (1.0 if look.night else 0.3)})
	strip_mat = shader("strip", {"noise_tex": SurfaceValues.NOISE, "albedo_tex": load(CONCRETE), "normal_tex": load(CONCRETE.replace("albedo", "normal")), "orm_tex": load(CONCRETE.replace("albedo", "orm")),
		"stone_tex": load(LAID), "stone_normal": load(LAID.replace("albedo", "normal")), "stone_orm": load(LAID.replace("albedo", "orm")), "tex_gain": CONCRETE_NIGHT if look.night else CONCRETE_DAY, "stone_gain": STONE_NIGHT if look.night else STONE_DAY, "lap": path.length, "lamp_gain": look.lamp_gain,
		"glow_gain": look.glow_gain, "wetness": look.base_wetness})
	stone_mat = shader("masonry", {"noise_tex": SurfaceValues.NOISE, "chip_tex": load(CHIPS), "chip_orm": load(CHIPS.replace("normal", "orm")), "mortar": look.mortar, "wetness": look.base_wetness})
	storm_mats = [road_mat, strip_mat, stone_mat]

## What all worlds share now belongs to this one (it may have been built while another was driven).
func go_live() -> void:
	RedlineMaterials.mirror_world(look)
	RedlineKit.material().set_shader_parameter("noise_tex", SurfaceValues.NOISE)
	RedlineKit.material().set_shader_parameter("glow_gain", look.glow_gain)

## Things that move start when they stand in the game: a world may be built before that.
static func when_live(node: Node, start: Callable) -> void:
	if node.is_inside_tree():
		start.call()
	else:
		node.tree_entered.connect(start, CONNECT_ONE_SHOT)

func set_storm(on: bool, wet: float) -> void:
	for m in storm_mats:
		m.set_shader_parameter("wetness", maxf(look.base_wetness, wet) if on else look.base_wetness)
	if roadside != null:
		roadside.wet(maxf(look.base_wetness, wet) if on else look.base_wetness)
	_stormy = on
	on_storm(on)
	_show_beams(GraphicsSettings.current)

func _show_beams(p: GraphicsPreset) -> void:
	for b in beams:
		b.visible = not _stormy and (p == null or p.light_cones)

func _finish_light() -> void:
	var l := light.light_texture()
	road_mat.set_shader_parameter("road_light", l)
	road_mat.set_shader_parameter("mirror_tex", light.mirror_texture())
	road_mat.set_shader_parameter("sun_tex", SunShadow.baked(t.def3.environment, t.time))
	strip_mat.set_shader_parameter("road_light", l)

func apply_graphics(p: GraphicsPreset) -> void:
	for h in _halos:
		h.visible = p.light_cones
	for m in mist:
		m.visible = p.fog_cards
	_show_beams(p)
	if roadside != null:
		roadside.apply(p)
	if _stormy:
		on_storm(true)
	if drift != null:
		drift.emitting = p.prop_density > 0.5
		drift.visible = drift.emitting
	for g in _grass:
		(g as Node3D).visible = p.prop_density > 0.5
	for e: Array in _scaled:
		(e[0] as MultiMesh).visible_instance_count = -1 if p.prop_density >= 1.0 else int(ceil(int(e[1]) * p.prop_density))

const DRIFT_BOX := Vector3(26, 7, 46)
const DRIFT_AHEAD := 52.0  ## m

## Small things that hang in the air: `amount` quads of `size`, falling at `fall`, blown by `wind`.
func drifting(amount: int, size: Vector2, colors: Gradient, wind: Vector3, tumble: float, life: float) -> void:
	drift = CPUParticles3D.new()
	drift.name = "Drift"
	drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.amount = amount
	drift.lifetime = life
	drift.preprocess = life
	drift.local_coords = false
	drift.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	drift.emission_box_extents = DRIFT_BOX
	drift.direction = wind.normalized()
	drift.spread = 24.0
	drift.gravity = Vector3.ZERO
	drift.initial_velocity_min = wind.length() * 0.6
	drift.initial_velocity_max = wind.length() * 1.3
	drift.angle_max = 360.0
	drift.angular_velocity_min = -tumble
	drift.angular_velocity_max = tumble
	drift.scale_amount_min = 0.6
	drift.scale_amount_max = 1.4
	drift.color_initial_ramp = colors
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = RedlineTrack._flake()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.0
	m.distance_fade_max_distance = 6.0
	q.material = m
	drift.mesh = q
	drift.custom_aabb = AABB(-DRIFT_BOX * 4.0, DRIFT_BOX * 8.0)
	root.add_child(drift)

# ------------------------------------------------------------------ road and barriers

func _road() -> void:
	var n := path.count()
	var holder := Node3D.new()
	holder.name = "Road"
	root.add_child(holder)
	var from := 0
	while from < n:
		var to := mini(from + CHUNK, n)
		var v := PackedVector3Array()
		var nn := PackedVector3Array()
		var tg := PackedFloat32Array()
		var uv := PackedVector2Array()
		var u2 := PackedVector2Array()
		var c := PackedColorArray()
		var idx := PackedInt32Array()
		for i in range(from, to + 1):
			var k := i % n
			var a := path.across_at(k)
			var up := path.up_at(k)
			var half := path.width_at(k) * 0.5
			var reach := t.wall_line(k) + 0.1
			var line := t.line_offset(k)
			var kerb := Color(t.kerb_at(k, -1.0), t.kerb_at(k, 1.0), 0)
			var s := path.length if i == n else path.dists[k]
			for x in ACROSS:
				v.append(path.positions[k] + a * reach * x)
				nn.append(up)
				tg.append_array([a.x, a.y, a.z, 1.0])
				uv.append(Vector2(reach * x, s))
				u2.append(Vector2(half, line))
				c.append(kerb)
		var w := ACROSS.size()
		for i in to - from:
			for x in w - 1:
				var q := i * w + x
				idx.append_array([q, q + w, q + 1, q + 1, q + w, q + w + 1])
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = nn
		arr[Mesh.ARRAY_TANGENT] = tg
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = u2
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		add_mesh(m, road_mat, "Road%d" % (from / CHUNK), ROAD_FAR, false, holder)
		from = to

## What each barrier is made of: [x outward, y, colour (alpha: concrete), glow].
func barrier_profile(kind: StringName, side: float) -> Array:
	var con := Color(0.62, 0.62, 0.63, 1.0)
	var dark := Color(0.16, 0.17, 0.19, 0.35)
	var steel := Color(0.55, 0.57, 0.6, 0.0)
	match kind:
		&"concrete":
			var mark := Color(0.7, 0.06, 0.05, 0.6) if side > 0.0 else Color(0.85, 0.85, 0.85, 0.6)
			return [[0.0, 0.0, con, 0.0], [0.05, 0.22, con, 0.0], [0.2, 0.42, con, 0.0], [0.27, 0.78, con, 0.0],
				[0.29, 0.98, mark, 0.0], [0.52, 0.98, con, 0.0], [0.72, 0.0, con, 0.0]]
		&"neon":
			var glow: Color = neon_color(side)
			return [[0.0, 0.0, dark, 0.0], [0.04, 0.52, dark, 0.0], [0.0, 0.56, glow, 2.6], [0.0, 0.66, glow, 2.6],
				[0.06, 0.7, dark, 0.0], [0.1, 1.02, dark, 0.0], [0.34, 1.02, dark, 0.0], [0.4, 0.0, dark, 0.0]]
		&"rail":
			return [[0.1, 0.38, steel, 0.0], [0.0, 0.44, steel, 0.0], [0.0, 0.52, steel, 0.0], [0.09, 0.58, steel, 0.0],
				[0.0, 0.64, steel, 0.0], [0.0, 0.72, steel, 0.0], [0.1, 0.78, steel, 0.0], [0.14, 0.58, steel, 0.0], [0.1, 0.38, steel, 0.0]]
		&"railing":
			return [[0.0, 0.0, con, 0.0], [0.05, 0.34, con, 0.0], [0.3, 0.34, con, 0.0], [], [0.1, 0.62, steel, 0.0],
				[0.08, 0.7, steel, 0.0], [0.2, 0.7, steel, 0.0], [0.2, 0.62, steel, 0.0], [], [0.08, 0.98, steel, 0.0],
				[0.06, 1.08, steel, 0.0], [0.22, 1.08, steel, 0.0], [0.22, 0.98, steel, 0.0]]
		&"stone":
			var st := Color(0.78, 0.7, 0.58, 1.0)
			var cap := st.lightened(0.2)
			return [[0.0, 0.0, st, LAID_STONE], [0.02, 0.8, st, LAID_STONE], [-0.05, 0.82, cap, LAID_STONE], [-0.05, 0.95, cap, LAID_STONE],
				[0.55, 0.95, cap, LAID_STONE], [0.5, 0.0, st, LAID_STONE]]
	return []

func neon_color(side: float) -> Color:
	return Color(0.1, 0.75, 1.0, 0.0) if side < 0.0 else Color(1.0, 0.12, 0.5, 0.0)

func _barriers() -> void:
	var n := path.count()
	var from := 0
	while from < n:
		var to := mini(from + CHUNK, n)
		var strip := RedlineStrip.new()
		for side: float in [-1.0, 1.0]:
			var a := from
			while a < to:  # runs of one kind
				var kind := barrier(a, side)
				var b := a + 4
				while b < to and barrier(b, side) == kind:
					b += 4
				b = mini(b, to)
				var prof := barrier_profile(kind, side)
				if not prof.is_empty():
					strip.sweep(path, a, b, 2 if path.radius_at((a + b) / 2) < 140.0 else 4, side, t.wall_line, prof)
				a = b
		if not strip.is_empty():
			add_mesh(strip.commit(), strip_mat, "Barrier%d" % (from / CHUNK), BARRIER_FAR, true)
		from = to
	for kind: StringName in [&"rail", &"railing"]:
		_posts(kind)

func _posts(kind: StringName) -> void:
	var xf: Array[Transform3D] = []
	for i in range(0, path.count(), 2):
		for side: float in [-1.0, 1.0]:
			if barrier(i, side) == kind:
				xf.append(Transform3D(Basis(Vector3.UP, path.heading_at(path.dists[i])), edge(i, side, 0.2)))
	if xf.is_empty():
		return
	var h := 0.82 if kind == &"rail" else 1.02
	var mesh := RedlineKit.build([[RedlineKit.box(Vector3(0.09, h, 0.12)), RedlineKit.at(0, h * 0.5, 0), Color(0.42, 0.44, 0.47, 0.5), 0.0, 0.6]])
	scatter("Posts_" + kind, mesh, xf, 190.0)

# ------------------------------------------------------------------ trackside, every world

const CHEVRON_RADIUS := 175.0
const CHEVRON_EVERY := 6  ## samples

func _trackside() -> void:
	_chevrons()
	flush_halos()

func flush_halos() -> void:
	if _halo_xf.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.material = shader("halo")
	var before := root.get_child_count()
	scatter("Halos", q, _halo_xf, 340.0, _halo_col)
	for i in range(before, root.get_child_count()):
		_halos.append(root.get_child(i))

## A soft glow in the air round something bright.
func halo(p: Vector3, w: float, h: float, c: Color) -> void:
	_halo_xf.append(Transform3D(Basis.from_scale(Vector3(w, h, 1)), p))
	_halo_col.append(c)

func chevron_color() -> Color:
	return Color(1.0, 0.75, 0.1, 0.4)

## One arrow board; `way` +1 points right, -1 left.
func _chevron_mesh(way: float) -> ArrayMesh:
	var c := chevron_color()
	var parts: Array = [[RedlineKit.box(Vector3(1.7, 1.25, 0.08)), RedlineKit.at(0, 1.75, 0), Color(0.03, 0.03, 0.035, 0.6)],
		[RedlineKit.box(Vector3(0.1, 1.2, 0.1)), RedlineKit.at(0, 0.6, -0.06), Color(0.2, 0.2, 0.22, 0.6), 0.0, 0.5]]
	for x: float in [-0.34, 0.34]:  # each arrow: two slanted bars, pointing to `way` x
		for y: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.6, 0.17, 0.05)), RedlineKit.at(x, 1.75 + y * 0.2, 0.05, Basis(Vector3.BACK, -y * way * 0.75)), c, 1.6])
	return RedlineKit.build(parts)

## Lit arrow boards on the outside of the bends: they rush at you and tell you which way it goes.
func _chevrons() -> void:
	var left: Array[Transform3D] = []
	var right: Array[Transform3D] = []
	for i in range(0, path.count(), CHEVRON_EVERY):
		if path.radius_at(i) > CHEVRON_RADIUS or t.covered_at(i):
			continue
		var turn := signf(path.curvatures[i])  # + = right-hander: the board stands on the left, points right
		var at := Transform3D(facing(i) * Basis(Vector3.UP, turn * 0.5), edge(i, -turn, 0.8, 0.2))
		(right if turn > 0.0 else left).append(at)
	for turn: float in [-1.0, 1.0]:  # a board for either way
		var xf := right if turn > 0.0 else left
		if not xf.is_empty():
			scatter("ChevronsR" if turn > 0.0 else "ChevronsL", _chevron_mesh(turn), xf, 300.0)

const STAND := Vector3(34.0, 0.62, 1.15)  ## length, tier height, tier depth
const TIERS := 7
const CLOTHES: Array[Color] = [Color(0.04, 0.045, 0.06), Color(0.5, 0.5, 0.52), Color(0.06, 0.09, 0.2), Color(0.35, 0.03, 0.03),
	Color(0.14, 0.13, 0.12), Color(0.5, 0.36, 0.1), Color(0.05, 0.17, 0.16), Color(0.25, 0.27, 0.3)]

## Someone in the stands, feet at the origin, looking down -Z (RIOT's stands use it too).
static func person_mesh(crowd: Material) -> ArrayMesh:
	var torso := CapsuleMesh.new()
	torso.radius = 0.21
	torso.height = 0.95
	torso.radial_segments = 6
	torso.rings = 1
	return RedlineKit.build([[torso, RedlineKit.at(0, 0.46, 0), Color.WHITE], [ThemeKit.sphere(0.12, -1.0, 6), RedlineKit.at(0, 1.05, 0), Color.WHITE, 1.0],
		[ThemeKit.sphere(0.125, -1.0, 6), RedlineKit.at(0, 1.1, 0.03), Color.WHITE, 2.0],
		[RedlineKit.box(Vector3(0.09, 0.5, 0.09)), RedlineKit.at(0.24, 0.95, -0.05, Basis(Vector3.BACK, -0.3)), Color.WHITE]], crowd)

## A covered stand full of people beside the road from distance `s` on.
func grandstand(s: float, side: float, out: float = 3.0, deep: float = 0.0) -> void:
	var a := edge(path.index_at(s), side, out)
	var b := edge(path.index_at(s + STAND.x), side, out)
	var x_axis := (b - a).normalized() * side
	var g := Node3D.new()
	g.name = "Grandstand"
	g.transform = Transform3D(Basis(x_axis, Vector3.UP, x_axis.cross(Vector3.UP)), (a + b) * 0.5 - Vector3.UP * 0.3)
	root.add_child(g)
	var con := Color(0.3, 0.3, 0.32, 0.9)
	var steel := Color(0.12, 0.13, 0.15, 0.45)
	var depth := TIERS * STAND.z
	var top := TIERS * STAND.y + 1.2
	var parts: Array = []
	for k in TIERS:
		var h := STAND.y * (k + 1) + 1.2
		parts.append([RedlineKit.box(Vector3(STAND.x, h, STAND.z)), RedlineKit.at(0, h * 0.5, STAND.z * (k + 0.5)), con])
	if deep > 0.0:  # stands on piers over water or a drop
		parts.append([RedlineKit.box(Vector3(STAND.x + 1.0, 1.2, depth + 4.0)), RedlineKit.at(0, -0.2, depth * 0.5 - 1.6), con])
		for k in 4:
			parts.append([RedlineKit.box(Vector3(1.4, deep, 1.4)), RedlineKit.at(STAND.x * (k / 3.0 - 0.5) * 0.9, -deep * 0.5, depth - 0.8), con.darkened(0.2)])
	parts.append([RedlineKit.box(Vector3(STAND.x + 1.5, 0.22, depth + 3.0)), RedlineKit.at(0, top + 3.6, depth * 0.5 - 0.6, Basis(Vector3.RIGHT, -0.07)), steel, 0.0, 0.5])
	parts.append([RedlineKit.box(Vector3(STAND.x + 1.5, 0.3, 0.12)), RedlineKit.at(0, top + 3.22, -2.15), Color(1.0, 0.08, 0.08, 0.4), 2.2 if look.night else 0.25])
	parts.append([RedlineKit.box(Vector3(STAND.x, 0.9, 0.12)), RedlineKit.at(0, 0.75, -0.1), Color(0.5, 0.03, 0.04, 0.5)])
	for k in 6:
		var x := STAND.x * (k / 5.0 - 0.5)
		parts.append([RedlineKit.box(Vector3(0.24, top + 3.6, 0.24)), RedlineKit.at(x, (top + 3.6) * 0.5, depth), steel, 0.0, 0.5])
		parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(x, top + 1.0, depth), Vector3(x, top + 3.3, -1.6), 0.2), steel, 0.0, 0.5])
		if look.night:
			parts.append([RedlineKit.box(Vector3(2.2, 0.08, 0.3)), RedlineKit.at(x * 0.9, top + 3.35, 2.0), Color(1, 0.95, 0.85, 0.3), 3.0])
	add_mesh(RedlineKit.build(parts), null, "Stand", 420.0, true, g)
	var crowd := SoftLight.people({"lift": 0.35 if look.night else 0.0})
	var person := person_mesh(crowd)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = person
	var seats: Array[Vector3] = []
	for k in TIERS:
		var x := -STAND.x * 0.5 + 0.5
		while x < STAND.x * 0.5 - 0.4:
			if rng.randf() < 0.86:
				seats.append(Vector3(x + rng.randf_range(-0.12, 0.12), STAND.y * (k + 1) + 1.15, STAND.z * (k + 0.5) + rng.randf_range(-0.15, 0.15)))
			x += 0.66
	for i in range(seats.size() - 1, 0, -1):  # mixed, so lower presets thin the crowd evenly
		var j := rng.randi_range(0, i)
		var keep := seats[i]
		seats[i] = seats[j]
		seats[j] = keep
	mm.instance_count = seats.size()
	_scaled.append([mm, seats.size()])
	var buf := PackedFloat32Array()
	for k in seats.size():
		var way := Basis(Vector3.UP, rng.randf_range(-0.5, 0.5)) * Basis.from_scale(Vector3(rng.randf_range(0.9, 1.1) * (1.0 if k % 2 == 0 else -1.0), rng.randf_range(0.92, 1.08), 1.0))
		var cloth := CLOTHES[rng.randi() % CLOTHES.size()]
		buf.append_array([way.x.x, way.y.x, way.z.x, seats[k].x, way.x.y, way.y.y, way.z.y, seats[k].y, way.x.z, way.y.z, way.z.z, seats[k].z, cloth.r, cloth.g, cloth.b, cloth.a])
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Crowd"
	mmi.multimesh = mm
	mmi.visibility_range_end = 220.0
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(mmi)
	if MatchSession.force_audio or DisplayServer.get_name() != "headless":
		var voice := CrowdSound.new()
		g.add_child(voice)
		voice.position = Vector3(0, 3.0, 2.0)
		voice.setup(t, crowd, s + STAND.x * 0.5)

# ------------------------------------------------------------------ helpers

## Point `out` metres outside the barrier line at a sample (on the road's own slope).
func edge(i: int, side: float, out: float = 0.0, up: float = 0.0) -> Vector3:
	var k := posmod(i, path.count())
	return path.positions[k] + path.across_at(k) * side * t.wall_line(k) + path.right_at(k) * side * out + Vector3.UP * up

func add_mesh(mesh: Mesh, mat: Material, node_name: String, far: float = 0.0, shadows: bool = false, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	if mat != null:
		mi.material_override = mat
	mi.visibility_range_end = far
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent != null else root).add_child(mi)
	RedlineWorldAhead.breathe()
	return mi

## MultiMeshes of `mesh`, one per CELL square, drawn while its centre is nearer than `far` (0 = always;
## one MultiMesh for everything then). `thin`: the preset's prop density applies.
func scatter(node_name: String, mesh: Mesh, xforms: Array[Transform3D], far: float, colors: PackedColorArray = [],
		custom: PackedColorArray = [], thin: bool = false, shadows: bool = false, cell: float = CELL) -> void:
	var groups := {}
	cell = maxf(cell, coarse)
	for i in xforms.size():
		assert(xforms[i].basis.determinant() >= 0.0, "a mirrored copy is drawn inside out: %s" % node_name)
		var o := xforms[i].origin
		var key := Vector2i(floori(o.x / cell), floori(o.z / cell)) if far > 0.0 else Vector2i.ZERO
		if not groups.has(key):
			groups[key] = PackedInt32Array()
		groups[key].append(i)
	for key: Vector2i in groups:
		var ids: PackedInt32Array = groups[key]
		if thin:  # a preset draws the first so many: mix them, so they thin out evenly
			for i in range(ids.size() - 1, 0, -1):
				var j := rng.randi_range(0, i)
				var keep := ids[i]
				ids[i] = ids[j]
				ids[j] = keep
		var mid := Vector3.ZERO
		for i in ids:
			mid += xforms[i].origin / ids.size()
		var stride := 12 + (4 if not colors.is_empty() else 0) + (4 if not custom.is_empty() else 0)
		var buf := PackedFloat32Array()
		buf.resize(stride * ids.size())
		var w := 0
		for i in ids:
			var b := xforms[i].basis
			var o := xforms[i].origin - mid
			for row: Array in [[b.x.x, b.y.x, b.z.x, o.x], [b.x.y, b.y.y, b.z.y, o.y], [b.x.z, b.y.z, b.z.z, o.z]]:
				for f: float in row:
					buf[w] = f
					w += 1
			for extra: PackedColorArray in [colors, custom]:
				if not extra.is_empty():
					var c := extra[i]
					for f: float in [c.r, c.g, c.b, c.a]:
						buf[w] = f
						w += 1
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = not colors.is_empty()
		mm.use_custom_data = not custom.is_empty()
		mm.mesh = mesh
		mm.instance_count = ids.size()
		mm.buffer = buf
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [node_name, key.x, key.y]
		mmi.multimesh = mm
		mmi.position = mid
		mmi.visibility_range_end = far
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mmi)
		if DisplayServer.get_name() == "headless":  # its renderer keeps no instance data; tests read this
			var spots := PackedVector3Array()
			for i in ids:
				spots.append(xforms[i].origin)
			mmi.set_meta(&"spots", spots)
		if thin:
			_scaled.append([mm, ids.size()])
		RedlineWorldAhead.breathe()

const NEAR_CELL := 40.0

func _index_path() -> void:
	for i in range(0, path.count(), 3):
		var p := path.positions[i]
		var key := Vector2i(floori(p.x / NEAR_CELL), floori(p.z / NEAR_CELL))
		if not _near.has(key):
			_near[key] = PackedInt32Array()
		_near[key].append(i)

## Flat distance from `p` to the nearest barrier line of any part of the road, up to `reach` m
## (negative = on the road; `reach` = further than that). Roads more than `over` m above p don't count.
func gap(p: Vector3, reach: float = 80.0, over: float = INF) -> float:
	var best := reach
	var r := ceili(reach / NEAR_CELL)
	var cx := floori(p.x / NEAR_CELL)
	var cz := floori(p.z / NEAR_CELL)
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			var ids: Variant = _near.get(Vector2i(x, z))
			if ids == null:
				continue
			for i: int in ids:
				var q := path.positions[i]
				if q.y - p.y > over:
					continue
				var d := Vector2(q.x - p.x, q.z - p.z).length() - t.wall_line(i)
				if d < best:
					best = d
	return best

## Samples of a set piece: [from, to] (to may run past the end of the lap).
func span(q: Dictionary) -> Vector2i:
	var a := path.index_at(float(q["from"]))
	var b := path.index_at(float(q["to"]))
	return Vector2i(a, b if b > a else b + path.count())

func facing(i: int) -> Basis:
	return Basis(Vector3.UP, path.heading_at(path.dist_of(i)))

# ------------------------------------------------------------------ start gantry

const GANTRY_Y := 7.4

func _gantry() -> void:
	var g := Node3D.new()
	g.name = "StartGantry"
	g.transform = Transform3D(facing(0), path.positions[0])
	t.add_child(g)
	var half := t.wall_line(0) + 1.2
	var dark := Color(0.05, 0.055, 0.065, 0.45)
	var red := Color(0.95, 0.05, 0.06, 0.4)
	var parts: Array = []
	for side: float in [-1.0, 1.0]:
		for z: float in [-0.7, 0.7]:
			parts.append([RedlineKit.box(Vector3(0.32, GANTRY_Y + 1.4, 0.32)), RedlineKit.at(side * half, GANTRY_Y * 0.5 + 0.7, z), dark, 0.0, 0.7])
		for k in 5:
			var y := 0.6 + k * 1.5
			parts.append([RedlineKit.box(Vector3.ONE), RedlineKit.beam(Vector3(side * half, y, -0.7), Vector3(side * half, y + 1.5, 0.7), 0.12), dark, 0.0, 0.7])
		parts.append([RedlineKit.box(Vector3(0.1, GANTRY_Y, 0.1)), RedlineKit.at(side * (half - 0.22), GANTRY_Y * 0.5, 0.92), red, 3.0])
		parts.append([RedlineKit.box(Vector3(1.6, 0.5, 2.6)), RedlineKit.at(side * half, 0.25, 0), Color(0.5, 0.5, 0.5, 0.9)])
	parts.append([RedlineKit.box(Vector3(half * 2.0 + 0.4, 1.9, 1.1)), RedlineKit.at(0, GANTRY_Y + 0.5, 0), dark, 0.0, 0.4])
	for y: float in [GANTRY_Y - 0.48, GANTRY_Y + 1.48]:
		parts.append([RedlineKit.box(Vector3(half * 2.0 + 0.5, 0.08, 1.2)), RedlineKit.at(0, y, 0), red, 3.0])
	for side: float in [-1.0, 1.0]:  # chequers either end of the board
		for k in 12:
			if (k / 2 + k % 2) % 2 == 0:
				parts.append([RedlineKit.box(Vector3(0.6, 0.6, 0.06)), RedlineKit.at(side * (half - 0.9 - (k / 2) * 0.6), GANTRY_Y + 0.2 + (k % 2) * 0.6, 0.57), Color(0.9, 0.9, 0.9, 0.5), 0.5])
	parts.append([RedlineKit.box(Vector3(5.6, 1.0, 0.5)), RedlineKit.at(0, GANTRY_Y - 1.05, 0.2), Color(0.02, 0.02, 0.02, 0.6)])
	var mi := add_mesh(RedlineKit.build(parts), null, "Frame", 700.0, true, g)
	mi.position = Vector3.ZERO
	var text := TextMesh.new()
	text.text = def.display_name.to_upper()
	text.font = load("res://assets/fonts/sairastencilone/SairaStencilOne-Regular.ttf")
	text.font_size = 96
	text.pixel_size = 0.011
	text.depth = 0.06
	text.curve_step = 1.5
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.6, 1.6, 1.7)
	text.material = tm
	add_mesh(text, null, "Title", 420.0, false, g).position = Vector3(0, GANTRY_Y + 0.5, 0.6)
	var bulb := ThemeKit.sphere(0.36, -1.0, 14)
	for i in RaceTrack.START_LIGHTS:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		add_mesh(bulb, m, "Lamp%d" % i, 420.0, false, g).position = Vector3((float(i) - (RaceTrack.START_LIGHTS - 1) * 0.5) * 1.05, GANTRY_Y - 1.05, 0.5)
		t._light_mats.append(m)
	var fw := Fireworks.new()
	fw.name = "Fireworks"
	fw.position = Vector3(0, GANTRY_Y, 0)
	g.add_child(fw)
	light.pool(0.0, 0.0, 9.0, 0.3, Color(0.5, 0.02, 0.03))
	light.pool(0.0, 1.0, 9.0, 0.3, Color(0.5, 0.02, 0.03))
