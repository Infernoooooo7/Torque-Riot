extends Control
## Host / Join screen (SPEC §9/§10): host a game, pick a discovered host (name, players, ping), or
## always-visible Join by IP. Placeholder styling until M6.

const LOBBY := "res://src/ui/lobby.tscn"
const MENU := "res://src/ui/main_menu.tscn"

var host_list: VBoxContainer
var ip_field: LineEdit
var status: Label

func _ready() -> void:
	var v := UiKit.centered_root(self)
	UiKit.label(v, "MULTIPLAYER (same Wi-Fi or hotspot)")
	var name_field := LineEdit.new()
	name_field.name = "NameField"
	name_field.placeholder_text = "Your driver name"
	name_field.text = Net.local_name
	name_field.custom_minimum_size = UiKit.BUTTON_MIN
	name_field.text_changed.connect(func(t: String) -> void: Net.local_name = t.strip_edges() if not t.strip_edges().is_empty() else "Driver")
	v.add_child(name_field)
	var host_btn := UiKit.button(v, "Host a game", _on_host, "HostButton")
	UiKit.label(v, "Games on this network:")
	host_list = UiKit.vbox(v, 8)
	host_list.name = "HostList"
	var row := HBoxContainer.new()
	v.add_child(row)
	ip_field = LineEdit.new()
	ip_field.name = "IpField"
	ip_field.placeholder_text = "Host IP, e.g. 192.168.1.20"
	ip_field.custom_minimum_size = Vector2(UiKit.BUTTON_MIN.x, UiKit.BUTTON_MIN.y)
	ip_field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_NUMBER_DECIMAL
	row.add_child(ip_field)
	var join_btn := UiKit.button(row, "Join by IP", func() -> void: _join(ip_field.text), "JoinByIp")
	join_btn.custom_minimum_size.x = 200
	status = UiKit.label(v, "", "Status")
	var back := UiKit.button(v, "Back", _back, "Back")
	UiKit.chain_focus([name_field, host_btn, ip_field, join_btn, back])
	Discovery.hosts_changed.connect(_refresh_hosts)
	if Discovery.start_listening() != OK:
		status.text = "Can't listen for games on this device right now (port busy). Join by IP still works."
	_refresh_hosts()
	Net.connection_failed.connect(_on_failed)
	Net.join_refused.connect(_on_failed)
	Net.lobby_changed.connect(_on_lobby)
	host_btn.grab_focus.call_deferred()

func _exit_tree() -> void:
	Discovery.stop_listening()

func _refresh_hosts() -> void:
	for c in host_list.get_children():
		c.queue_free()
	if Discovery.hosts.is_empty():
		UiKit.label(host_list, "Looking for games… (none yet)")
		return
	for key: String in Discovery.hosts:
		var h: Dictionary = Discovery.hosts[key]
		var ping := "%d ms" % h["ping_ms"] if int(h["ping_ms"]) >= 0 else "…"
		var text := "%s   %d/%d players   %s" % [h["host_name"], h["players"], h["max_players"], ping]
		UiKit.button(host_list, text, func() -> void: _join(h["ip"], int(h["port"])))

func _on_host() -> void:
	if Net.host() != OK:
		status.text = Net.last_message
		return
	get_tree().change_scene_to_file(LOBBY)

func _join(ip: String, port: int = NetConstants.GAME_PORT) -> void:
	status.text = "Connecting to %s…" % ip.strip_edges()
	Net.join(ip, port)

func _on_lobby() -> void:
	if Net.state == Net.State.IN_LOBBY:
		get_tree().change_scene_to_file(LOBBY)

func _on_failed(reason: String) -> void:
	status.text = reason

func _back() -> void:
	Net.leave("")
	get_tree().change_scene_to_file(MENU)
