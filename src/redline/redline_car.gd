class_name RedlineCar
extends Kart
## A full-size REDLINE car: Kart's interface (input, state, snapshots) with car physics and nitro
## (docs/redline/CONTRACT.md, "Car physics"). Every value is in data/redline/handling.tres.
##
## How a tick works (host): the body's velocity is split along the road plane. The stick asks for a
## share of the tyres' lateral limit, so full lock is always the tightest line the car can hold at that
## speed; a drift swaps that for an angle the stick controls. Walls are found by sweeping the hull
## through the coming tick (nothing tunnels), four wheel rays look where the car will be next tick and
## carry it over the road, and Jolt only has to settle the car-to-car shoves.

signal nitro_started
signal nitro_ended
signal nitro_leveled(level: int)  ## tapped again: HOT, SURGE or BLAST
signal nitro_gained(reason: StringName, amount: float)
signal landed(speed: float)  ## m/s into the road
signal wall_hit(speed: float)  ## m/s into the wall
signal car_hit(other: RedlineCar, speed: float)
signal near_miss(other: RedlineCar)  ## null = an ordinary car
signal civilian_hit(which: int, hit: RedlineCivilians.Hit, closing: float, wrecks: bool)
signal gear_changed(gear: int)
signal stunt_started(kind: int, dir: int, turns: int, secs: float)
signal stunt_landed(kind: int, turns: int)
signal wrecked

const HANDLING: RedlineHandling = preload("res://data/redline/handling.tres")
const G := RedlineHandling.G
const GAIN_DRIFT := &"drift"
const GAIN_DRAFT := &"draft"
const GAIN_NEAR := &"near_miss"
const GAIN_AIR := &"air"
const GAIN_CLEAN := &"clean"
const GAIN_STUNT := &"stunt"
const GAIN_WRECK := &"wreck"
const STUNT_ROLL := 1  ## over its long axis
const STUNT_SPIN := 2  ## flat, round the vertical
const STUNT_WHIRL := 3  ## the same on the road
const BURN := 1  ## strengths of nitro
const HOT := 2
const SURGE := 3
const BLAST := 4
const LIMP := -0.4  ## a wrecked car's pedals
const GROUND_LOOK := 80.0  ## m down that a flight looks for the road
const TANK_STEPS := 255.0  ## the tank's level in a snapshot byte
const SLOW := 8.0  ## m/s: below this sideways speed is simply rubbed off
const WALL_DOT := 0.6  ## a surface leaning less than this against the road's up is a wall
const SWEEPS := 3  ## walls one tick can meet (a corner is two)
const SWEEP_LIFT := 0.15  ## m the hull is raised while looking for walls, off the road's bumps
const KEEP_SPEED_COS := 0.9  ## changes of slope gentler than this turn the speed, not eat it
const WALL_STEER := 0.15  ## share of the steering left towards a wall being touched
const HULL_ARC := 3  ## segments per hull corner
const ACCEL_FOLLOW := 8.0  ## 1/s smoothing of accel_long
const TANK_FOLLOW := 15.0  ## 1/s a client's tank gauge closes in on the host's
const REVERSE_STEER := 0.6  ## share of the steering when backing up
const CLIMB_MIN := 4.0  ## m/s the road may always lift a slow car
const DRIFT_BUILD_MIN := 0.3  ## share of the drift's turn from the first moment

var spec: RedlineCarSpec
var stats: RedlineStats
var car_look: Dictionary = {}  ## RedlineCars.sanitize_look()
var nitro: float = 0.0  ## tank, 0..1
var nitro_active: bool = false
var nitro_level: int = 0  ## 0 out, BURN .. BLAST
var gear: int = 1  ## 1..stats.gears (0 = neutral on the grid, -1 = reverse)
var rpm: float = 0.0  ## 0..1 of the rev range
var slip: float = 0.0  ## rad between heading and travel, signed (+ = sliding right)
var air_time: float = 0.0  ## s since the wheels left the road
var drafting: bool = false  ## in another car's tow
var draft_car: RedlineCar  ## the car ahead making it
var wheelspin: float = 0.0  ## 0..1 (looks and sound)
var braking: float = 0.0  ## 0..1 brake pedal
var accel_long: float = 0.0  ## m/s², smoothed: + speeding up (camera, body pitch)
var yaw_rate: float = 0.0  ## rad/s, + = left
var wall_side: float = 0.0  ## +1 a wall on the right, -1 left, 0 none (scrape sparks and sound)

var predicted: bool = false  ## a client's own car: simulated here, corrected by the host (RedlineNetView)

static var _all: Array[RedlineCar] = []
static var _roster_version: int = 0

var _engine := RedlineEngine.new()
var _up: Vector3 = Vector3.UP
var _steer: float = 0.0
var _sent: Vector3 = Vector3.ZERO  ## velocity handed to the physics step
var _carry: Vector3 = Vector3.ZERO  ## the part of it that only closes the gap to a wall
var _blend: float = 0.0  ## nitro push fading in and out
var _lit_tank: float = 0.0  ## the tank when it was lit
var _since_tap: float = INF
var _drift_was: bool = false
var _drift_spent: bool = false  ## a held drift button that already had its slide
var _since_drift_tap: float = INF
var _since_whirl: float = INF
var _ramp_left: float = 0.0  ## s since a ramp was touched, counting down
var _ramp_road: TrackPath  ## the road the ramp we last touched stands on
var _ramp_at: float = NAN  ## m along it while flying off that ramp
var _ramp_twist: int = 0  ## the ramp under the wheels rolls the car: +1 right, -1 left
var wreck_time: float = -1.0  ## s since it was wrecked, -1 = it wasn't
var _lift: float = 0.0  ## m/s up still to be given to the body
var _fire_was: bool = false
var _pad_left: float = 0.0
var _wall_time: float = 0.0
var _wall_normal: Vector3 = Vector3.ZERO
var _wall_quiet: float = 0.0
var _brake_steer_time: float = 0.0
var _shoved: float = 0.0  ## s left of giving way to a push
var _flick_time: float = 0.0
var tail: float = 0.0  ## rad the power holds the tail out on a wet road, + = nose left of the travel
var stunt: int = 0  ## the trick being done (STUNT_*), 0 = none
var stunt_dir: int = 0  ## +1 right, -1 left
var stunt_turns: int = 0
var stunt_done: float = 0.0  ## 0..1 of it
var _stunt_secs: float = 0.0  ## a remote car's trick runs by the clock
var _tricked: bool = false  ## one trick a jump
var _pending: Dictionary = {}  ## reason -> tank gained but not yet reported
var _clock: float = 0.0
var _jolt_at: float = -INF
var _touching: Dictionary = {}  ## cars in contact
var _touch_at: Dictionary = {}  ## car -> time of the last contact
var _hit_at: Dictionary = {}  ## car -> time of the last car_hit
var civilians: RedlineCivilians  ## ordinary traffic on this road, if there is any
var _pass_at: Dictionary = {}  ## car -> time of the last near miss
var _along: Dictionary = {}  ## car -> m it was ahead last tick
var _draft_time: float = 0.0
var _tank_seen: float = 0.0  ## clients: the host's tank level
var _last_speed: float = 0.0
var _last_velocity: Vector3 = Vector3.ZERO
var _seen_roster: int = -1
var _rays: Array[PhysicsRayQueryParameters3D] = []
var _hits: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _motion := PhysicsTestMotionParameters3D.new()
var _motion_result := PhysicsTestMotionResult3D.new()
var _idle := InputFrame.new()
var _limp := InputFrame.make(LIMP)

