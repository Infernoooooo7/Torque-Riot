class_name YardFrame
extends RefCounted
## Lets a REDLINE world build its place round a RIOT arena (2.1): where scenery may stand (outside the
## yard's walls, or beside a circuit's barriers), the fronts that face the play, the ground and the light
## baked onto it, and what the shifts do to all of it. Visual only: collision stays the arena's.

const STEP := 2.0  ## m between two places on a front
const OVERHANG := 30.0  ## m a front runs on past the yard's corners
const WALL := 1.0  ## m: the yard's walls are this thick
const LIGHT_PX := 128  ## the baked light, seen from above
const MIRROR_PX := 160  ## per side
const MIRROR_ROWS := 48
const MIRROR_TOP := 40.0  ## m of height the ground mirrors
const COARSE := 700.0  ## m: scenery is culled by quarter
const FRONTS := 6.0  ## m beyond the wall: where the mirrored fronts are taken to stand
const RAMP_GLOW := 1.8
const CUT := 0.06  ## share of light left in a power cut
const NEAR := 24.0  ## m: cells the circuit's centre line is indexed in
const LOOKS := 16  ## directions each spot looks for cover in
const SKY_REACH := 2.2  ## a wall hides next to nothing of the sky this many times its height away
const POWERED: Array[StringName] = [&"window_gain", &"accent_gain", &"gain", &"lamp_gain", &"glow_gain"]

var arena: GreyboxArena
var track: RaceTrack  ## null in the yard
var look: RedlineWorldLook
var world: RedlineWorld
var half: float  ## m from the centre to the inside of the yard's wall (or the edge of a circuit's floor)
var fronts: Array = []  ## runs of Transform3D along the outside of the walls: x along, z away from the play
var ground: ShaderMaterial
var to_sun: Vector3 = Vector3.UP
var _near: Dictionary = {}
var _lit := PackedFloat32Array()
var _mir := PackedFloat32Array()
var _powered: Array = []  ## [Material, property, full value]

## Attach `w` (a REDLINE world script) to the arena.
func _init(p_arena: GreyboxArena, p_look: RedlineWorldLook, w: RedlineWorld) -> void:
	arena = p_arena
	look = p_look
	world = w
	track = arena as RaceTrack
	half = arena.tiles * arena.tile_size * 0.5
	if arena._moon != null:
		to_sun = arena._moon.basis.z.normalized()
	w.look = look
	w.def = RedlineTrackDef.new()
	w.rng.seed = hash(look.id) + (hash(track.track_def.id) if track != null else 0)
	w.coarse = COARSE
	w.root = Node3D.new()
	w.root.name = "World"
	arena.add_child(w.root)
	RedlineMaterials.mirror_world(look)
	var props := RedlineKit.material()
	props.set_shader_parameter("noise_tex", SurfaceValues.NOISE)
	props.set_shader_parameter("glow_gain", look.glow_gain)
	w.root.tree_exiting.connect(func() -> void:
		RedlineMaterials.mirror_world(null)
		props.set_shader_parameter("glow_gain", 1.0))
	_lit.resize(LIGHT_PX * LIGHT_PX * 4)
	for i in LIGHT_PX * LIGHT_PX:
		_lit[i * 4 + 3] = 1.0  # the whole sky
	_mir.resize(MIRROR_PX * 4 * MIRROR_ROWS * 4)
	if track != null:
		_index_track()
	else:
		_yard_fronts()

# ------------------------------------------------------------------ where things may stand

func _yard_fronts() -> void:
	var out := half + WALL
	for side: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var run: Array[Transform3D] = []
		var along := Vector3.UP.cross(side)
		var b := Basis(along, Vector3.UP, side)
		var s := -out - OVERHANG
		while s <= out + OVERHANG:
			run.append(Transform3D(b, side * out + along * s))
			s += STEP
		fronts.append(run)

func _index_track() -> void:
	var path := track.path
	var off := track.track_def.road_width * 0.5 + track.track_def.runoff + RaceTrack.BARRIER_THICKNESS
	var every := maxi(1, int(round(STEP * path.count() / path.length)))
	for i in path.count():
		var p := path.positions[i]
		var key := Vector2i(floori(p.x / NEAR), floori(p.z / NEAR))
		if not _near.has(key):
			_near[key] = PackedInt32Array()
		_near[key].append(i)
	for side: float in [-1.0, 1.0]:
		var run: Array[Transform3D] = []
		for i in range(0, path.count(), every):
			var out := path.right_at(i) * side
			run.append(Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), path.positions[i] + out * off))
		fronts.append(run)

