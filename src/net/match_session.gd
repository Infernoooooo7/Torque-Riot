class_name MatchSession
extends Node3D
## One networked match. Host: simulates every kart at 60 Hz from validated InputFrames and sends
## 30 Hz WorldSnapshots. Client: sends its InputFrame every tick and renders all karts (its own
## included: pure host authority in M2) from interpolated snapshots (SPEC §10).

signal kart_spawned(kart_id: int)
signal kart_removed(kart_id: int)
signal snapshot_received(tick: int)

const ARENA_SCENE := preload("res://src/arena/greybox_arena.tscn")
const KART_SCENE := preload("res://src/kart/kart.tscn")
const BOT_OWNER := 0
const CLOCK_SMOOTHING := 0.1
const CLOCK_SNAP_MS := 250.0

var is_host: bool = false
var arena: GreyboxArena
var tick: int = 0
var karts: Dictionary = {}  ## kart_id -> Kart
var owners: Dictionary = {}  ## kart_id -> peer id (0 = bot)
var names: Dictionary = {}  ## kart_id -> String
var local_kart_id: int = -1
## Where the local driver's input comes from (default: touch/keyboard/gamepad). Tests and the LAN
## harness replace it; it still produces InputFrames.
var input_source: Callable

var _local_input: LocalInput
var _bots: Dictionary = {}  ## kart_id -> BotDriver
var _inputs: Dictionary = {}  ## kart_id -> {"frame": InputFrame, "tick": int}
var _last_seq: Dictionary = {}  ## kart_id -> int
var _interps: Dictionary = {}  ## kart_id -> SnapshotInterpolator
var _receiver := SnapshotReceiver.new()
var _clock_offset_ms: float = 0.0
var _clock_synced: bool = false
var _camera: KartCamera
var _last_heard_ms: Dictionary = {}  ## host: peer -> msec of last input
var _last_snapshot_ms: int = 0  ## client

func setup(as_host: bool, settings: Dictionary) -> void:
	is_host = as_host
	arena = ARENA_SCENE.instantiate()
	add_child(arena)
	_local_input = LocalInput.new()
	add_child(_local_input)
	input_source = _local_input.sample
	if is_host:
		_host_spawn_all(settings)

# ---------------------------------------------------------------- host

func _host_spawn_all(settings: Dictionary) -> void:
	var peers: Array = Net.players.keys()
	peers.sort()
	var spawns := arena.get_spawn_points()
	var kart_id := 0
	for peer: int in peers:
		if kart_id >= NetConstants.MAX_KARTS:
			break
		_host_spawn(kart_id, peer, str(Net.players[peer]["name"]), spawns[kart_id % spawns.size()])
		kart_id += 1
	var bots := clampi(int(settings.get("bots", 0)), 0, NetConstants.MAX_KARTS - kart_id)
	for i in bots:
		_host_spawn(kart_id, BOT_OWNER, "Bot %d" % (i + 1), spawns[kart_id % spawns.size()])
		_bots[kart_id] = BotDriver.new(arena.get_waypoints(), 4 + i)
		kart_id += 1

func _host_spawn(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3) -> void:
	_spawn_local(kart_id, owner_peer, kart_name, pos, PI, false)
	Net.broadcast_spawn(kart_id, owner_peer, kart_name, pos, PI)

## Validate and store a client's InputFrame (SPEC §10: sender check + clamping).
## Returns false when rejected.
func host_receive_input(sender: int, kart_id: int, raw: Array) -> bool:
	if not owners.has(kart_id) or owners[kart_id] != sender:
		return false
	var frame := InputFrame.from_array(raw).clamped()
	if frame.seq <= int(_last_seq.get(kart_id, 0)):
		return false
	_last_seq[kart_id] = frame.seq
	_inputs[kart_id] = {"frame": frame, "tick": tick}
	_last_heard_ms[sender] = Time.get_ticks_msec()
	return true

## Latest accepted input for a kart (host), or null.
func host_input_for(kart_id: int) -> InputFrame:
	var entry: Dictionary = _inputs.get(kart_id, {})
	return entry.get("frame") as InputFrame if not entry.is_empty() else null

func on_peer_left(peer: int) -> void:
	for kart_id: int in owners.keys():
		if owners[kart_id] != peer:
			continue
		if bool(Net.settings.get("bot_takeover", false)):
			owners[kart_id] = BOT_OWNER
			_bots[kart_id] = BotDriver.new(arena.get_waypoints(), kart_id)
		else:
			_remove_kart(kart_id)
			Net.broadcast_despawn(kart_id)

func _host_tick() -> void:
	_drop_silent_peers()
	for kart_id: int in karts:
		var kart: Kart = karts[kart_id]
		var owner_peer: int = owners[kart_id]
		var frame: InputFrame
		if owner_peer == BOT_OWNER:
			frame = (_bots[kart_id] as BotDriver).think(kart, tick)
		elif owner_peer == multiplayer.get_unique_id():
			frame = input_source.call(tick)
			_last_seq[kart_id] = frame.seq
		else:
			var entry: Dictionary = _inputs.get(kart_id, {})
			if entry.is_empty() or tick - int(entry["tick"]) > NetConstants.INPUT_TIMEOUT_TICKS:
				frame = InputFrame.new()
			else:
				frame = entry["frame"]
		kart.set_input(frame)
	if tick % NetConstants.SNAPSHOT_EVERY_TICKS == 0:
		Net.broadcast_snapshot(build_snapshot().encode())

