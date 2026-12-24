class_name RedlineDriver
extends BotDriver
## A REDLINE rival (docs/redline/CONTRACT.md, "Rivals and rules"). Reads the road, the other cars and
## its own car, and returns an InputFrame like a thumb would: no speed, grip or position is ever given.
##
## Every tick: aim at a point on the wanted line a moment ahead, ask the tyres for exactly that
## curvature, and hold the speed that still lets the car brake for whatever comes next. A few times a
## second: look at the traffic and choose a lane. Numbers: data/redline/driving.tres; who drives:
## data/redline/rivals.tres.

const DRIVING: RedlineDriving = preload("res://data/redline/driving.tres")
const DT := 1.0 / NetConstants.TICK_RATE
const SPEED_ALPHA := 6.0  ## m/s: below this the nose, not the travel, is what we steer from
const TABLE_STAGGER := 3  ## ticks between rivals working out their speeds (during the countdown)
const GRIP_STEP := 0.02  ## change of grip (rain) worth new speeds
const BAND_TICKS := 30
const LANES_COST := 0.35  ## per m off the line
const MOVE_COST := 0.2  ## per m to move
const CHANGE_MIND_COST := 1.5  ## for going round the other side after all
const BLOCK_COST := 6.0  ## per share of speed lost behind a car in that lane
const BESIDE_COST := 60.0  ## a lane somebody is in
const TOW_MIN := 6.0  ## m
const TOW_MAX := 30.0  ## m
const STREET := -10  ## ordinary traffic in the plan: STREET - its number
const TAP_TICKS := 4  ## a tap on nitro, released on the last ones
const OUT_PEDAL := -0.02
const FAR := 10000.0
const NOSE_GAP := 0.3  ## m: nearer than this behind a bumper there is no steering round it
const LAST_LAP_FROM := 0.75  ## share of the last lap from which nothing is saved
const WANDER_HZ := 0.13
const HOLD_BUTTON_STEER := -0.4  ## a held drift button and more opposite lock than this would flick it

var skill: float = 0.5
var aggression: float = 0.5
var nitro_habit: float = 0.5
var drift_love: float = 0.5
var show_off: float = 0.0  ## 0 = slides where it is quick (every race); 1 = wherever the car will (Drift Attack)
var rival: int = -1
var session: MatchSession
var traffic: RedlineTraffic
var line: RedlineRaceLine

var _level: int = 1
var _rng := RandomNumberGenerator.new()
var _v_line: PackedFloat32Array = []
var _v_road: PackedFloat32Array = []
var _table_grip: float = -1.0
var _shift: float = 0.0  ## m off the line, eased
var _lane: float = NAN  ## m right of the centre wanted by the traffic plan (NAN = the line)
var _lo: float = -FAR  ## cars alongside: stay right of this...
var _hi: float = FAR  ## ...and left of this
var _cap: float = FAR  ## m/s: not faster than this, somebody is in front
var _dodging: bool = false  ## steering round a car that stands in the way
var _crowded: bool = false  ## somebody is alongside or about to be
var _passing: int = -1  ## traffic slot of the car we are going round, and on which side
var _pass_side: float = 0.0
var _pace: float = 0.0
var _band: float = 0.0  ## -1 far behind the best human .. 1 far ahead
var _misjudge: float = 1.0
var _in_bend: bool = false
var _wants_drift: bool = false
var _burning: bool = false
var _tap: int = 0
var _blasts: bool = false  ## this burn gets the second tap at once
var _good_eye: bool = false  ## ...or inside the mark
var _rest: int = 0  ## ticks before the nitro is lit again
var _go_ticks: int = 0
var _copilot: bool = false
var _wish_at: float = NAN  ## m right of the middle on the way there
var lane_wish: float = NAN  ## m right of the middle the player wants to be, NAN = up to us
var _react: int = 0
var _phase: float = 0.0
var _seeks_ramps: bool = false
var _hunts: bool = false  ## Wreck Run: drives at whoever is in front
var _patrol: bool = false  ## Blue Lights: after the players and nobody else, wherever they are
var _prey: int = -1  ## traffic slot
var _flying: bool = false
var _flair: bool = false  ## this jump gets a trick
var _flair_spin: bool = false

