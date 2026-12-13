extends BaseWeapon
## Rivet Spitter: hitscan-ish burst in a forward cone / short suppressing spray behind.
## One burst lands at most one hit (on the nearest kart in the cone).

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, _tick: int) -> void:
	var dir := aim(cs, kart_id, rear)
	var reach := def.rear_range if rear else def.range
	var half_angle := def.rear_radius if rear else def.radius
	var target := cone_target(cs, kart_id, dir, reach, half_angle)
	var from := muzzle(cs, kart_id, rear)
	var to := from + dir * reach
	if target != -1:
		to = cs.kart(target).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT
		cs.try_hit(target, kart_id, cs.kart(kart_id).get_kart_position())
	cs.emit_shot(kart_id, from, to, CombatSystem.SHOT_KART if target != -1 else CombatSystem.SHOT_MISS)