func _drop_silent_peers() -> void:
	var now := Time.get_ticks_msec()
	for kart_id: int in owners.keys():
		var peer: int = owners.get(kart_id, BOT_OWNER)
		if peer == BOT_OWNER or peer == multiplayer.get_unique_id():
			continue
		if not _last_heard_ms.has(peer):
			_last_heard_ms[peer] = now  # grace from spawn
		elif now - int(_last_heard_ms[peer]) > NetConstants.PEER_SILENT_DROP_MS:
			_last_heard_ms.erase(peer)
			Net.drop_peer(peer)

func build_snapshot() -> Snapshot:
	var s := Snapshot.new()
	s.tick = tick
	for kart_id: int in karts:
		s.karts.append((karts[kart_id] as Kart).to_state(kart_id, int(_last_seq.get(kart_id, 0))))
	return s

# ---------------------------------------------------------------- client

func client_spawn(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float) -> void:
	if karts.has(kart_id):
		return
	_spawn_local(kart_id, owner_peer, kart_name, pos, heading, true)
	var interp := SnapshotInterpolator.new()
	_interps[kart_id] = interp

func client_despawn(kart_id: int) -> void:
	_remove_kart(kart_id)

func client_snapshot(data: PackedByteArray) -> void:
	var s := Snapshot.decode(data)
	_last_snapshot_ms = Time.get_ticks_msec()
	if not _receiver.accept(s):
		return
	var host_ms := NetConstants.tick_to_ms(s.tick)
	var local_ms := Time.get_ticks_msec() * 1.0
	var sample := host_ms - local_ms
	if not _clock_synced or absf(sample - _clock_offset_ms) > CLOCK_SNAP_MS:
		_clock_offset_ms = sample
		_clock_synced = true
	else:
		_clock_offset_ms = lerpf(_clock_offset_ms, sample, CLOCK_SMOOTHING)
	for k in s.karts:
		if _interps.has(k.id):
			(_interps[k.id] as SnapshotInterpolator).push(host_ms, k.position, k.velocity, k.rotation, k.flags)
	snapshot_received.emit(s.tick)

func _client_tick() -> void:
	if _last_snapshot_ms == 0:
		_last_snapshot_ms = Time.get_ticks_msec()  # grace from match start
	elif Time.get_ticks_msec() - _last_snapshot_ms > NetConstants.HOST_SILENT_DROP_MS:
		Net.host_timed_out()
		return
	if local_kart_id != -1:
		var frame: InputFrame = input_source.call(tick)
		Net.send_input(local_kart_id, frame)
		if karts.has(local_kart_id):
			# Remote karts don't simulate; this only feeds the camera (look-back) and wheel visuals.
			(karts[local_kart_id] as Kart).set_input(frame)
	if not _clock_synced:
		return
	var now := Time.get_ticks_msec() + _clock_offset_ms
	for kart_id: int in _interps:
		if not karts.has(kart_id):
			continue
		var st := (_interps[kart_id] as SnapshotInterpolator).sample_at(now)
		if not st.is_empty():
			(karts[kart_id] as Kart).apply_remote_state(st["position"], st["velocity"], st["rotation"], st["flags"])

# ---------------------------------------------------------------- shared

func _physics_process(_delta: float) -> void:
	tick += 1
	if is_host:
		_host_tick()
	else:
		_client_tick()

func _spawn_local(kart_id: int, owner_peer: int, kart_name: String, pos: Vector3, heading: float,
		as_remote: bool) -> void:
	var kart: Kart = KART_SCENE.instantiate()
	kart.name = "Kart%d" % kart_id
	kart.remote = as_remote
	kart.position = pos
	kart.rotation.y = heading
	arena.add_child(kart)
	karts[kart_id] = kart
	owners[kart_id] = owner_peer
	names[kart_id] = kart_name
	if owner_peer == multiplayer.get_unique_id() and owner_peer != BOT_OWNER:
		local_kart_id = kart_id
		if DisplayServer.get_name() != "headless":
			_camera = KartCamera.new()
			add_child(_camera)
			_camera.follow(kart)
	kart_spawned.emit(kart_id)

func _remove_kart(kart_id: int) -> void:
	if not karts.has(kart_id):
		return
	(karts[kart_id] as Kart).queue_free()
	karts.erase(kart_id)
	owners.erase(kart_id)
	names.erase(kart_id)
	_interps.erase(kart_id)
	_inputs.erase(kart_id)
	_bots.erase(kart_id)
	if kart_id == local_kart_id:
		local_kart_id = -1
	kart_removed.emit(kart_id)
