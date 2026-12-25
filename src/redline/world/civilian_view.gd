class_name RedlineCivilianView
extends Node3D
## Draws the ordinary traffic (RedlineCivilians): per kind of car one MultiMesh near, one far and one that
## only casts the sun's shadow, and one soft dark patch under them all, and one draw for the light of all their lamps.
## A full street costs about a dozen draws. Presentation only.

const SHADER := preload("res://src/shaders/redline/civilian.gdshader")
const DIR := "res://assets/models/redline/traffic/%s.glb"
const KINDS: Array[String] = ["trim", "grille", "interior", "plate", "carbon", "chrome", "paint2", "light_head", "light_drl",
	"light_tail", "tyre", "rim", "disc", "caliper", "glass_far", "paint", "box", "belly"]  ## as tools/blender/civilians.py numbers them
const OWN_LOOKS := {"paint": [Color.WHITE, 0.15, 0.28, 0.5], "box": [Color(0.72, 0.73, 0.74), 0.0, 0.5, 0.35], "belly": [Color(0.5, 0.49, 0.48), 0.0, 0.75, 0.3], "rim": [Color(0.42, 0.43, 0.44), 0.5, 0.35, 0.4],
	"caliper": [Color(0.3, 0.3, 0.3), 0.0, 0.5, 0.3]}
const SEE := 520.0  ## m
const NEAR_LODS := 1.15  ## of the preset's car_lod_distance
const SHADOW_GROW := 0.35  ## m
const ROUGH := 25.0  ## m a car may be from the middle of the road and from where it was a tick ago
const BIG := 100000.0
const WARM_FRAMES := 3  ## in the first pictures every layer is drawn, unseen: the graphics driver is ready for the first car
const WARM_SIZE := 0.0002

var street: RedlineCivilians
var road: RedlineTrack  ## its rain wets the paint
var _wet: float = 0.0
var _near: Array[MultiMesh] = []
var _far: Array[MultiMesh] = []
var _cast: Array[MultiMesh] = []
var _patch: MultiMesh
var _lamps: MultiMesh
var _mats: Array[ShaderMaterial] = []
var _drawn: PackedInt32Array = []
var _layers: Array[MultiMeshInstance3D] = []
var _warm: int = WARM_FRAMES

func setup(p_street: RedlineCivilians, p_road: RedlineTrack = null) -> void:
	street = p_street
	road = p_road
	name = "Traffic"
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # placed for the drawn frame, not the tick
	var r := RedlineCivilians.RULES
	for k in r.kinds.size():
		var scene := (load(DIR % r.kinds[k]) as PackedScene).instantiate()
		var near := (scene.find_child("Near", true, false) as MeshInstance3D).mesh
		var far := (scene.find_child("Far", true, false) as MeshInstance3D).mesh
		scene.free()
		var mat := _look(r.axles[k])
		_mats.append(mat)
		_near.append(_layer(near, mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
		_far.append(_layer(far, mat, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF))
		_cast.append(_layer(far, mat, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY))
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	_patch = _layer(q, RedlineCarVisual.shadow_material(), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_lamps = _layer(Halo.of_street(r.lamps_head, r.lamps_tail), Halo.material(), GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_layers.back().name = "Lamps"

## How often car i was drawn in the last picture (its shadow aside).
func drawn(i: int) -> int:
	return _drawn.count(i)

func _layer(mesh: Mesh, mat: Material, shadow: GeometryInstance3D.ShadowCastingSetting) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = street.count()
	mm.visible_instance_count = 0
	mm.physics_interpolation_quality = MultiMesh.INTERP_QUALITY_FAST
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	i.material_override = mat
	i.cast_shadow = shadow
	i.custom_aabb = AABB(Vector3.ONE * -BIG, Vector3.ONE * BIG * 2.0)  # they are all over the map
	add_child(i)
	_layers.append(i)
	return mm

static func _look(axles: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	var color := PackedColorArray()
	var glow := PackedVector3Array()
	var surface := PackedVector4Array()
	for kind in KINDS:
		var l: Array = OWN_LOOKS.get(kind, RedlineMaterials.LOOKS.get(kind))
		color.append(l[0])
		surface.append(Vector4(l[1], l[2], l[3], 0.0))
		glow.append(RedlineMaterials.glow_of(kind))
	m.set_shader_parameter(&"look_color", color)
	m.set_shader_parameter(&"look_glow", glow)
	m.set_shader_parameter(&"look_surface", surface)
	m.set_shader_parameter(&"axles", axles)
	return m

func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or street == null:
		return
	var r := RedlineCivilians.RULES
	var at := street.time + (Engine.get_physics_interpolation_fraction() - 1.0) / NetConstants.TICK_RATE  # as the racing cars are shown
	var preset := GraphicsSettings.current
	var close := maxf(preset.car_lod_distance, 1.0) * NEAR_LODS
	var eye := cam.get_camera_transform().origin
	var ahead := -cam.get_camera_transform().basis.z
	if road != null and road.wetness != _wet:
		_wet = road.wetness
		for m in _mats:
			m.set_shader_parameter(&"wetness", _wet)
	_drawn.clear()
	var n := PackedInt32Array()
	n.resize(r.kinds.size() * 3 + 2)
	var kinds := r.kinds.size()
	var path := street.path
	var all := street.now()
	var beside := maxf(close, preset.shadow_distance) + ROUGH
	for i in street.count():
		if not street.shown(i):
			continue
		var lies := not street.driving(i)
		var rough := path.positions[path.index_at((street.hits[i] as RedlineCivilians.Hit).s if lies else all[i])]
		var gap := rough.distance_to(eye)
		if gap > SEE or gap > beside and not lies and (rough - eye).dot(ahead) < 0.0:
			continue
		var xf := street.place(i, at)
		gap = xf.origin.distance_to(eye)
		var k := street.kind[i]
		var c := street.paint[i].srgb_to_linear()
		c.a = fposmod(street.speed_of(i) * at / (TAU * r.axles[k].z), 1.0)
		if gap < preset.shadow_distance:
			_put(_cast[k], n, kinds * 2 + k, xf, c)
		_drawn.append(i)
		if gap < close:
			_put(_near[k], n, k, xf, c)
		else:
			_put(_far[k], n, kinds + k, xf, c)
		if not lies:
			var size := Vector3(r.width[k] + SHADOW_GROW * 2.0, 1.0, r.length[k] + SHADOW_GROW * 2.0)
			_put(_patch, n, kinds * 3, Transform3D(xf.basis.scaled_local(size), xf.origin + xf.basis.y * 0.03), c)
			if preset.lamp_halos:
				_put(_lamps, n, kinds * 3 + 1, xf, Color(k, 0.0, 0.0))
	for k in kinds:
		_near[k].visible_instance_count = n[k]
		_far[k].visible_instance_count = n[kinds + k]
		_cast[k].visible_instance_count = n[kinds * 2 + k]
	_patch.visible_instance_count = n[kinds * 3]
	_lamps.visible_instance_count = n[kinds * 3 + 1]
	for l in _layers:
		if l.multimesh.visible_instance_count == 0 and _warm > 0:
			l.multimesh.set_instance_transform(0, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * WARM_SIZE), eye + ahead))
			l.multimesh.visible_instance_count = 1
		l.visible = l.multimesh.visible_instance_count > 0
	_warm = maxi(_warm - 1, 0)

static func _put(mm: MultiMesh, n: PackedInt32Array, slot: int, xf: Transform3D, c: Color) -> void:
	mm.set_instance_transform(n[slot], xf)
	mm.set_instance_custom_data(n[slot], c)
	n[slot] += 1