## Before the node enters the tree.
func setup_car(p_look: Dictionary) -> void:
	car_look = RedlineCars.sanitize_look(p_look)
	spec = RedlineCars.car(car_look["car"])
	stats = RedlineUpgrades.stats(spec, car_look["levels"])
	nitro = HANDLING.nitro_start_tank
	_tank_seen = nitro
	_engine.setup(HANDLING, stats)
	tuning = tuning.duplicate()  # what kart code outside the physics reads: sound, bots, camera effects
	tuning.max_speed = stats.top_speed
	tuning.hard_speed_cap = maxf(tuning.hard_speed_cap, (stats.top_speed + stats.nitro_speed) * 1.1)
	tuning.ball_radius = HANDLING.hull_width * 0.5
	tuning.drift_min_speed = HANDLING.drift_min_speed
	tuning.drift_visual_angle = 0.0  # the heading itself shows the slide
	tuning.align_speed = 60.0  # _up is already smooth

func _enter_tree() -> void:
	_all.append(self)
	_roster_version += 1

func _exit_tree() -> void:
	_all.erase(self)
	_roster_version += 1

func _ready() -> void:
	if stats == null:
		setup_car({})
	heading = global_rotation.y
	($Ball/Shape as CollisionShape3D).shape = _hull_shape()
	ball.mass = stats.mass
	ball.gravity_scale = 0.0
	ball.linear_damp = 0.0
	ball.top_level = true
	ball.contact_monitor = true
	ball.max_contacts_reported = 4
	ball.body_entered.connect(_on_touch)
	ball.body_exited.connect(func(b: Node) -> void: _touching.erase(b.get_parent()))
	if remote:
		ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
		ball.freeze = true
	for i in 4:
		var q := PhysicsRayQueryParameters3D.new()
		q.collision_mask = WORLD_MASK
		_rays.append(q)
	_pose(global_position, Vector3.UP)
	visual.setup(self)

## A box with rounded corners seen from above (it slides along barriers instead of snagging) and a
## tucked-in lower edge that clears the foot of a ramp. Local to the body, body_height above the road.
static func _hull_shape() -> ConvexPolygonShape3D:
	var h := HANDLING
	var pts := PackedVector3Array()
	var x := h.hull_width * 0.5 - h.hull_corner
	var z := h.hull_length * 0.5 - h.hull_corner
	for c in 4:
		var sx := 1.0 if c == 0 or c == 3 else -1.0
		var sz := 1.0 if c < 2 else -1.0
		for k in HULL_ARC + 1:
			var a := (c + float(k) / HULL_ARC) * PI * 0.5
			var px := sx * x + cos(a) * h.hull_corner
			var pz := sz * z + sin(a) * h.hull_corner
			for y: float in [(h.hull_low + h.hull_high) * 0.5, h.hull_high]:
				pts.append(Vector3(px, y - h.body_height, pz))
			pts.append(Vector3(px, h.hull_low - h.body_height, pz * h.hull_low_inset))
	var s := ConvexPolygonShape3D.new()
	s.points = pts
	return s

# ---------------------------------------------------------------- Kart's interface

func get_speed() -> float:
	return get_velocity().dot(_forward(_up))

func is_boosting() -> bool:
	return nitro_active

func get_kart_position() -> Vector3:
	return ball.global_position - _up * HANDLING.body_height

func visual_up() -> Vector3:
	return _up

## The car's orientation: nose along the road, up away from it.
func body_basis() -> Basis:
	var f := _forward(_up)
	return Basis(f.cross(_up), _up, -f)

## Lateral acceleration (m/s²) the tyres hold at speed `v` on the flat, right now (rain included).
func max_lateral(v: float) -> float:
	return stats.grip * G * grip_mult * HANDLING.lateral_mult(v)

## The fastest this car can take a flat corner of this radius, m/s.
func corner_speed(radius: float) -> float:
	return HANDLING.corner_speed(stats.grip * grip_mult, radius)

func set_disabled(value: bool) -> void:
	super.set_disabled(value)
	_reset_motion()
	_client_body()

func set_ghost(value: bool) -> void:
	super.set_ghost(value)
	_client_body()

# ---------------------------------------------------------------- the player's car on a client

## Simulate this client car (true) or show what the host sends (false).
func set_predicted(value: bool) -> void:
	var v := get_velocity()
	predicted = value
	remote = not value
	ball.freeze = remote or disabled
	_reset_motion()
	_sent = v
	_last_velocity = v
	ball.linear_velocity = v if value else Vector3.ZERO
	_remote_velocity = v
	_seen_roster = -1
	_client_body()

## A replay moves this car (true); false: it is the race's again, standing where it was left.
func set_shown(value: bool) -> void:
	remote = value
	ball.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	ball.freeze = value or disabled
	_reset_motion()
	_last_velocity = Vector3.ZERO
	_remote_velocity = Vector3.ZERO
	if not value and not disabled:
		ball.linear_velocity = Vector3.ZERO

## Shown somewhere else from one tick to the next: no wreck, trick or bump of before goes with it.
func set_down(pos: Vector3, velocity: Vector3, rot: Quaternion) -> void:
	_reset_motion()
	heading = rot.get_euler().y
	_pose(pos, Basis(rot).y)
	_last_velocity = Vector3.ZERO
	_remote_velocity = velocity
	_last_speed = velocity.length()
	accel_long = 0.0
	visual.snap_to_kart()

## A predicted car meets the world only: other cars are where the host says, bumps come from there too.
func _client_body() -> void:
	if predicted:
		ball.collision_layer = 0
		ball.collision_mask = WORLD_MASK

func predicted_velocity() -> Vector3:
	return _sent - _carry

func correct(dp: Vector3, dv: Vector3, turn: float) -> void:
	heading = wrapf(heading + turn, -PI, PI)
	_sent += dv
	_last_velocity += dv
	ball.linear_velocity += dv
	ball.global_position += dp

func agree_drift(dir: int) -> void:
	if dir == 0:
		_end_car_drift()
	elif dir != drift_dir:
		drift_dir = dir
		drift_time = 0.0
		drift_started.emit(dir)

func agree_nitro(on: bool) -> void:
	if not on:
		_stop_nitro()
	elif not nitro_active and nitro > 0.0:
		_light()

