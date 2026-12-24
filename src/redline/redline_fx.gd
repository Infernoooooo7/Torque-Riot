class_name RedlineFx
extends Node3D
## The show around a REDLINE race: speed effects, what the cars throw up, sound, music, the fly-by of the
## grid and the finish. Reads the match and the cars, never changes how anything drives. Built from a few
## fixed-size pieces (RedlineFxRing: one draw call each) sized by the graphics preset (RedlineFxBudget).

const TUNING: RedlineShowTuning = preload("res://data/redline/show.tres")
const PUFF := preload("res://src/redline/fx/shaders/puff.gdshader")
const SPARK := preload("res://src/redline/fx/shaders/spark.gdshader")
const CONFETTI := preload("res://src/redline/fx/shaders/confetti.gdshader")
const WIND := preload("res://src/redline/fx/shaders/wind.gdshader")
const SKID := preload("res://src/redline/fx/shaders/skid.gdshader")
const CONFETTI_COLORS: Array[Color] = [Color(1.0, 0.33, 0.16), Color(0.18, 0.85, 1.0), Color(1.0, 0.82, 0.25), Color(0.95, 0.96, 1.0), Color(0.55, 0.35, 1.0)]
const SPARK_COLOR := Color(1.0, 0.85, 0.6, 1.0)
const REAR := 2  ## first rear wheel in RedlineCarFx.wheels
const HALF_WIDTH := 1.0  ## m from the car's middle to its flank
const SMOKE_SIZE := Vector2(0.5, 3.1)
const SPRAY_SIZE := Vector2(0.6, 2.6)
const SPRAY_CARRY := 0.82  ## the wake drags the mist along: it hangs behind the car, not in the air it left
const DUST_SIZE := Vector2(0.45, 2.7)
const LAND_SIZE := Vector2(0.4, 2.6)
const SPARK_SIZE := Vector2(0.035, 0.035)  ## m wide, s of flight a streak covers
const MARK_UP := 0.035
const TELEPORT := 12.0  ## m in a tick: a respawn, not driving
const SCRAPE_SPEED := 8.0
const GRAVITY := -9.8
const RAIN_ALPHA := 0.4

signal local_hit(speed: float)  ## the player's car hit something this hard (sound, haptics)

var session: MatchSession
var camera: KartCamera
var budget: RedlineFxBudget
var cars: Dictionary = {}  ## kart_id -> RedlineCarFx
var puffs: RedlineFxRing
var sparks: RedlineFxRing
var paper: RedlineFxRing
var skids: MultiMeshInstance3D
var wind: MultiMeshInstance3D
var overlay: RedlineSpeedOverlay
var sound: RedlineSound
var intro: RedlineIntro
var finish: RedlineFinish
var slow_motion: RedlineSlowMotion
var feel: float = 0.0  ## 0..1+: how fast it feels
var jolt: float = 0.0  ## lens jolt left from a hit, 1 = the hardest
var skid_count: int = 0
var haptics: int = 0  ## vibrations asked for (tests)
var last_haptic_ms: int = 0
var _haptic_scale: float = 1.0
var _skid_next: int = 0
var _travel: float = 0.0
var _scrape_tick: float = 0.0
var _last_gear: int = 1
var _rng := RandomNumberGenerator.new()
var _wind_mat: ShaderMaterial

func setup(p_session: MatchSession, p_camera: KartCamera) -> void:
	session = p_session
	camera = p_camera
	_rng.seed = 11
	_read_settings()
	Prefs.changed.connect(func(section: String, _k: String) -> void:
		if section == "access":
			_read_settings())
	GraphicsSettings.changed.connect(func(_p: GraphicsPreset) -> void: _read_settings())
	puffs = _ring("Puffs", TUNING.puffs, PUFF, {"puff_tex": RedlineFxArt.puff()})
	sparks = _ring("Sparks", TUNING.sparks, SPARK)
	paper = _ring("Confetti", TUNING.confetti, CONFETTI)
	_make_skids()
	_make_wind()
	overlay = RedlineSpeedOverlay.new()
	add_child(overlay)
	slow_motion = RedlineSlowMotion.new()
	add_child(slow_motion)
	slow_motion.setup(session, self)
	session.kart_removed.connect(func(id: int) -> void: cars.erase(id))  # its node goes with the car
	session.event_applied.connect(_on_event)
	for id: int in session.karts:
		_add_car(id)
	session.kart_spawned.connect(_add_car)
	sound = RedlineSound.new()
	add_child(sound)
	sound.setup(session, self)
	finish = RedlineFinish.new()
	add_child(finish)
	finish.setup(session, self)
	intro = RedlineIntro.new()
	add_child(intro)
	intro.setup(session, self)

