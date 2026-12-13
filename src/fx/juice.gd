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
## Accessibility (Settings): 0..1 multipliers on camera shake and light flashes.
var shake_scale: float = 1.0
var flash_scale: float = 1.0
var haptics_scale: float = 1.0
var hitstop_left_ms: float = 0.0

func setup(p_session: MatchSession, p_camera: KartCamera) -> void:
	session = p_session
	camera = p_camera
	def = session.mode.def
	_read_prefs()
	Prefs.changed.connect(func(section: String, _k: String) -> void:
		if section == "access":
			_read_prefs())
	pool = ParticlePool.new(def.particle_pool_size)
	session.add_child(pool)
	session.combat.hit_landed.connect(_on_hit)
	session.combat.kart_smashed.connect(_on_smash)
	session.combat.kart_respawned.connect(func(kart_id: int) -> void:
		if is_lets_go_car(kart_id) and session.karts.has(kart_id):
			Audio.play_lets_go((session.karts[kart_id] as Kart).get_kart_position()))
	session.combat.chip_landed.connect(func(victim: int, _attacker: int) -> void:
		if session.karts.has(victim):
			var p := (session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6
			pool.burst(p, Color(1.0, 0.85, 0.4))
			Audio.play_at("hit", p, CHIP_DB))
	session.combat.explosion.connect(_on_explosion)
	session.combat.weapon_fired.connect(_on_fired)
	session.combat.crate_taken.connect(func(_c: int, kart_id: int, _w: StringName) -> void:
		if kart_id == session.local_kart_id:
			Audio.play_ui("pickup"))
	session.shifts.announced.connect(func(_k: String, _s: float) -> void: Audio.play_ui("horn"))
	session.mode.round_clock.connect(func(t: float) -> void: Audio.set_round_time_left(t))
	session.mode.round_ended.connect(func(_s: Array, _a: Dictionary) -> void: Audio.stop_music())

## Meme car (data/cars.tres lets_go): shouts on every smash and respawn.
func is_lets_go_car(kart_id: int) -> bool:
	var look: Dictionary = session.looks.get(kart_id, {})
	var roster := Prefs.GARAGE.CARS
	return roster.lets_go[posmod(int(look.get("car", 0)), roster.count())]

func _read_prefs() -> void:
	shake_scale = Prefs.shake_scale()
	flash_scale = Prefs.flash_scale()
	haptics_scale = Prefs.haptics_scale()

const FLASH_TIME := 0.12  ## s
const CHIP_DB := -9.0  ## pistol chips sound lighter than real hits
const RING_TIME := 0.45  ## s

func _on_explosion(pos: Vector3, radius: float) -> void:
	Audio.play_at("explosion", pos)
	pool.burst(pos, Color(1.0, 0.5, 0.1))
	pool.burst(pos + Vector3.UP * 0.5, Color(0.45, 0.45, 0.45))
	_flash(pos + Vector3.UP, Color(1.0, 0.55, 0.2), 8.0, maxf(6.0, radius * 3.0))
	_ring(pos, maxf(radius, 1.5))

func _on_fired(kart_id: int, _weapon: StringName, rear: bool) -> void:
	var k: Kart = session.karts.get(kart_id)
	if k == null:
		return
	var dir := -k.forward_dir() if rear else k.forward_dir()
	Audio.play_at("fire", k.get_kart_position())
	_flash(k.get_kart_position() + Vector3.UP * 0.7 + dir * 1.4, Color(1.0, 0.8, 0.45), 4.0, 6.0)
	if _weapon == &"rivet_spitter" or _weapon == CombatSystem.SIDEARM_ID:
		var def := CombatSystem.weapon_def(_weapon)
		_tracers(k.get_kart_position() + Vector3.UP * 0.7 + dir * 1.2, dir,
			def.rear_range if rear else def.range, def.rear_radius if rear else def.radius)

## Rivet Spitter burst: a few bright streaks fanning across the cone (the shot is hitscan, so
## without these there would be nothing to see).
const TRACER_COUNT := 3
const TRACER_TIME := 0.12  ## s
const TRACER_WIDTH := 0.05
func _tracers(from: Vector3, dir: Vector3, reach: float, half_angle_deg: float) -> void:
	for i in TRACER_COUNT:
		var spread := deg_to_rad(half_angle_deg) * (float(i) / float(TRACER_COUNT - 1) * 2.0 - 1.0) * 0.6
		var d := dir.rotated(Vector3.UP, spread)
		var mi := MeshInstance3D.new()
		mi.name = "Tracer"
		var box := BoxMesh.new()
		box.size = Vector3(TRACER_WIDTH, TRACER_WIDTH, reach)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(1.0, 0.85, 0.5, 0.9)
		box.material = mat
		mi.mesh = box
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		session.add_child(mi)
		mi.global_position = from + d * reach * 0.5
		mi.look_at(from + d * reach, Vector3.UP)
		var tw := mi.create_tween()
		tw.tween_property(mat, "albedo_color:a", 0.0, TRACER_TIME)
		tw.tween_callback(mi.queue_free)

## Brief light flash (explosions, muzzle flashes): lights the wet ground around it.
func _flash(at: Vector3, color: Color, energy: float, light_range: float) -> void:
	if flash_scale <= 0.0:
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy * flash_scale
	l.omni_range = light_range
	session.add_child(l)
	l.global_position = at
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, FLASH_TIME)
	tw.tween_callback(l.queue_free)

