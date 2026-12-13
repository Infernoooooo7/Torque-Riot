class_name Juice
extends Node
## Local presentation of hits and smashes (SPEC §7): hitstop, screen shake (attacker/victim only),
## audio duck, haptics, pooled particles. Never touches the simulation.

var session: MatchSession
var camera: KartCamera
var def: ModeDef
var pool: ParticlePool
## Hooks so tests can observe effects without a device.
var haptic_calls: Array[int] = []
var shake_left_ms: float = 0.0
var hitstop_left_ms: float = 0.0

func setup(p_session: MatchSession, p_camera: KartCamera) -> void:
	session = p_session
	camera = p_camera
	def = session.mode.def
	pool = ParticlePool.new(def.particle_pool_size)
	session.add_child(pool)
	session.combat.hit_landed.connect(_on_hit)
	session.combat.kart_smashed.connect(_on_smash)
	session.combat.explosion.connect(func(pos: Vector3, _r: float) -> void: pool.burst(pos, Color(1.0, 0.5, 0.1)))

func _involves_me(victim: int, attacker: int) -> bool:
	var me := session.local_kart_id
	return me != -1 and (victim == me or attacker == me)

func _on_hit(victim: int, attacker: int, plates_left: int) -> void:
	if session.karts.has(victim):
		pool.burst((session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6, Color(1.0, 0.8, 0.3))
	if plates_left > 0 and _involves_me(victim, attacker):  # the last plate is felt as the smash
		_kick(def.haptic_hit_ms)

func _on_smash(victim: int, attacker: int) -> void:
	if session.karts.has(victim):
		var at := (session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6
		pool.burst(at, Color(1.0, 0.45, 0.1))
		pool.burst(at, Color(0.6, 0.6, 0.6))
	Audio.duck(def.duck_db, def.duck_ms)
	if _involves_me(victim, attacker):
		_kick(def.haptic_smash_ms)

func _kick(haptic_ms: int) -> void:
	hitstop_left_ms = def.hitstop_ms
	shake_left_ms = minf(def.shake_ms, 120.0)
	haptic_calls.append(haptic_ms)
	Input.vibrate_handheld(haptic_ms)

func _process(delta: float) -> void:
	var ms := delta * 1000.0
	if camera == null:
		return
	if hitstop_left_ms > 0.0:
		hitstop_left_ms = maxf(0.0, hitstop_left_ms - ms)
	camera.hold = hitstop_left_ms > 0.0
	if shake_left_ms > 0.0:
		shake_left_ms = maxf(0.0, shake_left_ms - ms)
		var amp := def.shake_amplitude * (shake_left_ms / def.shake_ms)
		camera.shake_offset = Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)
	else:
		camera.shake_offset = Vector3.ZERO