## The host's velocity broke away from ours sideways: somebody hit us there.
func feel_jolt(speed: float) -> void:
	if speed < HANDLING.remote_hit or _clock - _jolt_at < HANDLING.car_report_every:
		return
	for c in _all:
		if c != self and not c.disabled and c.get_parent() == get_parent() \
				and c.get_kart_position().distance_to(get_kart_position()) < HANDLING.hull_length * 1.5:
			_jolt_at = _clock
			_touch_at[c] = _clock
			car_hit.emit(c, speed)
			return

func respawn_at(pos: Vector3, p_heading: float) -> void:
	heading = p_heading
	_pose(pos + Vector3.UP * HANDLING.ground_gap, Vector3.UP)
	ball.linear_velocity = Vector3.ZERO
	_remote_velocity = Vector3.ZERO
	set_ghost(false)
	set_disabled(false)
	visual.snap_to_kart()

func _reset_motion() -> void:
	stunt = 0
	stunt_done = 0.0
	_tricked = false
	_stop_nitro()
	_sent = Vector3.ZERO
	_carry = Vector3.ZERO
	_blend = 0.0
	_pad_left = 0.0
	wreck_time = -1.0
	_lift = 0.0
	_ramp_twist = 0
	_ramp_road = null
	_ramp_at = NAN
	_wall_time = 0.0
	_steer = 0.0
	_shoved = 0.0
	tail = 0.0
	yaw_rate = 0.0
	slip = 0.0
	air_time = 0.0
	_along.clear()
	_engine.reset()

## Boost pads give a moment of free nitro push.
func apply_boost(tier: int) -> void:
	_pad_left = maxf(_pad_left, HANDLING.pad_push_time * maxi(1, tier))
	boost_started.emit(tier)

func to_state(id: int, last_seq: int) -> Snapshot.KartState:
	var k := super.to_state(id, last_seq)
	k.rotation = body_basis().get_rotation_quaternion()
	k.velocity = _sent - _carry
	k.plates = roundi(nitro * TANK_STEPS)
	return k

func apply_snapshot_extra(state: Snapshot.KartState) -> void:
	_tank_seen = state.plates / TANK_STEPS

func apply_remote_state(pos: Vector3, velocity: Vector3, rot: Quaternion, flags: int) -> void:
	heading = rot.get_euler().y
	_pose(pos, Basis(rot).y)
	ground_normal = _up
	_last_velocity = _remote_velocity
	_remote_velocity = velocity
	grounded = (flags & Snapshot.F_GROUNDED) != 0
	drift_dir = 0
	if flags & Snapshot.F_DRIFTING:
		drift_dir = 1 if flags & Snapshot.F_DRIFT_RIGHT else -1
	stun_time = 1.0 if flags & Snapshot.F_STUNNED else 0.0
	if ((flags & Snapshot.F_BOOSTING) != 0) != nitro_active:
		if nitro_active:
			_stop_nitro()
		else:
			_lit_tank = maxf(nitro, _tank_seen)
			nitro_active = true
			nitro_level = BURN
			nitro_started.emit()

## Put gas in the tank. `reason`: one of the GAIN_* names, or anything the mode invents.
func add_nitro(amount: float, reason: StringName) -> void:
	if not remote:
		nitro = clampf(nitro + amount, 0.0, 1.0)
	nitro_gained.emit(reason, amount)

# ---------------------------------------------------------------- one tick

func _physics_process(delta: float) -> void:
	_clock += delta
	if remote:
		_remote_tick(delta)
		return
	if disabled:
		return
	var h := HANDLING
	var inp := _input if stun_time <= 0.0 else _idle
	stun_time = maxf(0.0, stun_time - delta)
	if is_wrecked():
		wreck_time += delta
		inp = _limp
	_shoved = maxf(0.0, _shoved - delta)
	var pos := get_kart_position()
	var was := _last_velocity
	var v := _take_velocity()
	var vn := v.dot(_up) + _lift
	var vt := v - _up * v.dot(_up)
	_lift = 0.0
	if grounded:  # a change of slope turns the speed, it doesn't eat it
		var m := v.length()
		if vt.length() > m * KEEP_SPEED_COS and m > 0.1:
			vt *= m / vt.length()
	_update_nitro(inp, delta)

	var f := _forward(_up)
	var vf := vt.dot(f)
	var vr := vt.dot(f.cross(_up))
	var before := vf
	var along := _drive(inp, vf, vr, delta)  # turns the car too
	f = _forward(_up)
	vt = f * along.x + f.cross(_up) * along.y
	if not grounded:
		var g_air := Vector3.DOWN * G * h.gravity * delta
		vt += g_air - _up * g_air.dot(_up)
		vt = _fly_round(pos, vt)
	elif _ramp_left <= 0.0:  # back on the road
		_ramp_road = null
		_ramp_at = NAN
	else:
		_ramp_at = NAN
	if civilians != null and not ghost and not is_wrecked():
		vt = civilians.meet(self, pos, vt)
	vt = _walls(pos, vt, delta)
	_follow_road(pos, vt, vn, delta)
	_tame_ramp(was, delta)
	_update_stunt(inp, delta)

	var forward_now := vt.dot(_forward(_up))
	accel_long = lerpf(accel_long, (forward_now - before) / delta, minf(1.0, delta * ACCEL_FOLLOW))
	_after(forward_now, inp.throttle, delta)

## The body's velocity since the last tick, with what the contact solver did to it made safe: other
## cars can shove, never launch, and a wall's push only cancels the part that closed the gap to it.
func _take_velocity() -> Vector3:
	var hit := ball.linear_velocity - _sent
	if _ramp_left > 0.0 and _touching.is_empty():
		hit = Vector3.ZERO  # the wheels and the sweep already know the ramp
	if _carry != Vector3.ZERO:
		var out := -_carry.normalized()
		hit -= out * clampf(hit.dot(out), 0.0, _carry.length())
	if grounded:
		hit -= _up * maxf(0.0, hit.dot(_up))
	var side := _forward(_up).cross(_up)
	var sideways := hit.dot(side)
	hit += side * (clampf(sideways, -HANDLING.car_shove_max, HANDLING.car_shove_max) - sideways)
	if absf(sideways) > HANDLING.shoved_from:
		_shoved = HANDLING.shoved_time
	var v := _sent - _carry + hit
	_carry = Vector3.ZERO
	return v

