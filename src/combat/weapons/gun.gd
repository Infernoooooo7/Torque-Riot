extends BaseWeapon
## Race crate guns (0.12.2): Pistol, Assault Rifle, Shotgun, Sniper. Fired from the roof turret like
## the Pistol Turret, with the gun's own numbers: `pellets` rounds per shot, each thrown off-line by a
## seeded random angle within the gun's spread (base + a moving penalty); a round that passes within
## `hit_radius` of the rival hits for `damage_plates` of a plate (in the mode's chips, at least one,
## never more than a plate). Pellets on the same rival add up before damage is applied.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, seed_value: int, tick: int) -> void:
	var dir := aim(cs, kart_id, rear)
	var target := cone_target(cs, kart_id, dir, def.range, def.radius)
	var from := muzzle(cs, kart_id, rear)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var k := cs.kart(kart_id)
	var moving := clampf(absf(k.get_speed()) / maxf(0.1, k.tuning.max_speed), 0.0, 1.0) * def.spread_move
	var spread := def.spread_base + moving
	var tp := Vector3.ZERO
	var to_t := Vector3.ZERO
	if target != -1:
		tp = cs.kart(target).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT
		to_t = tp - from
		dir = Vector3(to_t.x, 0, to_t.z).normalized()
	var chips := 0
	var per := cs.chips_per_plate()
	for i in maxi(1, def.pellets):
		var dev := deg_to_rad(rng.randf_range(-1.0, 1.0) * spread)
		if target != -1 and absf(sin(dev)) * to_t.length() <= def.hit_radius:
			chips += clampi(roundi(def.damage_plates * per), 1, per)  # one round never takes more than a plate
			var side := Vector3(-dir.z, 0, dir.x) * signf(dev) * absf(sin(dev)) * to_t.length()
			cs.emit_shot(kart_id, from, tp + side, CombatSystem.SHOT_KART)
			continue
		var end := from + dir.rotated(Vector3.UP, dev) * def.range
		var q := PhysicsRayQueryParameters3D.create(from, end, CombatSystem.WORLD_MASK)
		var hit := cs.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty():
			cs.emit_shot(kart_id, from, hit["position"], CombatSystem.SHOT_WALL)
		else:
			cs.emit_shot(kart_id, from, end, CombatSystem.SHOT_MISS)
	if chips <= 0:
		return
	while chips >= per:  # whole plates first (sniper, a full shotgun blast)
		cs.try_hit(target, kart_id, from)
		chips -= per
		if cs.hull(target) == null or cs.hull(target).smashed:
			return
	if chips > 0:
		cs.pistol_chip(target, kart_id, tick, chips)
