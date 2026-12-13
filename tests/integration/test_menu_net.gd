extends TestCase
## M2-15: Host/Join screen lists discovered hosts and always shows Join-by-IP; buttons call Net.

var screen: Control

func before_each() -> void:
	screen = load("res://src/ui/host_join.tscn").instantiate()
	add_child(screen)
	await get_tree().process_frame

func after_each() -> void:
	Net.leave("")
	Discovery.stop_listening()

func test_join_by_ip_always_visible() -> void:
	var ip: LineEdit = screen.find_child("IpField", true, false)
	var join: Button = screen.find_child("JoinByIp", true, false)
	assert_true(ip != null and ip.is_visible_in_tree(), "IP field visible")
	assert_true(join != null and join.is_visible_in_tree(), "Join by IP button visible")

func test_join_by_ip_calls_net_join() -> void:
	(screen.find_child("IpField", true, false) as LineEdit).text = "127.0.0.1"
	(screen.find_child("JoinByIp", true, false) as Button).pressed.emit()
	assert_eq(Net.state, Net.State.CONNECTING)
	assert_eq(Net.host_ip, "127.0.0.1")

func test_bad_ip_gives_actionable_message() -> void:
	(screen.find_child("IpField", true, false) as LineEdit).text = "not-an-ip"
	(screen.find_child("JoinByIp", true, false) as Button).pressed.emit()
	assert_eq(Net.state, Net.State.OFFLINE)
	var status: Label = screen.find_child("Status", true, false)
	assert_true(status.text.contains("IP"), "status explains: " + status.text)

func test_discovered_host_listed_with_players_and_ping() -> void:
	Discovery.hosts["10.0.0.9:47800"] = {"ip": "10.0.0.9", "port": 47800, "host_name": "Pavan (OnePlus)",
		"players": 3, "max_players": 8, "mode": "scrap_brawl", "version": NetConstants.PROTOCOL_VERSION,
		"last_seen": Time.get_ticks_msec() / 1000.0, "ping_ms": 12}
	Discovery.hosts_changed.emit()
	await get_tree().process_frame
	var list: VBoxContainer = screen.find_child("HostList", true, false)
	var texts: PackedStringArray = []
	for c in list.get_children():
		if c is Button and not c.is_queued_for_deletion():
			texts.append((c as Button).text)
	assert_eq(texts.size(), 1, str(texts))
	if texts.size() == 1:
		assert_true(texts[0].contains("Pavan (OnePlus)") and texts[0].contains("3/8") and texts[0].contains("12 ms"), texts[0])

func test_host_button_hosts() -> void:
	var port_free := Net.host(47831)
	Net.leave("")
	assert_eq(port_free, OK)
	(screen.find_child("HostButton", true, false) as Button).pressed.emit()
	assert_true(Net.is_host(), "now hosting")
	assert_eq(UiKit.last_navigation, "res://src/ui/lobby.tscn", "goes to the lobby")
