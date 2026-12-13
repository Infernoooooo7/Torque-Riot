class_name BotDriver
extends RefCounted
## Simple AI driver that outputs InputFrames (SPEC §6): seek a crate when empty-handed, then hunt
## the nearest rival and fire when aligned (rear use when chased); otherwise lap the waypoints.
## Avoids walls, backs out when stuck, drifts through wide turns.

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
## Set by MatchSession for combat-aware bots (null = racing line only, as in M1).
var combat: CombatSystem
var kart_id: int = -1
var _prev_fire: bool = false

const HUNT_RANGE := 45.0
const FIRE_ALIGN := 0.12  ## rad
const REAR_THREAT_RANGE := 14.0
## Preferred firing distance window per weapon (m).
const FIRE_WINDOW := {&"rivet_spitter": Vector2(0, 26), &"flare_rocket": Vector2(4, 45),
	&"mortar_pod": Vector2(12, 28), &"bulwark_plate": Vector2(0, 14), &"overdrive_cell": Vector2(8, 40),
	&"bait_crate": Vector2(0, 0)}
const REAR_USERS: Array[StringName] = [&"rivet_spitter", &"mortar_pod", &"bait_crate", &"flare_rocket"]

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
	var fire_now := false
	var rear_now := false
	if combat != null and kart_id != -1 and combat.hull(kart_id) != null:
		var plan := _combat_plan(kart, pos)
		if plan.has("goal"):
			target = plan["goal"]
		fire_now = plan.get("fire", false)
		rear_now = plan.get("rear", false)
	# Fire on a fresh press only (the host fires on the rising edge).
	f.fire = fire_now and not _prev_fire
	f.rear_modifier = rear_now
	_prev_fire = fire_now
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

func _combat_plan(kart: Kart, pos: Vector3) -> Dictionary:
	var h := combat.hull(kart_id)
	var plan := {}
	var beacon := combat.session.mode as BeaconHold
	if beacon != null and not h.smashed:
		if beacon.holder == -1:
			plan["goal"] = beacon.beacon_pos  # grab it
			return plan
		if beacon.holder == kart_id:
			return plan  # keep lapping with it (default racing line)
		if h.weapon == &"" and pos.distance_to(beacon.beacon_pos) > 25.0:
			pass  # far away and unarmed: fall through to crate hunting
		else:
			var hp := beacon.beacon_pos
			plan["goal"] = hp
			var window: Vector2 = FIRE_WINDOW.get(h.weapon, Vector2(0, 30))
			var d := pos.distance_to(hp)
			if h.weapon != &"" and absf(heading_error(kart, hp)) < FIRE_ALIGN and d >= window.x and d <= window.y:
				plan["fire"] = true
			return plan
	if h.weapon == &"":
		var best_d := INF
		for cid: int in combat.crates:
			var c: Dictionary = combat.crates[cid]
			var d := pos.distance_to(c["pos"])
			if c["active"] and d < best_d:
				best_d = d
				plan["goal"] = c["pos"]
		return plan
	var enemy := -1
	var enemy_d := INF
	var chaser := -1
	for id in combat.live_karts():
		if id == kart_id:
			continue
		var ep := combat.kart(id).get_kart_position()
		var d := pos.distance_to(ep)
		var to := ep - pos
		if to.dot(kart.forward_dir()) < 0.0 and d < REAR_THREAT_RANGE:
			chaser = id
		if d < enemy_d and d < HUNT_RANGE:
			enemy_d = d
			enemy = id
	if chaser != -1 and REAR_USERS.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	if enemy == -1:
		return plan
	var ep2 := combat.kart(enemy).get_kart_position()
	plan["goal"] = ep2
	var window: Vector2 = FIRE_WINDOW.get(h.weapon, Vector2(0, 30))
	if absf(heading_error(kart, ep2)) < FIRE_ALIGN and enemy_d >= window.x and enemy_d <= window.y:
		plan["fire"] = true
	return plan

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
