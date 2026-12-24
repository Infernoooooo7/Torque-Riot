extends Node3D
## Practice: an offline Scrap Brawl (or Race, profile "practice_mode" / --mode=race) against bots, using the same MatchSession as LAN games (no
## network peers). Args: --autodrive (a bot drives the player kart, for screenshots/benchmarks),
## --touch (force touch controls on desktop), --bots=N, --mode=race, --track=<id> (one race, no Cup),
## --photo (Pause > Photo after a short drive, then a capture: screenshots/photo_mode.png;
## --photo-dof turns depth of field on).

const MENU := "res://src/ui/main_menu.tscn"
const DEFAULT_BOTS := 5
const TIME_TRIAL_LAPS := 5
const HOWTO_RUNS := 2
const PHOTO_AFTER_S := 2.0  ## --photo renders: seconds of driving before Pause > Photo
const PHOTO_ORBIT_PX := Vector2(-260, 60)  ## --photo renders: a three-quarter front view

var session: MatchSession
var _redline_race: Dictionary = {}  ## the hub's race settings, for Rematch
var autodrive: BotDriver

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var bot_count := DEFAULT_BOTS
	var map_override := ""
	var weather_override := ""
	var seed_value := randi()
	for a in args:
		if a.begins_with("--preset="):
			GraphicsSettings.preset_name = a.substr(9).to_upper()
			GraphicsSettings.apply()
		if a.begins_with("--gfx="):  # A/B renders: --gfx=headlight_shadows:false,render_scale:0.8
			for kv in a.substr(6).split(","):
				var parts := kv.split(":")
				if parts.size() == 2:
					GraphicsSettings.overrides[parts[0]] = str_to_var(parts[1])
			GraphicsSettings.apply()
		if a.begins_with("--seed="):  # deterministic A/B renders
			seed_value = a.substr(7).to_int()
		if a.begins_with("--weather="):  # race weather for renders (1.0.6)
			weather_override = a.substr(10)
		if a.begins_with("--map="):
			map_override = a.substr(6)
		if a.begins_with("--car="):  # car for renders (1.0.15), not saved
			Prefs.set_value("profile", "car", a.substr(6).to_int(), false)
		if a.begins_with("--camera="):  # camera view for renders (1.0.15); saved like the Settings choice
			Prefs.set_value("access", "camera_view", a.substr(9), false)
		if a.begins_with("--bots="):
			bot_count = clampi(a.substr(7).to_int(), 0, NetConstants.MAX_KARTS - 1)
	session = MatchSession.new()
	session.name = "Practice"
	add_child(session)
	var mode_id := str(Prefs.get_value("profile", "practice_mode"))
	for a in args:
		if a.begins_with("--mode="):
			mode_id = a.substr(7)
	var settings := {"mode": mode_id, "bots": bot_count, "bot_difficulty": str(Prefs.get_value("profile", "bot_difficulty")), "seed": seed_value, "sidearm": true, "aim_assist": true, "wreck_echo": false, "drums": true,
		"weather": weather_override if not weather_override.is_empty() else str(Prefs.get_value("profile", "race_weather")),  # races only (1.0.6)
		"map": map_override if not map_override.is_empty() else str(Prefs.get_value("profile", "practice_map"))}
	if mode_id == "time_trial":  # Time Trial (0.13.0): one circuit, alone, against your ghost
		settings["mode"] = "race"
		settings["time_trial"] = true
		settings["bots"] = 0
		settings["sidearm"] = false
		settings["track"] = str(Prefs.get_value("profile", "practice_track"))
		settings["race_laps"] = TIME_TRIAL_LAPS
	elif mode_id == "race":  # Practice Race runs the Cup (0.12.1); Next race reloads with the carried settings
		settings["cup"] = str(Prefs.get_value("profile", "practice_cup"))
		settings["cup_round"] = 0
		settings["cup_points"] = {}
		for a in args:
			if a.begins_with("--track="):  # one race on this circuit (screenshots, benchmarks)
				settings["cup"] = ""
				settings["track"] = a.substr(8)
		if not RaceMode.practice_next.is_empty():
			settings = RaceMode.practice_next.duplicate(true)
			RaceMode.practice_next = {}
	if mode_id == Redline.MODE:  # REDLINE (2.0): the race the hub picked, or --track= / the first circuit
		settings["cup"] = ""
		settings["sidearm"] = false
		for a in args:
			if a.begins_with("--track="):
				settings["track"] = a.substr(8)
		settings.merge(Redline.pending, true)
		_redline_race = Redline.pending.duplicate(true)
		Redline.pending = {}
	var look := Prefs.look()
	if settings.has("player_look"):
		look[RedlineCars.LOOK_KEY] = settings["player_look"]
	if not DailyChallenge.pending.is_empty():  # Daily Challenge: its race, in its car (this race only)
		settings = DailyChallenge.race_settings(DailyChallenge.pending)
		DailyChallenge.pending = {}
		look["car"] = int(settings["daily_car"])
	session.setup(true, settings, {1: {"name": Net.local_name, "look": look}})
	DailyChallenge.watch(session)
	if session.redline():
		RedlineRaceFlow.attach(session)
		if session.mode is RedlineFreeRide:
			(session.mode as RedlineFreeRide).travel.connect(_next_world)
	var hud := session.create_presentation(args.has("--touch") or TouchControls.wanted())
	hud.rematch_requested.connect(_rematch)
	hud.menu_requested.connect(func() -> void:
		RaceMode.practice_next = {}
		DailyChallenge.pending = {}
		UiKit.go(self, _home()))
	hud.leave_requested.connect(func() -> void:
		RaceMode.practice_next = {}
		UiKit.go(self, _home()))
	# First two Practice runs: explain the controls before the first crate goes missing.
	if not session.redline() and not args.has("--autodrive") and int(Prefs.get_value("profile", "howto_seen")) < HOWTO_RUNS:
		Prefs.set_value("profile", "howto_seen", int(Prefs.get_value("profile", "howto_seen")) + 1)
		hud.open_how_to_play()
	if args.has("--tv"):  # renders (1.0.22): the victory lap's TV cameras, 2 s after GO
		get_tree().create_timer(5.5).timeout.connect(func() -> void:
			session.emit_event("race_finish", [session.local_kart_id, 1, 60.0]))
	if args.has("--autodrive"):
		autodrive = session._make_bot(session.local_kart_id, 5)
		session.input_source = func(tick: int) -> InputFrame: return autodrive.think(session.karts[session.local_kart_id], tick)
	if args.has("--drift"):  # renders (1.0.23): flat out, then a held drift
		session.input_source = func(tick: int) -> InputFrame:
			return InputFrame.make(1.0, 1.0, true) if tick % 600 > 330 else InputFrame.make(1.0)
	if args.has("--photo"):  # renders (photo mode): Pause > Photo after a short drive, orbit, capture
		get_tree().create_timer(PHOTO_AFTER_S).timeout.connect(func() -> void:
			hud.open_pause()
			(hud.pause_menu as Screen).call("open_photo")
			if hud.photo != null:
				hud.photo.orbit(PHOTO_ORBIT_PX)
				(hud.photo.find_child("PhotoDof", true, false) as BaseButton).button_pressed = args.has("--photo-dof")
				print("PHOTO distance %.2f fov %.1f" % [hud.photo.distance, hud.photo.camera.fov])
				hud.photo.captured.connect(func(p: String) -> void:
					print("PHOTO saved %s" % ProjectSettings.globalize_path(p)))
				hud.photo.capture())

## Where leaving goes: a REDLINE race back to its hub, the rest to the main menu.
func _home() -> String:
	return RedlineHub.SCENE if session.redline() else MENU

## Free Ride: through a ring of light.
func _next_world(to: Dictionary) -> void:
	var ride := session.mode as RedlineFreeRide
	Transition.warp(Redline.track(str(to["track"])), "World %d of %d" % [(to["free_seen"] as Array).size(), RedlineCareer.playable_tracks().size()],
		ride.rules.portal_color, func() -> void: Redline.pending = to)

## Results > Rematch: the next Cup race, the same Daily Challenge again, or the same match.
func _rematch() -> void:
	var date := str(session.settings.get("daily_date", ""))
	if session.redline():
		if Redline.pending.is_empty():  # Rewards > Next has already set the next event
			Redline.pending = RedlineRaceFlow.again(_redline_race)
	elif not date.is_empty():
		DailyChallenge.pending = DailyChallenge.pick(date)
	elif session.mode is RaceMode:
		RaceMode.practice_next = RaceMode.after_race(session.settings, session.mode.standings())
	await RedlineWorldAhead.settle()  # Free Ride may be building the next world
	if is_inside_tree() and get_tree().current_scene == self:
		get_tree().reload_current_scene()