## Metres from `p` to the outside of the nearest wall, up to `reach` (negative: inside the play area).
func gap(p: Vector3, reach: float = 80.0) -> float:
	if track == null:
		return minf(reach, maxf(absf(p.x), absf(p.z)) - half - WALL)
	var best := reach
	var off := track.track_def.road_width * 0.5 + track.track_def.runoff + RaceTrack.BARRIER_THICKNESS
	var r := ceili((reach + off) / NEAR)
	var cx := floori(p.x / NEAR)
	var cz := floori(p.z / NEAR)
	for x in range(cx - r, cx + r + 1):
		for z in range(cz - r, cz + r + 1):
			for i: int in _near.get(Vector2i(x, z), PackedInt32Array()):
				var q := track.path.positions[i]
				best = minf(best, Vector2(q.x - p.x, q.z - p.z).length() - off)
	return best

## Metres past the edge of the arena's square floor (negative = over it).
func beyond(p: Vector3) -> float:
	return maxf(absf(p.x), absf(p.z)) - half

## Ground already used by the arena itself: a circuit's stand, its cover boxes and the corner masts.
func taken() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for kind: String in ["Container", "FloodPole"]:
		for b in ThemeKit.bodies(arena, kind):
			out.append(b.position)
	if track != null:
		var stand := track.find_child("Grandstand", false, false)
		if stand != null:
			for c: Vector3 in stand.get_meta("footprint", []):
				out.append(c)
	return out

# ------------------------------------------------------------------ ground and its light

## Lay `slug`'s texture as the arena's floor. `extra`: more parameters of yard.gdshader.
func lay_ground(slug: String, extra: Dictionary = {}) -> ShaderMaterial:
	var p := ThemeKit.TEX % [slug, slug]
	ground = ShaderMaterial.new()
	ground.shader = load("res://src/shaders/redline/yard.gdshader")
	var set_to := {"albedo_tex": load(p + "albedo.jpg"), "normal_tex": load(p + "normal.jpg"), "orm_tex": load(p + "orm.jpg"),
		"noise_tex": SurfaceValues.NOISE, "half_size": half, "reach": half + FRONTS, "mirror_top": MIRROR_TOP,
		"sky_low": look.sky_low * (1.0 if look.night else 0.3), "wetness": look.base_wetness, "tint": look.road_tint, "gain": look.road_gain,
		"lamp_gain": look.lamp_gain, "snow": look.road_snow}
	set_to.merge(extra, true)
	if track != null:
		set_to["marks"] = 4 if int(set_to.get("marks", 0)) == 4 else 0  # the road carries its own paint
	for k: String in set_to:
		ground.set_shader_parameter(k, set_to[k])
	ThemeKit.reskin(arena, "Floor", ground)
	return ground

## A soft pool of light on the ground.
func pool(p: Vector3, reach: float, c: Color) -> void:
	var px := half * 2.0 / LIGHT_PX
	var at := Vector2((p.x + half) / px, (p.z + half) / px)
	var r := reach / px
	for y in range(maxi(0, int(at.y - r)), mini(LIGHT_PX, int(at.y + r) + 1)):
		for x in range(maxi(0, int(at.x - r)), mini(LIGHT_PX, int(at.x + r) + 1)):
			var d := Vector2(x + 0.5 - at.x, y + 0.5 - at.y).length_squared() / (r * r)
			if d < 1.0:
				var k := (1.0 - d) * (1.0 - d)
				var i := (y * LIGHT_PX + x) * 4
				_lit[i] += c.r * k
				_lit[i + 1] += c.g * k
				_lit[i + 2] += c.b * k

## Light that is everywhere (a glowing city sky).
func fill(c: Color) -> void:
	for i in LIGHT_PX * LIGHT_PX:
		_lit[i * 4] += c.r
		_lit[i * 4 + 1] += c.g
		_lit[i * 4 + 2] += c.b

static var _skies: Dictionary = {}  ## the layout -> _open_sky()'s answer: every yard is laid out alike

