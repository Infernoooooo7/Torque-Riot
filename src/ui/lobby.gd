extends Screen
## Lobby: players, the host's IP for Join-by-IP, and the host's
## match rules (SPEC §6): mode, time limit, score limit, lives, Glass Hull, bots, crews, per-weapon
## and per-Harbor-Shift toggles, bot takeover. Clients see a summary.

const MODES := [["scrap_brawl", "Scrap Brawl"], ["crew_brawl", "Crew Brawl"], ["beacon_hold", "Beacon Hold"],
	["bolt_rush", "Bolt Rush"], ["last_engine", "Last Engine Running"], ["upgrade_ladder", "Upgrade Ladder"],
	["tick_tock", "Tick Tock"], ["race", "Race"], [Redline.MODE, "Redline"]]

## Only the rules that matter for the chosen game are shown (2.0.1).
const RACE_ONLY: Array[String] = ["RaceEventRow"]
const REDLINE_ONLY: Array[String] = ["RedlineTrackRow", "RedlineGameRow", "RedlineTrafficRow", "RedlineTimeRow", "RedlineEqual"]
const RACING: Array[String] = ["LapsRow", "RaceWeatherRow"]  ## Race and Redline
const BATTLE: Array[String] = ["MapRow", "TimeLimitRow", "ScoreLimitRow", "LivesRow", "ShiftsCard"]
const NOT_REDLINE: Array[String] = ["ExtraCard", "WeaponsCard"]

const SIDE_W := 430.0
const TEAM_W := 200.0
const STEP := Vector2(56, 56)
const SPIN_W := 120.0

var _seen: Array = []  ## players already shown; new ones pop in
var players_box: VBoxContainer
var info: Label
var summary: Label

func _init() -> void:
	title_text = "Lobby"
	back_target = MENU

func build() -> void:
	var side := UiKit.rail(self)  # who is here and Start stay in view while the rules scroll
	side.custom_minimum_size.x = SIDE_W
	var here := UiKit.group(side, "Players")
	info = UiKit.note(here, "", "Info")
	var list := ScrollContainer.new()
	list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	here.add_child(list)
	(here.get_parent() as Control).size_flags_vertical = Control.SIZE_EXPAND_FILL
	players_box = UiKit.vbox(list, 6)
	players_box.name = "Players"
	players_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mine := UiKit.vbox(here)
	mine.name = "MyChoices"
	var team := UiKit.options(_team_names(), int(_me().get("team", 0)), func(i: int) -> void: Net.set_my_flag("team", i))
	team.name = "TeamPick"
	team.custom_minimum_size.x = 0
	UiKit.row(mine, "My crew", team, "TeamRow")
	team.custom_minimum_size.x = TEAM_W
	if not Net.is_host():
		var ready := CheckButton.new()
		ready.name = "ReadyToggle"
		ready.text = "I'm ready"
		ready.custom_minimum_size = Vector2(240, 56)
		ready.button_pressed = bool(_me().get("ready", false))
		ready.toggled.connect(func(on: bool) -> void:
			Audio.play_ui("ui_tick")
			Net.set_my_flag("ready", on))
		mine.add_child(ready)
	var rules := UiKit.group(body, "This match", "MatchCard")
	summary = UiKit.note(rules, "", "Summary")
	if Net.is_host():
		var ips := Discovery.local_ipv4()
		info.text = "Your IP: %s" % ", ".join(ips) if not ips.is_empty() else "No network found. Turn on Wi-Fi or your hotspot."
		UiKit.button(side, "Start match", Net.start_match, "Start", "MenuPlayButton").custom_minimum_size.x = 0
		_host_controls(rules)
		if not Net.next_mode.is_empty():
			var mode := find_child("Mode", true, false) as OptionButton
			mode.select(maxi(0, MODES.map(func(m: Array) -> String: return m[0]).find(Net.next_mode)))
			mode.item_selected.emit(mode.selected)
			Net.next_mode = ""
	else:
		info.text = "Waiting for the host to start…"
	Net.lobby_changed.connect(_refresh)
	Net.host_left.connect(func(_r: String) -> void: UiKit.go(self, Screen.home))
	Net.match_started.connect(_on_match_started)
	_refresh()

