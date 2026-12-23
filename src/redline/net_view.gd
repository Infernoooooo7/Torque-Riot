class_name RedlineNetView
extends RefCounted
## What a client sees of a REDLINE race. At 100 m/s the kart modes' picture (50 ms in the past for your
## car, 100 ms for the others) is 5 and 10 m old, and by different amounts. Here every car is shown at
## one moment: the host tick in which the input we send now will be used.
##
## - The clock: newest snapshot + the inputs the host hasn't acknowledged yet. It runs at exactly one
##   tick per tick and is only nudged, so nothing jitters with packet timing.
## - Other cars are carried forward from their newest snapshot along the arc they were driving; what a
##   new snapshot corrects is eased out over a few frames.
## - Our own car is simulated here with the same RedlineCar physics and the same InputFrames, and
##   compared with the host's car at the same input: the difference is worked in bit by bit. The host
##   stays the authority for everything (laps, contacts, tank, results).
## Cars don't collide on a client: a bump arrives from the host as a correction.

const TUNING: RedlineNetTuning = preload("res://data/redline/net.tres")
const DT := 1.0 / NetConstants.TICK_RATE
const HISTORY := 64  ## ticks of our own car kept (over 1 s)
const LONE_LEAD := 3.0  ## ticks shown ahead when no car here is ours

## A car as the host last had it.
class Seen:
	var tick: int = -1
	var pos: Vector3
	var vel: Vector3
	var rot: Quaternion = Quaternion.IDENTITY
	var flags: int = 0
	var turn: float = 0.0  ## rad/s of the travel, + = left
	var spin: float = 0.0  ## rad/s of the heading
	var accel: float = 0.0  ## m/s²
	var off: Vector3 = Vector3.ZERO  ## what is still being eased out
	var off_yaw: float = 0.0

## Our own car after the physics step of one input.
class Moment:
	var seq: int = -1
	var pos: Vector3
	var vel: Vector3
	var heading: float
	var drift: int
	var nitro: bool
	var tank: float

var session: MatchSession
var shown: float = -1.0  ## host tick on screen
var newest: int = -1  ## host tick of the newest snapshot
var seen: Dictionary = {}  ## kart_id -> Seen
var error_side: float = 0.0  ## m, smoothed size of our own car's corrections (diagnostics)
var snaps: int = 0  ## times our own car was set to the host's place
var _seq: int = 0  ## last input sent
var _acked: int = 0
var _past: Array[Moment] = []
var _inbox: Array[Snapshot] = []
var _wait: int = 0  ## snapshots to ignore for our own car (after a respawn, until it is answered)
var _drift_off: int = 0
var _nitro_off: int = 0

func _init(p_session: MatchSession) -> void:
	session = p_session
	for i in HISTORY:
		_past.append(Moment.new())

static func on() -> bool:
	var t := TUNING  # through a variable: GDScript reads a constant's members when it compiles
	return t.enabled

func own() -> RedlineCar:
	return session.karts.get(session.local_kart_id) as RedlineCar

## Whether our car is ours to drive right now (not on the victory lap, not switched off).
func _driving(car: RedlineCar) -> bool:
	return TUNING.predict_own and car != null and not car.disabled and not session.mode.over \
		and not session.mode.autopilot(session.local_kart_id)

# ---------------------------------------------------------------- from the host

## Snapshots arrive between physics steps, when the bodies still stand where the step before last left
## them (moving one then would lose a step): they wait for the next tick.
func on_snapshot(s: Snapshot) -> void:
	_inbox.append(s)

func _read(s: Snapshot) -> void:
	newest = s.tick
	for k in s.karts:
		if not session.karts.has(k.id):
			continue
		var car := session.karts[k.id] as RedlineCar
		if k.id == session.local_kart_id:
			_acked = k.last_input_seq
		_observe(k, s.tick)
		if car.predicted:
			_correct(car, k)
		else:
			car.apply_snapshot_extra(k)
	var want := s.tick + _lead()
	if shown < 0.0 or absf(want - shown) > TUNING.clock_snap:
		shown = want
		for r: Seen in seen.values():
			r.off = Vector3.ZERO
			r.off_yaw = 0.0
	else:
		shown += (want - shown) * TUNING.clock_gain