## The share of the sky each spot of the yard's floor sees past the walls and the cover (2.15), kept beside the
## light: yard.gdshader takes only light from all round away by it, so sunlit ground gets no dark edge.
func _open_sky() -> void:
	var boxes: Array = []  # [to the box's own axes, half its size on the ground, height]
	for kind: String in ["Container", "Ramp"]:
		for b in ThemeKit.bodies(arena, kind):
			var size := ThemeKit.box_size(b)
			var own := Transform3D(Basis(Vector3.UP, b.basis.x.signed_angle_to(Vector3.RIGHT, Vector3.DOWN)), b.position * Vector3(1, 0, 1))
			if b.position.y > size.y * 0.5 + GreyboxArena.FOOT_GAP and kind == "Container":
				for under: Array in boxes:  # it makes the one below it taller
					if ((under[0] as Transform3D) * own.origin).length() < 1.0:
						under[2] = maxf(under[2], b.position.y + size.y * 0.5)
				continue
			boxes.append([own.affine_inverse(), Vector2(size.x, size.z) * 0.5, b.position.y * 2.0])
	var key := hash([half, arena.wall_height, boxes])
	if not _skies.has(key):
		_skies[key] = _look_up(boxes)
	var sky: PackedFloat32Array = _skies[key]
	for i in sky.size():
		_lit[i * 4 + 3] = sky[i]

func _look_up(boxes: Array) -> PackedFloat32Array:
	var px := half * 2.0 / LIGHT_PX
	var line := PackedFloat32Array()  # what the two walls across one axis leave
	for i in LIGHT_PX:
		var x := (i + 0.5) * px
		line.append((1.0 - hidden(x, arena.wall_height)) * (1.0 - hidden(half * 2.0 - x, arena.wall_height)))
	var sky := PackedFloat32Array()
	sky.resize(LIGHT_PX * LIGHT_PX)
	for y in LIGHT_PX:
		for x in LIGHT_PX:
			sky[y * LIGHT_PX + x] = line[x] * line[y]
	for box: Array in boxes:
		var to_box: Transform3D = box[0]
		var h: Vector2 = box[1]
		var tall: float = box[2]
		var at := -(to_box.basis.inverse() * to_box.origin)
		var reach := tall * SKY_REACH + h.length()
		var from := Vector2i(((Vector2(at.x, at.z) + Vector2.ONE * (half - reach)) / px).floor()).clamp(Vector2i.ZERO, Vector2i.ONE * (LIGHT_PX - 1))
		var to := Vector2i(((Vector2(at.x, at.z) + Vector2.ONE * (half + reach)) / px).ceil()).clamp(Vector2i.ZERO, Vector2i.ONE * (LIGHT_PX - 1))
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var p := to_box * Vector3((x + 0.5) * px - half, 0, (y + 0.5) * px - half)
				sky[y * LIGHT_PX + x] *= 1.0 - _hidden_by(Vector2(p.x, p.z), h, tall)
	return sky

## Share of the sky an endless wall `tall` m high hides from the ground `d` m away from it.
static func hidden(d: float, tall: float) -> float:
	return 0.5 * (1.0 - d / sqrt(d * d + tall * tall))

## The same for a box round the origin, `h` = half its size, from `p` in its own axes.
static func _hidden_by(p: Vector2, h: Vector2, tall: float) -> float:
	if absf(p.x) < h.x and absf(p.y) < h.y:
		return 0.5  # under it: as at its foot
	var sum := 0.0
	for k in LOOKS:
		var a := TAU * (k + 0.5) / LOOKS
		var d := Vector2(cos(a), sin(a))
		var t1 := (-h - p) / d
		var t2 := (h - p) / d
		var enter := maxf(minf(t1.x, t2.x), minf(t1.y, t2.y))
		if enter >= 0.0 and enter <= minf(maxf(t1.x, t2.x), maxf(t1.y, t2.y)):
			sum += tall * tall / (tall * tall + enter * enter)
	return sum / LOOKS

## Something `wide` m across standing outside the wall at `p`, from height h0 to h1: the wet ground shows it.
func mirror(p: Vector3, wide: float, h0: float, h1: float, c: Color) -> void:
	if track != null or h0 > MIRROR_TOP:
		return
	var on_x := absf(p.x) > absf(p.z)
	var side := (0 if p.x > 0.0 else 1) if on_x else (2 if p.z > 0.0 else 3)
	var deep := half + FRONTS
	var mid := ((p.z if on_x else p.x) / deep * 0.5 + 0.5) * MIRROR_PX
	var r := maxf(0.5, wide / deep * 0.25 * MIRROR_PX)
	var y0 := clampi(int(h0 / MIRROR_TOP * MIRROR_ROWS), 0, MIRROR_ROWS - 1)
	var y1 := clampi(int(h1 / MIRROR_TOP * MIRROR_ROWS), y0, MIRROR_ROWS - 1)
	for x in range(maxi(0, int(mid - r)), mini(MIRROR_PX, int(mid + r) + 1)):
		for y in range(y0, y1 + 1):
			var i := (y * MIRROR_PX * 4 + side * MIRROR_PX + x) * 4
			_mir[i] += c.r
			_mir[i + 1] += c.g
			_mir[i + 2] += c.b
			_mir[i + 3] = 1.0