## Steering, tyres, engine and brakes in the road plane: (forward, right) speed in, the same out,
## measured against the new heading.
func _drive(inp: InputFrame, vf: float, vr: float, delta: float) -> Vector2:
	var h := HANDLING
	var control := 1.0 if grounded else (h.air_steer if stunt == 0 else 0.0)
	var speed := Vector2(vf, vr).length()
	var steer := inp.steer
	if _wall_time > 0.0 and signf(steer) * _forward(_up).cross(_up).dot(_wall_normal) < 0.0:
		steer *= WALL_STEER
	var build := lerpf(h.steer_in_slow, h.steer_in_fast, clampf(speed / h.steer_fast_speed, 0.0, 1.0))
	if absf(steer) < absf(_steer) or steer * _steer < 0.0:
		build = h.steer_out
	_steer = lerpf(_steer, steer, 1.0 - exp(-build * delta))
	var want := signf(_steer) * pow(absf(_steer), h.steer_expo)
	braking = maxf(0.0, -inp.throttle) if vf > h.hold_speed else 0.0
	var gas := 1.0 if (nitro_active or _pad_left > 0.0) else maxf(0.0, inp.throttle)
	wheelspin = gas * clampf(1.0 - vf / (h.wheelspin_speed * lerpf(1.0, h.wet_wheelspin, wet)), 0.0, 1.0) if grounded and vf > -1.0 else 0.0

	# --- the tyres' limit: grip, downforce, the bank under the car, what braking takes
	var side_y := _forward(_up).cross(_up).y
	var limit := max_lateral(speed)
	limit = maxf(limit * h.grip_floor, limit - signf(want) * G * side_y * h.bank_help)
	limit *= 1.0 - h.brake_corner * braking

	_update_car_drift(inp, vf, delta)
	if vf < -0.3 or (vf < 0.5 and inp.throttle < 0.0) or (vf < 2.0 and absf(vr) > absf(vf) * 2.0 + 1.0):
		return _creep(inp, gas, want, vf, vr, limit, control, delta)

	if speed < SLOW and not is_drifting():
		vr = move_toward(vr, 0.0, limit * control * delta)
		speed = Vector2(vf, vr).length()
	slip = atan2(vr, maxf(vf, 0.01)) if speed > 1.0 else 0.0
	_push_tail(gas, want, speed, delta)
	var travel := heading - slip
	var turn := 0.0  # rad/s of the travel direction, + = left
	if is_drifting():
		var into := (want * drift_dir + 1.0) * 0.5
		var share := clampf(speed / h.drift_angle_speed, 0.0, 1.0)
		var angle := deg_to_rad(lerpf(h.drift_angle_min, h.drift_angle_max + h.drift_angle_bonus * stats.drift + h.wet_drift_angle * wet, into)) * share
		var now := -slip * drift_dir
		var spring := lerpf(h.drift_spring_planted, h.drift_spring_loose, stats.drift) * lerpf(1.0, h.wet_drift_spring, wet)
		var built := clampf(now / maxf(angle, 0.01), DRIFT_BUILD_MIN, 1.0)
		turn = -drift_dir * limit / maxf(speed, SLOW) * lerpf(h.drift_turn_min, h.drift_turn_max, into) * built * control
		# Critically damped: the nose swings out and settles on the angle the stick asks for.
		var swing := (yaw_rate - turn) * -drift_dir
		swing += (spring * spring * (angle - now) - 2.0 * spring * swing) * delta * control
		yaw_rate = turn - swing * drift_dir
	else:
		var ask := -want * minf(speed / h.min_radius, limit / maxf(speed, 0.1)) * control
		yaw_rate = lerpf(yaw_rate, ask, 1.0 - exp(-h.yaw_response * delta))
		var free := deg_to_rad(h.align_free) + absf(tail)
		var past := signf(slip) * maxf(0.0, absf(slip) - free)
		if grounded:
			heading -= past * (1.0 - exp(-h.align_rate * delta))
			var most := limit * h.grip_reserve / maxf(speed, SLOW)
			var rate := lerpf(h.grip_rate_planted, h.grip_rate_loose, stats.drift) if _shoved <= 0.0 else h.grip_rate_shoved
			rate *= lerpf(1.0, h.wet_follow, wet)
			turn = clampf((slip - tail) * rate, -most, most)
	travel += turn * delta
	heading = wrapf(heading + yaw_rate * delta - _wall_turn(delta), -PI, PI)
	slip = wrapf(heading - travel, -PI, PI) if speed > 1.0 else 0.0

	# --- engine, brakes and drag along the direction of travel
	if grounded:
		speed = maxf(0.0, speed + _long_accel(gas, speed, limit) * delta)
		if inp.drift and not is_drifting() and absf(steer) < h.drift_steer:
			speed = maxf(0.0, speed - h.handbrake * delta)
		if gas <= 0.0 and speed < h.hold_speed and _hold_suspend_ticks == 0:
			speed = 0.0
	elif nitro_active:
		speed += h.nitro_push * h.burn_push[nitro_level] * _blend * delta * h.air_steer
	_hold_suspend_ticks = maxi(0, _hold_suspend_ticks - 1)
	return Vector2(cos(slip), sin(slip)) * speed

## Wet road, gas down, wheel turned: the rear steps out and stays out until you lift or straighten. You see
## and hear it; where the car goes is still up to the wheel.
func _push_tail(gas: float, want: float, speed: float, delta: float) -> void:
	var h := HANDLING
	var most := h.wet_tail + h.wet_tail_loose * stats.drift
	var share := clampf(speed / h.wet_tail_speed, 0.0, 1.0) * gas * wet if grounded and not is_drifting() else 0.0
	var to := -deg_to_rad(most) * want * share
	var was := tail
	tail = lerpf(tail, to, 1.0 - exp(-(h.wet_tail_in if absf(to) > absf(tail) else h.wet_tail_out) * delta))
	heading += tail - was  # the nose swings, the path doesn't (2.3: it used to steer the car the wrong way first)
	slip += tail - was

func _long_accel(gas: float, speed: float, limit: float) -> float:
	var h := HANDLING
	var top := stats.top_speed * speed_mult  # a tow stretches the whole speed range
	var bite := lerpf(1.0, lerpf(h.wet_traction, 1.0, clampf(speed / h.wet_traction_speed, 0.0, 1.0)), wet)
	var a := _engine.pull(speed / speed_mult, gas) * bite - _engine.drag(speed / speed_mult)
	if speed > top and a < 0.0:  # after nitro: ease back instead of hitting the wall of air
		a = maxf(a, -maxf(h.overspeed_min, h.overspeed_fade * (speed - top)))
	if gas <= 0.0 and braking <= 0.0:
		a -= h.coast_brake * minf(1.0, speed)
	if braking > 0.0:
		var pedal := braking * (h.drift_brake_share if is_drifting() else 1.0)
		var cars_own := stats.brake_g * G - _engine.drag(minf(speed, RedlineEngine.KMH100))
		a -= pedal * cars_own * sqrt(h.lateral_mult(speed)) * minf(1.0, grip_mult)
	elif _blend > 0.0:
		var push := h.nitro_push * (h.burn_push[nitro_level] if nitro_active else 1.0)
		var cap := top + stats.nitro_speed * (1.0 + h.burn_speed[nitro_level])
		if speed > top:
			a = maxf(a, a * (1.0 - _blend))
		a += _blend * clampf(h.nitro_reach * (cap - speed), 0.0, push)
	if is_drifting():
		a -= h.drift_scrub * lerpf(1.0, h.wet_drift_scrub, wet) * absf(sin(slip))
	else:
		var used := clampf(absf(yaw_rate) * speed / maxf(limit, 0.1), 0.0, 1.0)
		a -= h.corner_scrub * used * used
	if stunt == STUNT_WHIRL:
		a -= h.whirl_scrub
	if is_wrecked():
		a -= h.wreck_drag
	return a - G * h.slope_gravity * _forward(_up).y