## Ticks between the newest snapshot and the input about to be sent (_seq + 1). The host's state is the
## one before it used its newest input: one more.
func _lead() -> float:
	if own() == null or _acked <= 0:
		return LONE_LEAD
	return clampf(float(_seq + 1 - _acked) + 1.0, TUNING.lead_min, TUNING.lead_max)

func _observe(k: Snapshot.KartState, tick: int) -> void:
	var r: Seen = seen.get(k.id)
	if r == null:
		r = Seen.new()
		seen[k.id] = r
	var was_pos := Vector3.ZERO
	var was_yaw := 0.0
	var known := r.tick >= 0 and shown >= 0.0
	if known:
		var old := _carried(r, shown)
		was_pos = old.origin + r.off
		was_yaw = old.basis.get_euler().y + r.off_yaw
		var span := (tick - r.tick) * DT
		var g := TUNING.rate_smooth
		var a := Vector2(r.vel.x, r.vel.z)
		var b := Vector2(k.velocity.x, k.velocity.z)
		if a.length() > 5.0 and b.length() > 5.0:
			r.turn = lerpf(r.turn, clampf(-a.angle_to(b) / span, -TUNING.turn_max, TUNING.turn_max), g)
			r.accel = lerpf(r.accel, clampf((b.length() - a.length()) / span, -TUNING.accel_max, TUNING.accel_max), g)
		else:
			r.turn = 0.0
			r.accel = 0.0
		var yaw := angle_difference(r.rot.get_euler().y, k.rotation.get_euler().y) / span
		r.spin = lerpf(r.spin, clampf(yaw, -TUNING.turn_max * 2.0, TUNING.turn_max * 2.0), g)
	r.tick = tick
	r.pos = k.position
	r.vel = k.velocity
	r.rot = k.rotation
	r.flags = k.flags
	if known:
		var now := _carried(r, shown)
		r.off = was_pos - now.origin
		r.off_yaw = angle_difference(now.basis.get_euler().y, was_yaw)
		if r.off.length() > TUNING.jump:
			r.off = Vector3.ZERO
			r.off_yaw = 0.0

## Where a car will be at host tick `at`, driving on as it was.
func _carried(r: Seen, at: float) -> Transform3D:
	var t := clampf(at - r.tick, 0.0, TUNING.lead_max) * DT
	var half := Basis(Vector3.UP, r.turn * t * 0.5)
	var speed := r.vel.length()
	var stretch := 1.0
	if speed > 1.0:
		stretch = maxf(0.0, 1.0 + 0.5 * r.accel * t / speed)
	return Transform3D(Basis(Vector3.UP, r.spin * t) * Basis(r.rot), r.pos + half * r.vel * t * stretch)

func teleported(kart_id: int) -> void:
	seen.erase(kart_id)
	if kart_id == session.local_kart_id:
		_wait = maxi(1, _seq)

func forget(kart_id: int) -> void:
	seen.erase(kart_id)

# ---------------------------------------------------------------- every tick

## `frame` is the input just sent.
func tick(frame: InputFrame) -> void:
	shown += 1.0 if shown >= 0.0 else 0.0
	var mine := own()
	if mine != null:
		_remember(mine)
	for s in _inbox:
		_read(s)
	_inbox.clear()
	if mine != null and frame != null:
		_drive(mine, frame)
	if shown < 0.0:
		return
	var ease_out := exp(-DT / TUNING.blend_time)
	for id: int in seen:
		var car := session.karts.get(id) as RedlineCar
		if car == null or car.predicted:
			continue
		var r: Seen = seen[id]
		r.off *= ease_out
		r.off_yaw *= ease_out
		var at := _carried(r, shown)
		var t := clampf(shown - r.tick, 0.0, TUNING.lead_max) * DT
		car.apply_remote_state(at.origin + r.off, Basis(Vector3.UP, r.turn * t) * r.vel,
			(Basis(Vector3.UP, r.off_yaw) * at.basis).get_rotation_quaternion(), r.flags)

