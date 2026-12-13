class_name CombatHarness
extends RefCounted
## Host-only match (no network peers) in the greybox arena with karts placed where a test needs
## them. Karts are driven only by InputFrames (host_set_frame); weapons are granted as host events.

const NO_BOTS := {"bots": 0, "mode": "scrap_brawl", "seed": 777}

static func session(test: Node, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	test.add_child(s)
	var settings := NO_BOTS.duplicate()
	settings.merge(extra, true)
	s.setup(true, settings, {})
	return s

## A kart driven by test frames, facing `heading` (0 = -Z).
static func kart(s: MatchSession, pos: Vector3, heading: float = 0.0, kart_name: String = "") -> int:
	return s.host_add_kart(MatchSession.BOT_OWNER, kart_name if not kart_name.is_empty() else "K", pos, heading)

## Route this peer's own (local) kart input through host_set_frame too, so fire()/frames() work for it.
static func script_local_input(s: MatchSession) -> void:
	s.input_source = func(_tick: int) -> InputFrame:
		return s._scripted.get(s.local_kart_id, InputFrame.new())

static func give(s: MatchSession, kart_id: int, weapon: StringName) -> void:
	s.emit_event("crate_taken", [-1, kart_id, weapon])

static func frames(test: TestCase, s: MatchSession, kart_id: int, f: InputFrame, ticks: int) -> void:
	s.host_set_frame(kart_id, f)
	await test.physics_frames(ticks)

## Press Fire for one tick (rising edge), then release.
static func fire(test: TestCase, s: MatchSession, kart_id: int, rear: bool = false) -> void:
	var f := InputFrame.new()
	f.fire = true
	f.rear_modifier = rear
	s.host_set_frame(kart_id, f)
	await test.physics_frames(1)
	s.host_set_frame(kart_id, InputFrame.new())
	await test.physics_frames(1)

static func count_events(s: MatchSession, kind: String) -> Array:
	var bag: Array = []
	s.event_applied.connect(func(k: String, a: Array) -> void:
		if k == kind:
			bag.append(a))
	return bag
