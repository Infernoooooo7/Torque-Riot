class_name RedlineThumbPlayer
extends RefCounted
## A person on a phone, as far as steering goes: LEFT or RIGHT fully down or nothing, automatic gas, and a
## reaction time. It looks down the road, presses when the car will miss it and lets go when it lines up.
## `brakes` = also presses BRAKE when a bend is far too fast.

const REACTION := 9  ## ticks between seeing and pressing (150 ms)
const LOOK_BASE := 8.0  ## m
const LOOK_TIME := 0.75  ## s down the road
const LINE_SHARE := 0.5  ## how much of the fast line it dares: people keep off the walls
const PRESS := 0.45  ## share of the car's turning it must need before a thumb goes down
const LET_GO := 0.15
const TOO_FAST := 1.12  ## share of the bend's speed at which even a beginner brakes

var line: RedlineRaceLine
var brakes: bool
var _queue: Array[InputFrame] = []
var _held: float = 0.0
var _plan: PackedFloat32Array

func _init(p_line: RedlineRaceLine, car: RedlineCar, p_brakes: bool) -> void:
	line = p_line
	brakes = p_brakes
	_plan = line.speeds(car, 0.8)
	for i in REACTION:
		_queue.append(InputFrame.make(1.0))

func think(car: RedlineCar, sample: int) -> InputFrame:
	var v := car.get_velocity()
	var speed := maxf(1.0, Vector2(v.x, v.z).length())
	var look := LOOK_BASE + speed * LOOK_TIME
	var i := posmod(sample + roundi(look / line.step), line.count)
	var to := line.path.positions[i] + line.rights[i] * line.offsets[i] * LINE_SHARE - car.get_kart_position()
	var dir := Vector2(v.x, v.z).normalized() if speed > 5.0 else Vector2(-sin(car.heading), -cos(car.heading))
	var off := dir.angle_to(Vector2(to.x, to.z))  # + = to the right (x right, z towards us)
	var need := 2.0 * sin(clampf(off, -1.4, 1.4)) / maxf(look, 1.0) * speed  # rad/s
	var can := car.max_lateral(speed) / speed
	var share := need / can
	if _held != 0.0 and share * _held < LET_GO:
		_held = 0.0
	if _held == 0.0 and absf(share) > PRESS:
		_held = signf(share)
	var fast := brakes and speed > _plan[posmod(sample + roundi(speed * 0.15 / line.step), line.count)] * TOO_FAST
	_queue.append(InputFrame.make(-1.0 if fast else 1.0, _held))
	return _queue.pop_front()

## A race alone on `track` with this player at the wheel; the caller waits for finished().
static func race(parent: Node, track: String, car_id: String, brakes: bool, laps: int, weather: String = "clear",
		grip: float = 1.0) -> RedlinePace:
	var p := RedlinePace.new()
	parent.add_child(p)
	p.start({"track": track, "race_laps": laps, "bots": 0, "weather": weather,
		"players": {1: {"name": "Thumb", "look": {RedlineCars.LOOK_KEY: {"car": car_id, "levels": {}}}}}})
	var s := p.session
	var car := s.karts[s.local_kart_id] as RedlineCar
	car.stats.grip *= grip
	var me := RedlineThumbPlayer.new(p.mode.traffic.line, car, brakes)
	s.input_source = func(tick: int) -> InputFrame:
		p.mode.traffic.update(s, tick)
		return me.think(car, p.mode.traffic.idx[p.mode.traffic.slot(s.local_kart_id)])
	return p
