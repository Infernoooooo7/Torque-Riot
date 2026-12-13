extends Control
## Lobby (placeholder until M6): players, the host's IP for Join-by-IP, bot count, Start (host).

const MENU := "res://src/ui/main_menu.tscn"

var players_box: VBoxContainer
var info: Label

func _ready() -> void:
	var v := UiKit.centered_root(self)
	UiKit.label(v, "LOBBY")
	info = UiKit.label(v, "", "Info")
	players_box = UiKit.vbox(v, 6)
	players_box.name = "Players"
	var focus: Array = []
	if Net.is_host():
		var ips := Discovery.local_ipv4()
		info.text = "Others join with your IP: %s" % (", ".join(ips) if not ips.is_empty() else "(no network found)")
		var bots := SpinBox.new()
		bots.name = "Bots"
		bots.min_value = 0
		bots.max_value = NetConstants.MAX_KARTS - 1
		bots.value = int(Net.settings.get("bots", 0))
		bots.prefix = "Bots:"
		bots.custom_minimum_size = UiKit.BUTTON_MIN
		bots.value_changed.connect(func(x: float) -> void: Net.set_setting("bots", int(x)))
		v.add_child(bots)
		focus.append(bots)
		var takeover := CheckButton.new()
		takeover.name = "BotTakeover"
		takeover.text = "Bots take over players who disconnect"
		takeover.button_pressed = bool(Net.settings.get("bot_takeover", false))
		takeover.toggled.connect(func(on: bool) -> void: Net.set_setting("bot_takeover", on))
		v.add_child(takeover)
		focus.append(takeover)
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

func _refresh() -> void:
	for c in players_box.get_children():
		c.queue_free()
	var ids: Array = Net.players.keys()
	ids.sort()
	for id: int in ids:
		UiKit.label(players_box, "• %s%s" % [Net.players[id]["name"], "  (host)" if id == 1 else ""])
	UiKit.label(players_box, "Bots: %d" % int(Net.settings.get("bots", 0)))

func _on_match_started() -> void:
	# The match runs under /root/Match; hide the lobby until it ends.
	visible = false
	Net.match_ended.connect(func() -> void: visible = true, CONNECT_ONE_SHOT)

func _leave() -> void:
	Net.leave("")
	UiKit.go(self, MENU)
