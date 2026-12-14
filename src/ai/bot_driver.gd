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
## 1 = M3 behaviour (kept as the benchmark opponent), 2 = M6 (leads shots, picks weak targets,
## knows every weapon's range). Set by MatchSession from settings "bot_level".
var level: int = 2
## Arena layout scale (GreyboxArena.layout_scale): search ranges grow with the yard (2026-12-14).
var reach_scale: float = 1.0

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
		var plan := _combat_plan(kart, pos) if level < 2 else _combat_plan_v2(kart, pos)
		if plan.has("goal"):
			target = plan["goal"]
		# Mode objectives (bolts, the Tick Tock bomb) win over wandering; an armed bot still fires.
		var m := combat.session.mode
		if m.has_method("bot_goal") and (combat.hull(kart_id).weapon == &"" or m is TickTock):
			var g: Variant = m.call("bot_goal", kart_id, pos)
			if g is Vector3:
				target = g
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
		if h.weapon == &"" and pos.distance_to(beacon.beacon_pos) > 25.0 * reach_scale:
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
		if d < enemy_d and d < HUNT_RANGE * reach_scale:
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

# ---------------------------------------------------------------- level 2 (M6)

## M6 bots: every weapon's real range, lead moving targets with projectile weapons, prefer weak or
## close rivals and skip shielded ones, aim tolerance from the target's size at that distance.
const TARGET_HALF_WIDTH := 1.4  ## m, a kart seen side-on, plus margin
const ALIGN_MIN := 0.08  ## rad
const ALIGN_MAX := 0.35
const WEAK_TARGET_BIAS := 0.6  ## one-plate rivals look this much closer
const SHIELDED_BIAS := 3.0
const FIRE_WINDOW_V2 := {&"rivet_spitter": Vector2(0, 28), &"flare_rocket": Vector2(3, 55),
	&"mortar_pod": Vector2(10, 24), &"bulwark_plate": Vector2(0, 10), &"overdrive_cell": Vector2(4, 30),
	&"tick_charge": Vector2(0, 26), &"magnet_pulse": Vector2(0, 13), &"slick_can": Vector2(6, 12),
	&"tar_lobber": Vector2(6, 12), &"bait_crate": Vector2(0, 0)}
const REAR_USERS_V2: Array[StringName] = [&"rivet_spitter", &"mortar_pod", &"bait_crate", &"flare_rocket",
	&"slick_can", &"tar_lobber", &"tick_charge"]

## Pickups that can't smash anyone: use them at once (behind, as a hazard) so the slot is free for
## the next crate.
const UTILITY_V2: Array[StringName] = [&"slick_can", &"tar_lobber"]  ## bait is a trap: kept for chasers
const SHIELD_DETOUR := 18.0  ## m: L2 bots fetch a shield pickup this close when their bar is empty
const TURN_COST := 20.0  ## m of extra distance per radian of turning, when choosing goals (tuned over 15 seeds)

func _combat_plan_v2(kart: Kart, pos: Vector3) -> Dictionary:
	var h := combat.hull(kart_id)
	if combat.session.mode is BeaconHold:
		return _combat_plan(kart, pos)  # beacon logic is shared
	var plan := {}
	if h.shield_hp <= 0.0:  # an empty shield bar and a pickup close by: grab it
		var best_s := SHIELD_DETOUR * reach_scale
		for sid: int in combat.shield_pickups:
			var sp := (combat.shield_pickups[sid] as Node3D).global_position
			var ds := pos.distance_to(sp)
			if ds < best_s:
				best_s = ds
				plan["goal"] = sp
		if plan.has("goal"):
			return plan
	if h.weapon == &"":
		# On the way to a crate, snipe with the always-loaded Scrap Pistol when a rival lines up.
		if combat.mode.sidearm:
			var pd := CombatSystem.weapon_def(CombatSystem.SIDEARM_ID)
			for id in combat.live_karts():
				if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
					continue
				var ep := combat.kart(id).get_kart_position()
				var d := pos.distance_to(ep)
				if d <= pd.range and absf(heading_error(kart, ep)) < deg_to_rad(pd.radius):
					plan["fire"] = true
					break
		var best_c := INF
		for cid: int in combat.crates:
			var c: Dictionary = combat.crates[cid]
			var cost: float = pos.distance_to(c["pos"]) + TURN_COST * absf(heading_error(kart, c["pos"]))
			if c["active"] and cost < best_c:
				best_c = cost
				plan["goal"] = c["pos"]
		if not plan.has("goal") and combat.mode.sidearm:
			# Every crate is respawning (12 s): go after the nearest rival with the pistol instead.
			var best_e := HUNT_RANGE * reach_scale
			for id in combat.live_karts():
				if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
					continue
				var ep := combat.kart(id).get_kart_position()
				if pos.distance_to(ep) < best_e:
					best_e = pos.distance_to(ep)
					plan["goal"] = ep
		return plan
	if UTILITY_V2.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	var enemy := -1
	var best := INF
	var chaser := -1
	for id in combat.live_karts():
		if id == kart_id or not combat.session.mode.allows_damage(kart_id, id):
			continue
		var other := combat.kart(id)
		if other.ghost:
			continue
		var ep := other.get_kart_position()
		var d := pos.distance_to(ep)
		if (ep - pos).dot(kart.forward_dir()) < 0.0 and d < REAR_THREAT_RANGE:
			chaser = id
		var oh := combat.hull(id)
		var score := (d + TURN_COST * absf(heading_error(kart, ep))) \
			* (WEAK_TARGET_BIAS if oh.plates <= 1 else 1.0) * (SHIELDED_BIAS if oh.is_shielded() else 1.0)
		if score < best and d < HUNT_RANGE * reach_scale:
			best = score
			enemy = id
	if chaser != -1 and REAR_USERS_V2.has(h.weapon):
		plan["fire"] = true
		plan["rear"] = true
		return plan
	if enemy == -1:
		return plan
	var target := combat.kart(enemy)
	var ep2 := target.get_kart_position()
	var d2 := pos.distance_to(ep2)
	var def := CombatSystem.weapon_def(h.weapon)
	var aim := ep2
	if def != null and def.speed > 0.0:
		aim = ep2 + target.get_velocity() * (d2 / def.speed)  # lead the shot
	plan["goal"] = aim
	var window: Vector2 = FIRE_WINDOW_V2.get(h.weapon, Vector2(0, 30))
	var tol := clampf(atan2(TARGET_HALF_WIDTH, maxf(d2, 0.1)), ALIGN_MIN, ALIGN_MAX)
	if h.weapon == &"rivet_spitter" and def != null:
		tol = maxf(tol, deg_to_rad(def.radius))  # hitscan cone half-angle
	if absf(heading_error(kart, aim)) < tol and d2 >= window.x and d2 <= window.y:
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
