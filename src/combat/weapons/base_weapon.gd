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

## Firing direction. With aim assist on, bends toward the rival CombatSystem.assist_target picks
## (leading it by `speed` m/s for projectiles); otherwise straight ahead / behind.
static func aim(cs: CombatSystem, kart_id: int, rear: bool, speed: float = 0.0) -> Vector3:
	var k := cs.kart(kart_id)
	var base := -k.forward_dir() if rear else k.forward_dir()
	var t := cs.assist_target(kart_id, rear)
	if t == -1:
		return base
	var other := cs.kart(t)
	var to := other.get_kart_position() - k.get_kart_position()
	if speed > 0.0:
		to += other.get_velocity() * (to.length() / speed)
	to.y = 0.0
	return to.normalized() if to.length() > 0.01 else base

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
