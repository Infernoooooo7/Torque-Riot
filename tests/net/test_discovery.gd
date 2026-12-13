extends TestCase
## M2-08: a beacon is found over loopback/broadcast; payload fields; version filter; 3 s expiry.

func after_each() -> void:
	Discovery.stop_beacon()
	Discovery.stop_listening()

func _wait_real(seconds: float, until: Callable = Callable()) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if until.is_valid() and until.call():
			return
		await get_tree().process_frame

func test_finds_host_via_beacon() -> void:
	assert_eq(Discovery.start_listening(), OK, "listener bound to discovery port")
	Discovery.start_beacon(NetConstants.GAME_PORT, Net)
	await _wait_real(3.0, func() -> bool: return not Discovery.hosts.is_empty())
	assert_false(Discovery.hosts.is_empty(), "host heard")
	if Discovery.hosts.is_empty():
		return
	var h: Dictionary = Discovery.hosts.values()[0]
	assert_eq(h["port"], NetConstants.GAME_PORT)
	assert_eq(h["max_players"], NetConstants.MAX_KARTS)
	assert_eq(h["version"], NetConstants.PROTOCOL_VERSION)
	assert_true(str(h["ip"]).is_valid_ip_address(), "sender ip recorded")
	await _wait_real(3.0, func() -> bool: return int(Discovery.hosts.values()[0].get("ping_ms", -1)) >= 0)
	assert_true(int(Discovery.hosts.values()[0]["ping_ms"]) >= 0, "ping measured")

func test_beacon_payload_fields() -> void:
	Discovery.start_beacon(NetConstants.GAME_PORT, Net)
	var p := Discovery.beacon_payload()
	for k in ["game", "version", "host_name", "port", "players", "max_players", "mode"]:
		assert_true(p.has(k), k)
	assert_eq(p["game"], "torque_riot")

func test_mismatched_version_ignored() -> void:
	var good := {"game": "torque_riot", "version": NetConstants.PROTOCOL_VERSION, "host_name": "a", "port": 47800,
		"players": 1, "max_players": 8, "mode": "x"}
	assert_false(Discovery.parse_beacon(JSON.stringify(good), "10.0.0.2").is_empty())
	var bad := good.duplicate()
	bad["version"] = "tr-net-0"
	assert_true(Discovery.parse_beacon(JSON.stringify(bad), "10.0.0.2").is_empty())
	var other := good.duplicate()
	other["game"] = "something_else"
	assert_true(Discovery.parse_beacon(JSON.stringify(other), "10.0.0.2").is_empty())
	assert_true(Discovery.parse_beacon("not json", "10.0.0.2").is_empty())

func test_host_expires_after_3s() -> void:
	# A distinctive game port so other hosts on the network can't keep "our" entry alive.
	var port := 47877
	var ours := func() -> bool:
		for h: Dictionary in Discovery.hosts.values():
			if int(h["port"]) == port:
				return true
		return false
	Discovery.start_listening()
	Discovery.start_beacon(port, Net)
	await _wait_real(3.0, ours)
	assert_true(ours.call(), "our host heard")
	Discovery.stop_beacon()
	await _wait_real(2.0, func() -> bool: return not ours.call())
	assert_true(ours.call(), "still listed 2 s after the last beacon")
	await _wait_real(2.5, func() -> bool: return not ours.call())
	assert_false(ours.call(), "gone after 3 s silence")

func test_lan_ip_filter_prefers_hotspot_ranges() -> void:
	# Typical hotspot host: Wi-Fi AP 192.168.x.1, mobile data on CGNAT/private ranges, IPv6, loopback.
	var got: PackedStringArray = Discovery.filter_lan_ipv4(PackedStringArray(["127.0.0.1", "100.72.13.9", "fe80::1",
		"10.143.22.7", "192.168.43.1", "169.254.3.3", "172.20.10.1", "8.8.8.8"]))
	assert_eq(got, PackedStringArray(["192.168.43.1", "172.20.10.1", "10.143.22.7"]))

func test_broadcast_targets_cover_private_subnets() -> void:
	var t: PackedStringArray = Discovery.broadcast_targets_for(PackedStringArray(["192.168.43.1", "10.0.5.20"]))
	assert_true(t.has("255.255.255.255"))
	assert_true(t.has("192.168.43.255"), "hotspot subnet broadcast")
	assert_true(t.has("10.0.5.255"))

func test_mobile_data_interfaces_hidden() -> void:
	var ifaces := [
		{"name": "rmnet_data0", "addresses": ["10.143.22.7"]},
		{"name": "wlan1", "addresses": ["192.168.43.1"]},
		{"name": "v4-rmnet_data0", "addresses": ["192.0.0.4"]},
		{"name": "ap0", "addresses": ["10.20.30.1"]}]
	assert_eq(Discovery.lan_ipv4_from_interfaces(ifaces), PackedStringArray(["192.168.43.1", "10.20.30.1"]))

func test_found_via_broadcast_only() -> void:
	# No loopback unicast: the beacon must arrive through a broadcast address.
	Discovery.include_loopback_target = false
	Discovery.start_listening()
	Discovery.start_beacon(47878, Net)
	await _wait_real(3.5, func() -> bool:
		for h: Dictionary in Discovery.hosts.values():
			if int(h["port"]) == 47878:
				return true
		return false)
	Discovery.include_loopback_target = true
	var found := false
	for h: Dictionary in Discovery.hosts.values():
		found = found or int(h["port"]) == 47878
	assert_true(found, "beacon heard via 255.255.255.255 / subnet broadcast")
