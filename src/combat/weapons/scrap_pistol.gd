extends BaseWeapon
## Scrap Pistol (always-loaded sidearm): one rivet at the nearest rival in a narrow cone. Rivets
## chip: every def.count hits within CombatSystem.CHIP_WINDOW_S take one plate, so the pistol
## gives Fire something to do without out-gunning crate weapons.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var dir := aim(cs, kart_id, rear)
	var reach := def.rear_range if rear else def.range
	var half_angle := def.rear_radius if rear else def.radius
	var target := cone_target(cs, kart_id, dir, reach, half_angle)
	var from := muzzle(cs, kart_id, rear)
	var to := from + dir * reach
	if target != -1:
		to = cs.kart(target).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT
		cs.pistol_chip(target, kart_id, tick)
	cs.emit_shot(kart_id, from, to)
