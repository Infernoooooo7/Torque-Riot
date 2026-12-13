extends BaseWeapon
## Pistol Turret (always-loaded roof gun): one round per shot. Aim (with assist) picks the rival, then
## the turret's spread (base + bloom from recent shots + a moving penalty, CombatSystem.spread_deg)
## throws the round off-line by a seeded random angle: it hits if it passes within def.hit_radius of
## the rival, otherwise it flies on to a wall or full range. Rounds chip: every def.count hits within
## CombatSystem.CHIP_WINDOW_S take one plate.

static func fire(cs: CombatSystem, kart_id: int, def: WeaponDef, rear: bool, seed_value: int, tick: int) -> void:
	var dir := aim(cs, kart_id, rear)
	var reach := def.rear_range if rear else def.range
	var half_angle := def.rear_radius if rear else def.radius
	var target := cone_target(cs, kart_id, dir, reach, half_angle)
	var from := muzzle(cs, kart_id, rear)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var dev := deg_to_rad(rng.randf_range(-1.0, 1.0) * cs.spread_deg(kart_id))
	cs.add_bloom(kart_id)
	if target != -1:
		var tp := cs.kart(target).get_kart_position() + Vector3.UP * MUZZLE_HEIGHT
		var to_t := tp - from
		dir = Vector3(to_t.x, 0, to_t.z).normalized()
		var miss := absf(sin(dev)) * to_t.length()  # how far beside the rival the round passes
		if miss <= def.hit_radius:
			var side := Vector3(-dir.z, 0, dir.x) * signf(dev) * miss
			cs.pistol_chip(target, kart_id, tick)
			cs.emit_shot(kart_id, from, tp + side, CombatSystem.SHOT_KART)
			return
	var shot_dir := dir.rotated(Vector3.UP, dev)
	var end := from + shot_dir * reach
	var q := PhysicsRayQueryParameters3D.create(from, end, CombatSystem.WORLD_MASK)
	var hit := cs.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		cs.emit_shot(kart_id, from, hit["position"], CombatSystem.SHOT_WALL)
	else:
		cs.emit_shot(kart_id, from, end, CombatSystem.SHOT_MISS)
