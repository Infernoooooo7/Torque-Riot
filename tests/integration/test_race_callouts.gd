extends TestCase
## 1.0.24: race callouts in the feed. "You passed Rossa" when you gain a place on someone, "Rossa passed
## you" when you lose one, and "FASTEST LAP" when someone beats the race's best lap so far.

func _init() -> void:
	timeout_s = 120.0

func _setup() -> Array:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3})
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	var a := CombatHarness.kart(s, t.get_spawn_points()[1], t.spawn_heading(1), "Rossa")
	var b := CombatHarness.kart(s, t.get_spawn_points()[2], t.spawn_heading(2), "Blitz Bo")
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	await physics_frames(2)
	return [s, hud, me, a, b]

func _feed(hud: Hud) -> PackedStringArray:
	var out := PackedStringArray()
	for l in hud._feed.get_children():
		out.append((l as Label).text)
	return out

func test_overtakes_are_called_out() -> void:
	var r: Array = await _setup()
	var s: MatchSession = r[0]
	var hud: Hud = r[1]
	var me: int = r[2]
	var a: int = r[3]
	var b: int = r[4]
	s.emit_event("race_pos", [a, me, b])
	await physics_frames(2)
	s.emit_event("race_pos", [me, a, b])  # past Rossa
	await physics_frames(2)
	assert_true(_feed(hud).has("You passed Rossa"), str(_feed(hud)))
	s.emit_event("race_pos", [me, b, a])  # two others swap: not about you
	await physics_frames(2)
	assert_eq(_feed(hud).size(), 1, "only your own place changes are called (%s)" % str(_feed(hud)))
	s.emit_event("race_pos", [b, me, a])  # Blitz Bo gets by
	await physics_frames(2)
	assert_true(_feed(hud).has("Blitz Bo passed you"), str(_feed(hud)))
	s.queue_free()

func test_fastest_laps_are_called_out() -> void:
	var r: Array = await _setup()
	var s: MatchSession = r[0]
	var hud: Hud = r[1]
	var a: int = r[3]
	var b: int = r[4]
	s.emit_event("race_lap", [a, 1, 42.0])  # the first lap anyone does: no fuss
	await physics_frames(2)
	assert_eq(_feed(hud).size(), 0, str(_feed(hud)))
	s.emit_event("race_lap", [b, 1, 43.0])  # slower
	s.emit_event("race_lap", [b, 2, 41.5])  # faster than anyone so far
	await physics_frames(2)
	assert_true(_feed(hud).has("FASTEST LAP Blitz Bo 0:41.5"), str(_feed(hud)))
	s.queue_free()
