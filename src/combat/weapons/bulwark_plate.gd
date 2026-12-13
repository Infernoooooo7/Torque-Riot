extends BaseWeapon
## Bulwark Plate: 5 s full shield, ramming while shielded smashes / rear: rear-only shield that reflects one projectile.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, _tick: int) -> void:
	if rear:
		cs.session.emit_event("shield", [kart_id, "rear", def.rear_duration])
	else:
		cs.session.emit_event("shield", [kart_id, "full", def.duration])