## Reversing, and any speed too low or too sideways for the driving model.
func _creep(inp: InputFrame, gas: float, want: float, vf: float, vr: float, limit: float, control: float,
		delta: float) -> Vector2:
	var h := HANDLING
	slip = 0.0
	yaw_rate = lerpf(yaw_rate, -want * vf / h.min_radius * REVERSE_STEER, 1.0 - exp(-h.yaw_response * delta))
	heading = wrapf(heading + yaw_rate * delta - _wall_turn(delta), -PI, PI)
	if not grounded:
		return Vector2(vf, vr)
	vr = move_toward(vr, 0.0, limit * control * delta)
	if gas > 0.0:
		vf += _engine.pull(0.0, gas) * delta
	elif inp.throttle < 0.0:
		vf = move_toward(vf, -h.reverse_speed, -inp.throttle * h.reverse_accel * delta)
	elif absf(vf) < h.hold_speed and _hold_suspend_ticks == 0:
		vf = 0.0
	else:
		vf = move_toward(vf, 0.0, (h.coast_brake + h.rolling_drag) * delta)
		vf -= G * h.slope_gravity * _forward(_up).y * delta
	_hold_suspend_ticks = maxi(0, _hold_suspend_ticks - 1)
	return Vector2(vf, vr)

# ---------------------------------------------------------------- drifting

func _update_car_drift(inp: InputFrame, vf: float, delta: float) -> void:
	var h := HANDLING
	var steer := inp.steer
	_drift_spent = _drift_spent and inp.drift
	if stunt == STUNT_WHIRL:
		return
	if not is_drifting():
		var hard := vf > h.drift_brake_speed and inp.throttle < -h.drift_brake_pedal and absf(steer) > h.drift_brake_steer
		_brake_steer_time = _brake_steer_time + delta if hard else 0.0
		var button := inp.drift and not _drift_spent and absf(steer) >= h.drift_steer * (1.0 - 0.5 * stats.drift) and vf > h.drift_min_speed
		if grounded and (button or _brake_steer_time > h.drift_brake_time) and _wall_time <= 0.0:
			drift_dir = 1 if steer > 0.0 else -1
			drift_time = 0.0
			_flick_time = 0.0
			_brake_steer_time = 0.0
			_stop_nitro()  # a slide fills the tank, it doesn't burn it
			drift_started.emit(drift_dir)
		return
	drift_time += delta
	var into := steer * drift_dir
	_flick_time = _flick_time + delta if inp.drift and into < -h.drift_flick_steer else 0.0
	if _flick_time > h.drift_flick_time:  # swing straight into the other drift
		drift_dir = -drift_dir
		_flick_time = 0.0
		drift_ended.emit(0)
		drift_started.emit(drift_dir)
		return
	if vf < h.drift_end_speed or air_time > h.drift_air_end or (not inp.drift and into < h.drift_catch_steer):
		_end_car_drift()

func _end_car_drift() -> void:
	if not is_drifting():
		return
	drift_dir = 0
	drift_time = 0.0
	drift_ended.emit(0)

# ---------------------------------------------------------------- nitro

## One tap lights it and it burns by itself; the brakes, a slide, a wall or an empty tank put it out.
func _update_nitro(inp: InputFrame, delta: float) -> void:
	var h := HANDLING
	var pressed := inp.fire and not _fire_was
	_fire_was = inp.fire
	_pad_left = maxf(0.0, _pad_left - delta)
	_since_tap += delta
	if pressed and inp.throttle >= 0.0:
		if nitro_active:
			_tap_again()
		elif nitro >= h.nitro_min_start:
			if is_drifting():
				_end_car_drift()
				_drift_spent = true
			_light()
	if nitro_active:
		nitro = maxf(0.0, nitro - delta / stats.nitro_capacity * h.burn_drain[nitro_level])
		if nitro <= 0.0 or inp.throttle < 0.0:
			_stop_nitro()
	var on := nitro_active or _pad_left > 0.0
	_blend = lerpf(_blend, 1.0 if on else 0.0, 1.0 - exp(-(h.nitro_in if on else h.nitro_out) * delta))
	if not on and _blend < 0.01:
		_blend = 0.0

func _light() -> void:
	nitro_active = true
	nitro_level = BURN
	_lit_tank = nitro
	_since_tap = 0.0
	nitro_started.emit()

func _tap_again() -> void:
	if nitro_level != BURN:
		return
	_strengthen(maxi(HOT, second_tap()))

## What a second tap right now is worth beyond a hot burn: SURGE, BLAST or 0.
func second_tap() -> int:
	var mark := nitro_mark()
	if mark == Vector2.ZERO:
		return 0
	if _lit_tank >= HANDLING.blast_tank and _since_tap <= HANDLING.blast_window:
		return BLAST
	return SURGE if nitro >= mark.x and nitro <= mark.y else 0

func _strengthen(level: int) -> void:
	nitro_level = level
	nitro_leveled.emit(level)

## The stretch of the tank (from, to) in which a second tap is a surge; zero when there is none to hit.
func nitro_mark() -> Vector2:
	var h := HANDLING
	if not nitro_active or nitro_level != BURN:
		return Vector2.ZERO
	var from := _lit_tank * h.mark_from
	return Vector2(maxf(0.0, minf(_lit_tank * h.mark_to, from - h.mark_least)), from)

func _stop_nitro() -> void:
	if nitro_active:
		nitro_active = false
		nitro_level = 0
		nitro_ended.emit()

## Everybody else hears of a stronger burn as an event ("car_nitro").
func agree_level(level: int) -> void:
	if nitro_active and level != nitro_level:
		_strengthen(level)

## Slow fills raise the tank every tick and are reported in lumps the HUD can show.
func _fill(rate: float, reason: StringName, delta: float) -> void:
	if not remote:
		nitro = minf(1.0, nitro + rate * delta)
	var sum := float(_pending.get(reason, 0.0)) + rate * delta
	if sum >= HANDLING.gain_report:
		nitro_gained.emit(reason, sum)
		sum = 0.0
	_pending[reason] = sum

## What fills the tank. Clients run it too, only for the signals (the level comes from the host).
func _earn(speed: float, delta: float) -> void:
	var h := HANDLING
	_scan_cars(speed, delta)
	if speed < h.drift_end_speed:
		return
	if is_drifting() and grounded:
		var grown := 1.0 + minf(h.fill_drift_grow_max, drift_time * h.fill_drift_grow)
		_fill(h.fill_drift * grown * minf(h.fill_drift_max, absf(slip) / deg_to_rad(h.fill_drift_angle) * speed / h.fill_speed),
			GAIN_DRIFT, delta)
	if drafting:
		_fill(h.fill_draft, GAIN_DRAFT, delta)
	if air_time > h.land_air_time:
		_fill(h.fill_air, GAIN_AIR, delta)
	if not nitro_active:
		_fill(h.fill_trickle, GAIN_CLEAN, delta)