func _ring(n: String, count: int, shader: Shader, params: Dictionary = {}) -> RedlineFxRing:
	var r := RedlineFxRing.new()
	r.setup(n, maxi(8, int(count * budget.particles)), shader, params)
	add_child(r)
	return r

func _read_settings() -> void:
	budget = RedlineFxBudget.make(GraphicsSettings.current, Prefs.reduced_motion(), Prefs.shake_scale(), TUNING)
	_haptic_scale = Prefs.haptics_scale()

func _add_car(id: int) -> void:
	if cars.has(id) or not session.karts.has(id):
		return
	var k: Kart = session.karts[id]
	var c := RedlineCarFx.new()
	c.setup(id, k, id == session.local_kart_id)
	cars[id] = c
	if c.local and slow_motion != null and k is RedlineCar:
		slow_motion.watch(k as RedlineCar)
	_listen(k, &"nitro_leveled", func(level: int) -> void:
		if sound != null:
			sound.nitro_lit(c, level >= RedlineCar.SURGE)
		if c.local:
			buzz(TUNING.haptic_near_miss * level))
	_listen(k, &"wrecked", func() -> void: _on_hit(c, TUNING.wreck_hit, true))
	_listen(k, &"wall_hit", func(...a: Array) -> void: _on_hit(c, float(a[0]) if a.size() > 0 else 0.0, true))
	_listen(k, &"car_hit", func(...a: Array) -> void: _on_hit(c, float(a[1]) if a.size() > 1 else 0.0, false))
	if id == session.local_kart_id:
		_listen(k, &"near_miss", func(..._a: Array) -> void: buzz(TUNING.haptic_near_miss))
	_listen(k, &"stunt_started", func(..._a: Array) -> void:
		if sound != null:
			sound.whoosh(c.last_xform.origin, TUNING.stunt_whoosh_db, 0.8)
		if c.local:
			buzz(TUNING.haptic_near_miss))
	_listen(k, &"landed", func(...a: Array) -> void: _on_landed(c, float(a[0]) if a.size() > 0 else 0.0))
	if intro != null:
		intro.on_car()
	var engine := k.visual.get_node_or_null("Engine") as EngineSound
	if engine != null:
		engine.popped.connect(c.backfire)

static func _listen(k: Kart, s: StringName, to: Callable) -> void:
	if k.has_signal(s):
		k.connect(s, to)

func my_car() -> RedlineCarFx:
	return cars.get(session.local_kart_id)

func eye() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else Vector3.ZERO

func track() -> RaceTrack:
	return session.arena as RaceTrack

func wet() -> bool:
	return session.arena != null and session.arena.wetness > TUNING.spray_wetness

## Rain here is snow (Glacier Pass): white powder off the tyres, no streaks of water.
func snowy() -> bool:
	return session.arena != null and session.arena.theme != null and not session.arena.theme.wet_weather

## Dry road under a roof, whatever the weather.
func covered(c: RedlineCarFx) -> bool:
	var rt := session.arena as RedlineTrack
	return rt != null and c.hint >= 0 and rt.covered_at(c.hint)

# ---------------------------------------------------------------- 60 Hz: what the cars throw

func _physics_process(delta: float) -> void:
	if session == null:
		return
	var from := eye()
	var t := track()
	for id: int in cars:
		var c: RedlineCarFx = cars[id]
		c.track(delta)
		var at := c.last_xform.origin
		if c.car.disabled or at.distance_to(c.prev_xform.origin) > TELEPORT:
			c.last_mark[0] = Vector3.INF
			c.last_mark[1] = Vector3.INF
			c.prev_xform = c.last_xform
			continue
		var near := at.distance_squared_to(from) < TUNING.emit_range * TUNING.emit_range or from == Vector3.ZERO
		if t != null and near:
			c.hint = RedlineDriveState.sample_at(t.path, at, c.hint)
		_landing(c)
		if near:
			_throw(c, t, delta)

func _landing(c: RedlineCarFx) -> void:
	var v := c.car.get_velocity()
	if c.drive.grounded and not c.was_grounded and not c.car.has_signal(&"landed"):
		_on_landed(c, c.fall_speed)
	c.was_grounded = c.drive.grounded
	c.fall_speed = maxf(0.0, -v.y)