func _host_controls(v: VBoxContainer) -> Array:
	var out: Array = []
	var mode := OptionButton.new()
	mode.name = "Mode"
	for m: Array in MODES:
		mode.add_item(m[1])
	mode.select(maxi(0, MODES.map(func(m: Array) -> String: return m[0]).find(str(Net.settings.get("mode", "scrap_brawl")))))
	mode.item_selected.connect(func(i: int) -> void:
		_track_for_mode(MODES[i][0])
		Net.set_setting("mode", MODES[i][0])
		var sl := find_child("ScoreLimit", true, false) as SpinBox
		if sl != null:
			sl.set_value_no_signal(_score_limit_for(MODES[i][0]))
			sl.editable = MODES[i][0] != "beacon_hold")
	UiKit.row(v, "Game", mode)
	out.append(mode)
	var maps := OptionButton.new()
	maps.name = "Map"
	var map_ids: Array = Array(GreyboxArena.MAPS) + [GreyboxArena.RANDOM]
	for id: String in map_ids:
		maps.add_item("Random map" if id == GreyboxArena.RANDOM else GreyboxArena.load_theme(id).display_name)
	maps.select(maxi(0, map_ids.find(str(Net.settings.get("map", "harbor")))))
	maps.item_selected.connect(func(i: int) -> void: Net.set_setting("map", map_ids[i]))
	UiKit.row(v, "Map", maps, "MapRow")
	out.append(maps)
	out.append(_spin(v, "TimeLimit", "Minutes", 1, 10, float(Net.settings.get("round_time", 180.0)) / 60.0,
		func(x: float) -> void: Net.set_setting("round_time", x * 60.0)))
	out.append(_spin(v, "ScoreLimit", "Score to win (0 = no limit)", 0, 50, _score_limit_for(str(Net.settings.get("mode", "scrap_brawl"))),
		func(x: float) -> void:
			var limits: Dictionary = (Net.settings.get("score_limits", {}) as Dictionary).duplicate()
			limits[str(Net.settings.get("mode", "scrap_brawl"))] = int(x)
			Net.set_setting("score_limits", limits)))
	out.append(_race_event(v))
	out.append_array(_redline_rules(v))
	out.append(_spin(v, "Laps", "Laps", 1, 9, int(Net.settings.get("race_laps", 3)),
		func(x: float) -> void: Net.set_setting("race_laps", int(x))))
	var weather := UiKit.options(RaceMode.WEATHER_NAMES, maxi(0, RaceMode.WEATHERS.find(RaceMode.weather_of(Net.settings))),
		func(i: int) -> void: Net.set_setting("weather", RaceMode.WEATHERS[i]))
	weather.name = "RaceWeather"
	UiKit.row(v, "Weather", weather, "RaceWeatherRow")
	out.append(weather)
	out.append(_spin(v, "Lives", "Lives (0 = no limit)", 0, 9, int(Net.settings.get("lives", 0)),
		func(x: float) -> void: Net.set_setting("lives", int(x))))
	var bots := UiKit.group(body, "Bots")
	out.append(_spin(bots, "Bots", "Bots", 0, NetConstants.MAX_KARTS - 1, int(Net.settings.get("bots", 0)),
		func(x: float) -> void: Net.set_setting("bots", int(x))))
	var diff := UiKit.options(BotDifficulty.IDS.map(func(d: String) -> String: return BotDifficulty.get_def(d).display_name),
		maxi(0, BotDifficulty.IDS.find(str(Net.settings.get("bot_difficulty", "normal")))),
		func(i: int) -> void: Net.set_setting("bot_difficulty", BotDifficulty.IDS[i]))
	diff.name = "BotDifficulty"
	UiKit.row(bots, "How good they are", diff, "BotDifficultyRow")
	out.append(diff)
	out.append(_spin(v, "Teams", "Crews", 2, 4, int(Net.settings.get("teams", 2)),
		func(x: float) -> void: Net.set_setting("teams", int(x))))
	var extra := UiKit.group(body, "Extra rules", "ExtraCard")
	out.append(_check(extra, "Sidearm", "Scrap Pistol: Fire always works, even without a crate", bool(Net.settings.get("sidearm", false)),
		func(on: bool) -> void: Net.set_setting("sidearm", on)))
	out.append(_check(extra, "WreckEcho", "Wreck Echo: drive your ghost while respawning to steal a point back", bool(Net.settings.get("wreck_echo", false)),
		func(on: bool) -> void: Net.set_setting("wreck_echo", on)))
	out.append(_check(extra, "AimAssist", "Aim assist: shots bend toward a rival near the crosshair", bool(Net.settings.get("aim_assist", false)),
		func(on: bool) -> void: Net.set_setting("aim_assist", on)))
	out.append(_check(extra, "Drums", "Fuel drums: shoot or ram them and they blow up", bool(Net.settings.get("drums", false)),
		func(on: bool) -> void: Net.set_setting("drums", on)))
	out.append(_check(extra, "GlassHull", "Glass Hull (one hit smashes)", bool(Net.settings.get("glass_hull", false)),
		func(on: bool) -> void: Net.set_setting("glass_hull", on)))
	out.append(_check(bots, "BotTakeover", "Bots take over players who disconnect", bool(Net.settings.get("bot_takeover", false)),
		func(on: bool) -> void: Net.set_setting("bot_takeover", on)))
	var guns := _two_wide(UiKit.group(body, "Weapons in crates", "WeaponsCard"))
	for w: StringName in CombatSystem.WEAPON_DEFS:
		if CombatSystem.weapon_def(w).gun:
			continue  # race guns come from the Race crates, not this list
		out.append(_check(guns, "Weapon_" + w, CombatSystem.weapon_def(w).display_name, _list_has("weapons", w),
			func(on: bool) -> void: _toggle_list("weapons", w, on, CombatSystem.WEAPON_DEFS.keys().filter(func(x: StringName) -> bool: return not CombatSystem.weapon_def(x).gun))))
	var shifts := _two_wide(UiKit.group(body, "Harbor Shifts", "ShiftsCard"))
	for k: String in HarborShifts.KINDS:
		out.append(_check(shifts, "Shift_" + k, HarborShifts.DISPLAY[k].capitalize(), _list_has("shifts", k),
			func(on: bool) -> void: _toggle_list("shifts", k, on, Array(HarborShifts.KINDS))))
	return out