## Slipstream and near misses: where every other car is relative to this one.
func _scan_cars(speed: float, delta: float) -> void:
	var h := HANDLING
	var pos := get_kart_position()
	var f := _forward(_up)
	var v := get_velocity()
	var tow: RedlineCar = null
	var tow_gap := h.draft_max
	for c in _all:
		if c == self or c.disabled or c.get_parent() != get_parent():
			continue
		var d := c.get_kart_position() - pos
		if d.length_squared() > h.draft_max * h.draft_max:
			_along.erase(c)
			continue
		var along := d.dot(f)
		var side := (d - f * along).length()
		if along > h.draft_min and along < tow_gap and side < h.draft_lateral and speed > h.draft_speed \
				and c.get_velocity().dot(f) > h.draft_speed:
			tow = c
			tow_gap = along
		if _touching.has(c):
			_touch_at[c] = _clock
		if along <= 0.0 and float(_along.get(c, -1.0)) > 0.0 and side < h.near_lateral and speed > h.near_speed \
				and (v - c.get_velocity()).dot(f) > h.near_relative \
				and _clock - float(_pass_at.get(c, -INF)) > h.near_again \
				and _clock - float(_touch_at.get(c, -INF)) > h.near_touch:
			_pass_at[c] = _clock
			near_miss.emit(c)
			add_nitro(h.fill_near_miss, GAIN_NEAR)
		_along[c] = along
	_draft_time = _draft_time + delta if tow != null else 0.0
	drafting = _draft_time >= h.draft_build
	draft_car = tow if drafting else null

# ---------------------------------------------------------------- walls and other cars

## Sweep the hull through this tick's motion; what it meets that isn't road turns the motion along it.
func _walls(pos: Vector3, vt: Vector3, delta: float) -> Vector3:
	var h := HANDLING
	_wall_time = maxf(0.0, _wall_time - delta)
	_wall_quiet = maxf(0.0, _wall_quiet - delta)
	if _wall_time <= 0.0:
		wall_side = 0.0
	else:  # leaning on it is never the quick way round
		var v := vt.length()
		if v > 0.001:
			vt *= maxf(0.0, v - h.wall_scrape * clampf(v / h.wall_scrape_speed, 0.0, 1.0) * delta) / v
	if _seen_roster != _roster_version:
		_seen_roster = _roster_version
		var others: Array[RID] = []
		for c in _all:
			if c != self and c.ball != null:
				others.append(c.ball.get_rid())
		_motion.exclude_bodies = others
	_motion.from = Transform3D(body_basis(), pos + _up * (h.body_height + SWEEP_LIFT))
	var fresh := _wall_time <= 0.0  # a long barrier is hit once, then leaned on
	var worst := 0.0
	for i in SWEEPS:
		if vt.length_squared() < 0.0001:
			break
		_motion.motion = vt * delta
		if not PhysicsServer3D.body_test_motion(ball.get_rid(), _motion, _motion_result):
			break
		var n := Vector3.ZERO
		var into := 0.01
		for k in _motion_result.get_collision_count():
			var kn := _motion_result.get_collision_normal(k)
			if (_motion_result.get_collider(k) as Object).has_meta(RedlineRamps.TWIST):
				_ramp_left = h.ramp_mind
			if absf(kn.dot(_up)) > WALL_DOT:
				continue
			kn = (kn - _up * kn.dot(_up)).normalized()
			if -vt.dot(kn) > into:
				into = -vt.dot(kn)
				n = kn
		if n == Vector3.ZERO:
			break
		if i == SWEEPS - 1:
			vt = Vector3.ZERO
			break
		if i == 0:  # this tick still moves up to the wall; from the next one it slides
			_carry = -n * into * _motion_result.get_collision_safe_fraction()
		vt += n * into
		var speed := vt.length()
		if speed > 0.001 and _ramp_left <= 0.0:  # a ramp's side leans, it doesn't crash you
			var crash := clampf((into - h.wall_crash_from) / (h.wall_crash_full - h.wall_crash_from), 0.0, 1.0) if fresh else 0.0
			vt *= maxf(0.0, speed - h.wall_friction * into) / speed * (1.0 - h.wall_crash_loss * pow(crash, h.wall_crash_curve) * (1.0 if grounded else h.wall_crash_air))
		worst = maxf(worst, into)
		_wall_normal = n
		_wall_time = h.wall_contact_time
		wall_side = -signf(n.dot(_forward(_up).cross(_up)))
	if worst > h.wall_report:
		vt += _wall_normal * minf(h.wall_bounce_max, worst * h.wall_bounce)
		_carry -= _wall_normal * minf(h.wall_bounce_max, worst * h.wall_bounce)
		if worst > h.wall_nitro_out:
			_stop_nitro()
		if worst > h.wall_drift_end:
			_end_car_drift()
		if _wall_quiet <= 0.0:
			_wall_quiet = h.wall_report_every
			wall_hit.emit(worst)
	return vt

## Radians the nose turns this tick (+ = clockwise) to run along a wall it is pressed against.
func _wall_turn(delta: float) -> float:
	if _wall_time <= 0.0 or (get_speed() < 1.0 and _input.throttle <= 0.0):
		return 0.0
	var f := _forward(_up)
	var into := -f.dot(_wall_normal)
	if into <= 0.0:
		return 0.0
	var side := f.cross(_up)
	var right_turn := side.dot(_wall_normal) > 0.0
	if absf(side.dot(_wall_normal)) < 0.15 and absf(_input.steer) > 0.1:
		right_turn = _input.steer > 0.0  # nose to the wall: the stick picks the way out
	return asin(minf(1.0, into)) * (1.0 - exp(-HANDLING.wall_straighten * delta)) * (1.0 if right_turn else -1.0)

## Passed an ordinary car with `gap` m between us, `faster` m/s quicker than it.
func pass_close(gap: float, faster: float) -> void:
	var h := HANDLING
	if gap < h.near_lateral - h.hull_width and get_speed() > h.near_speed and faster > h.near_relative:
		near_miss.emit(null)
		add_nitro(h.fill_near_miss, GAIN_NEAR)

func meet_civilian(which: int, hit: RedlineCivilians.Hit, closing: float, wrecks: bool) -> void:
	hit.sure = not predicted
	civilians.knock(which, hit)
	civilian_hit.emit(which, hit, closing, wrecks)
	car_hit.emit(null, closing)

