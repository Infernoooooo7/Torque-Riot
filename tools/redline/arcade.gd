extends Node
## What an arcade game's scores look like, no screen: a rival's brain drives the player's car.
##   godot --headless --path . --fixed-fps 60 res://tools/redline/arcade.tscn -- [--game=drift_attack] [--track=a,b]
##     [--difficulty=easy,normal,hard] [--rivals=5] [--seed=5] [--car=falcata_v10] [--gates=1: only where they stand]

const LIMIT_S := 600.0

func _ready() -> void:
	var o := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	var games: Array = RedlineArcade.all().map(func(d: RedlineArcadeDef) -> String: return d.id)
	for g: String in str(o.get("game", ",".join(PackedStringArray(games)))).split(","):
		for t: String in str(o.get("track", "neon_bay,costa_alta,glacier_pass,red_mesa,sakura_heights,crown_city")).split(","):
			for d: String in str(o.get("difficulty", "normal")).split(","):
				await _play(g, t, d, o)
	get_tree().quit()

func _play(game: String, track: String, difficulty: String, o: Dictionary) -> void:
	var look := {"car": str(o.get("car", "falcata_v10")), "levels": {}}
	var settings := RedlineArcade.race(game, track, int(o.get("rivals", 5)), difficulty, "clear", look, int(o.get("seed", 5)))
	settings["mode"] = Redline.MODE
	var s := MatchSession.new()
	add_child(s)
	s.setup(true, settings, {1: {"name": "ME", "look": {RedlineCars.LOOK_KEY: look}}})
	var brain := RedlineDriver.new(s.arena.get_waypoints())
	brain.setup_race(s, s.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def(difficulty))
	s.input_source = func(tick: int) -> InputFrame: return brain.think(s.karts[s.local_kart_id], tick)
	var m := s.mode as RedlineArcadeMode
	if o.has("gates"):
		print("gates %s %s: %s of %d m" % [game, track, m.gates, roundi(m.track().path.length)])
		s.queue_free()
		return
	while not m.over and m.race_time < LIMIT_S:
		await get_tree().physics_frame
	if m is RedlineTimeTrial:
		var best := (m as RedlineTimeTrial).best(s.local_kart_id)
		print("trial %-13s %-7s best %.2f  medals %s  %s" % [track, difficulty, best, Array((m as RedlineTimeTrial).targets).map(func(x: float) -> String: return "%.2f" % x), RedlineArcade.MEDALS[(m as RedlineTimeTrial).medal(best)]])
	print("%-15s %-13s %-7s %4.0f s  %s" % [game, track, difficulty, m.race_time,
		"  ".join(PackedStringArray(m.race_rows().map(func(r: Array) -> String: return "%s %s" % [str(r[1]).get_slice(" ", 0), r[2]])))])
	s.queue_free()
	await get_tree().physics_frame
