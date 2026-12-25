extends Node
## Autoload "Net": ENet connection, lobby and every RPC endpoint (SPEC §10). Host-authoritative
## listen server: the host is peer 1 and simulates; clients send InputFrames and render snapshots.
## All RPCs live on this node (same path on every peer); match logic is in MatchSession.

signal state_changed(state: int)
signal lobby_changed
signal join_refused(reason: String)
signal host_left(reason: String)
signal connection_failed(reason: String)
signal match_started
signal match_ended

enum State { OFFLINE, HOSTING, CONNECTING, IN_LOBBY, IN_MATCH }

const MATCH_SCENE := preload("res://src/net/match_session.gd")

var state: int = State.OFFLINE
var dedicated: bool = false
var local_name: String = "Driver"
var players: Dictionary = {}  ## peer id -> {"name": String}
## A new lobby's rules. "sidearm": empty-handed Fire shoots the Scrap Pistol (owner play-test).
const DEFAULT_SETTINGS := {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false, "sidearm": true,
	"aim_assist": true, "wreck_echo": false, "drums": true}
var settings: Dictionary = DEFAULT_SETTINGS.duplicate()
var next_mode: String = ""  ## the game a lobby opened from a menu starts with ("" = as last time)
var last_message: String = ""  ## shown by menus after a disconnect/refusal
var session: MatchSession = null
var host_ip: String = ""

var _refused: bool = false
var _dropped: Dictionary = {}  ## host: peers being removed (no more sends to them)
var _connect_deadline: float = 0.0

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func is_host() -> bool:
	return state != State.OFFLINE and multiplayer.has_multiplayer_peer() and multiplayer.is_server()

func is_online() -> bool:
	return state != State.OFFLINE

func human_count() -> int:
	return players.size()

# ---------------------------------------------------------------- host / join / leave

func host(port: int = NetConstants.GAME_PORT, p_dedicated: bool = false) -> Error:
	leave("")
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port, NetConstants.MAX_CLIENT_CONNECTIONS)
	if err != OK:
		last_message = "Couldn't host on port %d (is another game already hosting on this device?)" % port
		return err
	multiplayer.multiplayer_peer = peer
	# No client-to-client relay: clients only talk to the host. (Relay also announces every
	# disconnect to the other clients, which fails noisily when several leave at once.)
	(multiplayer as SceneMultiplayer).server_relay = false
	_dropped.clear()
	dedicated = p_dedicated
	players.clear()
	if not dedicated:
		players[1] = {"name": local_name, "look": Prefs.look()}
	last_message = ""
	_set_state(State.HOSTING)
	Discovery.start_beacon(port, self)
	lobby_changed.emit()
	return OK

func join(ip: String, port: int = NetConstants.GAME_PORT) -> Error:
	leave("")
	var addr := ip.strip_edges()
	if not addr.is_valid_ip_address():
		last_message = "\"%s\" isn't an IP address. Ask the host for the IP shown on their screen (like 192.168.1.20)." % addr
		connection_failed.emit(last_message)
		return ERR_INVALID_PARAMETER
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(addr, port)
	if err != OK:
		last_message = "Couldn't start connecting to %s." % addr
		connection_failed.emit(last_message)
		return err
	multiplayer.multiplayer_peer = peer
	host_ip = addr
	_refused = false
	last_message = ""
	_connect_deadline = Time.get_ticks_msec() / 1000.0 + NetConstants.CONNECT_TIMEOUT_S
	_set_state(State.CONNECTING)
	return OK

## Close everything and go back to OFFLINE. `message` is kept for the menu to show.
func leave(message: String = "") -> void:
	Discovery.stop_beacon()
	_end_session()
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null and enet.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED \
			and not multiplayer.is_server() and state in [State.IN_LOBBY, State.IN_MATCH]:
		# Tell the host first so it stops sending to us before ENet tears the link down.
		_bye.rpc_id(1)
		if enet.host != null:
			enet.host.flush()
	if multiplayer.has_multiplayer_peer():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	dedicated = false
	if not message.is_empty():
		last_message = message
	if state != State.OFFLINE:
		_set_state(State.OFFLINE)

func _process(_delta: float) -> void:
	if state == State.CONNECTING and Time.get_ticks_msec() / 1000.0 > _connect_deadline:
		_fail_connect()

# ---------------------------------------------------------------- lobby

func set_setting(key: String, value: Variant) -> void:
	if not is_host():
		return
	settings[key] = value
	_to_clients(_lobby_state, [players, settings])
	lobby_changed.emit()

## This player's own lobby flags: "ready" (bool) and "team" (Crew Brawl pick, 0..3).
func set_my_flag(key: String, value: Variant) -> void:
	if not multiplayer.has_multiplayer_peer():
		return
	if is_host():
		_apply_player_flag(1, key, value)
	else:
		_player_flag.rpc_id(1, key, value)

