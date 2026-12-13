extends BaseWeapon
## Flare Rocket: straight projectile with small splash / rear: decoy flare that pulls enemy rockets for 2 s.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	if rear:
		var at := cs.ground_at(muzzle(cs, kart_id, true))
		cs.spawn_entity(WorldEntity.Kind.DECOY, kart_id, at, 0.0, 0.0, def.rear_duration, tick)
		return
	var dir := aim(cs, kart_id, false, def.speed)
	cs.spawn_projectile(Projectile.Kind.ROCKET, kart_id, muzzle(cs, kart_id, false), dir * def.speed,
		Vector3.ZERO, 0.0, def.radius, def.range, tick)