func _throw(c: RedlineCarFx, t: RaceTrack, delta: float) -> void:
	var d := c.drive
	var v := c.car.get_velocity()
	if not d.grounded:
		c.last_mark[0] = Vector3.INF
		c.last_mark[1] = Vector3.INF
		return
	var is_wet := wet() and not covered(c)
	var off := t != null and c.hint >= 0 and t.surface_at(c.last_xform.origin, c.hint) == RaceTrack.SURFACE_OFF
	var slide := clampf(inverse_lerp(TUNING.smoke_slip, TUNING.smoke_slip_full, d.slip), 0.0, 1.0) if d.speed > TUNING.smoke_min_speed else 0.0
	if d.drifting:
		slide = maxf(slide, 0.5)
	if d.wheelspin > 0.3 and (d.speed > 1.0 or c.car.get_input().throttle > 0.0):
		slide = maxf(slide, d.wheelspin)
	if slide > 0.0 and not off:
		c.smoke_due += slide * TUNING.smoke_rate * budget.particles * delta * 2.0
		while c.smoke_due >= 1.0:
			c.smoke_due -= 1.0
			var col := TUNING.smoke_color
			col.a *= (0.45 + 0.55 * slide) * (0.35 if is_wet else 1.0)
			_puff(c, v * 0.32, TUNING.smoke_life * _rng.randf_range(0.7, 1.15), SMOKE_SIZE, 0.7, 1.6, col, 0.7)
	if off and not is_wet and d.speed > TUNING.smoke_min_speed:
		c.spray_due += TUNING.dust_rate * budget.particles * delta * 2.0 * clampf(d.speed / 30.0, 0.3, 1.0)
		while c.spray_due >= 1.0:
			c.spray_due -= 1.0
			_puff(c, v * 0.25, TUNING.dust_life * _rng.randf_range(0.7, 1.2), DUST_SIZE, -0.5, 1.4, TUNING.dust_color, 1.6)
	elif is_wet and d.speed > TUNING.smoke_min_speed:
		var pace := clampf(d.speed / 60.0, 0.15, 1.0)
		c.spray_due += TUNING.spray_rate * budget.particles * delta * 2.0 * pace
		while c.spray_due >= 1.0:
			c.spray_due -= 1.0
			var col := TUNING.spray_color if not snowy() else TUNING.snow_color
			col.a *= pace
			_puff(c, v * SPRAY_CARRY, TUNING.spray_life * _rng.randf_range(0.7, 1.3), SPRAY_SIZE, -1.2, 1.2, col, 1.5 + 2.2 * pace)
	_mark(c, slide if not off and not is_wet else 0.0)
	_scrape(c, v, delta)

## One puff from a rear tyre, spread along the last tick's travel.
func _puff(c: RedlineCarFx, carry: Vector3, life: float, size: Vector2, gravity: float, drag: float, col: Color, up: float) -> void:
	var at := c.wheel_at(REAR + (_rng.randi() & 1), _rng.randf()) + Vector3.UP * 0.12
	var vel := carry + Vector3(_rng.randf_range(-0.9, 0.9), _rng.randf_range(0.3, 1.0) * up, _rng.randf_range(-0.9, 0.9))
	puffs.emit(at, vel, life, size * _rng.randf_range(0.8, 1.2), gravity, drag, col)

## Grinding along a barrier (RedlineCar.wall_side): sparks off that flank.
func _scrape(c: RedlineCarFx, v: Vector3, delta: float) -> void:
	c.scrape_due -= delta
	var rc := c.car as RedlineCar
	if rc == null or rc.wall_side == 0.0 or c.drive.speed < SCRAPE_SPEED or c.scrape_due > 0.0:
		return
	c.scrape_due = TUNING.scrape_every / maxf(budget.particles, 0.2)
	var out := c.last_xform.basis.x * rc.wall_side
	var from := c.prev_xform.origin + out * HALF_WIDTH + c.last_xform.basis.y * 0.45 - c.last_xform.basis.z * _rng.randf_range(-1.6, 1.6)
	_sparks(from, v * 0.7 - out * 2.5, TUNING.scrape_sparks, 2.6)
	if c.local:
		_scrape_tick -= TUNING.scrape_every
		if _scrape_tick <= 0.0:
			_scrape_tick = TUNING.haptic_scrape_every
			buzz(TUNING.haptic_scrape)

func _sparks(at: Vector3, vel: Vector3, count: int, spread: float) -> void:
	for i in maxi(1, int(count * budget.particles)):
		var u := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.2, 1.3), _rng.randf_range(-1, 1)) * spread
		sparks.emit(at + u * 0.03, vel * _rng.randf_range(0.6, 1.05) + u, _rng.randf_range(0.25, 0.75), SPARK_SIZE, GRAVITY * 1.4, 0.8, SPARK_COLOR, 0.45)

