extends BaseWeapon
## Magnet Pulse: telegraphed 3 s vortex that pulls karts and rockets, then pops with a hit
## (SPEC §4). Forward: placed ahead / rear: dropped behind.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var k := cs.kart(kart_id)
	var p := k.get_kart_position() + (-k.forward_dir() * def.rear_range if rear else k.forward_dir() * def.range)
	var r := def.rear_radius if rear else def.radius
	var life := def.rear_duration if rear else def.duration
	cs.spawn_entity(WorldEntity.Kind.MAGNET, kart_id, cs.ground_at(p), r, def.arm_time, life, tick)
