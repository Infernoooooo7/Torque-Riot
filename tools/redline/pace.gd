extends Node
## Rival pace on a circuit, no screen: a full field races and the result is printed.
##   godot --headless --path . --fixed-fps 60 res://tools/redline/pace.tscn -- --track=neon_bay --laps=2
##     [--difficulty=easy,normal,hard] [--bots=8] [--seed=11] [--car=<id>|mixed] [--level=0..5] [--set=use_max:1.0,room:3] [--seeds=N] [--weather=clear|storm|fog] [--brief] [--parked] [--trace] [--watch=<kart id> --from=<s> --to=<s>] [--why]

const TIMED_EVERY := 60  ## ticks between timings of the rivals' thinking

func _ready() -> void:
	var o := LanTestAgent.parse_args(OS.get_cmdline_user_args())
	for kv: String in str(o.get("set", "")).split(",", false):  # try a driving value without editing the data
		var parts := kv.split(":")
		RedlineDriver.DRIVING.set(parts[0], str_to_var(parts[1]))
	var runs: Array = []
	for d: String in str(o.get("difficulty", "easy,normal,hard")).split(","):
		for n in int(o.get("seeds", 1)):
			runs.append([d, int(o.get("seed", 11)) + n])
	for run: Array in runs:
		var d: String = run[0]
		var p := RedlinePace.new()
		add_child(p)
		var settings := {"track": str(o.get("track", "proving_ground")), "race_laps": int(o.get("laps", 2)), "bot_difficulty": d,
			"bots": int(o.get("bots", 8)), "seed": int(run[1]), "weather": str(o.get("weather", "clear"))}
		if str(o.get("car", "mixed")) != "mixed":
			var levels := {}
			for id in RedlineUpgrades.RULES.ids:
				levels[id] = int(o.get("level", 0))
			settings["redline_field"] = [{"car": str(o["car"]), "levels": levels}]
		if o.has("parked"):  # somebody who never presses the gas, in pole position
			settings["players"] = {1: {"name": "Parked"}}
		p.log_hits = o.has("why")
		p.start(settings)
		var think := 0.0
		var timed := 0
		var t0 := Time.get_ticks_msec()
		while not p.finished():
			await get_tree().physics_frame
			if o.has("trace") and p.mode.go and p.session.tick % 30 == 0:
				_trace(p)
			if o.has("watch") and p.mode.race_time >= float(o.get("from", 0)) and p.mode.race_time <= float(o.get("to", INF)) and p.session.tick % 4 == 0:
				_watch(p, int(o["watch"]))
			if p.mode.go and p.session.tick % TIMED_EVERY == 0:
				think += p.time_thinking()
				timed += 1
		print("=== %s, %s, %d laps: mean lap %.2f s, %d overtakes, %d car hits, %d wall hits (%d hard), %.1f s on walls, %d resets, thinking %.3f ms/tick, run took %.0f s"
			% [settings["track"], d, settings["race_laps"], p.mean_lap(), p.overtakes, p.car_hits, int(p.total(p.wall_hits)), p.hard_hits,
			p.total(p.scrape), p.resets.size(), think / maxi(1, timed), (Time.get_ticks_msec() - t0) / 1000.0])
		if not o.has("brief"):
			print(p.table(), "resets: ", p.resets)
		p.queue_free()
		await get_tree().physics_frame
	get_tree().quit()

func _trace(p: RedlinePace) -> void:
	var t := p.mode.traffic
	var out := "%5.1f " % p.mode.race_time
	for k in t.ids.size():
		out += "| %d s%4.0f x%5.1f v%3.0f d%d n%.2f " % [t.ids[k], t.s[k], t.lat[k], t.speed[k], t.cars[k].drift_dir, t.cars[k].nitro]
	print(out)

func _watch(p: RedlinePace, id: int) -> void:
	var t := p.mode.traffic
	var k := t.slot(id)
	var c := t.cars[k]
	var b := p.session._bots[id] as RedlineDriver
	var i := t.idx[k]
	var f := c.get_input()
	print("%s " % [[snappedf(b._lane, 0.1), snappedf(b._lo, 0.1), snappedf(b._hi, 0.1), snappedf(b._cap, 0.1), b._reverse, snappedf(rad_to_deg(c.heading - t.line.path.heading_at(t.s[k])), 1.0)]], "%6.2f s %4.0f x %5.1f side %5.1f v %4.1f plan %4.1f line %5.1f shift %4.1f | steer %5.2f gas %5.2f %s%s| drift %d slip %4.0f air %.2f | curve %6.4f left %5.2f" % [p.mode.race_time, t.s[k],
		t.lat[k], t.side[k], t.speed[k], b._v_line[i], t.line.offsets[i], b._shift, f.steer, f.throttle, "D" if f.drift else " ", "N" if f.fire else " ",
		c.drift_dir, rad_to_deg(c.slip), c.air_time, t.line.curve[i], t.line.bend_left[i]])
