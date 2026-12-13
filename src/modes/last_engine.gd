class_name LastEngine
extends BaseMode
## Last Engine Running (stretch, SPEC §6): every kart has 3 lives (or the lobby's), smashed out of
## lives = spectate; the last kart still running wins. Smashes still score for the awards.

func setup(p_session: MatchSession, p_def: ModeDef, p_lives: int = 0) -> void:
	super.setup(p_session, p_def, p_lives if p_lives > 0 else p_def.lives_default)
