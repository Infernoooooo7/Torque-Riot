class_name RedlineDriving
extends Resource
## How REDLINE rivals drive: every number of RedlineDriver, and what the difficulty changes. Values live
## in data/redline/driving.tres.

@export_group("Difficulty (easy, normal, hard)")
@export var ids: Array[String] = []
@export var corner: Array[float] = []  ## share of a bend's limit speed a middling driver uses
@export var straight: Array[float] = []  ## share of top speed used on the straights
@export var tank_floor: Array[float] = []  ## tank kept back before lighting the nitro
@export var mistakes: Array[float] = []  ## share of speed a bend can be misjudged by
@export var perfect_starts: Array[float] = []  ## chance of one, for a perfect driver
@export var band_ahead: Array[float] = []  ## share of pace given up when well ahead of the best human...
@export var band_behind: Array[float] = []  ## ...and found (up to the driver's own limit) when well behind
@export var skill_corner: float  ## corner share between the worst and the best driver
@export var corner_max: float  ## nobody plans above this share of the limit
@export var band_from: float  ## s of gap where the pace starts to change
@export var band_full: float  ## s of gap where it has changed all the way
@export var cruise: float  ## share of pace after the flag

@export_group("Line and steering")
@export var look_base: float  ## m
@export var look_time: float  ## s of travel looked ahead
@export var lag: float  ## s from the stick to the car turning
@export var slip_follow: float  ## share of a slide's angle the travel still turns by when the tyres bite
@export var car_room: float  ## m from a car's centre to the edge of the road it keeps
@export var lane_rate: float  ## m/s it moves across the road
@export var shift_lead: float  ## m the wanted place across the road may be ahead of the real one
@export var wish_rate: float  ## m/s across the road to a lane the player picked (auto steer)
@export var grid_lane_rate: float  ## m/s it may move across just after the start...
@export var grid_s: float  ## s until everybody has found a place
@export var wander: float  ## m the line of the worst driver drifts about
@export var off_line: float  ## m off the line from which a bend counts as the road's own radius

@export_group("Speed")
@export var brake_use: float  ## share of the brakes a braking point is planned with
@export var speed_ahead: float  ## s ahead the wanted speed is read
@export var brake_band: float  ## m/s too fast that means full brakes
@export var gas_band: float  ## m/s too slow that means full gas
@export var hold_gas: float  ## gas that roughly holds speed in a bend
@export var use_max: float  ## share of the grip limit a correction may ask for before slowing down
@export var wet_care: float  ## share of the grip left alone on a soaked road, where the tail moves about
@export var limit_pedal: float  ## most brake while asking for all the grip
@export var turn_pedal: float  ## most brake while steering hard (more would throw the tail out)

@export_group("Drift")
@export var drift_use: float  ## share of the grip limit a bend must need
@export var drift_angle: float  ## rad of bend left for the keenest slider
@export var drift_angle_shy: float  ## ...and for the shyest
@export var drift_from: float  ## m/s
@export var drift_to: float  ## m/s
@export var drift_ahead: float  ## s before the bend it is started
@export var drift_catch: float  ## s ahead: caught once the nose points where the road goes there
@export var drift_out: float  ## rad of bend left when it is caught
@export var drift_pace: float  ## a sliding car turns tighter: bend speed times this
@export var drift_room: float  ## m sideways to other cars
@export var drift_clear: float  ## m along the road to other cars
@export var drift_angle_show: float = 0.2  ## drift_angle when sliding is the point (Drift Attack)
@export var drift_use_show: float = 0.25  ## drift_use then

@export_group("Nitro")
@export var nitro_straight: float  ## share of the grip in use that still counts as straight
@export var nitro_let_go: float  ## ...and the share at which a burn is ended
@export var nitro_view: float  ## s of road ahead that must allow more speed
@export var nitro_spare: float  ## m/s it must allow
@export var nitro_save: float  ## tank a driver who saves waits for
@export var nitro_spend: float  ## tank one who doesn't
@export var nitro_rest_ticks: int  ## ticks between two burns
@export var surge_skill: float  ## drivers at least this good hit the mark with a second tap
@export var blast_chance: Array[float] = []  ## with a full tank, by level

@export_group("Other cars")
@export var plan_ticks: int  ## ticks between looks at the traffic
@export var scan_time: float  ## s of closing speed looked ahead
@export var scan_min: float  ## m
@export var beside: float  ## m along the road that is still side by side
@export var beside_time: float  ## s ahead that a car we close in on already counts
@export var room: float  ## m between centres when passing
@export var room_shy: float  ## m more for the least aggressive
@export var room_slide: float  ## m more when either car is sideways
@export var gap: float  ## m between centres kept behind a car
@export var gap_human: float  ## m more behind a player
@export var follow_rate: float  ## 1/s speed difference per m of gap
@export var creep: float  ## m/s it always may do to get round a car that stands in the way
@export var dodge_look: float  ## m it aims ahead while doing so
@export var tow_pull: float  ## how much a tow draws a driver behind a car
@export var defend_gap: float  ## m behind
@export var defend_shift: float  ## m moved over, times aggression

@export_group("Hunting")
@export var hunt_range: float  ## m ahead a car is worth going after (Wreck Run)
@export var hunt_strike: float  ## m: nearer than this the nitro goes on
@export var hunt_line: float  ## m beside the prey that still hits
@export var hunt_tank: Array[float]  ## a tank worth striking with, per difficulty
@export var hunt_strong: Array[float]  ## chance of a second tap for more force
@export var hunt_wait: float  ## share of the speed kept with nobody in reach: the others come up

@export_group("Patrol")
@export var patrol_box: float  ## m behind a player where it matches speeds instead of storming past
@export var patrol_nudge: float  ## m/s faster than them there: it leans on the bumper
@export var patrol_close: float  ## 1/s: and this much more for every m still between
@export var patrol_block: float  ## share of the player's speed it keeps when in front of them
@export var patrol_crawl: float  ## m/s it keeps there at least...
@export var patrol_rolling: float  ## ...as long as the player does this many m/s; it stops with one who stops

@export_group("Trouble")
@export var stuck_speed: float  ## m/s
@export var stuck_ticks: int
@export var back_ticks: int
@export var react_min: float  ## s after GO, best driver
@export var react_max: float  ## s, worst

func level(id: String) -> int:
	return maxi(0, ids.find(id)) if ids.has(id) else ids.find("normal")
@export_range(0.0, 1.0) var trick_min: float  ## chance that the driver with the least flair does a trick off a jump
@export var ramp_from: float  ## m before a ramp's lip that a rival who wants it lines up
