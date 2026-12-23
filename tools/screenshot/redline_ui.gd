extends Node
## Renders the REDLINE menus with a made-up career (scratch save, nothing of the player's):
##   SCENE=res://tools/screenshot/redline_ui.tscn scripts/screenshot.sh redline/ui_garage 60 -- --page=garage [--car=falcata_v10]
## Pages: home, career, quick, arcade (--game=speed_trap), arcade_rewards, garage, upgrades, paint, owner (sign-in form), tools (owner signed in), rewards, menu.

const FILES: Array[String] = ["user://shot_redline.cfg", "user://shot_redline_owner.cfg", "user://shot_redline_login.cfg"]

func _ready() -> void:
	var page := "career"
	var car := "roadhammer_440"
	var part := "engine"
	var game := "knockout"
	var every := 60
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--page="):
			page = a.substr(7)
		if a.begins_with("--every="):
			every = a.substr(8).to_int()
		if a.begins_with("--car="):
			car = a.substr(6)
		if a.begins_with("--game="):
			game = a.substr(7)
		if a.begins_with("--part="):
			part = a.substr(7)
	DisplayServer.window_set_position(Vector2i.ZERO)  # a window partly off the virtual screen shrinks the safe area
	Prefs.set_value("access", "reduced_motion", true, false)  # everything in its final place at once
	var more := page.split(",")
	page = more[0]
	more.remove_at(0)
	for f in FILES:
		DirAccess.remove_absolute(f)
	RedlineProfile.use_paths(FILES[0], FILES[1])
	RedlineAdmin.path = FILES[2]
	var d := RedlineProfile.save().data
	d["credits"] = 18450
	d["owned"] = ["brisk_rs", "tanuki_s", "roadhammer_440"]
	if not (d["owned"] as Array).has(car):
		(d["owned"] as Array).append(car)
	d["selected"] = car
	d["levels"] = {car: {"engine": 3, "turbo": 2, "gearbox": 1, "tyres": 2, "brakes": 1, "aero": 0, "nitro": 2, "weight": 0}}
	d["arcade"] = {"knockout/neon_bay": 5, "speed_trap/neon_bay": 1864, "drift_attack/neon_bay": 38200, "beat_the_clock/neon_bay": 11}
	d["events"] = {"c1_1": {"stars": 7, "best": 1}, "c1_2": {"stars": 3, "best": 1}, "c1_3": {"stars": 5, "best": 1}, "c1_4": {"stars": 2, "best": 3},
		"c1_5": {"stars": 1, "best": 1}, "c2_1": {"stars": 3, "best": 1}, "c2_2": {"stars": 2, "best": 2}}
	if page == "menu":
		add_child((load("res://src/ui/main_menu.tscn") as PackedScene).instantiate())
		return
	RedlineArcadeTab.choice = {"id": game, "track": RedlineCareer.playable_tracks().map(func(t: RedlineTrackDef) -> String: return str(t.id)).find("neon_bay"), "rivals": {}, "difficulty": 1, "weather": 1}
	if page == "rewards" or page == "arcade_rewards":
		var bg := RedlineShowroom.new()
		add_child(bg)
		bg.set_look(RedlineProfile.look(car))
		var r := (load("res://src/redline/ui/rewards.tscn") as PackedScene).instantiate() as RedlineRewardsScreen
		var e := RedlineCareer.event("c2_3")
		r.receipt = RedlineProfile.award({"event": e.id, "prize": e.prize, "place": 1, "finished": true, "time": 131.4, "best_lap": 64.2, "top_speed": 74.0,
			"drift_m": 312.0, "near_misses": 4, "clean": true, "rating": 1100})
		if page == "arcade_rewards":
			r.receipt = RedlineProfile.award({"event": "", "arcade": game, "track": "neon_bay", "points": 52, "place": 1, "place_label": "Gold", "finished": true,
				"time": 214.6, "best_lap": 66.1, "top_speed": 81.0, "drift_m": 140.0, "near_misses": 0, "clean": false, "prize": 900, "rating": 1100} if game == "beat_the_clock" else {
				"event": "", "arcade": game, "track": "neon_bay", "points": 1912, "place": 2, "finished": true, "time": 119.2, "best_lap": 58.3, "top_speed": 84.0,
				"drift_m": 90.0, "near_misses": 3, "clean": true, "prize": 900, "rating": 1100})
		add_child(r)
		return
	if page == "tools":
		var key := Crypto.new().generate_random_bytes(13).hex_encode().left(RedlineAdmin.KEY_LENGTH)  # made up for this render
		RedlineAdmin.key_hash = (RedlineAdmin.KEY_PREFIX + key.to_upper()).sha256_text()
		RedlineAdmin.iterations = 1
		var once := Crypto.new().generate_random_bytes(8).hex_encode()
		await RedlineAdmin.set_up(key, "render", once, once)
		RedlineProfile.select(car)
	RedlineHub.open_tab = "owner" if page == "tools" else page
	RedlineUpgradeTab.path = part
	var hub := (load(RedlineHub.SCENE) as PackedScene).instantiate() as RedlineHub
	add_child(hub)
	for next in more:  # --page=garage,paint: the next page every --every frames
		for i in every:
			await get_tree().physics_frame
		hub.show_tab(next)
