extends Node
## Autoload "Discovery": LAN host beacons and host list (SPEC §10).
## Host: once per second, a JSON beacon to 255.255.255.255, each interface's /24 broadcast and
## 127.0.0.1, all on DISCOVERY_PORT; answers pings on PING_PORT.
## Client: listens on DISCOVERY_PORT, keeps hosts heard in the last 3 s with a matching version,
## and pings them to show latency.

signal hosts_changed

## Tests can turn off the 127.0.0.1 target to prove broadcast delivery on its own.
static var include_loopback_target: bool = true

var hosts: Dictionary = {}  ## "ip:port" -> {ip, port, host_name, players, max_players, mode, version, last_seen, ping_ms}

var _beacon: PacketPeerUDP
var _beacon_port: int = 0
var _beacon_net: Node
var _beacon_timer: float = 0.0
var _ping_server: PacketPeerUDP
var _listener: PacketPeerUDP
var _ping_client: PacketPeerUDP
var _ping_sent: Dictionary = {}  ## ip -> msec
var _ping_timer: float = 0.0

# ---------------------------------------------------------------- host side

func start_beacon(game_port: int, net: Node) -> void:
	stop_beacon()
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon_port = game_port
	_beacon_net = net
	_beacon_timer = 0.0
	_ping_server = PacketPeerUDP.new()
	if _ping_server.bind(NetConstants.PING_PORT) != OK:
		_ping_server = null  # another host on this device; pings just won't be answered

func stop_beacon() -> void:
	if _beacon != null:
		_beacon.close()
		_beacon = null
	if _ping_server != null:
		_ping_server.close()
		_ping_server = null

func beacon_payload() -> Dictionary:
	var player_count := 0
	var mode := ""
	if _beacon_net != null:
		player_count = int(_beacon_net.call("human_count"))
		mode = str(_beacon_net.get("settings").get("mode", ""))
	return {"game": NetConstants.GAME_ID, "version": NetConstants.PROTOCOL_VERSION,
		"host_name": _host_name(), "port": _beacon_port, "players": player_count,
		"max_players": NetConstants.MAX_KARTS, "mode": mode}

static func broadcast_targets() -> PackedStringArray:
	return broadcast_targets_for(local_ipv4())

## Global broadcast, loopback, and the /24 broadcast of every LAN address (Godot exposes no
## netmask; phone hotspots and home routers are /24 in practice).
static func broadcast_targets_for(lan_ips: PackedStringArray) -> PackedStringArray:
	var out: PackedStringArray = ["255.255.255.255"]
	if include_loopback_target:
		out.append("127.0.0.1")
	for addr in lan_ips:
		var parts := addr.split(".")
		var bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
		if not out.has(bcast):
			out.append(bcast)
	return out

## Interfaces that carry mobile data / VPN / tunnels on Android, never the hotspot or Wi-Fi.
const NON_LAN_IFACE_PREFIXES: PackedStringArray = ["rmnet", "ccmni", "v4-", "pdp", "wwan", "clat",
	"dummy", "tun", "ppp", "ipsec", "seth", "radio"]

## This device's LAN IPv4 addresses, best first (shown on the host screen for "Join by IP").
static func local_ipv4() -> PackedStringArray:
	return lan_ipv4_from_interfaces(IP.get_local_interfaces())

## Addresses from Wi-Fi / hotspot / Ethernet interfaces only (mobile data often uses 10.x too).
static func lan_ipv4_from_interfaces(ifaces: Array) -> PackedStringArray:
	var addrs: PackedStringArray = []
	for iface: Dictionary in ifaces:
		var iname := str(iface.get("name", "")).to_lower()
		var skip := false
		for pre in NON_LAN_IFACE_PREFIXES:
			if iname.begins_with(pre):
				skip = true
		if not skip:
			for a: String in iface.get("addresses", []):
				addrs.append(a)
	return filter_lan_ipv4(addrs)

## Keep private LAN IPv4 only (drops loopback, link-local, IPv6, public and carrier-NAT 100.64/10
## mobile-data addresses) and order hotspot/home ranges first: 192.168, then 172.16–31, then 10.
static func filter_lan_ipv4(addresses: PackedStringArray) -> PackedStringArray:
	var ranked: Array = []
	for addr in addresses:
		if not addr.is_valid_ip_address() or addr.contains(":"):
			continue
		var p := addr.split(".")
		var a := p[0].to_int()
		var b := p[1].to_int()
		var rank := -1
		if a == 192 and b == 168:
			rank = 0
		elif a == 172 and b >= 16 and b <= 31:
			rank = 1
		elif a == 10:
			rank = 2
		if rank >= 0:
			ranked.append([rank, addr])
	ranked.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var out: PackedStringArray = []
	for r: Array in ranked:
		if not out.has(r[1]):
			out.append(r[1])
	return out