## Who this is: an index into RedlineRivals (-1 = nobody in particular), and the race they are in.
func setup_race(p_session: MatchSession, p_kart_id: int, p_rival: int) -> void:
	session = p_session
	kart_id = p_kart_id
	rival = p_rival
	_rng.seed = hash([int(session.settings.get("seed", 0)), p_kart_id, p_rival])
	var r := RedlineRivals.roster()
	if rival >= 0 and rival < r.count():
		skill = r.skill[rival]
		aggression = r.aggression[rival]
		nitro_habit = r.nitro[rival]
		drift_love = r.drift[rival]
	var arcade := RedlineArcade.of(session.settings)
	if arcade != null:
		show_off = arcade.rivals_show_off
		_seeks_ramps = arcade.ramp_seekers
		_patrol = arcade.police and session.owners.get(p_kart_id, MatchSession.BOT_OWNER) == MatchSession.BOT_OWNER
		_hunts = arcade.hunters or _patrol
	_phase = _rng.randf() * TAU
	_react = roundi(lerpf(DRIVING.react_max, DRIVING.react_min, skill) * NetConstants.TICK_RATE)

## Drive for a player (RedlineCopilot): quick and clean, no slides, tricks or nitro of its own.
func be_copilot() -> void:
	_copilot = true
	skill = 1.0
	aggression = 1.0
	_react = 0
	_level = DRIVING.corner.size() - 1

func apply_difficulty(d: BotDifficulty) -> void:
	super.apply_difficulty(d)
	_level = DRIVING.level(d.id)
	rocket_starts = _rng.randf() < DRIVING.perfect_starts[_level] * lerpf(0.5, 1.0, skill)

func think(kart: Kart, tick: int) -> InputFrame:
	var car := kart as RedlineCar
	if car == null or session == null or not session.arena is RaceTrack:
		return super.think(kart, tick)
	var f := InputFrame.new()
	_seq += 1
	f.seq = _seq
	f.tick = tick
	var mode := session.mode as RedlineMode
	if line == null:
		line = RedlineRaceLine.of(session.arena as RaceTrack)
		traffic = mode.traffic if mode != null else RedlineTraffic.new(line)
	if _v_line.is_empty() or absf(car.grip_mult - _table_grip) > GRIP_STEP:
		if tick % TABLE_STAGGER == 0 and (tick / TABLE_STAGGER) % NetConstants.MAX_KARTS == kart_id or (mode != null and mode.go):
			_table_grip = car.grip_mult
			_v_line = line.speeds(car, DRIVING.brake_use)
			_v_road = line.speeds(car, DRIVING.brake_use, true)
		if _v_line.is_empty():
			return f
	traffic.update(session, tick)
	var me := traffic.slot(kart_id)
	if me < 0:
		return f
	if mode != null and not mode.go:
		return f
	_go_ticks += 1
	if (tick + kart_id) % BAND_TICKS == 0 or _pace == 0.0:
		_set_pace(mode)
	if (tick + kart_id) % DRIVING.plan_ticks == 0:
		_plan(car, me)
	var done := mode != null and bool(mode.state(kart_id).get("finished", false))
	_drive(car, me, f, done, mode)
	return f

