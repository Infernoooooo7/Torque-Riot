extends BaseWeapon
## Overdrive Cell: instant tier-3 boost / rear: brake-dash sideways dodge (towards the steer side).

const DODGE_FORWARD_KEEP := 0.6  ## fraction of forward speed kept by the brake-dash

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, _tick: int) -> void:
	var k := cs.kart(kart_id)
	if not rear:
		k.apply_boost(3)
		return
	var side := 1.0 if k.get_input().steer >= 0.0 else -1.0
	var right := k.forward_dir().cross(Vector3.UP).normalized()
	var fwd_speed := k.get_speed()
	var dv := right * side * def.speed - k.forward_dir() * fwd_speed * (1.0 - DODGE_FORWARD_KEEP)
	k.apply_knockback(dv, 0.0)
