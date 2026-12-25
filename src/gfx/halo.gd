class_name Halo
extends MeshInstance3D
## The soft light round a car's lamps, with the ribbons of light behind them, or round a pickup (graphics brief,
## effect 7): one mesh, one draw, one shader for all (src/shaders/lamp_halo.gdshader). How strong it is belongs to the map
## on the screen (Bloom.live); a car only says when it brakes.

enum {HEAD, TAIL, ROUND, TRAIL}

const SHADER: Shader = preload("res://src/shaders/lamp_halo.gdshader")
const CORNERS := 6  ## vertices of a card
const KINDS := 16.0  ## as in the shader: a street has fewer kinds of cars
const GROW := 1.5  ## m a card may reach past the lamps
const TRAIL_WIDTH := 0.13
const TRAIL_SEGMENTS := 12
const TRAIL_REACH := 20.0  ## m: never longer (for culling)

static var _mat: ShaderMaterial
static var _meshes: Dictionary = {}  ## shared by all cars of a model

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = SHADER
	return _mat

## The lamps of a car, given in its own space; one in the middle counts once. `trails`: ribbons behind the tail lamps.
static func of_car(key: String, heads: Array[Vector3], tails: Array[Vector3], size: float = 1.0, trails: bool = false) -> Halo:
	var b := Bloom.values()
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for at in heads:
			_card(st, at, Vector3.FORWARD, HEAD, b.head_radius * size, b.head_color)
		for at in tails:
			_card(st, at, Vector3.BACK, TAIL, b.tail_radius * size, b.tail_color)
		if trails:
			for at in tails:
				_ribbon(st, at, b.tail_color)
		_meshes[key] = st.commit()
	return _make(_meshes[key], TRAIL_REACH if trails else 0.0)

## The lamps of every kind of car in a street, given by the right-hand one: a car shows those of its own kind.
static func of_street(heads: Array[Vector3], tails: Array[Vector3]) -> ArrayMesh:
	var b := Bloom.values()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for kind in heads.size():
		for side: Vector3 in [Vector3.ONE, Vector3(-1, 1, 1)]:
			_card(st, heads[kind] * side, Vector3.FORWARD, HEAD, b.head_radius, Color(b.head_color, kind / KINDS))
			_card(st, tails[kind] * side, Vector3.BACK, TAIL, b.tail_radius, Color(b.tail_color, kind / KINDS))
	return st.commit()

## Round a pickup.
static func round_light(color: Color, radius: float) -> Halo:
	var key := "round %s %.2f" % [color, radius]
	if not _meshes.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_card(st, Vector3.ZERO, Vector3.UP, ROUND, radius, color)
		_meshes[key] = st.commit()
	return _make(_meshes[key], 0.0)

static func _make(m: ArrayMesh, behind: float) -> Halo:
	var h := Halo.new()
	h.name = "Halo"
	h.mesh = m
	h.material_override = material()
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var box := m.get_aabb().grow(GROW)  # the mesh is only where the lamps are: the shader spreads it
	h.custom_aabb = box.merge(AABB(box.position + Vector3(-GROW * 2.0, 0.0, 0.0), box.size + Vector3(GROW * 4.0, 0.0, behind))) if behind > 0.0 else box
	h.set_braking(false)
	return h

func _ready() -> void:
	GraphicsSettings.changed.connect(_on_graphics)
	_on_graphics(GraphicsSettings.current)

var out: bool = false:  ## a ghost's lamps are
	set(v):
		out = v
		_on_graphics(GraphicsSettings.current)

func _on_graphics(p: GraphicsPreset) -> void:
	visible = not out and (p == null or p.lamp_halos)

func set_braking(on: bool) -> void:
	set_instance_shader_parameter(&"braking", 1.0 if on else 0.0)

## `reach` m of light behind the tail lamps, curving with the car's path; `pitch`: how far the body leans back.
func set_trail(reach: float, bend: float, strength: float, pitch: float) -> void:
	set_instance_shader_parameter(&"trail", Vector4(reach, bend, strength, pitch))

static func _card(st: SurfaceTool, at: Vector3, way: Vector3, kind: int, radius: float, color: Color) -> void:
	st.set_normal(way)
	st.set_color(color.srgb_to_linear())
	st.set_uv2(Vector2(radius, kind))
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_uv(c)
		st.add_vertex(at)

static func _ribbon(st: SurfaceTool, at: Vector3, color: Color) -> void:
	st.set_normal(Vector3.BACK)
	st.set_color(color.srgb_to_linear())
	st.set_uv2(Vector2(TRAIL_WIDTH, TRAIL))
	for i in TRAIL_SEGMENTS:
		for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(-1, 1), Vector2(-1, 1), Vector2(1, 0), Vector2(1, 1)]:
			st.set_uv(Vector2(c.x, (i + c.y) / TRAIL_SEGMENTS))
			st.add_vertex(at + Vector3(c.x * TRAIL_WIDTH * 0.5, 0.0, 0.0))
