class_name RedlineGhostRun
extends Node3D
## Writes down the lap being driven on this phone, and shows the ghost lap beside it. Looks only: it touches nothing.

const EVERY := 3  ## physics ticks between samples
const LOOK: Shader = preload("res://src/shaders/redline/ghost.gdshader")
const SKIN: Shader = preload("res://src/shaders/redline/ghost_depth.gdshader")
const PACE_COLOR := Color(1.0, 0.72, 0.3)
const OWN_COLOR := Color(0.55, 0.9, 1.0)

var mode: RedlineTimeTrial
var ghost: RedlineGhostLap
var view: Node3D
var _rec: RedlineGhostLap
var _tick: int = 0
var _track_id: String = ""

func setup(p_mode: RedlineTimeTrial) -> void:
	mode = p_mode
	name = "GhostRun"
	_track_id = str(mode.track().track_def.id)
	ghost = RedlineGhostLap.read(_track_id)
	if ghost == null:
		ghost = RedlineGhostLap.pace_car(mode.track(), _car(), mode.targets[0])
	_dress()
	_begin()
	mode.session.event_applied.connect(_on_event)

func _car() -> RedlineCar:
	return mode.session.karts.get(mode.session.local_kart_id) as RedlineCar

## The middle level of the car's own model, all of it in one see-through material.
func _dress() -> void:
	if view != null:
		view.queue_free()
	view = Node3D.new()
	view.name = "GhostCar"
	view.top_level = true
	view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	view.visible = false
	add_child(view)
	var mat := ShaderMaterial.new()
	mat.shader = LOOK
	mat.set_shader_parameter(&"tint", PACE_COLOR if ghost.pace else OWN_COLOR)
	var skin := ShaderMaterial.new()
	skin.shader = SKIN
	skin.render_priority = -1
	skin.next_pass = mat
	var model := (load(RedlineCarVisual.model_path(RedlineCars.car(ghost.car))) as PackedScene).instantiate()
	for part: String in ["Body_LOD1", "Wheels_LOD1"]:
		var from := model.get_node_or_null(part) as MeshInstance3D
		if from == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = part
		mi.mesh = from.mesh
		mi.transform = from.transform
		mi.material_override = skin
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.add_child(mi)
	model.free()

func _begin() -> void:
	_rec = RedlineGhostLap.new()
	_tick = 0

## s into the lap on the road now; negative = not in one.
func lap_time() -> float:
	var st := mode.state(mode.session.local_kart_id)
	if st.is_empty() or not mode.go or not bool(st["started"]) or bool(st["finished"]):
		return -1.0
	return mode.race_time - float(st["lap_start"])

## s behind the ghost at this spot, negative = ahead; NAN = not in a lap.
func gap() -> float:
	var t := lap_time()
	return t - ghost.time_at(float(mode.state(mode.session.local_kart_id)["s"])) if t >= 0.0 else NAN

func _physics_process(_delta: float) -> void:
	var car := _car()
	var t := lap_time()
	if car == null or t < 0.0:
		return
	if _tick % EVERY == 0:
		_sample(car, t)
	_tick += 1

func _sample(car: RedlineCar, t: float) -> void:
	_rec.add(t, Transform3D(car.body_basis(), car.get_kart_position()), float(mode.state(mode.session.local_kart_id)["s"]))

func _process(_delta: float) -> void:
	var t := lap_time()
	view.visible = t >= 0.0 and t <= ghost.time
	if view.visible:  # as the racing car is shown: between the last two ticks
		view.global_transform = ghost.pose(maxf(0.0, t + (Engine.get_physics_interpolation_fraction() - 1.0) / NetConstants.TICK_RATE))

## A lap of mine is done: a better one takes the ghost's place, and the next is written down.
func _on_event(kind: String, a: Array) -> void:
	if kind != "race_lap" or int(a[0]) != mode.session.local_kart_id:
		return
	var car := _car()
	var t := float(a[2])
	if car != null and _rec.count() > 1 and (ghost.pace or t < ghost.time):
		_rec.add(t, Transform3D(car.body_basis(), car.get_kart_position()), mode.track().path.length)
		_rec.time = t
		_rec.car = str(car.spec.id)
		_rec.paint = str(car.car_look.get("paint", ""))
		_rec.save(_track_id)
		ghost = _rec
		_dress()
	_begin()
