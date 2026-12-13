extends BaseWeapon
## Mortar Pod: 3 telegraphed arcing shells ahead / rear: 3 proximity mines dropped behind.

const SPREAD_STEP := 5.0  ## m between shells / mines along the line

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var k := cs.kart(kart_id)
	if rear:
		for i in def.count:
			var p := k.get_kart_position() - k.forward_dir() * (MUZZLE_FORWARD + i * def.rear_range)
			cs.spawn_entity(WorldEntity.Kind.MINE, kart_id, cs.ground_at(p), def.rear_radius, def.arm_time,
				def.lifetime, tick)
		return
	var origin := muzzle(cs, kart_id, false)
	var dir := aim(cs, kart_id, false)  # aim assist turns the shell line toward a rival
	for i in def.count:
		var dist := def.range + (i - (def.count - 1) * 0.5) * SPREAD_STEP
		var target := cs.ground_at(k.get_kart_position() + dir * dist)
		cs.spawn_projectile(Projectile.Kind.SHELL, kart_id, origin, Vector3.ZERO, target, def.duration,
			def.radius, 0.0, tick)
