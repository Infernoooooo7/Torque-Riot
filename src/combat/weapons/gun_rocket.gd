extends BaseWeapon
## Rocket Launcher (race crate, mythic, 0.12.2): a straight rocket (forward, or behind with Rear) with a
## big blast radius; anyone inside the blast loses a plate.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, _seed: int, tick: int) -> void:
	var dir := aim(cs, kart_id, rear, def.speed)
	cs.spawn_projectile(Projectile.Kind.ROCKET, kart_id, muzzle(cs, kart_id, rear), dir * def.speed,
		Vector3.ZERO, 0.0, def.radius, def.range, tick)
