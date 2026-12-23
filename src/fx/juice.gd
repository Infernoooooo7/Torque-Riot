class_name Juice
extends Node
## Local presentation of hits and smashes (SPEC §7): hitstop, screen shake (attacker/victim only),
## audio duck, haptics, pooled particles. Never touches the simulation.

signal car_exploded(kart_id: int)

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
	session.combat.shot.connect(_on_shot)
	session.combat.kart_respawned.connect(func(kart_id: int) -> void: _quiet(kart_id))  # 1.0.19: a teleport is no crash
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
	session.combat.weapon_changed.connect(func(kart_id: int, weapon: StringName) -> void:
		var k: Kart = session.karts.get(kart_id)
		if k != null and k.visual != null and k.visual.turret != null:
			k.visual.turret.set_gun(weapon))  # the picked-up gun goes on the roof (0.14.3)
	session.combat.crate_taken.connect(func(_c: int, kart_id: int, _w: StringName) -> void:
		if kart_id == session.local_kart_id:
			Audio.play_ui("pickup"))
	session.shifts.announced.connect(func(_k: String, _s: float) -> void: Audio.play_ui("horn"))
	session.mode.round_clock.connect(func(t: float) -> void: Audio.set_round_time_left(t))
	session.mode.round_ended.connect(func(_s: Array, _a: Dictionary) -> void: Audio.stop_music())
	session.event_applied.connect(func(kind: String, a: Array) -> void:
		if kind == "race_finish" and int(a[1]) == 1 and session.arena is RaceTrack:  # 1.0.17: the winner
			(session.arena as RaceTrack).celebrate()
		if kind == "race_finish" and int(a[0]) == session.local_kart_id and camera != null and session.arena is RaceTrack:
			camera.start_tv((session.arena as RaceTrack).tv_camera_points())  # 1.0.22: the victory lap
		if kind == "race_rocket" and session.karts.has(int(a[0])):  # 1.0.21: flames off the line
			var rk := session.karts[int(a[0])] as Kart
			rk.visual.backfire()
			Audio.play_at("boost", rk.get_kart_position()))

## A destroyed car blows up: flash, shockwave, boom, and a charred burning wreck left where it died
## until the respawn (the car itself is hidden while wrecked; presentation only).
const WRECK_TINT := Color(0.06, 0.05, 0.05)
const WRECK_EXTRA_S := 0.3
func _explode_car(victim: int) -> void:
	var k: Kart = session.karts[victim]
	var at := k.get_kart_position()
	Audio.play_at("explosion", at)
	_flash(at + Vector3.UP * 1.0, Color(1.0, 0.55, 0.2), 12.0, 14.0)
	_ring(at, 5.0)
	var wreck := Node3D.new()
	wreck.name = "Wreck%d" % victim
	session.add_child(wreck)
	var charred := StandardMaterial3D.new()
	charred.albedo_color = WRECK_TINT
	charred.roughness = 0.95
	var copies := {}  ## car mesh -> its charred copy
	for node in k.visual.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if not mi.is_visible_in_tree() and k.visual.visible:
			continue
		if mi.name == "ContactShadow" or mi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			continue  # 2.1: nothing you see on a REDLINE car
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		copy.material_override = charred
		wreck.add_child(copy)
		copy.global_transform = mi.global_transform
		copies[mi] = copy
	for mi: MeshInstance3D in copies:  # 1.0.27: a far car's wreck stays its far mesh (CarLod), a few draws
		var copy: MeshInstance3D = copies[mi]
		copy.visibility_range_begin = mi.visibility_range_begin
		copy.visibility_range_begin_margin = mi.visibility_range_begin_margin
		copy.visibility_range_end = mi.visibility_range_end
		copy.visibility_range_end_margin = mi.visibility_range_end_margin
		var parent := RenderBudget.visibility_parent_of(mi)
		if parent != null and copies.has(parent):
			copy.visibility_parent = copy.get_path_to(copies[parent])
	if GreyboxArena.wants_dressing():
		wreck.add_child(_wreck_fire(at))
	session.get_tree().create_timer(def.respawn_time + WRECK_EXTRA_S).timeout.connect(wreck.queue_free)
	car_exploded.emit(victim)

