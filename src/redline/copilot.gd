class_name RedlineCopilot
extends RefCounted
## Auto steer: the rivals' driving, without their mind of their own, keeps your car on the road and slows it
## for bends. A push left or right moves over a lane; with a ramp coming up on that side it takes the ramp.

const LANES := 1  ## lanes either side of the fast line
const LANE_SHARE := 0.62  ## of the half width that a side lane lies out
const RAMP_VIEW := 260.0  ## m
const COMMIT := 40.0  ## m before a ramp: not lined up by now = go round it
const LINED_UP := 1.7  ## m
const PUSH := 0.5  ## a stick or arrow this far over is a push
const SLIDE_STEER := 0.7  ## what a slide starts with where the road is straight
const LIGHT_BRAKE := -0.35  ## with the nitro lit, gentler braking than this is left out

var session: MatchSession
var kart_id: int
var lane: int = 0  ## -LANES .. LANES, 0 = the fast line
var _driver: RedlineDriver
var _pushed: bool = false
var _ramp: Dictionary = {}

func _init(p_session: MatchSession, p_kart_id: int) -> void:
	session = p_session
	kart_id = p_kart_id
	_driver = RedlineDriver.new(session.arena.get_waypoints())
	_driver.setup_race(session, kart_id, -1)
	_driver.be_copilot()

## Fill in steering and pedals; `push` is the player's own left/right (-1 .. 1).
func steer(f: InputFrame, push: float) -> void:
	var car := session.karts.get(kart_id) as RedlineCar
	var track := session.arena as RedlineTrack
	if car == null or track == null or car.disabled:
		return
	if not car.grounded and car.air_time > RedlineRamps.RULES.from_air:
		f.steer = push  # tricks
		_pushed = absf(push) >= PUSH  # still held on landing: not a lane
		return
	_pick(car, track, push)
	var own := _driver.think(car, session.tick)
	f.steer = own.steer
	if f.drift and not car.is_drifting() and absf(f.steer) <= RedlineCar.HANDLING.drift_steer:
		f.steer = SLIDE_STEER * _bend_side(car, track)
	if own.throttle < 0.0 and (not car.nitro_active or own.throttle < LIGHT_BRAKE):
		f.throttle = minf(f.throttle, own.throttle)

func _pick(car: RedlineCar, track: RedlineTrack, push: float) -> void:
	var side := signi(roundi(push)) if absf(push) >= PUSH else 0
	var i := track.path.closest(car.get_kart_position())
	var s := track.path.dist_of(i)
	if side != 0 and not _pushed:
		lane = clampi(lane + side, -LANES, LANES)
		_ramp = _ramp_on(track, s, side) if lane != 0 else {}
	_pushed = side != 0
	var to := _to_go(track, s, _ramp) if not _ramp.is_empty() else 0.0
	var missed := to < COMMIT and absf(track.path.lateral(car.get_kart_position(), i) - float(_ramp.get("lane", 0.0))) > LINED_UP
	if not _ramp.is_empty() and (missed or to > RAMP_VIEW):  # no good, or behind us
		_ramp = {}
		lane = 0
	if lane == 0:
		_driver.lane_wish = NAN
	elif not _ramp.is_empty():
		_driver.lane_wish = float(_ramp["lane"])
	else:
		_driver.lane_wish = lane * track.path.width_at(i) * 0.5 * LANE_SHARE

func _ramp_on(track: RedlineTrack, s: float, side: int) -> Dictionary:
	for q in RedlineRamps.spots(track, bool(track.get_meta(RedlineRamps.ALL, false))):
		var off := float(q["lane"]) - track.line_offset(track.path.index_at(float(q["from"])))
		if _to_go(track, s, q) < RAMP_VIEW and signi(roundi(off)) == side:
			return q
	return {}

static func _to_go(track: RedlineTrack, s: float, ramp: Dictionary) -> float:
	return fposmod(float(ramp["from"]) - s, track.path.length)

func _bend_side(car: RedlineCar, track: RedlineTrack) -> float:
	var line := RedlineRaceLine.of(track)
	var left := line.bend_left[line.at(track.path.closest(car.get_kart_position()) + int(car.get_speed() * 0.5 / line.step))]
	return -1.0 if left < 0.0 else 1.0
