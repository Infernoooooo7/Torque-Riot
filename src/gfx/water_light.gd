class_name WaterLight
extends Resource
## Caustics (graphics brief, effect 11): the net of light on everything under water. Values in data/water_light.tres.
## Only RIOT's Underwater map lies under water; the lakes and seas of the others can't be looked into.

@export_range(0.0, 20.0, 0.5) var strength: float = 6.0  ## times what the sun alone gives
@export_range(0.0, 1.0, 0.05) var on_road: float = 0.3  ## share of it that dark asphalt throws back
@export var size: Vector2 = Vector2(26, 19)  ## m the picture covers, first and second look
@export var speed: Vector2 = Vector2(0.5, 0.37)  ## m/s
@export_range(1.0, 12.0, 0.5) var thin: float = 5.0  ## how thin the lines are
@export var surface: float = 60.0  ## m, where the water ends
@export var deep: float = 90.0  ## m under it where no net is left
@export var far: float = 110.0  ## m from the eye
@export_range(0.0, 0.5, 0.01) var split: float = 0.12  ## m between the colours (HIGH)

static var _values: WaterLight

var net: ShaderMaterial
var _floor_net: ShaderMaterial
var _sheet: MeshInstance3D  ## over the arena's floor, or a circuit's road
var _on: Array[Material] = []  ## what else wears it, as one more pass

static func values() -> WaterLight:
	if _values == null:
		_values = load("res://data/water_light.tres")
	return _values

## A net over the arena's floor and over all that wears `mats`.
static func over(arena: GreyboxArena, half: float, mats: Array[Material]) -> void:
	var w := WaterLight.new()
	var v := values()
	w.net = ShaderMaterial.new()
	w.net.shader = load("res://src/shaders/caustics.gdshader")
	w.net.set_shader_parameter("noise_tex", SurfaceValues.NOISE)
	for k: String in ["strength", "size", "speed", "thin", "surface", "deep", "far"]:
		w.net.set_shader_parameter(k, v.get(k))
	var p := PlaneMesh.new()
	p.size = Vector2.ONE * half * 2.0
	w._floor_net = w.net.duplicate()
	w._floor_net.set_shader_parameter("strength", v.strength * (v.on_road if arena is RaceTrack else 1.0))
	p.material = w._floor_net
	w._sheet = MeshInstance3D.new()
	w._sheet.name = "Caustics"
	w._sheet.mesh = p
	w._sheet.position.y = 0.03
	w._sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena.add_child(w._sheet)
	w._on = mats
	arena.water_light = w
	w.show(GraphicsSettings.current, true)

## `sunny`: no storm and no cloud of silt between the sun and the floor.
func show(p: GraphicsPreset, sunny: bool) -> void:
	var lit := sunny and (p == null or p.caustics)
	for m in [net, _floor_net]:
		m.set_shader_parameter("split", values().split if p != null and p.caustic_colours else 0.0)
	_sheet.visible = lit
	for m in _on:
		m.next_pass = net if lit else null
