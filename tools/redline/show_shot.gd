extends Node
## Renders of REDLINE's show in one run (the first frames of a software renderer take minutes, so every
## picture comes from the same process): the fly-by, nitro, a drift, the barrier, a wet road, the finish,
## its card. Usage: scripts/screenshot.sh with SCENE=res://tools/redline/show_shot.tscn and
##   --clean: without the HUD (tile art)
##   --count: draw calls of each piece after every picture
##   --cost: how long a frame takes with and without each piece (software renderer: shares, not phone times)
##   --arcade=knockout|speed_trap|drift_attack|beat_the_clock|stunt_run
##   --shots=intro,nitro,drift,scrape,wet,finish,card (any part, in this order)  --dir=screenshots/redline
##   "ramp@0", "stunt@0", "spin@0": the first ramp of the circuit ahead, and a trick off it
##   "crash@3", "pass@3": into, or close past, the fourth car of the ordinary traffic (--traffic=busy)
##   "patrol@900": patrol cars round you 900 m round the lap (--arcade=blue_lights)
##   "ghost@700": the ghost car just ahead (--arcade=time_trial)
##   "surge", "blast": the strongest nitro; "wreck": the car just wrecked; "worn": dented, scraped and dirty
##   "nitro@1900" first puts the car on the road 1900 m round the lap (circuits: --track=neon_bay)
## plus drive_test.gd's own arguments. It drives through InputFrames like any driver; only the tank is
## topped up, the weather switched and the finish announced.

const STEER_GAIN := 3.0
const AHEAD_S := 0.55
const RUN_UP_SCALE := 0.1  ## 3D scale between pictures
const SPOT_TICKS := 270
const SPOT_SPEED := 62.0  ## m/s a car starts at on a spot
const COST_FRAMES := 8
const FULL_FRAMES := 14  ## drawn at full size before a picture
## name -> ticks this part lasts; its picture is its last frame
const PARTS := {"intro": 110, "nitro": 430, "drift": 330, "scrape": 200, "wet": 330, "finish": 70, "card": 170, "ramp": 48, "stunt": 270, "spin": 270, "surge": 230, "blast": 170, "wreck": 200, "crash": 78, "pass": 52, "patrol": 110, "ghost": 200, "worn": 430}
const RAMP_RUN := 75.0  ## m
const STRONG_FROM := 130  ## ticks before the picture the nitro is lit
const WRECK_AT := 16
const PATROL_AT: Array[Vector2] = [Vector2(13, -2.6), Vector2(24, 2.4), Vector2(5, 3.4), Vector2(-7, -3.0), Vector2(46, -1.0)]  ## m ahead, m right
const PATROL_FROM := 40  ## ticks before the picture they are put there
const GHOST_AHEAD_S := 0.17
const TRICKS: Array[String] = ["ramp", "stunt", "spin"]

var session: MatchSession
var shots: PackedStringArray = PackedStringArray(PARTS.keys())
var dir: String = "screenshots/redline"
var part: int = -1
var left: int = 0
var tick_no: int = 0
var weather: String = ""
var ramp_lane: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shots = a.substr(8).split(",")
		elif a.begins_with("--dir="):
			dir = a.substr(6)
		elif a.begins_with("--weather="):  # every picture in this weather
			weather = a.substr(10)
	Prefs.set_value("profile", "howto_seen", 99, false)
	Redline.pending = {"redline_intro": shots.has("intro"), "race_laps": 2, "weather": "clear", "player_look": {"car": "falcata_v10"}}
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--arcade="):  # one of the arcade games
			Redline.pending[RedlineArcade.KEY] = a.substr(9)
		elif a.begins_with("--time="):  # own | day | sunset | night
			Redline.pending[RedlineTime.KEY] = a.substr(7)
		elif a.begins_with("--traffic="):  # none | light | busy
			Redline.pending[RedlineCivilians.KEY] = a.substr(10)
	var scene := (load("res://src/main/drive_test.tscn") as PackedScene).instantiate()
	scene.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(scene)
	session = scene.get("session")
	session.input_source = _drive
	if not shots.has("intro"):
		(session.mode as RaceMode).countdown_left = 0.5
	_next()

func _kind() -> String:
	return shots[mini(part, shots.size() - 1)].get_slice("@", 0)