func _wreck_fire(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "Fire"
	p.amount = maxi(8, int(28 * GraphicsSettings.current.particle_scale))
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 20.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.5
	p.gravity = Vector3(0, 1.5, 0)
	p.scale_amount_min = 0.25
	p.scale_amount_max = 0.6
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.6
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = HarborLife._puff_texture()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	q.material = m
	p.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.3, 1.0))
	ramp.add_point(0.4, Color(1.0, 0.35, 0.05, 0.8))
	ramp.set_color(ramp.get_point_count() - 1, Color(0.15, 0.15, 0.15, 0.0))  # fades into smoke
	p.color_ramp = ramp
	p.position = at + Vector3.UP * 0.6
	p.emitting = true
	return p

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
	for id: int in session.karts:  # 1.0.19: the blast shoves cars about: not crashes
		if (session.karts[id] as Kart).get_kart_position().distance_to(pos) < radius * 2.0:
			_quiet(id)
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
	var look := GunLook.for_weapon(_weapon)
	if look.id == _weapon:  # a gun: layered shot (body at the car + the echo off the surroundings)
		var layers := shot_layers(look, _listener_distance(k.get_kart_position()))
		for clip: String in layers:  # tail first, body last (both start now)
			var db := FAR_DB if clip == "shot_far" else (look.tail_db if clip == look.sound_tail else look.sound_db)
			Audio.play_at(clip, k.get_kart_position(), db)
		if kart_id == session.local_kart_id:
			kick = maxf(kick, look.camera_kick)  # 1.0.9: each gun jolts the camera by its own amount
			_buzz(look.haptic_ms)
		if look.sound_action != "":  # the shotgun pumps, the sniper works its bolt
			var t := Timer.new()  # on the car: gone with it, so it never fires for a freed car
			t.one_shot = true
			t.wait_time = look.action_delay
			k.add_child(t)
			t.timeout.connect(func() -> void:
				Audio.play_at(look.sound_action, k.get_kart_position())
				t.queue_free())
			t.start()
		if look.tracer_speed <= 0.0 and k.visual != null and k.visual.turret != null:
			k.visual.turret.fire(k.get_kart_position() + dir * 20.0)  # launcher: no shot line, still kicks
	else:
		Audio.play_at("fire", k.get_kart_position())
	_flash(k.get_kart_position() + Vector3.UP * 0.7 + dir * 1.4, Color(1.0, 0.8, 0.45), 4.0, 6.0)
## A round from a car's gun: the roof turret kicks and flashes, a tracer runs from its muzzle to the
## end point, and the impact shows what it hit (sparks + dust on walls, bright sparks on cars).
func _on_shot(kart_id: int, from: Vector3, to: Vector3, impact: int) -> void:
	var k: Kart = session.karts.get(kart_id)
	var start := from
	var look := GunLook.for_weapon(CombatSystem.SIDEARM_ID)
	if k != null and k.visual != null and k.visual.turret != null:
		k.visual.turret.fire(to)
		start = k.visual.turret.muzzle_position()
		look = k.visual.turret.look
	_maybe_whiz(kart_id, start, to, impact)
	if impact == CombatSystem.SHOT_WALL:
		_add_hole(to, start)  # the hole goes in at once (a round lands within a frame or two)
	_tracer(start, to, look, func() -> void: _impact(to, impact))

## 1.0.4: a gun far from the listener is heard as a distant shot (the crack lost with distance).
const FAR_SHOT := 40.0  ## m
const FAR_DB := -4.0
const WHIZ_RANGE := 2.5  ## m: a round passing this close to you whizzes
const WHIZ_DB := -3.0

static func shot_layers(look: GunLook, distance: float) -> Array[String]:
	if distance > FAR_SHOT:
		return ["shot_far"] as Array[String]
	return [look.sound_tail, look.sound_body] as Array[String]

## Distance from the player's ears: the camera, else the local car, else right there.
func _listener_distance(at: Vector3) -> float:
	if camera != null and camera.is_inside_tree():
		return camera.global_position.distance_to(at)
	var me: Kart = session.karts.get(session.local_kart_id)
	return me.get_kart_position().distance_to(at) if me != null else 0.0