## How hard to push: difficulty, talent, and a little give and take with the best human (never past
## what this driver could do anyway, and nothing at all on Hard).
func _set_pace(mode: RedlineMode) -> void:
	var d := DRIVING
	_band = 0.0
	if mode != null and not _patrol and (d.band_ahead[_level] > 0.0 or d.band_behind[_level] > 0.0):
		var best := -INF
		for k in traffic.ids.size():
			if traffic.human[k] == 1 and traffic.ids[k] != kart_id:
				best = maxf(best, mode.progress(traffic.ids[k]))
		if best > -INF:
			var me := traffic.slot(kart_id)
			var gap := (mode.progress(kart_id) - best) / maxf(30.0, traffic.speed[me])
			_band = signf(gap) * clampf((absf(gap) - d.band_from) / (d.band_full - d.band_from), 0.0, 1.0)
	_pace = d.corner[_level] + (skill - 0.5) * d.skill_corner
	_pace -= _band * (d.band_ahead[_level] if _band > 0.0 else d.band_behind[_level])
	_pace = minf(_pace, d.corner_max)

# ---------------------------------------------------------------- traffic

## Pick a lane: the line if it is free, else the cheapest way past; if there is none, sit behind.
func _plan(car: RedlineCar, me: int) -> void:
	var d := DRIVING
	var t := traffic
	var v := t.speed[me]
	var here := t.lat[me]
	var room := d.room + d.room_shy * (1.0 - aggression)
	_lo = -FAR
	_hi = FAR
	_cap = FAR
	_crowded = false
	_dodging = false
	var ahead_i := line.at(t.idx[me] + int(v * 0.8 / line.step))
	var fast := line.offsets[ahead_i]
	var half := line.half[ahead_i]
	var nose := RedlineCar.HANDLING.hull_length + NOSE_GAP
	var near: Array[int] = []  ## slots; what follows holds the same cars, racing or not
	var lats := PackedFloat32Array()
	var speeds := PackedFloat32Array()
	var gaps := PackedFloat32Array()
	var lanes := PackedFloat32Array([fast])
	_prey = _pick_prey(me) if _hunts else -1
	for k in t.ids.size():
		if k == me or k == _prey or t.cars[k].disabled or t.cars[k].ghost:
			continue
		var gap := t.ahead(me, k)
		var closing := v - t.speed[k]
		var wide := room + (d.room_slide if t.cars[k].is_drifting() or car.is_drifting() else 0.0)
		# Beside us now, or about to be: that side is taken. (Straight ahead both sides are still open.)
		var now := gap > -d.beside and gap < nose and (gap < nose * 0.7 or absf(t.lat[k] - here) > RedlineCar.HANDLING.hull_width)
		var soon := gap - closing * d.beside_time
		if now or absf(soon) < d.beside or gap * soon < 0.0:
			_crowded = true
			if now or absf(t.lat[k] - here) > d.room * 0.8:
				if t.lat[k] > here:
					_hi = minf(_hi, t.lat[k] - wide)
				else:
					_lo = maxf(_lo, t.lat[k] + wide)
		if gap > 0.0 and gap < d.scan_min + maxf(0.0, closing) * d.scan_time + v * 0.12:
			near.append(k)
			gaps.append(gap)
			lats.append(t.lat[k])
			speeds.append(t.speed[k])
			var at := t.lat[k] + t.side[k] * 0.4
			lanes.append(at - wide)
			lanes.append(at + wide)
		elif gap < 0.0 and gap > -d.defend_gap and gap < -d.beside and closing < -1.0 and aggression > 0.6 \
				and absf(line.curve[ahead_i]) < RedlineRaceLine.BEND and absf(t.lat[k] - here) > 1.0:
			lanes[0] = clampf(fast + signf(t.lat[k] - here) * d.defend_shift * aggression, -half, half)  # cover that side a little
	_see_street(me, v, room, near, gaps, lats, speeds, lanes)
	if near.is_empty():
		_passing = -1
		_lane = lanes[0] if lanes[0] != fast else NAN
		return
	var closest := 0
	for n in near.size():
		if gaps[n] < gaps[closest]:
			closest = n
	var first := near[closest]
	var first_lat := lats[closest]
	var best := 0
	var best_cost := INF
	var want := minf(car.stats.top_speed, _v_line[ahead_i] * _pace)
	for l in lanes.size():
		var x := lanes[l]
		if absf(x) > half:
			continue
		var cost := absf(x - fast) * LANES_COST + absf(x - here) * MOVE_COST
		if x > _hi or x < _lo:
			cost += BESIDE_COST
		if first == _passing and signf(x - first_lat) != _pass_side:
			cost += CHANGE_MIND_COST
		for n in near.size():
			var over := 1.0 - absf(x - lats[n]) / room
			if over <= 0.01:
				continue
			var slower := (want - speeds[n]) / maxf(want, 10.0)
			if slower > 0.02 or gaps[n] < d.gap:
				cost += BLOCK_COST * (0.3 + clampf(slower * 5.0, 0.0, 2.0)) * minf(1.0, over * 3.0) * (1.0 if gaps[n] < d.scan_min * 2.0 else 0.5)
			elif gaps[n] > TOW_MIN and gaps[n] < TOW_MAX and v > RedlineCar.HANDLING.draft_speed:
				cost -= d.tow_pull * over  # as quick as us: use the hole in the air
		if cost < best_cost:
			best_cost = cost
			best = l
	_lane = lanes[best] if best_cost < INF else NAN
	_passing = first
	_pass_side = signf(lanes[best] - first_lat)
	# Whoever is still in front of where we are, or of where we are going, sets our speed.
	var goal := _lane if not is_nan(_lane) else fast
	for n in near.size():
		var x := lats[n]
		var in_way := absf(x - here) < RedlineCar.HANDLING.hull_width + 0.25 or (absf(x - goal) < room * 0.75 and gaps[n] < d.scan_min)
		if not in_way:
			continue
		if speeds[n] < d.creep * 0.5 and v < d.creep * 1.5:
			_dodging = true
		var keep := d.gap + (d.gap_human if near[n] >= 0 and t.human[near[n]] == 1 else 0.0)
		var least := d.creep if absf(goal - x) > room * 0.75 and gaps[n] > nose else 0.0  # round a standing car
		_cap = minf(_cap, maxf(least, speeds[n] + (gaps[n] - keep) * d.follow_rate))

