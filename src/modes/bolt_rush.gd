class_name BoltRush
extends BaseMode
## Bolt Rush (stretch): collect glowing bolts scattered over the yard (score = bolts held). Getting
## hit drops half your bolts around you; smashes score nothing by themselves. Score limit or time.
## Host decides; "bolt_add"/"bolt_take" events keep every peer's bolts in sync.

var bolts: Dictionary = {}  ## bolt id -> Vector3
var _nodes: Dictionary = {}  ## bolt id -> Node3D (presentation)
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()
var _spots: PackedVector3Array = []
static var _bolt_mesh: Mesh

const SPOT_JITTER := 4.0  ## m around crate/waypoint spots

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)
	_rng.seed = int(p_session.settings.get("seed", 1)) + 3

func crown_pays() -> bool:
	return false

func points_for_smash(_victim: int, _attacker: int) -> int:
	return 0  # bolts are the score

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if over:
		return
	if _spots.is_empty():
		_spots = session.arena.get_crate_points()
		_spots.append_array(session.arena.get_waypoints())
	while bolts.size() < def.bolt_count:
		_host_add(_random_spot())
	for id in session.combat.live_karts():
		var kp := session.combat.kart(id).get_kart_position()
		for bid: int in bolts.keys():
			if kp.distance_to(bolts[bid]) <= def.bolt_pickup_radius:
				session.emit_event("bolt_take", [bid, id])
				session.emit_event("score", [id, int(scores.get(id, 0)) + 1, 0, 0])
				if def.score_limit > 0 and int(scores[id]) >= def.score_limit:
					host_end()
					return

## Hit: drop half your bolts (rounded up) around you.
func host_on_hit(victim: int) -> void:
	if over or not scores.has(victim):
		return
	var held := int(scores[victim])
	var drop := (held + 1) / 2
	if drop <= 0:
		return
	session.emit_event("score", [victim, held - drop, 0, 0])
	var at := session.combat.kart(victim).get_kart_position()
	for i in drop:
		var a := TAU * float(i) / float(drop) + _rng.randf() * 0.5
		_host_add(at + Vector3(cos(a), 0.0, sin(a)) * def.bolt_scatter)

func _random_spot() -> Vector3:
	var p := _spots[_rng.randi_range(0, _spots.size() - 1)]
	return p + Vector3(_rng.randf_range(-SPOT_JITTER, SPOT_JITTER), 0.0, _rng.randf_range(-SPOT_JITTER, SPOT_JITTER))

func _host_add(at: Vector3) -> void:
	var g := session.combat.ground_at(at)
	session.emit_event("bolt_add", [_next_id, g])
	_next_id += 1

func apply_event(kind: String, a: Array) -> void:
	match kind:
		"bolt_add":
			var bid := int(a[0])
			bolts[bid] = a[1] as Vector3
			_next_id = maxi(_next_id, bid + 1)
			_show(bid)
		"bolt_take":
			var bid := int(a[0])
			bolts.erase(bid)
			if _nodes.has(bid):
				(_nodes[bid] as Node3D).queue_free()
				_nodes.erase(bid)
			if int(a[1]) == session.local_kart_id:
				Audio.play_ui("bolt_cycle")
		_:
			super.apply_event(kind, a)

## Nearest bolt (bots go for bolts unless a fight is right there).
func bot_goal(_kart_id: int, pos: Vector3) -> Variant:
	var best := INF
	var goal: Variant = null
	for bid: int in bolts:
		var d := pos.distance_to(bolts[bid])
		if d < best:
			best = d
			goal = bolts[bid]
	return goal

static func bolt_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.78, 0.25)
	mat.metallic = 0.9
	mat.roughness = 0.3
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.6, 0.15)
	mat.emission_energy_multiplier = Bloom.values().bolt
	return mat

func _show(bid: int) -> void:
	if DisplayServer.get_name() == "headless" and not GreyboxArena.force_dressing:
		return
	if _bolt_mesh == null:
		var m := CylinderMesh.new()
		m.top_radius = 0.22
		m.bottom_radius = 0.22
		m.height = 0.12
		m.radial_segments = 6  # a hex nut
		m.material = bolt_material()
		_bolt_mesh = m
	var mi := MeshInstance3D.new()
	mi.mesh = _bolt_mesh
	mi.rotation_degrees = Vector3(90, 0, 0)
	var pivot := Node3D.new()
	pivot.add_child(mi)
	session.arena.add_child(pivot)
	pivot.global_position = (bolts[bid] as Vector3) + Vector3.UP * 0.6
	var tw := pivot.create_tween().set_loops()
	tw.tween_property(pivot, "rotation:y", TAU, 1.6).from(0.0)
	_nodes[bid] = pivot