## A rival's round passing close to the local car whizzes by (not when it hits you).
func _maybe_whiz(shooter: int, start: Vector3, to: Vector3, impact: int) -> void:
	var me: Kart = session.karts.get(session.local_kart_id)
	if me == null or shooter == session.local_kart_id:
		return
	var p := me.get_kart_position() + Vector3.UP * 0.6
	if impact == CombatSystem.SHOT_KART and to.distance_to(p) < WHIZ_RANGE:
		return  # it hit you: the hit sounds play instead
	var c := CombatSystem._segment_closest_point(start, to, p)
	if c.distance_to(p) < WHIZ_RANGE:
		Audio.play_at("whiz", c, WHIZ_DB)

## What the round hit, shown when it gets there: sparks and a puff of this map's ground on walls (sand,
## snow, ash...), a bullet hole and now and then a ricochet; sparks, paint chips and a clang on cars.
const CONCRETE_DUST := Color(0.55, 0.52, 0.48)  ## maps whose wheels kick nothing up (asphalt, decks)
const SPARKS := Color(1.0, 0.75, 0.35)
const CAR_SPARKS := Color(1.0, 0.9, 0.6)
const RICOCHET_EVERY := 3  ## one wall hit in N whines (a full-auto burst would drown the mix)
const IMPACT_DB := -6.0
const CHIP_RANGE := 2.5  ## m: the car a kart hit landed on
var rounds_landed: int = 0  ## rounds whose tracer reached its end this match (tests)
var _wall_hits: int = 0

func impact_dust_color() -> Color:
	var arena := session.arena as GreyboxArena
	if arena != null and arena.theme != null and arena.theme.kick_up != "":
		return Color(arena.theme.kick_color, 1.0)
	return CONCRETE_DUST

func _impact(to: Vector3, impact: int) -> void:
	rounds_landed += 1
	match impact:
		CombatSystem.SHOT_WALL:
			_wall_hits += 1
			pool.burst(to, SPARKS)
			pool.burst(to, impact_dust_color())
			if _wall_hits % RICOCHET_EVERY == 0:
				Audio.play_at("ricochet", to, IMPACT_DB)
		CombatSystem.SHOT_KART:
			pool.burst(to, CAR_SPARKS)
			for kk: Kart in session.karts.values():
				if kk.visual != null and kk.get_kart_position().distance_to(to) < CHIP_RANGE:
					pool.burst(to, kk.visual.body_color())  # paint chips off the car that was hit
					break
			Audio.play_at("hit_metal", to, IMPACT_DB)