## Ordinary cars ahead go into the same plan, numbered from STREET down.
func _see_street(me: int, v: float, room: float, near: Array[int], gaps: PackedFloat32Array, lats: PackedFloat32Array, speeds: PackedFloat32Array,
		lanes: PackedFloat32Array) -> void:
	var mode := session.mode as RedlineMode
	var street := mode.civilians if mode != null else null
	if street == null:
		return
	for i in street.count():
		if not street.driving(i):
			continue
		var gap := street.ahead(traffic.s[me], i) - RedlineCivilians.RULES.length[street.kind[i]] * 0.5
		var speed := street.speed_of(i)
		if gap < -DRIVING.beside or gap > DRIVING.scan_min + maxf(0.0, v - speed) * DRIVING.scan_time + v * 0.12:
			continue
		var x := street.lat_of(i, street.s_of(i) + speed * 0.4)
		if gap < RedlineCar.HANDLING.hull_length:  # beside us: that side is taken
			_crowded = true
			if x > traffic.lat[me]:
				_hi = minf(_hi, x - room)
			else:
				_lo = maxf(_lo, x + room)
			continue
		near.append(STREET - i)
		gaps.append(gap)
		lats.append(x)
		speeds.append(speed)
		lanes.append(x - room)
		lanes.append(x + room)

## The nearest car in front that can be hit now; -1 = nobody in reach.
func _pick_prey(me: int) -> int:
	if _patrol:
		return _pick_player(me)
	var best := -1
	var near := DRIVING.hunt_range
	for k in traffic.ids.size():
		var c := traffic.cars[k]
		if k == me or c.disabled or c.ghost or c.is_wrecked():
			continue
		var gap := traffic.ahead(me, k)
		if gap > 0.0 and gap < near:
			near = gap
			best = k
	return best

