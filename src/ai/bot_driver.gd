class_name BotDriver
extends RefCounted
## Simple AI driver that outputs InputFrames (SPEC §6). M1: follow a waypoint loop, avoid walls,
## back out when stuck, drift through wide turns. M3 adds crate/target seeking and firing.

const WORLD_MASK := 1
const ARRIVE_DIST := 7.0
const STEER_FULL_ANGLE := 0.6  ## rad of heading error for full steer
const LOOK_AHEAD := 7.0  ## m, wall probe
const STUCK_SPEED := 1.0
const STUCK_TICKS := 60
const REVERSE_TICKS := 50

var waypoints: PackedVector3Array
var index: int = 0
var visited: int = 0
var _stuck: int = 0
var _reverse: int = 0
var _seq: int = 0

func _init(p_waypoints: PackedVector3Array, start_index: int = 0) -> void:
	waypoints = p_waypoints
	index = start_index % maxi(1, waypoints.size())

func think(kart: Kart, tick: int) -> InputFrame:
	var f := InputFrame.new()
	_seq += 1
	f.seq = _seq
	f.tick = tick
	if waypoints.is_empty():
		return f
	var pos := kart.get_kart_position()
	var target := waypoints[index]
	if Vector2(pos.x - target.x, pos.z - target.z).length() < ARRIVE_DIST:
		index = (index + 1) % waypoints.size()
		visited += 1
		target = waypoints[index]
	var err := heading_error(kart, target)
	if _reverse > 0:
		_reverse -= 1
		f.throttle = -1.0
		f.steer = -signf(err) if absf(err) > 0.05 else 1.0
		return f
	f.steer = clampf(-err / STEER_FULL_ANGLE, -1.0, 1.0)
	f.throttle = 1.0 if absf(err) < 1.2 else 0.5
	var wall := _wall_ahead(kart)
	if wall:
		f.steer = 1.0 if f.steer >= 0.0 else -1.0
		f.throttle = 0.6
	f.drift = absf(err) > 0.5 and absf(err) < 1.3 and kart.get_speed() > kart.tuning.drift_min_speed + 3.0
	if absf(kart.get_speed()) < STUCK_SPEED and f.throttle > 0.0:
		_stuck += 1
		if _stuck > STUCK_TICKS:
			_stuck = 0
			_reverse = REVERSE_TICKS
	else:
		_stuck = 0
	return f

## Signed heading error to a point: positive = target is to the left (counter-clockwise).
static func heading_error(kart: Kart, target: Vector3) -> float:
	var d := target - kart.get_kart_position()
	var desired := atan2(-d.x, -d.z)
	return angle_difference(kart.heading, desired)

func _wall_ahead(kart: Kart) -> bool:
	var space := kart.ball.get_world_3d().direct_space_state
	var from := kart.ball.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from + kart.forward_dir() * LOOK_AHEAD, WORLD_MASK)
	var hit := space.intersect_ray(q)
	return not hit.is_empty() and (hit["normal"] as Vector3).dot(Vector3.UP) < Kart.MIN_GROUND_DOT