func _apply_player_flag(id: int, key: String, value: Variant) -> void:
	if not players.has(id) or state == State.IN_MATCH:
		return
	match key:
		"ready":
			players[id]["ready"] = bool(value)
		"team":
			players[id]["team"] = clampi(int(value), 0, NetConstants.MAX_TEAMS - 1)
		_:
			return  # unknown flags are ignored
	_to_clients(_lobby_state, [players, settings])
	lobby_changed.emit()

func ready_count() -> int:
	var n := 0
	for id: int in players:
		if bool(players[id].get("ready", false)):
			n += 1
	return n

func start_match() -> void:
	if not is_host() or state == State.IN_MATCH:
		return
	settings["seed"] = randi()  # fresh crate sequence every match
	var team_of := {}  # Crew Brawl: each player's own pick from the lobby
	for id: int in players:
		if players[id].has("team"):
			team_of[id] = int(players[id]["team"])
	settings["team_of"] = team_of
	_to_clients(_start_match, [settings])
	_begin_session(true)

## Host: Rematch, or in a Cup the next race (settings carry the Cup points; 0.12.1).
func next_match() -> void:
	if not is_host():
		return
	if session != null and session.mode is RaceMode:
		settings = RaceMode.after_race(settings, session.mode.standings())
		lobby_changed.emit()
	end_match()
	start_match()

func end_match() -> void:
	if is_host():
		_to_clients(_end_match)
	_end_session()
	if state == State.IN_MATCH:
		_set_state(State.HOSTING if is_host() else State.IN_LOBBY)
	match_ended.emit()

# ---------------------------------------------------------------- connection callbacks

func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server():
		return
	_dropped.erase(id)
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		var p := enet.get_peer(id)
		if p != null:
			p.set_timeout(0, NetConstants.PEER_TIMEOUT_MIN_MS, NetConstants.PEER_TIMEOUT_MAX_MS)
			p.throttle_configure(NetConstants.THROTTLE_INTERVAL_MS, NetConstants.THROTTLE_ACCELERATION, NetConstants.THROTTLE_DECELERATION)  # tells the client too

func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	_dropped[id] = true
	if players.erase(id):
		if session != null:
			session.on_peer_left(id)
		_to_clients(_lobby_state, [players, settings])
		lobby_changed.emit()

func _on_connected_to_server() -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet != null:
		var p := enet.get_peer(1)
		if p != null:
			p.set_timeout(0, NetConstants.PEER_TIMEOUT_MIN_MS, NetConstants.PEER_TIMEOUT_MAX_MS)
	_hello.rpc_id(1, local_name, NetConstants.PROTOCOL_VERSION, Prefs.look())

func _on_connection_failed() -> void:
	_fail_connect()

func _fail_connect() -> void:
	var msg := ("Couldn't reach a host at %s. Check you're on the same Wi-Fi or hotspot, the host is in its "
		+ "lobby, and the IP is right. Guest Wi-Fi often blocks players from seeing each other.") % host_ip
	leave(msg)
	connection_failed.emit(msg)

func _on_server_disconnected() -> void:
	if _refused or state == State.OFFLINE:
		return
	var msg := "The host left the match. You're back at the menu."
	leave(msg)
	host_left.emit(msg)

# ---------------------------------------------------------------- RPCs: lobby

@rpc("any_peer", "call_remote", "reliable")
func _hello(player_name: String, version: String, look: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if version != NetConstants.PROTOCOL_VERSION:
		_refuse(id, "This host runs a different game version (%s, you have %s). Install the same build on both devices." % [version, NetConstants.PROTOCOL_VERSION])
		return
	if state == State.IN_MATCH:
		_refuse(id, "A match is in progress. Join when the host is back in the lobby.")
		return
	if players.size() >= NetConstants.MAX_KARTS:
		_refuse(id, "Lobby full (%d/%d players)." % [players.size(), NetConstants.MAX_KARTS])
		return
	players[id] = {"name": player_name.left(Prefs.GARAGE.max_name_length), "look": Prefs.GARAGE.sanitize(look)}
	_to_clients(_lobby_state, [players, settings])
	lobby_changed.emit()

func _refuse(id: int, reason: String) -> void:
	_refused_rpc.rpc_id(id, reason)
	await get_tree().create_timer(NetConstants.REFUSE_DISCONNECT_DELAY_S).timeout
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and _peer_connected(id):
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)

@rpc("any_peer", "call_remote", "reliable")
func _player_flag(key: String, value: Variant) -> void:
	if multiplayer.is_server():
		_apply_player_flag(multiplayer.get_remote_sender_id(), key, value)

@rpc("any_peer", "call_remote", "reliable")
func _bye() -> void:
	if multiplayer.is_server():
		var id := multiplayer.get_remote_sender_id()
		_dropped[id] = true
		_on_peer_disconnected(id)

@rpc("authority", "call_remote", "reliable")
func _kicked(reason: String) -> void:
	_refused = true
	leave(reason)
	host_left.emit(reason)