static func _texture(data: PackedFloat32Array, w: int, h: int, mips: bool) -> ImageTexture:
	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGBAF, data.to_byte_array())
	img.convert(Image.FORMAT_RGBAH)
	if mips:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

# ------------------------------------------------------------------ the arena's own bodies

## Swap the box a body shows for `mesh` (its collision stays).
static func dress_body(body: StaticBody3D, mesh: Mesh, node_name: String) -> MeshInstance3D:
	ThemeKit.hide_box(body)
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	body.add_child(mi)
	return mi

## A real light with no shadow, out in a power cut.
func lamp(p: Vector3, c: Color, energy: float, reach: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = c
	l.light_energy = energy
	l.omni_range = reach
	l.position = p
	arena.add_child(l)
	arena._floodlights.append(l)

# ------------------------------------------------------------------ finishing

## `m`'s light goes out with the power (only gains that were set on it by name).
func power(m: ShaderMaterial) -> void:
	for k in POWERED:
		var v: Variant = m.get_shader_parameter(k)
		if v is float:
			_powered.append([m, "shader_parameter/" + k, v])

## The same for a plain material: [[Material, property, full value], ...].
func power_list(list: Array) -> void:
	_powered.append_array(list)

## Edge strips and arrows on the ramps: paint by day, light by night.
func _ramps() -> void:
	var c := Color(look.lamp_color, 0.3) if look.night else Color(0.95, 0.5, 0.04, 0.6)
	var shine := RAMP_GLOW if look.night else 0.0
	for b in ThemeKit.bodies(arena, "Ramp"):
		var size := Vector3.ZERO
		for s in b.get_children():
			if s is CollisionShape3D:
				size = ((s as CollisionShape3D).shape as BoxShape3D).size
		var top := size.y * 0.5 + 0.012
		var parts: Array = []
		for x: float in [-1.0, 1.0]:
			parts.append([RedlineKit.box(Vector3(0.16, 0.024, size.z)), RedlineKit.at(x * (size.x * 0.5 - 0.12), top, 0), c, shine])
			parts.append([RedlineKit.box(Vector3(0.02, 0.1, size.z)), RedlineKit.at(x * (size.x * 0.5 + 0.01), size.y * 0.5 - 0.12, 0), c, shine])
			for k in 3:
				parts.append([RedlineKit.box(Vector3(1.9, 0.024, 0.3)), RedlineKit.at(x * 0.72, top, size.z * (0.28 - k * 0.26), Basis(Vector3.UP, x * -0.62)), c, shine * 0.7])
		parts.append([RedlineKit.box(Vector3(size.x, 0.1, 0.02)), RedlineKit.at(0, size.y * 0.5 - 0.12, -size.z * 0.5 - 0.01), c, shine])
		var mi := MeshInstance3D.new()
		mi.name = "RampMarks"
		mi.mesh = RedlineKit.build(parts)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.add_child(mi)

func finish() -> Dictionary:
	_ramps()
	world.flush_halos()
	if ground != null:
		if track == null:
			_open_sky()
		ground.set_shader_parameter("light_tex", _texture(_lit, LIGHT_PX, LIGHT_PX, false))
		ground.set_shader_parameter("mirror_tex", _texture(_mir, MIRROR_PX * 4, MIRROR_ROWS, true))
		if look.night:
			power(ground)
			if track != null:
				power(track._road_mat)
	if look.night:
		power(RedlineKit.material())
	arena.set_meta(&"city", self)  # keeps the world (and what its signals call) alive as long as the arena
	arena.floodlights_changed.connect(_on_power)
	GraphicsSettings.changed.connect(_on_graphics)
	arena.tree_exiting.connect(func() -> void:
		if GraphicsSettings.changed.is_connected(_on_graphics):
			GraphicsSettings.changed.disconnect(_on_graphics)
		world = null)  # it holds this frame too: together they kept every map played in memory (2.17)
	_on_graphics(GraphicsSettings.current)
	return {"floor_mat": ground}

func _on_power(on: bool) -> void:
	for e: Array in _powered:
		(e[0] as Material).set(e[1], float(e[2]) * (1.0 if on else CUT))
	if world == null:
		return
	for h in world._halos:
		h.visible = on and (GraphicsSettings.current == null or GraphicsSettings.current.light_cones)

func _on_graphics(p: GraphicsPreset) -> void:
	if p == null or world == null:
		return
	world.apply_graphics(p)
	if not arena.floodlights_on():
		for h in world._halos:
			h.visible = false
