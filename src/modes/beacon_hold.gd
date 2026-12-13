class_name BeaconHold
extends BaseMode
## Beacon Hold (SPEC §6): each player has a personal countdown (60 s) that runs only while they
## hold the glowing beacon. The holder is 15% slower and marked; any hit drops it. First to zero
## wins; at time-up the lowest remaining time wins. The crown marks the leader only (no bonus);
## a Wreck Echo ghost touching its killer knocks the beacon loose if the killer holds it.

signal beacon_changed(holder: int, pos: Vector3)

const SYNC_EVERY_S := 0.25

var countdowns: Dictionary = {}  ## kart_id -> seconds left
var holder: int = -1
var beacon_pos: Vector3
var _sync_accum: float = 0.0
var _cooldown_until: Dictionary = {}  ## kart_id -> match seconds
var _clock: float = 0.0
var _beacon_node: Node3D

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	p_def.score_limit = 0  # Beacon Hold is decided by countdowns, never by a smash score limit
	super.setup(p_session, p_def, p_lives)
	beacon_pos = p_session.arena.get_beacon_point()
	_beacon_node = _make_beacon()
	_place_beacon()

func add_kart(kart_id: int) -> void:
	super.add_kart(kart_id)
	countdowns[kart_id] = def.beacon_countdown

func remove_kart(kart_id: int) -> void:
	super.remove_kart(kart_id)
	countdowns.erase(kart_id)
	if kart_id == holder and session.is_host:
		session.emit_event("beacon", [-1, beacon_pos])

func crown_pays() -> bool:
	return false

func speed_mult_for(kart_id: int) -> float:
	return def.holder_speed_mult if kart_id == holder else 1.0

func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if over:
		return
	_clock += delta
	var combat := session.combat
	if holder != -1:
		var h := combat.hull(holder)
		if h == null or h.smashed:
			_emit_drop()
		else:
			countdowns[holder] = maxf(0.0, float(countdowns[holder]) - delta)
			beacon_pos = _holder_pos()
			_sync_accum += delta
			if _sync_accum >= SYNC_EVERY_S or float(countdowns[holder]) <= 0.0:
				_sync_accum = 0.0
				session.emit_event("countdown", [holder, float(countdowns[holder]), beacon_pos])
			if float(countdowns[holder]) <= 0.0:
				host_end()
		return
	for id in combat.live_karts():
		if _clock < float(_cooldown_until.get(id, 0.0)):
			continue
		var p := combat.kart(id).get_kart_position()
		if Vector2(p.x - beacon_pos.x, p.z - beacon_pos.z).length() <= def.beacon_pickup_radius:
			session.emit_event("beacon", [id, beacon_pos])
			break

## Final sync of the holder's countdown so every peer's standings match the host's exactly.
func host_end() -> void:
	if not over and holder != -1:
		session.emit_event("countdown", [holder, float(countdowns[holder]), beacon_pos])
	super.host_end()

## Host: any hit on the holder drops the beacon where it was.
func host_on_hit(victim: int) -> void:
	if victim == holder and not over:
		_cooldown_until[victim] = _clock + def.beacon_drop_cooldown
		_emit_drop()

## Drop where the holder is, carrying their exact countdown so every peer agrees.
func _emit_drop() -> void:
	session.emit_event("beacon", [-1, _holder_pos(), holder, float(countdowns.get(holder, 0.0))])

func host_on_ghost_steal(_ghost: int, killer: int) -> void:
	host_on_hit(killer)

func host_on_smash(victim: int, attacker: int, revenge_flag: bool) -> void:
	host_on_hit(victim)
	super.host_on_smash(victim, attacker, revenge_flag)

## Lowest remaining time first; scores shown as whole seconds left.
func standings() -> Array:
	var rows: Array = []
	for id: int in countdowns:
		rows.append([id, str(session.names.get(id, "?")), int(ceil(float(countdowns[id])))])
	rows.sort_custom(func(a: Array, b: Array) -> bool: return a[2] < b[2] or (a[2] == b[2] and a[0] < b[0]))
	return rows

func host_update_crown() -> void:
	var rows := standings()
	var c := -1
	if rows.size() >= 1 and int(rows[0][2]) < int(ceil(def.beacon_countdown)):
		c = int(rows[0][0])
		if rows.size() >= 2 and int(rows[1][2]) == int(rows[0][2]):
			c = -1
	if c != crown:
		session.emit_event("crown", [c])

func apply_event(kind: String, a: Array) -> void:
	super.apply_event(kind, a)
	match kind:
		"beacon":
			if a.size() > 3 and int(a[2]) >= 0:
				countdowns[int(a[2])] = float(a[3])
			holder = int(a[0])
			beacon_pos = a[1]
			_place_beacon()
			beacon_changed.emit(holder, beacon_pos)
			if session.is_host:
				host_update_crown()
		"countdown":
			countdowns[int(a[0])] = float(a[1])
			beacon_pos = a[2]
			if session.is_host:
				host_update_crown()

func _holder_pos() -> Vector3:
	var k: Kart = session.karts.get(holder)
	return k.get_kart_position() if k != null else beacon_pos

## Glowing beacon: a cyan pillar on the ground, or a light beam riding on the holder (marked).
func _make_beacon() -> Node3D:
	var root := Node3D.new()
	root.name = "Beacon"
	session.arena.add_child(root)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.25
	cyl.bottom_radius = 0.45
	cyl.height = 6.0
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 1.0, 0.95, 0.6)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.3, 1.0, 0.95)
	mat.emission_energy_multiplier = 3.0
	cyl.material = mat
	mi.mesh = cyl
	mi.position.y = 3.0
	root.add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(0.3, 1.0, 0.95)
	light.light_energy = 2.0
	light.omni_range = 8.0
	light.position.y = 2.0
	root.add_child(light)
	return root

func _place_beacon() -> void:
	if _beacon_node == null:
		return
	if holder != -1 and session.karts.has(holder):
		_beacon_node.reparent((session.karts[holder] as Kart).visual, false)
		_beacon_node.position = Vector3.ZERO
	else:
		_beacon_node.reparent(session.arena, false)
		_beacon_node.global_position = beacon_pos
