class_name UpgradeLadder
extends BaseMode
## Upgrade Ladder (stretch): no crates. Everyone starts on the first weapon of the ladder and gets
## it back after every shot; each smash moves the smasher one rung up. The first smash made with
## the last weapon wins. Score = rungs climbed.

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives)

func crown_pays() -> bool:
	return false

func rung_weapon(kart_id: int) -> StringName:
	return StringName(def.ladder[clampi(int(scores.get(kart_id, 0)), 0, def.ladder.size() - 1)])

func host_on_smash(victim: int, attacker: int, revenge_flag: bool) -> void:
	if over:
		return
	var final_rung := attacker >= 0 and int(scores.get(attacker, 0)) >= def.ladder.size() - 1
	super.host_on_smash(victim, attacker, revenge_flag)
	if final_rung and not over:
		host_end()  # smash with the last weapon: winner

## Refill: an empty-handed kart gets its rung's weapon back.
func host_tick(delta: float) -> void:
	super.host_tick(delta)
	if over:
		return
	for id: int in scores:
		var h := session.combat.hull(id)
		if h != null and not h.smashed and not h.eliminated and h.weapon == &"":
			session.emit_event("crate_taken", [-1, id, rung_weapon(id)])