func _on_touch(body: Node) -> void:
	var other := body.get_parent() as RedlineCar
	if other == null or other == self:
		return
	_touching[other] = true
	_touch_at[other] = _clock
	var d := other.get_kart_position() - get_kart_position()
	var f := _forward(_up)
	var axis := f if absf(d.dot(f)) > HANDLING.hull_length * 0.8 else f.cross(_up)
	var closing := absf((_last_velocity - other._last_velocity).dot(axis))
	if closing < HANDLING.car_report or _clock - float(_hit_at.get(other, -INF)) < HANDLING.car_report_every:
		return
	_hit_at[other] = _clock
	car_hit.emit(other, closing)

# ---------------------------------------------------------------- the road

## The side of a ramp may lift a car or lean on it, never throw it across the road.
func _tame_ramp(before: Vector3, delta: float) -> void:
	if _ramp_left <= 0.0:
		return
	_ramp_left -= delta
	var r := _forward(Vector3.UP).cross(Vector3.UP)
	var now := _sent - _carry
	var side := now.dot(r)
	var was := before.dot(r)
	var most := HANDLING.ramp_side
	_send(now + r * (clampf(side, minf(was, -most), maxf(was, most)) - side))

## Off a ramp the flight goes round a bend with the road under it: at full speed it is longer than some
## roads stay straight.
func _fly_round(pos: Vector3, vt: Vector3) -> Vector3:
	if _ramp_road == null:
		return vt
	var i := _ramp_road.closest(pos, _ramp_road.index_at(_ramp_at) if not is_nan(_ramp_at) else -1)
	var s := _ramp_road.dist_of(i)
	s += (pos - _ramp_road.positions[i]).dot(_ramp_road.dir_at(s))
	var turn := 0.0 if is_nan(_ramp_at) else angle_difference(_ramp_road.heading_at(_ramp_at), _ramp_road.heading_at(s))
	_ramp_at = s
	heading += turn
	return vt.rotated(Vector3.UP, turn)

## Look where the four wheels will be next tick and arrive exactly on the road there. The car only
## leaves it when gravity can't keep up with the road falling away (crests, ramps).
func _follow_road(pos: Vector3, vt: Vector3, vn: float, delta: float) -> void:
	var h := HANDLING
	var f := _forward(_up)
	var r := f.cross(_up)
	var g_now := G * (h.gravity * _up.y + (h.stick_g if grounded else 0.0))
	var fall := vn - g_now * delta
	var reach := h.probe_down + maxf(0.0, -fall * delta)
	var space := get_world_3d().direct_space_state
	var ahead := pos + vt * delta
	var count := 0
	var twist := 0
	var gap := 0.0
	var normals := Vector3.ZERO
	for i in 4:
		var from := ahead + f * (h.wheelbase_half if i < 2 else -h.wheelbase_half) \
			+ r * (h.track_half if i % 2 == 1 else -h.track_half) + _up * h.probe_up
		var q := _rays[i]
		q.from = from
		q.to = from - _up * (h.probe_up + reach)
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["normal"] as Vector3).y < MIN_GROUND_DOT:
			continue
		_hits[i] = hit["position"]
		gap += (from - _hits[i]).dot(_up) - h.probe_up
		normals += hit["normal"] as Vector3
		if (hit["collider"] as Object).has_meta(RedlineRamps.TWIST):
			_ramp_left = h.ramp_mind
			_ramp_road = (hit["collider"] as Object).get_meta(RedlineRamps.ROAD) if (hit["collider"] as Object).has_meta(RedlineRamps.ROAD) else null
		if twist == 0:
			twist = int((hit["collider"] as Object).get_meta(RedlineRamps.TWIST, 0))
		count += 1
	var was := grounded
	var touching := false
	if count > 0:
		gap /= count
		var need := minf(-gap / delta, vt.length() * WALL_DOT + CLIMB_MIN)
		touching = fall <= need
		if touching:
			vn = need
		grounded = touching or (was and count > 1 and gap < h.ground_gap)
		ground_normal = normals.normalized()
		if count == 4:  # the plane through the wheels: smoother than the mesh's own facets
			ground_normal = (_hits[1] - _hits[2]).cross(_hits[0] - _hits[3]).normalized()
			if ground_normal.y < 0.0:
				ground_normal = -ground_normal
	else:
		grounded = false
	if not touching:
		vn = fall
	var old_up := _up
	if grounded:
		_ramp_twist = twist
		if not was and air_time > h.land_air_time:
			var hard := maxf(0.0, -(vt + old_up * fall).dot(ground_normal))
			landed.emit(hard)
			vt *= lerpf(1.0, h.land_keep, clampf(hard / h.land_hard, 0.0, 1.0))
		air_time = 0.0
		_pose(pos, _up.lerp(ground_normal, 1.0 - exp(-h.up_follow * delta)).normalized())
		var out := vt + old_up * vn
		if touching and vt.length() > 1.0:  # following the road doesn't make speed
			out *= vt.length() / out.length()
		_send(out)
		return
	ground_normal = Vector3.UP
	air_time += delta
	var v := vt + old_up * vn
	var climb := asin(clampf(v.normalized().y, -1.0, 1.0)) * h.air_pitch if v.length() > SLOW else 0.0
	var fwd := forward_dir()
	var level := fwd.cross(Vector3.UP).cross(fwd * cos(climb) + Vector3.UP * sin(climb))
	_pose(pos, _up.lerp(level, 1.0 - exp(-h.air_level * delta)).normalized())
	_send(v)

# ---------------------------------------------------------------- tricks in the air

## Steering over in the air rolls the car, holding drift spins it flat, a twisted ramp rolls it by itself;
## two quick taps on drift spin it round on the road. Only what you see turns: the hull drives and flies on
## level, and a turn in the air is paced to be complete just before the wheels touch.
func _update_stunt(inp: InputFrame, delta: float) -> void:
	var r := RedlineRamps.RULES
	var h := HANDLING
	_since_drift_tap += delta
	_since_whirl += delta
	var tapped := inp.drift and not _drift_was
	_drift_was = inp.drift
	var twice := tapped and _since_drift_tap <= h.whirl_window
	if tapped:
		_since_drift_tap = 0.0
	if grounded:
		if stunt == STUNT_WHIRL:
			stunt_done = minf(1.0, stunt_done + delta / h.whirl_s)
			if stunt_done >= 1.0:
				_since_whirl = 0.0
				_land_stunt()
		elif stunt != 0:
			_land_stunt()
		elif twice and _since_whirl > h.whirl_again and get_speed() > h.whirl_speed:
			var side := _input.steer if absf(_input.steer) > 0.1 else float(drift_dir)
			_end_car_drift()
			_drift_spent = true
			show_stunt(STUNT_WHIRL, -1 if side < 0.0 else 1, 1, h.whirl_s)
		_tricked = false
		return
	var secs := flight_left() - r.done_early
	if stunt == STUNT_WHIRL:
		if air_time < r.from_air:
			stunt_done = minf(1.0, stunt_done + delta / h.whirl_s)
			return
		if secs >= r.min_left - r.done_early:  # over a ramp in the middle of it: it goes on in the air
			var so_far := stunt_done
			var turns := 1 + clampi(int(secs / r.spin_s), 1, r.max_turns)
			_tricked = true
			show_stunt(STUNT_SPIN, stunt_dir, turns, secs)
			stunt_done = so_far / turns
			return
		stunt_done = minf(1.0, stunt_done + delta / h.whirl_s)
		return
	if stunt != 0:
		stunt_done = minf(1.0, stunt_done + (1.0 - stunt_done) * delta / maxf(secs, delta))
		return
	if _tricked or air_time < r.from_air:
		return
	var kind := STUNT_ROLL if _ramp_twist != 0 else (STUNT_SPIN if inp.drift else STUNT_ROLL)
	if _ramp_twist == 0 and not (inp.drift or absf(inp.steer) >= r.roll_steer) or secs < r.min_left - r.done_early:
		return
	var turns := clampi(int(secs / (r.spin_s if kind == STUNT_SPIN else r.roll_s)), 1, r.max_turns)
	_end_car_drift()
	_tricked = true
	var dir := _ramp_twist if _ramp_twist != 0 else (-1 if inp.steer < 0.0 else 1)
	show_stunt(kind, dir, turns, secs)