@rpc("authority", "call_remote", "reliable")
func _refused_rpc(reason: String) -> void:
	_refused = true
	leave(reason)
	join_refused.emit(reason)

@rpc("authority", "call_remote", "reliable")
func _lobby_state(p_players: Dictionary, p_settings: Dictionary) -> void:
	players = p_players
	settings = p_settings
	if state == State.CONNECTING:
		_set_state(State.IN_LOBBY)
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _start_match(p_settings: Dictionary) -> void:
	settings = p_settings
	_begin_session(false)

@rpc("authority", "call_remote", "reliable")
func _end_match() -> void:
	end_match()

# ---------------------------------------------------------------- RPCs: match (forwarded to session)

@rpc("authority", "call_remote", "reliable")
func _spawn_kart(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float,
		look: Dictionary) -> void:
	if session != null:
		session.client_spawn(kart_id, owner_peer, kart_name, pos, heading, Prefs.GARAGE.sanitize(look))

@rpc("authority", "call_remote", "reliable")
func _despawn_kart(kart_id: int) -> void:
	if session != null:
		session.client_despawn(kart_id)

@rpc("authority", "call_remote", "reliable")
func _event(kind: String, args: Array) -> void:
	if session != null:
		session.on_event(kind, args)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func _snapshot(data: PackedByteArray) -> void:
	if session != null:
		session.client_snapshot(data)

@rpc("any_peer", "call_remote", "unreliable_ordered", 2)
func _kart_input(match_id: int, kart_id: int, frame: Array) -> void:
	if session != null and multiplayer.is_server():
		session.host_receive_input(multiplayer.get_remote_sender_id(), kart_id, frame, match_id)

## Called by MatchSession (host) to replicate.
func broadcast_spawn(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float,
		look: Dictionary = {}) -> void:
	_to_clients(_spawn_kart, [kart_id, owner_peer, kart_name, pos, heading, look])

func broadcast_despawn(kart_id: int) -> void:
	_to_clients(_despawn_kart, [kart_id])

func broadcast_event(kind: String, args: Array) -> void:
	_to_clients(_event, [kind, args])

func broadcast_snapshot(data: PackedByteArray) -> void:
	_to_clients(_snapshot, [data])

func send_input(kart_id: int, frame: InputFrame) -> void:
	_kart_input.rpc_id(1, int(settings.get("seed", 0)), kart_id, frame.to_array())  # match id: see host_receive_input

## Send an authority RPC to every fully connected client (skips peers mid-disconnect, which
## would make ENet log send errors).
func _to_clients(method: Callable, args: Array = []) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	for id: int in players:
		if id != 1 and _peer_connected(id):
			method.rpc_id.callv([id] + args)

func _peer_connected(id: int) -> bool:
	if _dropped.has(id) or not multiplayer.get_peers().has(id):
		return false
	# Another peer's disconnect can be mid-flight in the same ENet poll (state ZOMBIE/DISCONNECTING).
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if enet == null:
		return true
	var p := enet.get_peer(id)
	return p != null and p.get_state() == ENetPacketPeer.STATE_CONNECTED

## Host: drop a client that went silent mid-match (faster than ENet's own timeout).
func drop_peer(id: int) -> void:
	if not multiplayer.has_multiplayer_peer() or not multiplayer.is_server():
		return
	if _dropped.has(id):
		return
	if _peer_connected(id):
		_kicked.rpc_id(id, "The host stopped hearing from your device (weak Wi-Fi?), so you were taken out of the match. Rejoin from the lobby.")
	_dropped[id] = true
	_on_peer_disconnected(id)
	await get_tree().create_timer(NetConstants.REFUSE_DISCONNECT_DELAY_S).timeout
	if multiplayer.has_multiplayer_peer() and multiplayer.is_server() and multiplayer.get_peers().has(id):
		(multiplayer.multiplayer_peer as ENetMultiplayerPeer).disconnect_peer(id)

## Client: the host went silent mid-match.
func host_timed_out() -> void:
	_on_server_disconnected()

# ---------------------------------------------------------------- session

func _begin_session(as_host: bool) -> void:
	_end_session()
	session = MATCH_SCENE.new()
	session.name = "Match"
	get_tree().root.add_child(session)
	session.setup(as_host, settings)
	if DisplayServer.get_name() != "headless":
		if session.redline():
			RedlineRaceFlow.attach(session)
		var hud := session.create_presentation(TouchControls.wanted())
		hud.rematch_requested.connect(next_match)
		var to_menu := func() -> void:
			leave("")
			get_tree().change_scene_to_file(BlackBox.stand_in("res://src/ui/main_menu.tscn"))
		hud.menu_requested.connect(to_menu)
		hud.leave_requested.connect(to_menu)
		hud.lobby_requested.connect(func() -> void: end_match())  # everyone returns to the lobby
	_set_state(State.IN_MATCH)
	match_started.emit()

func _end_session() -> void:
	if session != null:
		session.queue_free()
		session = null

func _set_state(s: int) -> void:
	state = s
	state_changed.emit(s)
