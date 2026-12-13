extends Control
## Lobby (placeholder styling until M6): players, the host's IP for Join-by-IP, and the host's
## match rules (SPEC §6): mode, time limit, score limit, lives, Glass Hull, bots, crews, per-weapon
## and per-Harbor-Shift toggles, bot takeover. Clients see a summary.

const MENU := "res://src/ui/main_menu.tscn"
const MODES := [["scrap_brawl", "Scrap Brawl"], ["crew_brawl", "Crew Brawl"], ["beacon_hold", "Beacon Hold"]]

var players_box: VBoxContainer
var info: Label
var summary: Label

func _ready() -> void:
	var v := UiKit.centered_root(self)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(760, 620)
	v.get_parent().remove_child(v)
	scroll.add_child(v)
	get_child(get_child_count() - 1).add_child(scroll)
	UiKit.label(v, "LOBBY")
	info = UiKit.label(v, "", "Info")
	players_box = UiKit.vbox(v, 6)
	players_box.name = "Players"
	summary = UiKit.label(v, "", "Summary")
	var focus: Array = []
	if Net.is_host():
		var ips := Discovery.local_ipv4()
		info.text = "Others join with your IP: %s" % (", ".join(ips) if not ips.is_empty() else "(no network found — turn on your hotspot or Wi-Fi)")
		focus.append_array(_host_controls(v))
		focus.append(UiKit.button(v, "Start match", Net.start_match, "Start"))
	else:
		info.text = "Waiting for the host to start…"
	focus.append(UiKit.button(v, "Leave", _leave, "Leave"))
	UiKit.chain_focus(focus)
	(focus[0] as Control).grab_focus.call_deferred()
	Net.lobby_changed.connect(_refresh)
	Net.host_left.connect(func(_r: String) -> void: UiKit.go(self, MENU))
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
		Net.set_setting("mode", MODES[i][0])
		var sl := find_child("ScoreLimit", true, false) as SpinBox
		if sl != null:
			sl.set_value_no_signal(_score_limit_for(MODES[i][0]))
			sl.editable = MODES[i][0] != "beacon_hold")
	v.add_child(mode)
	out.append(mode)
	out.append(_spin(v, "TimeLimit", "Time (min):", 1, 10, float(Net.settings.get("round_time", 180.0)) / 60.0,
		func(x: float) -> void: Net.set_setting("round_time", x * 60.0)))
	out.append(_spin(v, "ScoreLimit", "Score limit (0 = none):", 0, 50, _score_limit_for(str(Net.settings.get("mode", "scrap_brawl"))),
		func(x: float) -> void:
			var limits: Dictionary = (Net.settings.get("score_limits", {}) as Dictionary).duplicate()
			limits[str(Net.settings.get("mode", "scrap_brawl"))] = int(x)
			Net.set_setting("score_limits", limits)))
	out.append(_spin(v, "Lives", "Lives (0 = unlimited):", 0, 9, int(Net.settings.get("lives", 0)),
		func(x: float) -> void: Net.set_setting("lives", int(x))))
	out.append(_spin(v, "Bots", "Bots:", 0, NetConstants.MAX_KARTS - 1, int(Net.settings.get("bots", 0)),
		func(x: float) -> void: Net.set_setting("bots", int(x))))
	out.append(_spin(v, "Teams", "Crews (Crew Brawl):", 2, 4, int(Net.settings.get("teams", 2)),
		func(x: float) -> void: Net.set_setting("teams", int(x))))
	out.append(_check(v, "GlassHull", "Glass Hull (one hit smashes)", bool(Net.settings.get("glass_hull", false)),
		func(on: bool) -> void: Net.set_setting("glass_hull", on)))
	out.append(_check(v, "BotTakeover", "Bots take over players who disconnect", bool(Net.settings.get("bot_takeover", false)),
		func(on: bool) -> void: Net.set_setting("bot_takeover", on)))
	UiKit.label(v, "Weapons in crates:")
	for w: StringName in CombatSystem.WEAPON_DEFS:
		out.append(_check(v, "Weapon_" + w, CombatSystem.weapon_def(w).display_name, _list_has("weapons", w),
			func(on: bool) -> void: _toggle_list("weapons", w, on, CombatSystem.WEAPON_DEFS.keys())))
	UiKit.label(v, "Harbor Shifts:")
	for k: String in HarborShifts.KINDS:
		out.append(_check(v, "Shift_" + k, HarborShifts.DISPLAY[k].capitalize(), _list_has("shifts", k),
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

func _spin(v: VBoxContainer, node_name: String, prefix: String, lo: float, hi: float, value: float, cb: Callable) -> SpinBox:
	var s := SpinBox.new()
	s.name = node_name
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.prefix = prefix
	s.custom_minimum_size = UiKit.BUTTON_MIN
	s.value_changed.connect(cb)
	v.add_child(s)
	return s

func _check(v: VBoxContainer, node_name: String, text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.name = node_name
	c.text = text
	c.button_pressed = on
	c.toggled.connect(cb)
	v.add_child(c)
	return c

func _refresh() -> void:
	for c in players_box.get_children():
		c.queue_free()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id: int in ids:
		UiKit.label(players_box, "• %s%s" % [Net.players[id]["name"], "  (host)" if id == 1 else ""])
	var st := Net.settings
	summary.text = "%s · %d min · score limit %s · lives %s · bots %d%s" % [
		str(st.get("mode", "scrap_brawl")).replace("_", " ").capitalize(), int(float(st.get("round_time", 180.0)) / 60.0),
		str(_score_limit_for(str(st.get("mode", "scrap_brawl")))), str(st.get("lives", 0)) if int(st.get("lives", 0)) > 0 else "∞",
		int(st.get("bots", 0)), " · Glass Hull" if bool(st.get("glass_hull", false)) else ""]

func _on_match_started() -> void:
	visible = false
	Net.match_ended.connect(func() -> void: visible = true, CONNECT_ONE_SHOT)

func _leave() -> void:
	Net.leave("")
	UiKit.go(self, MENU)