func _next() -> void:
	part += 1
	if part >= shots.size():
		get_tree().quit()
		return
	left = PARTS[_kind()]
	if shots[part].contains("@"):
		left = SPOT_TICKS if _kind() != "ramp" else int(PARTS["ramp"])
		var path := (session.arena as RaceTrack).path
		var s := shots[part].get_slice("@", 1).to_float()
		var lane := 0.0
		if _kind() in TRICKS:
			var q := RedlineRamps.spots(session.arena as RedlineTrack, true)[int(s)]
			s = float(q["from"]) - RAMP_RUN
			lane = float(q["lane"])
			ramp_lane = lane
		if _kind() in ["crash", "pass"]:
			var street := (session.mode as RedlineMode).civilians
			s = street.s_of(int(s)) - 24.0
			lane = street.lat_of(int(shots[part].get_slice("@", 1)), s)
			lane -= signf(lane) * (2.8 if _kind() == "pass" else 0.4)
			left = PARTS[_kind()]
		if _kind() == "patrol":
			left = PARTS[_kind()]
			session.emit_event("arcade_heat", [5])
		(session.karts[session.local_kart_id] as RedlineCar).respawn_at(path.surface_point(s, lane), path.heading_at(s))
		(session.karts[session.local_kart_id] as RedlineCar).push(path.dir_at(s) * (72.0 if ramp_lane != 0.0 else SPOT_SPEED))
	if _kind() == "nitro" and session.redline_fx.intro.running:
		session.redline_fx.intro.skip()
		(session.mode as RaceMode).countdown_left = 0.5
	session.shifts._apply("rain", _kind() == "wet", [])
	if weather != "":
		session.shifts.set_weather(weather)
	if _kind() == "finish":
		session.emit_event("race_lap", [session.local_kart_id, 1, 71.42])
		session.emit_event("race_finish", [session.local_kart_id, 1, 143.18])

func _process(_delta: float) -> void:
	if OS.get_cmdline_user_args().has("--clean"):  # tile art: no HUD
		session.hud.set("visible", false)
		for l in session.find_children("*", "Label3D", true, false):
			(l as Label3D).pixel_size = 0.00001  # their owner sets visible every frame
	get_viewport().scaling_3d_scale = GraphicsSettings.current.render_scale if left < FULL_FRAMES else RUN_UP_SCALE

func _physics_process(_delta: float) -> void:
	left -= 1
	if _kind() in ["stunt", "spin"] and left > FULL_FRAMES and (session.karts[session.local_kart_id] as RedlineCar).stunt_done > 0.12:
		left = FULL_FRAMES - 1
	if _kind() == "ghost" and (session.mode as RedlineTimeTrial).run != null:
		var trial := session.mode as RedlineTimeTrial
		if trial.run.ghost.pace:  # as if it were a lap of ours
			trial.run.ghost.pace = false
			trial.run._dress()
		var st := trial.state(session.local_kart_id)
		st["started"] = true
		st["lap_start"] = trial.race_time - trial.run.ghost.time_at(float(st["s"])) - GHOST_AHEAD_S
	if _kind() == "patrol" and left == PATROL_FROM:
		_gather()
	if left != 0:
		return
	await RenderingServer.frame_post_draw
	var path := ProjectSettings.globalize_path("res://%s/show_%s.png" % [dir, shots[part].replace("@", "_")])
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	get_viewport().get_texture().get_image().save_png(path)
	print("SCREENSHOT %s  draws %d  tris %dk" % [shots[part], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
	if OS.get_cmdline_user_args().has("--count"):
		await _count()
	if OS.get_cmdline_user_args().has("--cost"):
		await _cost()
	_next()

## Patrol cars all round the player's car, as fast as it is.
func _gather() -> void:
	var mode := session.mode as RedlineBlueLights
	var path := mode.track().path
	var me := mode.traffic.slot(session.local_kart_id)
	for i in PATROL_AT.size():
		var car := session.karts[mode.units()[i]] as RedlineCar
		var s := mode.traffic.s[me] + PATROL_AT[i].x
		car.respawn_at(path.surface_point(s, clampf(mode.traffic.lat[me] * 0.5 + PATROL_AT[i].y, -5.5, 5.5)), path.heading_at(s))
		car.push(path.dir_at(s) * mode.traffic.speed[me])

## Frame time saved by hiding a piece of the picture.
func _cost() -> void:
	var fx := session.redline_fx
	var parts := {"HUD": [session.hud], "overlay": [fx.overlay], "skids": [fx.skids], "wind": [fx.wind], "puffs": [fx.puffs], "own car": [fx.my_car().car.visual], "arena": [session.arena]}
	for n in session.arena.find_child("World", true, false).get_children():
		var key := "w:" + String(n.name).rstrip("0123456789-_")
		if not parts.has(key):
			parts[key] = []
		(parts[key] as Array).append(n)
	get_tree().paused = true
	var full := await _frame_ms()
	print("COST everything: %.0f ms" % full)
	for n: String in parts:
		var on: Array = (parts[n] as Array).filter(func(x: Node) -> bool: return x != null and x.get("visible") == true)
		if on.is_empty():
			continue
		for x: Node in on:
			x.set("visible", false)
		var without := await _frame_ms()
		for x: Node in on:
			x.set("visible", true)
		var less := minf(full, await _frame_ms()) - without
		if less > full * 0.015:
			print("COST %s: %.0f ms (%.0f%%)" % [n, less, less / full * 100.0])
	get_tree().paused = false

func _frame_ms() -> float:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var best := INF  # the quickest: other programs only ever add
	for k in COST_FRAMES:
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		best = minf(best, (Time.get_ticks_usec() - t0) / 1000.0)
	return best

## What each piece of the show costs in draw calls: hide it, look at the difference.
func _count() -> void:
	var h := session.hud as RedlineHud
	var fx := session.redline_fx
	var parts := {"HUD": h, "minimap": h.minimap, "touch": h.touch, "rev gauge": h.rev_gauge, "labels": h._drive, "overlay": fx.overlay,
		"skids": fx.skids, "wind": fx.wind, "puffs": fx.puffs, "own car fx": fx.my_car(), "own car": fx.my_car().car.visual, "arena": session.arena}
	get_tree().paused = true
	for n: String in parts:
		var node: Node = parts[n]
		if node == null:
			continue
		var full := await _draws()
		node.set("visible", false)
		print("COUNT %s: %d draws of %d" % [n, full - await _draws(), full])
		node.set("visible", true)
	get_tree().paused = false

func _draws() -> int:
	for k in 3:
		await RenderingServer.frame_post_draw
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))