func _on_hit(c: RedlineCarFx, speed: float, wall: bool) -> void:
	var hard := clampf(speed / TUNING.hit_full_speed, 0.0, 1.0)
	var v := c.car.get_velocity()
	var rc := c.car as RedlineCar
	var side := rc.wall_side if wall and rc != null else 0.0
	var out := c.last_xform.basis.x * side if side != 0.0 else -c.last_xform.basis.z
	var at := c.prev_xform.origin + out * HALF_WIDTH + Vector3.UP * 0.5
	_sparks(at, v * 0.55 - out * 3.0, int(TUNING.hit_sparks * (0.3 + 0.7 * hard)), 3.0 + 4.0 * hard)
	if hard > 0.35:  # paint dust and grit off the hit
		for i in 3:
			puffs.emit(at, v * 0.3 + Vector3.UP, 0.8, LAND_SIZE * 0.7, 0.0, 2.0, TUNING.dust_color * Color(1, 1, 1, 0.7))
	if sound != null:
		sound.impact(at, hard)
	if c.local:
		jolt = maxf(jolt, 0.2 + 0.8 * hard)
		buzz(int(lerpf(TUNING.haptic_hit_min, TUNING.haptic_hit_max, hard)))
		local_hit.emit(speed)

func _on_landed(c: RedlineCarFx, speed: float) -> void:
	if speed < TUNING.land_min_speed:
		return
	var hard := clampf(speed / 14.0, 0.25, 1.0)
	var v := c.car.get_velocity()
	for i in maxi(4, int(TUNING.land_puffs * budget.particles * hard)):
		var at := c.last_xform * c.wheels[i % c.wheels.size()] + Vector3.UP * 0.1
		var ring := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)) * 3.5
		puffs.emit(at, v * 0.35 + ring + Vector3.UP * 0.6, 0.9, LAND_SIZE, 0.0, 2.2, TUNING.dust_color)
	if hard > 0.5:
		_sparks(c.last_xform.origin + Vector3.UP * 0.15, v * 0.6, 8, 2.5)
	if sound != null:
		sound.landing(c.last_xform.origin, hard)
	if c.local:
		buzz(int(TUNING.haptic_land * hard))

# ---------------------------------------------------------------- skid marks

func _make_skids() -> void:
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	var m := ShaderMaterial.new()
	m.shader = SKID
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = q
	mm.custom_aabb = RedlineFxRing.FAR
	mm.instance_count = maxi(50, int(TUNING.skid_marks * budget.particles))
	mm.visible_instance_count = 0
	skids = MultiMeshInstance3D.new()
	skids.name = "Skids"
	skids.multimesh = mm
	skids.top_level = true
	skids.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	skids.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(skids)

func _mark(c: RedlineCarFx, amount: float) -> void:
	for i in 2:
		if amount <= 0.0:
			c.last_mark[i] = Vector3.INF
			continue
		var p := c.prev_xform * c.wheels[REAR + i] + c.prev_xform.basis.y * MARK_UP
		if c.last_mark[i] == Vector3.INF:
			c.last_mark[i] = p
			continue
		var from := c.last_mark[i]
		var along := p - from
		var length := along.length()
		if length < TUNING.skid_step:
			continue
		c.last_mark[i] = p
		var z := along / length
		var x := c.prev_xform.basis.y.cross(z).normalized()
		if x.is_zero_approx():
			continue
		var mm := skids.multimesh
		mm.set_instance_transform(_skid_next, Transform3D(x * TUNING.skid_width, z.cross(x), z * (length + 0.06), (p + from) * 0.5))
		var col := TUNING.skid_color
		col.a *= 0.35 + 0.65 * amount
		mm.set_instance_color(_skid_next, col)
		_skid_next = (_skid_next + 1) % mm.instance_count
		skid_count += 1
		mm.visible_instance_count = mini(skid_count, mm.instance_count)

# ---------------------------------------------------------------- every frame

func _make_wind() -> void:
	var q := QuadMesh.new()
	_wind_mat = ShaderMaterial.new()
	_wind_mat.shader = WIND
	q.material = _wind_mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.custom_aabb = AABB(Vector3(-12, -8, -60), Vector3(24, 16, 62))
	mm.instance_count = TUNING.wind_lines
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf(), _rng.randf(), _rng.randf()))
	wind = MultiMeshInstance3D.new()
	wind.name = "Wind"
	wind.multimesh = mm
	wind.top_level = true
	wind.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	wind.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wind.visible = false
	add_child(wind)