## Knocked out of the race for a moment: thrown up and aside (+1 right), nothing answers. The mode sets
## the car back on the road.
func wreck(dir: int) -> void:
	_end_car_drift()
	_stop_nitro()
	stunt = 0
	stunt_dir = dir
	wreck_time = 0.0
	_lift = HANDLING.wreck_lift
	if not remote:
		push(_forward(_up).cross(_up) * dir * HANDLING.wreck_side)
	wrecked.emit()

## From the car's middle towards what it hit last (world, level); zero: nothing yet.
func hit_way() -> Vector3:
	return -_wall_normal

func is_wrecked() -> bool:
	return wreck_time >= 0.0

## Cars this one is leaning on right now.
func touching() -> Array:
	return _touching.keys()

## Start a trick (clients: one the host says another car is doing).
func show_stunt(kind: int, dir: int, turns: int, secs: float) -> void:
	stunt = kind
	stunt_dir = dir
	stunt_turns = turns
	stunt_done = 0.0
	_stunt_secs = maxf(secs, 0.1)
	stunt_started.emit(kind, dir, turns, secs)

func _land_stunt() -> void:
	var kind := stunt
	var good := stunt_done >= RedlineRamps.RULES.counts_from
	stunt = 0
	stunt_done = 0.0
	if good:
		stunt_landed.emit(kind, stunt_turns)
		add_nitro((RedlineRamps.RULES.whirl_pay if kind == STUNT_WHIRL else RedlineRamps.RULES.pay * stunt_turns), GAIN_STUNT)

## Rad the trick has turned the car so far, + = clockwise from behind (roll) or from above (spin).
func stunt_angle() -> float:
	return stunt_dir * stunt_turns * TAU * stunt_done if stunt != 0 else 0.0

## s until the wheels are back on the road, from the height over it here and where the car comes down.
func flight_left() -> float:
	var v := get_velocity() if remote else _last_velocity
	var pos := get_kart_position()
	var g := G * HANDLING.gravity
	var secs := 0.0
	for _k in 3:
		var at := pos + Vector3(v.x, 0.0, v.z) * secs
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * GROUND_LOOK, ArenaBuilder.WORLD_LAYER)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			break
		var high := maxf(0.0, pos.y - (hit["position"] as Vector3).y)
		secs = (v.y + sqrt(v.y * v.y + 2.0 * g * high)) / g if v.y * v.y + 2.0 * g * high > 0.0 else 0.0
	return maxf(0.0, secs)

func _send(v: Vector3) -> void:
	_last_velocity = v
	_sent = v + _carry
	ball.linear_velocity = _sent

## Stand the body on `pos` (a point on the road) with this up axis and the current heading.
func _pose(pos: Vector3, up: Vector3) -> void:
	_up = up
	ball.global_transform = Transform3D(body_basis(), pos + up * HANDLING.body_height)

## The nose's direction along a surface with this normal: seen from above it is always `heading`.
func _forward(up: Vector3) -> Vector3:
	var x := -sin(heading)
	var z := -cos(heading)
	return Vector3(x, -(x * up.x + z * up.z) / maxf(up.y, 0.1), z).normalized()

# ---------------------------------------------------------------- state others read

func _after(speed: float, throttle: float, delta: float) -> void:
	var v := maxf(0.0, speed)
	if _engine.shift(v / speed_mult, throttle, delta):
		gear_changed.emit(_engine.gear)
	_engine.update_rpm(absf(speed) / speed_mult, maxf(grid_throttle, throttle), wheelspin, delta)
	rpm = _engine.rpm
	if speed < -0.5:
		gear = -1
	elif speed < 0.5 and throttle <= 0.0:
		gear = 0
	else:
		gear = _engine.gear
	_earn(v, delta)

## Clients: everything the host doesn't send, read from what it does.
func _remote_tick(delta: float) -> void:
	if is_wrecked():
		wreck_time += delta
	if stunt != 0:
		stunt_done = minf(1.0, stunt_done + delta / _stunt_secs)
		if stunt_done >= 1.0:
			stunt = 0
	var h := HANDLING
	var v := get_velocity()
	var speed := get_speed()
	accel_long = lerpf(accel_long, (speed - _last_speed) / delta, minf(1.0, delta * ACCEL_FOLLOW))
	_last_speed = speed
	nitro = lerpf(nitro, _tank_seen, minf(1.0, delta * TANK_FOLLOW))
	var r := v.dot(_forward(_up).cross(_up))
	slip = atan2(r, speed) if speed > 2.0 else 0.0
	braking = 1.0 if accel_long < -h.handbrake else 0.0
	wheelspin = clampf(1.0 - speed / h.wheelspin_speed, 0.0, 1.0) if accel_long > 2.0 else 0.0
	if grounded:
		if air_time > h.land_air_time:
			landed.emit(maxf(0.0, -_last_velocity.y))
		air_time = 0.0
	else:
		air_time += delta
	# A jump in the host's velocity across the road: a car if one is alongside, else the wall.
	var jolt := (v - _last_velocity)
	jolt.y = 0.0
	if jolt.length() > h.remote_hit and _wall_quiet <= 0.0 and _last_velocity != Vector3.ZERO:
		_wall_quiet = h.wall_report_every
		var near: RedlineCar = null
		for c in _all:
			if c != self and not c.disabled and c.get_parent() == get_parent() 					and c.get_kart_position().distance_to(get_kart_position()) < h.hull_length * 1.2:
				near = c
		if near != null:
			_touch_at[near] = _clock
			car_hit.emit(near, jolt.length())
		else:
			_wall_normal = jolt.normalized()
			wall_hit.emit(jolt.length())
	_wall_quiet = maxf(0.0, _wall_quiet - delta)
	_after(speed, clampf(accel_long, 0.0, 1.0), delta)