func _send_beacon() -> void:
	var data := JSON.stringify(beacon_payload()).to_utf8_buffer()
	for target in broadcast_targets():
		_beacon.set_dest_address(target, NetConstants.DISCOVERY_PORT)
		_beacon.put_packet(data)

# ---------------------------------------------------------------- client side

func start_listening() -> Error:
	stop_listening()
	_listener = PacketPeerUDP.new()
	# On Android this also takes the Wi-Fi multicast lock (needs CHANGE_WIFI_MULTICAST_STATE);
	# without it many phones drop incoming broadcast beacons, e.g. on the host's hotspot.
	_listener.set_broadcast_enabled(true)
	var err := _listener.bind(NetConstants.DISCOVERY_PORT)
	if err != OK:
		_listener = null
		return err
	_ping_client = PacketPeerUDP.new()
	_ping_client.bind(0)
	return OK

func stop_listening() -> void:
	if _listener != null:
		_listener.close()
		_listener = null
	if _ping_client != null:
		_ping_client.close()
		_ping_client = null
	hosts.clear()

func is_listening() -> bool:
	return _listener != null

## Parse one beacon; returns the host entry or {} when it isn't ours / wrong version.
static func parse_beacon(text: String, from_ip: String) -> Dictionary:
	var json := JSON.new()  # instance parse: junk packets don't log engine errors
	if json.parse(text) != OK:
		return {}
	var d: Variant = json.data
	if not d is Dictionary:
		return {}
	var b: Dictionary = d
	if b.get("game") != NetConstants.GAME_ID or b.get("version") != NetConstants.PROTOCOL_VERSION:
		return {}
	return {"ip": from_ip, "port": int(b.get("port", NetConstants.GAME_PORT)),
		"host_name": str(b.get("host_name", "?")).left(32), "players": int(b.get("players", 0)),
		"max_players": int(b.get("max_players", NetConstants.MAX_KARTS)), "mode": str(b.get("mode", "")),
		"version": str(b.get("version"))}

func _process(delta: float) -> void:
	if _beacon != null:
		_beacon_timer -= delta
		if _beacon_timer <= 0.0:
			_beacon_timer = NetConstants.BEACON_INTERVAL_S
			_send_beacon()
	if _ping_server != null:
		while _ping_server.get_available_packet_count() > 0:
			var pkt := _ping_server.get_packet()
			_ping_server.set_dest_address(_ping_server.get_packet_ip(), _ping_server.get_packet_port())
			_ping_server.put_packet(pkt)
	if _listener != null:
		_poll_listener(delta)

func _poll_listener(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var changed := false
	while _listener.get_available_packet_count() > 0:
		var pkt := _listener.get_packet()
		var ip := _listener.get_packet_ip()
		var entry := parse_beacon(pkt.get_string_from_utf8(), ip)
		if entry.is_empty():
			continue
		var key := "%s:%d" % [ip, entry["port"]]
		entry["last_seen"] = now
		entry["ping_ms"] = hosts[key]["ping_ms"] if hosts.has(key) else -1
		hosts[key] = entry
		changed = true
	for key: String in hosts.keys():
		if now - float(hosts[key]["last_seen"]) > NetConstants.HOST_EXPIRY_S:
			hosts.erase(key)
			changed = true
	_ping_timer -= delta
	if _ping_timer <= 0.0 and _ping_client != null:
		_ping_timer = NetConstants.BEACON_INTERVAL_S
		for key: String in hosts:
			var ip: String = hosts[key]["ip"]
			_ping_sent[ip] = Time.get_ticks_msec()
			_ping_client.set_dest_address(ip, NetConstants.PING_PORT)
			_ping_client.put_packet("ping".to_utf8_buffer())
	while _ping_client != null and _ping_client.get_available_packet_count() > 0:
		_ping_client.get_packet()
		var ip := _ping_client.get_packet_ip()
		if _ping_sent.has(ip):
			var ms := Time.get_ticks_msec() - int(_ping_sent[ip])
			for key: String in hosts:
				if hosts[key]["ip"] == ip:
					hosts[key]["ping_ms"] = ms
					changed = true
	if changed:
		hosts_changed.emit()

static func _host_name() -> String:
	var n := OS.get_model_name()
	if n.is_empty() or n == "GenericDevice":
		n = OS.get_environment("HOSTNAME")
	return ("%s's game" % Net.local_name) if n.is_empty() else "%s (%s)" % [Net.local_name, n]