func _process(delta: float) -> void:
	if session == null:
		return
	puffs.tick(delta)
	sparks.tick(delta)
	paper.tick(delta)
	var from := eye()
	for id: int in cars:
		var c: RedlineCarFx = cars[id]
		var burning := c.drive.nitro_active
		c.drive.update(delta)
		c.dress(delta, from == Vector3.ZERO or c.last_xform.origin.distance_squared_to(from) < 40000.0, budget, TUNING)
		if c.drive.nitro_active and not burning:
			_nitro_lit(c)
		var skin := c.car.visual as RedlineCarVisual
		if skin != null:
			skin.shelter(covered(c), delta)
	var me := my_car()
	if me != null and me.drive.gear != _last_gear:
		if _last_gear > 0 and me.drive.gear > _last_gear:
			buzz(TUNING.haptic_shift)
		_last_gear = me.drive.gear
	if me != null and me.lights != null:
		me.lights.update(track(), budget.car_wash, TUNING, delta)
	_feel(me, delta)
	_shake(delta)

func _nitro_lit(c: RedlineCarFx) -> void:
	if sound != null:
		sound.nitro_lit(c)
	if c.local:
		buzz(TUNING.haptic_nitro)

func _feel(me: RedlineCarFx, delta: float) -> void:
	var want := 0.0
	var speed := 0.0
	var watching := (camera == null or camera.view != "tv") and (finish == null or not finish.orbiting)  # chase or hood, not the finish cameras
	if me != null and not me.car.disabled and watching and (intro == null or not intro.running):
		speed = me.drive.speed
		want = clampf(inverse_lerp(TUNING.fast_from_kmh, TUNING.fast_full_kmh, me.drive.kmh), 0.0, 1.0) + TUNING.nitro_push * me.burn
	feel = move_toward(feel, want, (TUNING.feel_rise if want > feel else TUNING.feel_fall) * delta)
	if not watching:
		feel = 0.0  # a cut: the new camera isn't the one that was speeding
	overlay.show_speed(feel, me.burn if me != null else 0.0, speed, budget, TUNING, delta)
	var raining := session.arena != null and session.arena.is_raining() and not snowy() and (me == null or not covered(me))
	var a := maxf(feel * 0.4, RAIN_ALPHA if raining and speed > 0.0 else 0.0) * (1.0 if budget.wind > 0.0 else 0.0)
	wind.visible = a > 0.02
	if not wind.visible:
		return
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		wind.global_transform = cam.get_global_transform_interpolated()
	_travel = fposmod(_travel + speed * delta, 46000.0)
	wind.multimesh.visible_instance_count = int(wind.multimesh.instance_count * budget.wind * clampf(budget.particles, 0.3, 1.0))
	_wind_mat.set_shader_parameter(&"travel", _travel)
	_wind_mat.set_shader_parameter(&"stretch", 0.5 + speed * 0.045)
	_wind_mat.set_shader_parameter(&"alpha", a)
	_wind_mat.set_shader_parameter(&"rain", 1.0 if raining else 0.0)

## Hits only: RedlineCamera already shakes with speed and nitro and dips on landings.
func _shake(delta: float) -> void:
	if camera == null:
		return
	jolt = maxf(0.0, jolt - (TUNING.hit_shake_decay * jolt + 0.2) * delta)
	var amp := jolt * TUNING.hit_shake * budget.kick
	camera.shake_offset = Vector3(_rng.randf_range(-amp, amp), _rng.randf_range(-amp, amp), 0.0)

## Streaks, blur and wind lines on or off (photo mode; the race is paused then).
func lens_effects(on: bool) -> void:
	overlay.visible = on
	if not on:
		wind.visible = false

## Vibration scaled by the player's setting (0 = off).
func buzz(ms: int) -> void:
	var m := roundi(ms * _haptic_scale)
	if m <= 0 or (session != null and session.hud is RedlineHud and (session.hud as RedlineHud).replaying()):
		return
	haptics += 1
	last_haptic_ms = m
	Input.vibrate_handheld(m)

func confetti_burst(at: Vector3, count: int, carry: Vector3 = Vector3.ZERO) -> void:
	for i in count:
		var v := Vector3(_rng.randf_range(-7, 7), _rng.randf_range(-1, 3.5), _rng.randf_range(-7, 7))
		paper.emit(at + v * 0.5, v + carry, _rng.randf_range(2.5, 4.5), Vector2(0.16, 0.0), -0.9, 0.7, CONFETTI_COLORS[_rng.randi() % CONFETTI_COLORS.size()])

func _on_event(kind: String, a: Array) -> void:
	if kind == "race_rocket" and cars.has(int(a[0])):
		var c: RedlineCarFx = cars[int(a[0])]
		c.backfire()
		if c.local:
				buzz(TUNING.haptic_nitro)