## The nearest player still running, in front or behind.
func _pick_player(me: int) -> int:
	var best := -1
	var near := INF
	var mode := session.mode as RedlineBlueLights
	for k in traffic.ids.size():
		if traffic.cars[k].disabled or not mode.running(traffic.ids[k]):
			continue
		var gap := absf(traffic.ahead(me, k))
		if gap < near:
			near = gap
			best = k
	return best

# ---------------------------------------------------------------- one tick

func _drive(car: RedlineCar, me: int, f: InputFrame, done: bool, mode: RedlineMode) -> void:
	var d := DRIVING
	var h := RedlineCar.HANDLING
	var path := line.path
	var i := traffic.idx[me]
	var pos := car.get_kart_position()
	var vel := car.get_velocity()
	var v := Vector2(vel.x, vel.z).length()

	# --- where to
	var look := d.look_base + v * (d.look_time + d.lag) if not _dodging else d.dodge_look
	var j := line.at(i + int(look / line.step))
	var fast := line.offsets[j]
	var half := line.half[j]
	var goal := _lane if not is_nan(_lane) else fast + sin(_phase + _go_ticks * DT * TAU * WANDER_HZ) * d.wander * (1.0 - skill)
	if _seeks_ramps:
		goal = _to_ramp(path.dist_of(i), goal)
	var prey_gap := traffic.ahead(me, _prey) if _prey >= 0 else FAR
	if _prey >= 0 and not done and prey_gap < d.hunt_range:  # where it will be when we get there
		goal = traffic.lat[_prey] + clampf(traffic.side[_prey] * 0.4, -2.0, 2.0)
	if not is_nan(lane_wish):
		goal = lane_wish
	goal = clampf(goal, _lo, _hi) if _lo <= _hi else (_lo + _hi) * 0.5
	goal = clampf(goal, -half, half)
	var settle := lerpf(d.grid_lane_rate, d.lane_rate, clampf(_go_ticks * DT / d.grid_s, 0.0, 1.0))
	var real := traffic.lat[me] - line.offsets[i]  # knocked or run wide: come back in from there, not at once
	if _dodging:
		_shift = goal - fast
	if is_nan(lane_wish):
		_wish_at = NAN
		_shift = move_toward(clampf(_shift, real - d.shift_lead, real + d.shift_lead), goal - fast, settle * DT)
	else:  # across the road from where we are, whatever the fast line does meanwhile
		_wish_at = move_toward(traffic.lat[me] if is_nan(_wish_at) else _wish_at, goal, d.wish_rate * DT)
		_shift = _wish_at - fast
	var aim := path.positions[j] + line.rights[j] * clampf(fast + _shift, -half, half)
	var fwd := car.forward_dir()
	var travel := Vector2(vel.x, vel.z) if v > SPEED_ALPHA and vel.dot(fwd) > 0.0 else Vector2(fwd.x, fwd.z)
	# Steering takes a moment to act: judge it from where the car will be by then.
	travel = travel.rotated(-car.yaw_rate * d.lag)
	if not car.is_drifting():  # out of a slide the car still swings to where the nose points
		travel = travel.rotated(-(car.slip - car.tail) * d.slip_follow)
	var to := Vector2(aim.x - pos.x - vel.x * d.lag, aim.z - pos.z - vel.z * d.lag)
	var bend := 2.0 * sin(clampf(travel.angle_to(to), -PI * 0.5, PI * 0.5)) / maxf(1.0, to.length())  # 1/m, + = right
	if travel.dot(to) < 0.0:
		bend = signf(bend if bend != 0.0 else 1.0) / h.min_radius

	# --- what that asks of the tyres
	var grip := car.max_lateral(v)
	var limit := maxf(grip * h.grip_floor, grip + signf(bend) * RedlineHandling.G * line.lean[i] * h.bank_help)
	var use := absf(bend) * v * v / limit
	var want := signf(bend) * clampf(maxf(use, absf(bend) * h.min_radius), 0.0, 1.0)
	if car.is_drifting():  # sliding: the stick chooses between a wide and a tight arc
		var share := (signf(bend) * car.drift_dir * use - h.drift_turn_min) / (h.drift_turn_max - h.drift_turn_min)
		want = car.drift_dir * clampf(share * 2.0 - 1.0, -1.0, 1.0)
	f.steer = signf(want) * pow(absf(want), 1.0 / h.steer_expo)

	# --- how fast
	var ahead := line.at(i + int(v * d.speed_ahead / line.step))
	var turning := line.bend_left[j] != 0.0
	if turning and not _in_bend:
		var m := d.mistakes[_level] * (1.4 - skill)
		_misjudge = 1.0 + clampf(_rng.randfn(-0.3, 1.0), -2.0, 1.0) * m
	_in_bend = turning
	var off := clampf(absf(_shift) / d.off_line, 0.0, 1.0)
	var ok := lerpf(_v_line[ahead], minf(_v_road[ahead], _v_line[ahead]), off)
	var pace := minf(_pace * _misjudge, d.corner_max) * (d.cruise if done else 1.0)
	ok *= pace * (d.drift_pace if car.is_drifting() else 1.0)
	var top := car.stats.top_speed * (d.straight[_level] - maxf(0.0, _band) * d.band_ahead[_level]) * (d.cruise if done else 1.0)
	if d.straight[_level] < 1.0 or done or _band > 0.0:
		ok = minf(ok, top if not car.nitro_active else FAR)
	ok = minf(ok, _cap)
	if _patrol and _prey >= 0 and not _burning:
		var theirs := maxf(0.0, traffic.speed[_prey])
		if prey_gap < -d.beside:  # in front of them: in the way
			ok = minf(ok, maxf(d.patrol_crawl * minf(1.0, theirs / d.patrol_rolling), theirs * d.patrol_block))
		elif prey_gap < d.patrol_box:  # up to them, and stay
			ok = minf(ok, theirs + d.patrol_nudge + maxf(0.0, prey_gap - RedlineCar.HANDLING.hull_length) * d.patrol_close)
	if _hunts and _prey < 0:
		ok = minf(ok, car.stats.top_speed * d.hunt_wait)
	if use > d.use_max and not car.is_drifting():  # running wide: the bend we need is sharper than this speed allows
		ok = minf(ok, v * sqrt(d.use_max / use))
	var over := v - ok
	if over > 0.0:
		f.throttle = -clampf(over / d.brake_band, 0.0, 1.0) if over > 0.6 else 0.0
	else:
		f.throttle = lerpf(d.hold_gas, 1.0, clampf(-over / d.gas_band, 0.0, 1.0))
	if absf(f.steer) > h.drift_brake_steer - 0.1 and not _wants_drift:
		f.throttle = maxf(f.throttle, -d.turn_pedal)
	if use > d.use_max:  # brakes cost grip exactly where there is none to spare
		f.throttle = maxf(f.throttle, -d.limit_pedal)

	if not _copilot:
		_slide(car, me, f, i, v, limit, use, done)
		_trick(car, f)
		_boost(car, f, i, v, use, pace, done, mode)
	_get_going(car, f, travel.dot(to) > 0.0)