## The physics step of the last input is done: remember where it took us.
func _remember(car: RedlineCar) -> void:
	if not car.predicted:
		return
	var m := _past[_seq % HISTORY]
	m.seq = _seq
	m.pos = car.get_kart_position()
	m.vel = car.predicted_velocity()
	m.heading = car.heading
	m.drift = car.drift_dir
	m.nitro = car.nitro_active
	m.tank = car.nitro

func _drive(car: RedlineCar, frame: InputFrame) -> void:
	_seq = frame.seq
	var drive := _driving(car) and shown >= 0.0
	if drive != car.predicted:
		car.set_predicted(drive)
		if drive:
			_drift_off = 0
			_nitro_off = 0
		elif seen.has(session.local_kart_id):  # ease from where we had it to where the host has it
			var r: Seen = seen[session.local_kart_id]
			r.off = car.get_kart_position() - _carried(r, shown).origin
			r.off_yaw = 0.0
	if not car.predicted:
		return
	car.speed_mult = session.mode.speed_mult_for(session.local_kart_id)
	car.grip_mult = session.combat.env_grip_mult * session.arena.theme.grip_mult
	car.wet = session.combat.env_wet
	car.set_input(InputFrame.new() if session.mode.input_locked(session.local_kart_id) else frame)

## The host's car after input `last_input_seq - 1` against ours after the same one.
func _correct(car: RedlineCar, k: Snapshot.KartState) -> void:
	var n := TUNING
	if k.last_input_seq <= _wait:
		return
	var m := _past[posmod(k.last_input_seq - 1, HISTORY)]
	if m.seq != k.last_input_seq - 1:
		return
	var off := k.position - m.pos
	var turn := angle_difference(m.heading, k.rotation.get_euler().y)
	var dv := k.velocity - m.vel
	if off.length() > n.snap or absf(turn) > n.snap_turn:
		_shift(car, off, dv, turn)
		snaps += 1
		return
	var fwd := k.velocity.normalized() if k.velocity.length() > 3.0 else car.forward_dir()
	var along := off.dot(fwd)
	var side := off - fwd * along
	error_side = lerpf(error_side, side.length(), 0.1)
	var dv_along := dv.dot(fwd)
	car.feel_jolt((dv - fwd * dv_along).length() if absf(dv_along) < 40.0 else 0.0)
	_shift(car, fwd * along * n.gain_along + side * n.gain_side, dv * n.gain_speed, turn * n.gain_turn)
	var tank := (k.plates / RedlineCar.TANK_STEPS - m.tank) * n.gain_tank
	car.nitro = clampf(car.nitro + tank, 0.0, 1.0)
	for p in _past:
		p.tank += tank
	var drift := 0
	if k.flags & Snapshot.F_DRIFTING:
		drift = 1 if k.flags & Snapshot.F_DRIFT_RIGHT else -1
	_drift_off = _drift_off + 1 if drift != m.drift else 0
	_nitro_off = _nitro_off + 1 if ((k.flags & Snapshot.F_BOOSTING) != 0) != m.nitro else 0
	if _drift_off > n.disagree:
		car.agree_drift(drift)
		_drift_off = 0
	if _nitro_off > n.disagree:
		car.agree_nitro((k.flags & Snapshot.F_BOOSTING) != 0)
		_nitro_off = 0

## Move our car, and everything we remember of it, so the same error isn't worked in twice.
func _shift(car: RedlineCar, dp: Vector3, dv: Vector3, turn: float) -> void:
	car.correct(dp, dv, turn)
	for p in _past:
		p.pos += dp
		p.vel += dv
		p.heading = wrapf(p.heading + turn, -PI, PI)
