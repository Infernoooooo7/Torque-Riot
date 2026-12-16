class_name BaseWeapon
extends RefCounted
## Weapon behaviours are static: fire(cs, kart_id, def, rear, seed, tick) runs on the host only and
## spawns things through CombatSystem helpers (which replicate them as events).

const MUZZLE_HEIGHT := 0.6  ## m above the kart contact point
const MUZZLE_FORWARD := 1.4  ## m ahead of / behind the kart

static func muzzle(cs: CombatSystem, kart_id: int, rear: bool) -> Vector3:
	var k := cs.kart(kart_id)
	var dir := -k.forward_dir() if rear else k.forward_dir()
	return k.get_kart_position() + Vector3.UP * MUZZLE_HEIGHT + dir * MUZZLE_FORWARD

const LEAD_EPSILON := 0.001

## Firing direction. With aim assist on, bends toward the rival CombatSystem.assist_target picks; a
## projectile (`speed` m/s) is aimed from its muzzle at where it meets that rival (intercept_time),
## unless the lead would swing it past the assist's hard cap. Otherwise straight ahead / behind.
static func aim(cs: CombatSystem, kart_id: int, rear: bool, speed: float = 0.0) -> Vector3:
	var k := cs.kart(kart_id)
	var base := -k.forward_dir() if rear else k.forward_dir()
	var t := cs.assist_target(kart_id, rear)
	if t == -1:
		return base
	var other := cs.kart(t)
	# Hitscan measures from the kart, like its own cone_target; a projectile flies from the muzzle.
	var from := muzzle(cs, kart_id, rear) if speed > 0.0 else k.get_kart_position()
	var to := other.get_kart_position() - from
	to.y = 0.0
	if speed > 0.0:
		var meet := intercept_time(from, other.get_kart_position(), other.get_velocity(), speed)
		if meet > 0.0:
			var vel := other.get_velocity()
			var led := to + Vector3(vel.x, 0.0, vel.z) * meet
			if rad_to_deg(led.angle_to(base)) <= CombatSystem.ASSIST_MAX_DEG:
				to = led
	return to.normalized() if to.length() > 0.01 else base

## Seconds until a shot leaving `from` at `speed` m/s meets a rival now at `at` moving at `vel` (flat,
## steady), or -1 if it can't catch them: the exact root of |at - from + vel t| = speed t, so a car
## turning away is led as far as it really needs (a one-step guess under-leads it and misses).
static func intercept_time(from: Vector3, at: Vector3, vel: Vector3, speed: float) -> float:
	var p := Vector3(at.x - from.x, 0.0, at.z - from.z)
	var v := Vector3(vel.x, 0.0, vel.z)
	var a := v.dot(v) - speed * speed
	var b := 2.0 * p.dot(v)
	var c := p.dot(p)
	if absf(a) < LEAD_EPSILON:  # as fast as the shot: only a closing rival can be met
		return -c / b if b < 0.0 else -1.0
	var disc := b * b - 4.0 * a * c
	if disc < 0.0:
		return -1.0
	var r := sqrt(disc)
	var best := INF
	for root: float in [(-b - r) / (2.0 * a), (-b + r) / (2.0 * a)]:
		if root > 0.0 and root < best:
			best = root
	return best if best < INF else -1.0

## Nearest live enemy inside a cone (half-angle deg) within range with line of sight, or -1.
static func cone_target(cs: CombatSystem, kart_id: int, dir: Vector3, reach: float, half_angle_deg: float) -> int:
	var from := cs.kart(kart_id).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT
	var best := -1
	var best_d := INF
	for id in cs.live_karts():
		if id == kart_id or not cs.session.mode.allows_damage(kart_id, id):
			continue
		var to := cs.kart(id).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT - from
		var d := to.length()
		if d > reach or d < 0.01:
			continue
		if rad_to_deg(Vector3(to.x, 0, to.z).angle_to(Vector3(dir.x, 0, dir.z))) > half_angle_deg:
			continue
		var q := PhysicsRayQueryParameters3D.create(from, from + to, CombatSystem.WORLD_MASK)
		if not cs.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		if d < best_d:
			best_d = d
			best = id
	return best