## Straight bullet line (owner: bullets must fly straight). 0.14.3: a bright streak that travels from
## the muzzle at the round's speed (GunLook) and calls `arrived` when it gets there.
func _tracer(from: Vector3, to: Vector3, look: GunLook, arrived: Callable) -> void:
	var length := from.distance_to(to)
	if length < 0.1 or look.tracer_speed <= 0.0:
		arrived.call()
		return
	var streak := minf(look.tracer_length, length)
	var dir := (to - from) / length
	var mi := MeshInstance3D.new()
	mi.name = "Tracer"
	var box := BoxMesh.new()
	box.size = Vector3(look.tracer_width, look.tracer_width, streak)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = look.tracer_color
	box.material = mat
	mi.mesh = box
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	session.add_child(mi)
	var a := from + dir * streak * 0.5
	var b := to - dir * streak * 0.5
	mi.global_position = a
	mi.look_at(to, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", b, length / look.tracer_speed)
	tw.tween_callback(arrived)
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

# ---------------------------------------------------------------- 1.0.19: crashes and scrapes

const CRASH_DV := 3.0  ## m/s lost in one tick: only a collision does that (driving moves < 1 per tick)
const CRASH_FULL := 12.0  ## m/s lost: the hardest crash
const CRASH_GAIN_OK := 0.5  ## m/s: a jolt that speeds the car up more than this is a boost, not a crash
const CRASH_QUIET_MS := 300  ## after a weapon hit, a respawn or a wreck: that jolt is not a crash
const CRASH_DB_MIN := -9.0
const CRASH_DB_MAX := 3.0
const CRASH_HAPTIC_MIN := 20
const CRASH_HAPTIC_MAX := 70
const CRASH_SHAKE_MS := 140.0
const CRASH_SPARKS := Color(1.0, 0.8, 0.45)
const SCRAPE_SPARK_EVERY := 0.06  ## s between spark bursts while grinding a barrier
var crashes: int = 0  ## collisions felt this match (tests)
var _prev_v: Dictionary = {}  ## kart_id -> horizontal velocity last tick
var _quiet_until: Dictionary = {}  ## kart_id -> msec
var _scrape_spark: float = 0.0

func _quiet(kart_id: int) -> void:
	_quiet_until[kart_id] = Time.get_ticks_msec() + CRASH_QUIET_MS
	_prev_v.erase(kart_id)

func _physics_process(_delta: float) -> void:
	if session == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Kart
		if k == null or k.disabled or k.ghost:
			_prev_v.erase(id)
			continue
		var v := k.get_velocity()
		v.y = 0.0
		var had: Variant = _prev_v.get(id)
		_prev_v[id] = v
		if had == null or Time.get_ticks_msec() < int(_quiet_until.get(id, 0)):
			continue
		var lost: Vector3 = (had as Vector3) - v
		# A sudden change that doesn't speed the car up (a boost pad or a shove from behind does).
		if lost.length() >= CRASH_DV and v.length() <= (had as Vector3).length() + CRASH_GAIN_OK:
			_crash(id, k, lost)

## A collision: crunch and sparks where it hit, and for your car a jolt of the camera and the phone.
func _crash(id: int, k: Kart, lost: Vector3) -> void:
	crashes += 1
	var hard := clampf((lost.length() - CRASH_DV) / (CRASH_FULL - CRASH_DV), 0.0, 1.0)
	var at := k.get_kart_position() + lost.normalized() * k.tuning.ball_radius * 1.6 + Vector3.UP * 0.3
	pool.burst(at, CRASH_SPARKS)
	Audio.play_at("crash", at, lerpf(CRASH_DB_MIN, CRASH_DB_MAX, hard))
	if id == session.local_kart_id:
		shake_left_ms = maxf(shake_left_ms, CRASH_SHAKE_MS * (0.4 + 0.6 * hard))
		var ms := int(round(lerpf(CRASH_HAPTIC_MIN, CRASH_HAPTIC_MAX, hard) * haptics_scale))
		if ms > 0:
			haptic_calls.append(ms)
			Input.vibrate_handheld(ms)

const KERB_TICK_MS := 8  ## 1.0.20: a light vibration tick per kerb stripe-run
const KERB_TICK_EVERY := 0.12  ## s between ticks while your wheels ride a kerb
const KERB_TICK_LEVEL := 0.3  ## tyre rumble level that counts as "on the kerb"
var _kerb_tick: float = 0.0

## Your car grinding a barrier: sparks off the side that touches (the sound is the tyres' scrape);
## riding a kerb: light vibration ticks (1.0.20).
func _update_scrape(delta: float) -> void:
	var k: Kart = session.karts.get(session.local_kart_id)
	if k == null:
		return
	var tyres := k.visual.find_child("Tyres", false, false) as TyreSound
	if tyres == null:
		return
	_kerb_tick -= delta
	if tyres.rumble > KERB_TICK_LEVEL and _kerb_tick <= 0.0:
		_kerb_tick = KERB_TICK_EVERY
		_buzz(KERB_TICK_MS)
	if tyres.scrape < 0.2:
		return
	_scrape_spark -= delta
	if _scrape_spark <= 0.0:
		_scrape_spark = SCRAPE_SPARK_EVERY
		pool.burst(tyres.wall_point(), CRASH_SPARKS)

func _on_hit(victim: int, attacker: int, plates_left: int) -> void:
	_quiet(victim)
	if session.karts.has(victim):
		Audio.play_at("hit", (session.karts[victim] as Kart).get_kart_position())
		pool.burst((session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6, Color(1.0, 0.8, 0.3))
	if plates_left > 0 and _involves_me(victim, attacker):  # the last plate is felt as the smash
		_kick(def.haptic_hit_ms)

func _on_smash(victim: int, attacker: int) -> void:
	_quiet(victim)
	if session.karts.has(victim):
		var at := (session.karts[victim] as Kart).get_kart_position() + Vector3.UP * 0.6
		pool.burst(at, Color(1.0, 0.45, 0.1))
		pool.burst(at, Color(0.6, 0.6, 0.6))
		_explode_car(victim)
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

## A light buzz for my own shots (no hit-stop or shake: those are for hits).
func _buzz(haptic_ms: int) -> void:
	var ms := int(round(haptic_ms * haptics_scale))
	if ms <= 0:
		return
	haptic_calls.append(ms)
	Input.vibrate_handheld(ms)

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
	_update_shields()
	_update_name_tags()
	_update_turrets()
	_update_skids()
	_update_scrape(delta)
	_update_damage_smoke()
	_update_kick_up()
	_update_tyre_smoke(delta)
	if camera == null:
		return
	if hitstop_left_ms > 0.0:
		hitstop_left_ms = maxf(0.0, hitstop_left_ms - ms)
	camera.hold = hitstop_left_ms > 0.0
	kick = maxf(0.0, kick - KICK_DECAY * delta)
	if shake_left_ms > 0.0:
		shake_left_ms = maxf(0.0, shake_left_ms - ms)
		var amp := def.shake_amplitude * shake_scale * (shake_left_ms / def.shake_ms)
		camera.shake_offset = Vector3(randf_range(-amp, amp), randf_range(-amp, amp), 0.0)
	else:
		camera.shake_offset = Vector3.ZERO
	camera.shake_offset += Vector3(0, KICK_M * kick * shake_scale, KICK_M * 0.5 * kick * shake_scale)

# ---------------------------------------------------------------- shields (owner: "items have no effect")

const SHIELD_RADIUS := 1.7  ## m, bubble around the car (full shield: Bulwark Plate, spawn shield)
const SHIELD_COLOR := Color(0.35, 0.85, 1.0, 0.22)
var _shield_mat: ShaderMaterial
var _shield_plate_mat: StandardMaterial3D

## A glowing bubble while a car is fully shielded, a glowing plate behind it for the rear shield.
func _update_shields() -> void:
	if session == null or session.combat == null:
		return
	for id: int in session.karts:
		var k: Node3D = session.karts[id]
		var h := session.combat.hull(id)
		if k == null or h == null:
			continue
		var full := h.is_shielded() and not h.smashed
		var rear := h.rear_shield_left > 0.0 and not h.smashed
		var bubble := k.get_node_or_null("ShieldBubble") as MeshInstance3D
		if bubble == null and not (full or rear):
			continue
		if bubble == null:
			bubble = _make_shield(k)
		bubble.visible = full
		(k.get_node("RearShield") as Node3D).visible = rear and not full

func _make_shield(k: Node3D) -> MeshInstance3D:
	if _shield_mat == null:
		_shield_mat = ShaderMaterial.new()
		_shield_mat.shader = load("res://src/shaders/shield.gdshader")
		_shield_plate_mat = StandardMaterial3D.new()
		_shield_plate_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shield_plate_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shield_plate_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_shield_plate_mat.albedo_color = SHIELD_COLOR
	var s := SphereMesh.new()
	s.radius = SHIELD_RADIUS
	s.height = SHIELD_RADIUS * 1.5
	s.material = _shield_mat
	var bubble := MeshInstance3D.new()
	bubble.name = "ShieldBubble"
	bubble.mesh = s
	bubble.position.y = 0.6
	bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.add_child(bubble)
	var pulse := bubble.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	pulse.tween_property(bubble, "scale", Vector3.ONE * 1.06, 0.4).from(Vector3.ONE)
	pulse.tween_property(bubble, "scale", Vector3.ONE, 0.4)
	var plate := MeshInstance3D.new()
	plate.name = "RearShield"
	var b := BoxMesh.new()
	b.size = Vector3(2.0, 1.1, 0.08)
	b.material = _shield_plate_mat
	plate.mesh = b
	plate.position = Vector3(0, 0.7, 1.5)  # behind the car (it faces -Z)
	plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	k.add_child(plate)
	return bubble

# ---------------------------------------------------------------- realism: skid marks, damage smoke

const SKID_MAX := 600  ## marks kept per match (ring buffer: the oldest are reused)
const SKID_STEP := 0.35  ## m between marks along a tyre's path
const SKID_WIDTH := 0.24  ## m
const SKID_SLIP := 3.5  ## m/s sideways slide that marks the ground without a drift
const SKID_COLOR := Color(0.05, 0.05, 0.05, 0.55)
const SKID_FADE := 0.6  ## the oldest marks keep this share of their opacity
const REAR_AXLE := Vector2(0.62, 0.85)  ## m: half-track, distance behind the kart's centre
const SMOKE_COLOR := Color(0.18, 0.18, 0.2, 0.55)
var skid_count: int = 0  ## marks laid this match (tests)
var _skids: MultiMeshInstance3D
var _skid_next: int = 0
var _last_mark: Dictionary = {}  ## "id:side" -> Vector3

func _update_skids() -> void:
	if session == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Kart
		if k == null or k.ghost or not k.is_grounded():
			_last_mark.erase("%d:0" % id)
			_last_mark.erase("%d:1" % id)
			continue
		var v := k.get_velocity()
		var fwd := k.forward_dir()
		var side_slip := (Vector3(v.x, 0, v.z) - fwd * Vector3(v.x, 0, v.z).dot(fwd)).length()
		var marking := k.is_drifting() or side_slip > SKID_SLIP
		var right := Vector3(-fwd.z, 0, fwd.x)
		for side in 2:
			var key := "%d:%d" % [id, side]
			if not marking:
				_last_mark.erase(key)
				continue
			var p := k.get_kart_position() + right * (REAR_AXLE.x if side == 0 else -REAR_AXLE.x) - fwd * REAR_AXLE.y
			p.y = k.get_kart_position().y + 0.03
			if not _last_mark.has(key):
				_last_mark[key] = p
				continue
			var last: Vector3 = _last_mark[key]
			if last.distance_to(p) >= SKID_STEP:
				_add_skid(last, p)
				_last_mark[key] = p

func _add_skid(from: Vector3, to: Vector3) -> void:
	if _skids == null:
		var q := QuadMesh.new()
		q.size = Vector2(1, 1)
		q.orientation = PlaneMesh.FACE_Y
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		m.albedo_color = Color.WHITE
		q.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q
		mm.instance_count = SKID_MAX
		mm.visible_instance_count = 0
		_skids = MultiMeshInstance3D.new()
		_skids.name = "SkidMarks"
		_skids.multimesh = mm
		_skids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		session.add_child(_skids)
	var mm := _skids.multimesh
	var dir := to - from
	if Vector2(dir.x, dir.z).length() < 0.01:
		return  # no ground direction (marks differ only in height)
	var basis := Basis.looking_at(Vector3(dir.x, 0, dir.z).normalized(), Vector3.UP)
	basis = basis * Basis.from_scale(Vector3(SKID_WIDTH, 1.0, dir.length() + 0.05))  # local axes: width across, length along
	mm.set_instance_transform(_skid_next, Transform3D(basis, (from + to) * 0.5))
	mm.set_instance_color(_skid_next, SKID_COLOR)
	_skid_next = (_skid_next + 1) % SKID_MAX
	skid_count += 1
	mm.visible_instance_count = mini(skid_count, SKID_MAX)
	# Age the marks: the one about to be overwritten next is faintest.
	var old := (_skid_next + SKID_MAX / 2) % SKID_MAX
	if old < mm.visible_instance_count:
		mm.set_instance_color(old, Color(SKID_COLOR, SKID_COLOR.a * SKID_FADE))

## A car missing armour smokes from the engine bay (gone again after a respawn repairs it).
func _update_damage_smoke() -> void:
	if session == null or session.combat == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Node3D
		var h := session.combat.hull(id)
		if k == null or h == null:
			continue
		var hurt := not h.smashed and h.plates > 0 and h.plates < h.max_plates
		var smoke := k.get_node_or_null("DamageSmoke") as CPUParticles3D
		if smoke == null:
			if not hurt:
				continue
			smoke = _make_smoke(k)
		smoke.emitting = hurt

func _make_smoke(k: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "DamageSmoke"
	p.amount = int(round(18 * particle_count_scale()))
	p.lifetime = 1.4
	p.local_coords = false
	p.position = Vector3(0, 0.9, 0.3)
	p.direction = Vector3(0, 1, 0.4)
	p.spread = 20.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 2.2
	p.gravity = Vector3(0, 0.6, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = HarborLife._puff_texture()
	m.albedo_color = SMOKE_COLOR
	q.material = m
	p.mesh = q
	k.add_child(p)
	return p

func particle_count_scale() -> float:
	return GraphicsSettings.current.particle_scale if GraphicsSettings.current != null else 1.0

# ---------------------------------------------------------------- roof turrets

var _was_reloading: Dictionary = {}

## Reload pose for every turret; the local player's turret tracks the crosshair's lock target.
func _update_turrets() -> void:
	if session == null or session.combat == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Kart
		var h := session.combat.hull(id)
		if k == null or h == null or k.visual == null or k.visual.turret == null:
			continue
		var t := k.visual.turret
		var reloading := h.reload_left > 0.0
		t.reloading = reloading
		if reloading and not bool(_was_reloading.get(id, false)) and id == session.local_kart_id:
			Audio.play_ui("reload")
		_was_reloading[id] = reloading
		if id == session.local_kart_id:
			var lock := session.combat.assist_target(id, k.get_input().rear_modifier)
			t.aim_point = (session.karts[lock] as Kart).get_kart_position() + Vector3.UP * 0.6 if lock != -1 else null

# ---------------------------------------------------------------- name tags (owner, 0.10.2)

const TAG_HEIGHT := 2.1  ## m above the car's origin
const TAG_FONT := 56
const TAG_PIXEL := 0.006  ## world size of a font pixel
const TAG_OUTLINE := 12
const TAG_COLOR := Color(1, 1, 1, 0.95)

## Every other car carries its driver's name, facing the camera; hidden over wrecks and your own car.
func _update_name_tags() -> void:
	if session == null or session.combat == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Node3D
		if k == null:
			continue
		var tag := k.get_node_or_null("NameTag") as Label3D
		if tag == null:
			if id == session.local_kart_id:
				continue
			tag = Label3D.new()
			tag.name = "NameTag"
			tag.text = str(session.names.get(id, ""))
			tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			tag.font_size = TAG_FONT
			tag.pixel_size = TAG_PIXEL
			tag.outline_size = TAG_OUTLINE
			tag.modulate = TAG_COLOR
			tag.outline_modulate = Color(0, 0, 0, 0.85)
			tag.position.y = TAG_HEIGHT
			tag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			k.add_child(tag)
		var h := session.combat.hull(id)
		tag.visible = id != session.local_kart_id and h != null and not h.smashed

# ---------------------------------------------------------------- turret polish (0.11.3)

const KICK_M := 0.06  ## m the camera jolts per own round (scaled by the shake setting)
const KICK_DECAY := 12.0  ## per s
const HOLE_MAX := 120  ## bullet holes kept (ring buffer, one MultiMesh)
const HOLE_SIZE := 0.16  ## m
const HOLE_COLOR := Color(0.05, 0.04, 0.04, 0.85)
var kick: float = 0.0
var hole_count: int = 0
var _holes: MultiMeshInstance3D
var _hole_next: int = 0

## A dark scorched pock-mark where a round hit the world, facing back toward the shooter.
func _add_hole(at: Vector3, from: Vector3) -> void:
	if _holes == null:
		var q := QuadMesh.new()
		q.size = Vector2(HOLE_SIZE, HOLE_SIZE)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = HarborLife._puff_texture()
		m.albedo_color = HOLE_COLOR
		q.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = q
		mm.instance_count = HOLE_MAX
		mm.visible_instance_count = 0
		_holes = MultiMeshInstance3D.new()
		_holes.name = "BulletHoles"
		_holes.multimesh = mm
		_holes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		session.add_child(_holes)
	var back := from - at
	back.y = 0.0
	if back.length() < 0.01:
		return
	back = back.normalized()
	var basis := Basis.looking_at(-back, Vector3.UP)  # the quad faces +Z: turn it toward the shooter
	_holes.multimesh.set_instance_transform(_hole_next, Transform3D(basis, at + back * 0.02))
	_hole_next = (_hole_next + 1) % HOLE_MAX
	hole_count += 1
	_holes.multimesh.visible_instance_count = mini(hole_count, HOLE_MAX)

# ---------------------------------------------------------------- wheels kick up dust / snow / spray (0.12.4)
const KICK_MIN_SPEED := 7.0  ## m/s before the wheels throw anything up
const KICK_PARTICLES := 16  ## at particle scale 1
const SPRAY_COLOR := Color(0.78, 0.85, 0.92, 0.45)

## What this kart's wheels throw up right now: "spray" (rain), the venue's "dust"/"snow", or "".
func kick_kind(id: int) -> String:
	if session == null or session.arena == null or not session.karts.has(id):
		return ""
	var k := session.karts[id] as Kart
	if k.disabled or absf(k.get_speed()) < KICK_MIN_SPEED:
		return ""
	if session.arena.is_raining():
		return "spray"
	return session.arena.theme.kick_up

func _update_kick_up() -> void:
	if session == null or session.arena == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Node3D
		var kind := kick_kind(id)
		var p := k.get_node_or_null("KickUp") as CPUParticles3D
		if p == null:
			if kind.is_empty():
				continue
			p = _make_kick_up(k)
		if not kind.is_empty():
			p.color = SPRAY_COLOR if kind == "spray" else session.arena.theme.kick_color
		p.emitting = not kind.is_empty()

# ---------------------------------------------------------------- 1.0.23: tyre smoke

const TYRE_SMOKE_COLOR := Color(0.86, 0.86, 0.88, 0.55)
const SMOKE_SLIP := 4.0  ## m/s sideways: the tyres smoke
const SMOKE_MIN_SPEED := 3.0  ## m/s: slower slides don't
const SMOKE_PARTICLES := 26
const SMOKE_LIFE := 1.3  ## s
const SMOKE_HIDE_AFTER := 0.2  ## s after the last puff has faded: stop drawing the emitter
const SMOKE_WHEELS := [Vector3(0.62, 0.12, 0.85), Vector3(-0.62, 0.12, 0.85)]  ## rear tyres
var _smoke_idle: Dictionary = {}  ## kart_id -> s since the smoke stopped

func smoke_wanted(id: int) -> bool:
	var k := session.karts[id] as Kart
	if k.disabled or k.ghost:
		return false
	if session.mode is RaceMode and (session.mode as RaceMode).spinning(id):
		return true
	var v := k.get_velocity()
	v.y = 0.0
	if v.length() < SMOKE_MIN_SPEED:
		return false
	var fwd := k.forward_dir()
	return k.is_drifting() or (v - fwd * v.dot(fwd)).length() > SMOKE_SLIP

func _update_tyre_smoke(delta: float) -> void:
	if session == null or session.arena == null:
		return
	for id: int in session.karts:
		var k := session.karts[id] as Node3D
		var want := smoke_wanted(id)
		var p := k.get_node_or_null("TyreSmoke") as CPUParticles3D
		if p == null:
			if not want:
				continue
			p = _make_tyre_smoke(k)
		if want:
			var ground: String = session.arena.theme.kick_up if session.arena.theme != null else ""
			p.color = TYRE_SMOKE_COLOR if ground.is_empty() else session.arena.theme.kick_color
			p.visible = true
			_smoke_idle[id] = 0.0
		else:
			_smoke_idle[id] = float(_smoke_idle.get(id, 0.0)) + delta
			if float(_smoke_idle[id]) > SMOKE_LIFE + SMOKE_HIDE_AFTER:
				p.visible = false  # cleared: no draw call while idle
		p.emitting = want

func _make_tyre_smoke(k: Node3D) -> CPUParticles3D:
	var p := _make_kick_up(k)  # same soft puff, own settings
	p.name = "TyreSmoke"
	p.amount = maxi(4, int(round(SMOKE_PARTICLES * particle_count_scale())))
	p.lifetime = SMOKE_LIFE
	p.position = Vector3.ZERO
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	p.emission_points = PackedVector3Array(SMOKE_WHEELS)
	p.direction = Vector3(0, 0.5, 1)
	p.spread = 40.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.6
	p.gravity = Vector3(0, 0.6, 0)  # smoke drifts up
	p.scale_amount_min = 1.0
	p.scale_amount_max = 3.0
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.4))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color.WHITE)
	fade.set_color(1, Color(1, 1, 1, 0))
	p.color_ramp = fade
	return p

func _make_kick_up(k: Node3D) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "KickUp"
	p.amount = maxi(2, int(round(KICK_PARTICLES * particle_count_scale())))
	p.lifetime = 0.6
	p.local_coords = false
	p.position = Vector3(0, 0.15, 0.9)  # behind the rear wheels (forward is -Z)
	p.direction = Vector3(0, 0.6, 1)
	p.spread = 25.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -4, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = HarborLife._puff_texture()
	q.material = m
	p.mesh = q
	k.add_child(p)
	return p