## The score limit the host set for a mode, else that mode's own default.
func _score_limit_for(mode_id: String) -> int:
	var limits: Dictionary = Net.settings.get("score_limits", {})
	if limits.has(mode_id):
		return int(limits[mode_id])
	var d: ModeDef = MatchSession.MODE_DEFS.get(mode_id)
	return d.score_limit if d != null else 0

## Lists default to "everything on" until the host changes one.
func _list_has(key: String, item: Variant) -> bool:
	return not Net.settings.has(key) or (Net.settings[key] as Array).has(str(item))

func _toggle_list(key: String, item: Variant, on: bool, all_items: Array) -> void:
	var cur: Array = []
	if Net.settings.has(key):
		cur = (Net.settings[key] as Array).duplicate()
	else:
		for x in all_items:
			cur.append(str(x))
	cur.erase(str(item))
	if on:
		cur.append(str(item))
	Net.set_setting(key, cur)

func _two_wide(card: Control) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 2
	g.theme_type_variation = "MenuGrid"
	card.add_child(g)
	return g

## A number with a thumb-sized minus and plus.
func _spin(v: Container, node_name: String, caption: String, lo: float, hi: float, value: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.name = node_name
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.value_changed.connect(cb)
	var row := UiKit.row(v, caption, s, node_name + "Row")
	s.custom_minimum_size = Vector2(SPIN_W, STEP.y)
	for by: int in [-1, 1]:
		var b := RedlineTab.button(row, "−" if by < 0 else "+", "Less" if by < 0 else "More", func() -> void:
			Audio.play_ui("ui_tick")
			s.value += by, "MenuArrowButton", STEP)
		if by < 0:
			row.move_child(b, s.get_index())
	return s

func _check(v: Container, node_name: String, text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.name = node_name
	c.text = text
	c.button_pressed = on
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.toggled.connect(cb)
	v.add_child(c)
	return c

func _me() -> Dictionary:
	return Net.players.get(multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1, {})

func _team_names() -> Array:
	var out: Array = []
	for i in int(Net.settings.get("teams", 2)):
		out.append(CrewBrawl.TEAM_NAMES[i])
	return out

## One card per player: paint swatch, name, host / ready state, crew (in Crew Brawl).
func _card(id: int) -> Control:
	var p: Dictionary = Net.players[id]
	var card := PanelContainer.new()
	card.name = "Card_%d" % id
	card.theme_type_variation = "CardPanel"
	var row := HBoxContainer.new()
	card.add_child(row)
	var swatch := ColorRect.new()
	swatch.custom_minimum_size = Vector2(28, 28)
	swatch.color = Prefs.GARAGE.paint(int((p.get("look", {}) as Dictionary).get("paint", 0)))
	swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(swatch)
	var name_l := Label.new()
	name_l.text = str(p.get("name", "?"))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_l)
	var crew := str(Net.settings.get("mode", "")) == "crew_brawl"
	if crew:
		var t := Label.new()
		t.text = CrewBrawl.TEAM_NAMES[clampi(int(p.get("team", 0)), 0, CrewBrawl.TEAM_NAMES.size() - 1)]
		t.theme_type_variation = "DimLabel"
		row.add_child(t)
	var state := Label.new()
	state.name = "State"
	state.text = "HOST" if id == 1 else ("READY" if bool(p.get("ready", false)) else "not ready")
	state.theme_type_variation = "SectionLabel" if id == 1 or bool(p.get("ready", false)) else "DimLabel"
	row.add_child(state)
	return card

func _refresh() -> void:
	for c in players_box.get_children():
		players_box.remove_child(c)
		c.queue_free()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id: int in ids:
		var card := _card(id)
		players_box.add_child(card)
		if not _seen.has(id) and not _seen.is_empty():
			UiMotion.pop.call_deferred(card)
	_seen = ids
	var team_row := find_child("TeamRow", true, false) as Control
	if team_row != null:
		team_row.visible = str(Net.settings.get("mode", "")) == "crew_brawl"
	var game := str(Net.settings.get("mode", ""))
	var redline := game == Redline.MODE
	for show: Array in [[RACE_ONLY, game == "race"], [REDLINE_ONLY, redline], [RACING, redline or game == "race"],
			[BATTLE, not redline and game != "race"], [NOT_REDLINE, not redline], [["TeamsRow"], game == "crew_brawl"]]:
		for id: String in show[0]:
			var r := find_child(id, true, false) as Control
			if r != null:
				r.visible = show[1]
	var laps := find_child("LapsRow", true, false) as Control
	if laps != null and redline and RedlineArcade.of(Net.settings) != null:
		laps.visible = false  # the arcade games have their own length
	var start := find_child("Start", true, false) as Button
	if start != null:
		var guests := Net.players.size() - (1 if Net.players.has(1) else 0)
		start.text = "Start match (%d/%d ready)" % [Net.ready_count(), guests] if guests > 0 else "Start match"
	if is_inside_tree():
		UiKit.auto_focus(self)  # cards/rows changed: re-chain without moving focus
	var st := Net.settings
	if redline:
		var arcade := RedlineArcade.of(st)
		summary.text = "Redline · %s · %s · bots %d%s" % [arcade.title if arcade != null else "Race", Redline.track(str(st.get("track", ""))).display_name,
			int(st.get("bots", 0)), " · equal cars" if bool(st.get("redline_equal", false)) else ""]
		return
	summary.text = "%s · %d min · score limit %s · lives %s · bots %d%s" % [
		str(st.get("mode", "scrap_brawl")).replace("_", " ").capitalize(), int(float(st.get("round_time", 180.0)) / 60.0),
		str(_score_limit_for(str(st.get("mode", "scrap_brawl")))), str(st.get("lives", 0)) if int(st.get("lives", 0)) > 0 else "∞",
		int(st.get("bots", 0)), " · Glass Hull" if bool(st.get("glass_hull", false)) else ""]

func _on_match_started() -> void:
	visible = false
	Transition.meet_on_lan(Net.session)
	Net.match_ended.connect(func() -> void: visible = true, CONNECT_ONE_SHOT)

func _leave() -> void:
	Net.leave("")
	UiKit.go(self, Screen.home)

func go_back() -> void:
	Audio.play_ui("ui_back")
	_leave()

## Race: a Cup (races on four venues, points carried) or one race on a chosen circuit (0.12.1/0.12.6).
func _race_event(v: VBoxContainer) -> OptionButton:
	var events: Array = []  ## [cup id, track id]: one of the two is ""
	var names: Array = []
	for c: CupDef in RaceMode.cups():
		events.append([str(c.id), ""])
		names.append("%s (%d races)" % [c.display_name, c.race_count()])
	var files := Array(DirAccess.get_files_at("res://data/tracks"))
	files.sort()
	for f: String in files:
		if f.ends_with(".tres"):
			var def: TrackDef = load("res://data/tracks/" + f)
			events.append(["", str(def.id)])
			names.append("Single race: " + def.display_name)
	var cur_cup := str(Net.settings.get("cup", ""))
	var cur := 0
	for i in events.size():
		if (not cur_cup.is_empty() and events[i][0] == cur_cup) or \
				(cur_cup.is_empty() and events[i][1] == str(Net.settings.get("track", RaceMode.DEFAULT_TRACK))):
			cur = i
	var opt := UiKit.options(names, cur, func(i: int) -> void:
		if not str(events[i][0]).is_empty():
			Net.set_setting("cup", events[i][0])
			Net.set_setting("cup_round", 0)
			Net.set_setting("cup_points", {})
		else:
			Net.set_setting("cup", "")
			Net.set_setting("track", events[i][1]))
	opt.name = "RaceEvent"
	UiKit.row(v, "Race", opt, "RaceEventRow")
	return opt

## REDLINE (2.0): its own circuits, and Equal cars (everybody drives the same car at the same level).
func _redline_rules(v: VBoxContainer) -> Array:
	var tracks := RedlineCareer.playable_tracks()
	var opt := UiKit.options(tracks.map(func(t: RedlineTrackDef) -> String: return t.display_name),
		maxi(0, tracks.map(func(t: RedlineTrackDef) -> String: return str(t.id)).find(str(Net.settings.get("track", "")))),
		func(i: int) -> void: Net.set_setting("track", str(tracks[i].id)))
	opt.name = "RedlineTrack"
	UiKit.row(v, "Track", opt, "RedlineTrackRow")
	var games: Array = RedlineArcade.all().filter(func(d: RedlineArcadeDef) -> bool: return d.rivals_max > 0 and not d.offline)
	var ids: Array = [""] + games.map(func(d: RedlineArcadeDef) -> String: return d.id)
	var game := UiKit.options(["Race"] + games.map(func(d: RedlineArcadeDef) -> String: return d.title),
		maxi(0, ids.find(str(Net.settings.get(RedlineArcade.KEY, "")))),
		func(i: int) -> void: Net.set_setting(RedlineArcade.KEY, ids[i]))
	game.name = "RedlineGame"
	UiKit.row(v, "Game", game, "RedlineGameRow")
	var street := RedlineCivilians.RULES
	var cars := UiKit.options(street.amount_names, RedlineCivilians.amount_of(Net.settings),
		func(i: int) -> void: Net.set_setting(RedlineCivilians.KEY, street.amounts[i]))
	cars.name = "RedlineTraffic"
	UiKit.row(v, "Traffic (races only)", cars, "RedlineTrafficRow")
	var hours := RedlineTime.ids()
	var time := UiKit.options(RedlineTime.names(), maxi(0, hours.find(str(Net.settings.get(RedlineTime.KEY, RedlineTime.OWN)))),
		func(i: int) -> void: Net.set_setting(RedlineTime.KEY, hours[i]))
	time.name = "RedlineTime"
	UiKit.row(v, "Time of day", time, "RedlineTimeRow")
	return [opt, game, cars, time, _check(v, "RedlineEqual", "Equal cars: everybody drives the same car, upgrades don't count", bool(Net.settings.get("redline_equal", false)),
		func(on: bool) -> void: Net.set_setting("redline_equal", on))]

## Race and Redline share the "track" setting but not their circuits.
func _track_for_mode(mode_id: String) -> void:
	var id := str(Net.settings.get("track", ""))
	if mode_id == Redline.MODE:
		Net.set_setting("cup", "")
		if RedlineCareer.playable_tracks().all(func(t: RedlineTrackDef) -> bool: return str(t.id) != id):
			var opt := find_child("RedlineTrack", true, false) as OptionButton
			Net.set_setting("track", str(RedlineCareer.playable_tracks()[maxi(0, opt.selected if opt != null else 0)].id))
	elif not id.is_empty() and not ResourceLoader.exists("res://data/tracks/%s.tres" % id):
		var ev := find_child("RaceEvent", true, false) as OptionButton
		Net.settings.erase("track")
		if ev != null:
			ev.item_selected.emit(ev.selected)  # back to the event the Race picker shows