func _drive(_tick: int) -> InputFrame:
	tick_no += 1
	var now := _kind()
	var car := session.karts[session.local_kart_id] as RedlineCar
	var track := session.arena as RaceTrack
	var i := track.path.closest(car.get_kart_position())
	var lane := track.track_def.road_width * 0.5 + 0.4 if now == "scrape" else 0.0
	var s := track.path.dist_of(i) + 12.0 + car.get_speed() * AHEAD_S
	var j := track.path.index_at(s)
	var rt := track as RedlineTrack
	if now != "scrape" and rt.is_3d():
		lane = rt.line_offset(j)
	if now in TRICKS:
		lane = ramp_lane
	var to := track.path.pos_at(s) + track.path.right_at(j) * lane - car.get_kart_position()
	var err := wrapf(car.heading - atan2(-to.x, -to.z), -PI, PI)
	var f := InputFrame.make(1.0, clampf(err * STEER_GAIN * (3.0 if now in TRICKS else 1.0), -1.0, 1.0))
	if rt.is_3d():
		var v := car.get_speed()
		for k in 6:  # brake for the bend that needs it
			var m := (k + 1) * 15.0
			var most := rt.line_speed(track.path.index_at(track.path.dist_of(i) + m), car.stats.grip)
			if v * v - most * most > 2.0 * 9.0 * m:
				f.throttle = -1.0
	if now in ["stunt", "spin"] and car.air_time > 0.0:
		f.steer = 1.0
		f.drift = now == "spin"
	if now == "drift":
		f.throttle = 1.0 if car.get_speed() < 48.0 else -0.2
		f.drift = left < 200 and car.get_speed() > 25.0
		if f.drift and not car.is_drifting():
			f.steer = 1.0 if err > 0.0 else -1.0
	if now == "wet" and car.get_speed() > 58.0:
		f.throttle = 0.2  # slow enough to hold the road, or there is only gravel to see
	if now == "nitro" and f.throttle > 0.0:
		car.nitro = maxf(car.nitro, 0.7)
		f.fire = true
	if now in ["surge", "blast"]:
		if left > STRONG_FROM:
			car.nitro = 1.0
		f.fire = left in ([STRONG_FROM, STRONG_FROM - 8] if now == "blast" else [STRONG_FROM])
		if now == "surge" and left < STRONG_FROM - 30 and car.nitro_level == RedlineCar.BURN:
			f.fire = car.second_tap() == RedlineCar.SURGE
	if now == "worn" and left == 40:  # a hard race behind it, seen from close by
		var body := car.visual as RedlineCarVisual
		body.wear.hit(Vector3(0.9, 0.5, 1.9), 14.0)
		body.wear.hit(Vector3(-0.5, 0.5, 2.1), 9.0)
		body.wear.hit(Vector3(0.95, 0.5, -1.7), 18.0)
		body.wear.scrapes = Vector2(0.25, 0.9)
		body.wear.dirt = 0.9
		body._mark()
		body.wear._new = true
	if now == "wreck" and left == WRECK_AT:
		car.wreck(1)
	return f