## The lane of a ramp coming up (Stunt Run), else `lane`.
func _to_ramp(s: float, lane: float) -> float:
	for q in RedlineRamps.spots(session.arena as RedlineTrack, true):
		var to := fposmod(float(q["to"]) - s, line.path.length)
		if to < DRIVING.ramp_from:
			return float(q["lane"])
	return lane

## Off a ramp or a big crest some of them show off.
func _trick(car: RedlineCar, f: InputFrame) -> void:
	if car.air_time <= 0.0:
		_flying = false
		return
	if not _flying:
		_flying = true
		_flair = _rng.randf() < lerpf(DRIVING.trick_min, 1.0, maxf(show_off, drift_love))
		_flair_spin = _rng.randf() < 0.4
	if _flair and car.stunt == 0:
		f.steer = 1.0 if f.steer >= 0.0 else -1.0
		f.drift = _flair_spin

# ---------------------------------------------------------------- sliding

func _slide(car: RedlineCar, me: int, f: InputFrame, i: int, v: float, limit: float, use: float, done: bool) -> void:
	var d := DRIVING
	var b := line.at(i + int(v * d.drift_ahead / line.step))
	var left := line.bend_left[b]
	var dir := signf(left)
	if car.is_drifting():
		var still := line.bend_left[i] * car.drift_dir
		var road := line.path.dirs[line.at(i + int(v * d.drift_catch / line.step))]
		var vel := car.get_velocity()
		var to_go := Vector2(vel.x, vel.z).angle_to(Vector2(road.x, road.z)) * car.drift_dir
		_wants_drift = _wants_drift and to_go > absf(car.slip) * d.slip_follow and (not _crowded or show_off > 0.0) and still > lerpf(d.drift_out, 0.0, show_off) and f.steer * car.drift_dir > HOLD_BUTTON_STEER and v > RedlineCar.HANDLING.drift_min_speed and not done
		if _wants_drift:
			f.drift = true
			f.steer = car.drift_dir * maxf(f.steer * car.drift_dir, HOLD_BUTTON_STEER)
		elif f.steer * car.drift_dir > 0.0:  # let go and centre the stick: the car straightens itself
			f.steer = minf(absf(f.steer), RedlineCar.HANDLING.drift_catch_steer * 0.5) * car.drift_dir
		return
	_wants_drift = false
	if done or left == 0.0 or v < d.drift_from or v > d.drift_to:
		return
	if absf(left) < lerpf(lerpf(d.drift_angle_shy, d.drift_angle, drift_love), d.drift_angle_show, show_off):
		return
	if absf(line.curve[b]) * v * v / limit < lerpf(d.drift_use, d.drift_use_show, show_off) or use < lerpf(0.35, 0.0, show_off) or f.steer * dir < 0.0:
		return
	if _crowded and show_off <= 0.0 or not _room_to_slide(me):
		return
	_wants_drift = true
	f.drift = true
	f.steer = dir * maxf(absf(f.steer), RedlineCar.HANDLING.drift_steer + 0.1)

