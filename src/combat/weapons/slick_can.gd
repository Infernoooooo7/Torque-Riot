extends BaseWeapon
## Slick Can: oil patch (low grip, 8 s) lobbed ahead / dropped behind (SPEC §4, §5.4).

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var k := cs.kart(kart_id)
	var p := k.get_kart_position() + (-k.forward_dir() * def.rear_range if rear else k.forward_dir() * def.range)
	var r := def.rear_radius if rear else def.radius
	cs.spawn_entity(WorldEntity.Kind.OIL, kart_id, cs.ground_at(p), r, 0.0, cs.mode.zone_life, tick)
