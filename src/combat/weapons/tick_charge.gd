extends BaseWeapon
## Tick Charge: sticky 6 s timer bomb (SPEC §4). Forward: thrown, sticks to the first kart it
## touches (a miss lands as a trap). Rear: sticky trap dropped behind; first rival to touch holds it.
## Ramming passes it on; when it blows, the holder is smashed.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	if cs.tick_holder != -1:
		return  # one live Tick Charge at a time
	if rear:
		var k := cs.kart(kart_id)
		var p := k.get_kart_position() - k.forward_dir() * def.rear_range
		cs.spawn_entity(WorldEntity.Kind.TICK_TRAP, kart_id, cs.ground_at(p), def.rear_radius, def.arm_time, def.lifetime, tick)
		return
	var pid := cs.spawn_projectile(Projectile.Kind.ROCKET, kart_id, muzzle(cs, kart_id, false),
		aim(cs, kart_id, false) * def.speed, Vector3.ZERO, 0.0, 0.0, def.range, tick)
	cs.make_sticky(pid)