func _room_to_slide(me: int) -> bool:
	for k in traffic.ids.size():
		if k != me and absf(traffic.ahead(me, k)) < DRIVING.drift_clear and absf(traffic.lat[k] - traffic.lat[me]) < DRIVING.drift_room:
			return false
	return true

# ---------------------------------------------------------------- nitro

func _boost(car: RedlineCar, f: InputFrame, i: int, v: float, use: float, pace: float, done: bool, mode: RedlineMode) -> void:
	var d := DRIVING
	_rest = maxi(0, _rest - 1)
	var ready := not done and not car.is_drifting() and not f.drift and v > 10.0
	var far := line.at(i + int(v * d.nitro_view / line.step))
	var mid := line.at(i + int(v * d.nitro_view * 0.5 / line.step))
	var free := minf(_v_line[far], _v_line[mid]) * pace
	if _hunts and not (_patrol and _prey >= 0 and traffic.ahead(traffic.slot(kart_id), _prey) > d.hunt_strike * 1.5):
		_strike(car, f, v, use, free, ready)
		return
	if _burning:
		if not car.nitro_active and _tap <= 0 or not ready or f.throttle < 0.0 or use > d.nitro_let_go or free < v or _cap < v - 1.0:
			_burning = false
			_rest = d.nitro_rest_ticks
	elif ready and _rest <= 0 and f.throttle > 0.5 and use < d.nitro_straight and free > v + d.nitro_spare and _cap > v + d.nitro_spare:
		var last := mode != null and int(mode.state(kart_id).get("laps", 0)) >= mode.laps_total() - 1 \
			and line.path.dists[i] > line.path.length * LAST_LAP_FROM
		var need := maxf(lerpf(d.nitro_save, d.nitro_spend, nitro_habit), d.tank_floor[_level])
		if _band > 0.0:
			need += _band * d.band_ahead[_level] * 5.0  # well ahead: no hurry
		if last:
			need = 0.1
		if car.nitro >= need:
			_burning = true
			_tap = TAP_TICKS
			_blasts = car.nitro >= RedlineCar.HANDLING.blast_tank and _rng.randf() < d.blast_chance[_level] * lerpf(0.5, 1.0, aggression)
			_good_eye = skill >= d.surge_skill and _level > 0 and _rng.randf() < lerpf(0.4, 1.0, skill)
	_tap_nitro(car, f)

