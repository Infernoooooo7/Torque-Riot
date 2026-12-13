extends BaseWeapon
## Bait Crate: a fake Scrap Crate that explodes on whoever drives into it (not its owner).
## Forward: lobbed ahead / rear: dropped behind.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var k := cs.kart(kart_id)
	var p := k.get_kart_position() + (-k.forward_dir() * def.rear_range if rear else k.forward_dir() * def.range)
	cs.spawn_entity(WorldEntity.Kind.BAIT, kart_id, cs.ground_at(p), def.radius, def.arm_time, def.lifetime, tick)