## Expanding shockwave ring on the ground.
func _ring(at: Vector3, radius: float) -> void:
	var mi := MeshInstance3D.new()
	var t := TorusMesh.new()
	t.inner_radius = 0.85
	t.outer_radius = 1.0
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.7, 0.35, 0.8)
	t.material = mat
	mi.mesh = t
	session.add_child(mi)
	mi.global_position = at + Vector3.UP * 0.1
	mi.scale = Vector3.ONE * 0.3
	var tw := mi.create_tween().set_parallel()
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), RING_TIME).set_ease(Tween.EASE_OUT)
	tw.tween_property(mat, "albedo_color:a", 0.0, RING_TIME)
	tw.chain().tween_callback(mi.queue_free)

func _involves_me(victim: int, attacker: int) -> bool:
	var me := session.local_kart_id
	return me != -1 and (victim == me or attacker == me)

func _on_hit(victim: int, attacker: int, plates_left: int) -> void:
	if session.karts.has(victim):
		Audio.play_at("hit", (session.karts[victim] as Kart).get_kart_position())
		pool.burst((session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6, Color(1.0, 0.8, 0.3))
	if plates_left > 0 and _involves_me(victim, attacker):  # the last plate is felt as the smash
		_kick(def.haptic_hit_ms)

func _on_smash(victim: int, attacker: int) -> void:
	if session.karts.has(victim):
		var at := (session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6
		pool.burst(at, Color(1.0, 0.45, 0.1))
		pool.burst(at, Color(0.6, 0.6, 0.6))
	Audio.duck(def.duck_db, def.duck_ms)
	if attacker >= 0 and session.karts.has(attacker):  # the smasher's garage horn (or the meme shout)
		var look: Dictionary = session.looks.get(attacker, {})
		var at := (session.karts[attacker] as Kart).get_kart_position()
		if is_lets_go_car(attacker):
			Audio.play_lets_go(at)
		else:
			Audio.play_at(Prefs.GARAGE.horn(int(look.get("horn", 0))), at)
	if _involves_me(victim, attacker):
		_kick(def.haptic_smash_ms)

func _kick(haptic_ms: int) -> void:
	hitstop_left_ms = def.hitstop_ms
	shake_left_ms = minf(def.shake_ms, 120.0)
	var ms := int(round(haptic_ms * haptics_scale))
	if ms <= 0:
		return
	haptic_calls.append(ms)
	Input.vibrate_handheld(ms)

func _process(delta: float) -> void:
	var ms := delta * 1000.0
	if camera == null:
		return
	if hitstop_left_ms > 0.0:
		hitstop_left_ms = maxf(0.0, hitstop_left_ms - ms)
	camera.hold = hitstop_left_ms > 0.0
	if shake_left_ms > 0.0:
		shake_left_ms = maxf(0.0, shake_left_ms - ms)
		var amp := def.shake_amplitude * shake_scale * (shake_left_ms / def.shake_ms)
		camera.shake_offset = Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)
	else:
		camera.shake_offset = Vector3.ZERO