## Work the button for what was decided: one tap, and the second at once or on the mark.
func _tap_nitro(car: RedlineCar, f: InputFrame) -> void:
	if not _burning:
		if car.nitro_active:  # a touch of brake puts it out
			f.throttle = minf(f.throttle, OUT_PEDAL)
		return
	f.throttle = maxf(f.throttle, 0.0)
	var mark := car.nitro_mark()
	if _tap > 0:
		_tap -= 1
		f.fire = _tap > 1
	elif car.nitro_level == RedlineCar.BURN and (_blasts or _good_eye and car.nitro < lerpf(mark.x, mark.y, 0.6)):
		_blasts = false
		_good_eye = false
		_tap = TAP_TICKS

## Wreck Run: keep the tank for the last metres behind somebody, then all of it.
func _strike(car: RedlineCar, f: InputFrame, v: float, use: float, free: float, ready: bool) -> void:
	var d := DRIVING
	var gap := traffic.ahead(traffic.slot(kart_id), _prey) if _prey >= 0 else FAR
	var off := absf(traffic.lat[_prey] - traffic.lat[traffic.slot(kart_id)]) if _prey >= 0 else FAR
	if _burning:
		if not car.nitro_active and _tap <= 0 or not ready or use > d.nitro_let_go or gap > d.hunt_strike * 1.5 or free < v:
			_burning = false
			_rest = d.nitro_rest_ticks
	elif ready and _rest <= 0 and gap > 0.0 and gap < d.hunt_strike and off < d.hunt_line and use < d.nitro_straight and free > v and car.nitro >= d.hunt_tank[_level]:
		_burning = true
		_tap = TAP_TICKS
		_blasts = car.nitro >= RedlineCar.HANDLING.blast_tank and _rng.randf() < d.hunt_strong[_level]
		_good_eye = _rng.randf() < d.hunt_strong[_level]
	_tap_nitro(car, f)

# ---------------------------------------------------------------- trouble

func _get_going(car: RedlineCar, f: InputFrame, facing: bool) -> void:
	if _go_ticks < _react:
		f.throttle = 0.0
		f.fire = false
		return
	if _reverse > 0:
		_reverse -= 1
		f.throttle = -1.0
		f.steer = -f.steer
		f.drift = false
		f.fire = false
		return
	if absf(car.get_speed()) < DRIVING.stuck_speed and (f.throttle > 0.0 or _cap < DRIVING.creep) and _go_ticks > NetConstants.TICK_RATE:
		_stuck += 1
		if _stuck > DRIVING.stuck_ticks:
			_stuck = 0
			_reverse = DRIVING.back_ticks * (2 if _cap <= DRIVING.creep else 1)  # room to steer round whoever stands there
	else:
		_stuck = 0
	if not facing:  # spun: slow and round
		f.drift = false
		f.throttle = minf(f.throttle, 0.5) if car.get_speed() < DRIVING.stuck_speed * 5.0 else -0.4
		f.fire = false
