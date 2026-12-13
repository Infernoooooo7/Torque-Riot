extends TestCase
## M6-S1..S4: stretch modes. Each headless bot match completes with a valid winner, and each
## mode's own rule is checked.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _init() -> void:
	timeout_s = 300.0

## Bots-only match until round end (or the tick budget). Returns the session (caller frees it).
func _bot_match(mode_id: String, round_s: float, extra: Dictionary = {}) -> MatchSession:
	var s := MatchSession.new()
	add_child(s)
	var settings := {"mode": mode_id, "bots": 6, "seed": 2024, "round_time": round_s}
	settings.merge(extra, true)
	s.setup(true, settings, {})
	var t := 0
	while not s.mode.over and t < int(round_s * 60.0) + 120:
		await get_tree().physics_frame
		t += 1
	return s

func _assert_valid_winner(s: MatchSession, label: String) -> void:
	print("MODE %s: ended with %.0f s left, standings %s, lives %s" % [label, s.mode.time_left,
		s.mode.standings().slice(0, 3), s.mode.lives])
	assert_true(s.mode.over, label + ": round ended")
	var w := s.mode.winner_id()
	assert_true(s.karts.has(w), "%s: winner %d is a kart in the match" % [label, w])
	assert_eq(int(s.mode.standings()[0][0]), w, label + ": winner tops the standings")

# ---------------------------------------------------------------- Bolt Rush (M6-S1)

func test_bolt_rush_bot_match() -> void:
	var s := await _bot_match("bolt_rush", 60.0)
	_assert_valid_winner(s, "Bolt Rush")
	var total := 0
	for id: int in s.mode.scores:
		total += int(s.mode.scores[id])
	assert_gt(float(total), 0.0, "bots collected bolts")
	assert_gt(float(s.mode.get("bolts").size()), 0.0, "bolts on the ground")
	s.queue_free()

func test_bolt_rush_hit_drops_half() -> void:
	var s := CombatHarness.session(self, {"mode": "bolt_rush"})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(2)
	var m := s.mode as BoltRush
	s.emit_event("score", [b, 7, 0, 0])
	var before := m.bolts.size()
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(int(m.scores[b]), 3, "7 bolts, hit: drops 4 (half, rounded up)")
	assert_eq(int(m.scores[a]), 0, "the hitter gets no points for the hit itself")
	assert_eq(m.bolts.size(), before + 4, "dropped bolts land on the ground")
	s.queue_free()

# ---------------------------------------------------------------- Last Engine Running (M6-S2)

func test_last_engine_bot_match() -> void:
	var s := await _bot_match("last_engine", 150.0)
	_assert_valid_winner(s, "Last Engine")
	var m := s.mode
	assert_eq(m.lives_limit, 3, "3 lives by default")
	var w := m.winner_id()
	var alive := 0
	for id: int in m.lives:
		if int(m.lives[id]) > 0:
			alive += 1
	assert_gt(float(int(m.lives[w])), 0.0, "the winner still has lives")
	assert_true(alive == 1 or m.time_left <= 0.0, "ends with one kart running (or on time)")
	s.queue_free()

func test_last_engine_out_of_lives_spectates() -> void:
	var s := CombatHarness.session(self, {"mode": "last_engine", "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	var c := CombatHarness.kart(s, Vector3(-25, 0, LANE_Z), FACE_WEST, "C")
	await physics_frames(2)
	for i in 3:
		s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
		await physics_frames(int(s.mode.def.respawn_time * 60.0) + int(s.mode.def.spawn_shield * 60.0) + 10)
	assert_eq(int(s.mode.lives[b]), 0, "B out of lives")
	assert_true(s.combat.hull(b).eliminated, "B spectates")
	assert_false(s.mode.over, "two karts still running")
	for i in 3:
		s.combat.try_hit(c, a, Vector3(-27, 0, LANE_Z))
		await physics_frames(int(s.mode.def.respawn_time * 60.0) + int(s.mode.def.spawn_shield * 60.0) + 10)
	assert_true(s.mode.over, "last kart running ends the round")
	assert_eq(s.mode.winner_id(), a)
	s.queue_free()

# ---------------------------------------------------------------- Upgrade Ladder (M6-S3)

func test_upgrade_ladder_bot_match() -> void:
	var s := await _bot_match("upgrade_ladder", 120.0)
	_assert_valid_winner(s, "Upgrade Ladder")
	assert_eq((s.settings.get("weapons", null) as Array).size(), 0, "no crates")
	assert_true(Net.settings.get("weapons", null) == null or (Net.settings["weapons"] as Array).size() > 0,
		"the lobby's crate setting is untouched")
	s.queue_free()

func test_upgrade_ladder_rungs_and_final_smash() -> void:
	var s := CombatHarness.session(self, {"mode": "upgrade_ladder", "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(2)
	var m := s.mode as UpgradeLadder
	var ladder := m.def.ladder
	assert_eq(s.combat.hull(a).weapon, StringName(ladder[0]), "starts on the first rung")
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_eq(int(m.scores[a]), 1, "a smash climbs one rung")
	assert_eq(m.rung_weapon(a), StringName(ladder[1]))
	s.emit_event("score", [a, ladder.size() - 1, 0, 0])  # put A on the last rung
	await physics_frames(int(m.def.respawn_time * 60.0) + int(m.def.spawn_shield * 60.0) + 10)
	assert_false(m.over)
	s.combat.try_hit(b, a, Vector3(-12, 0, LANE_Z))
	await physics_frames(1)
	assert_true(m.over, "smash with the last weapon wins")
	assert_eq(m.winner_id(), a)
	s.queue_free()

func test_upgrade_ladder_refills_after_firing() -> void:
	var s := CombatHarness.session(self, {"mode": "upgrade_ladder"})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(2)
	await CombatHarness.fire(self, s, a)
	await physics_frames(2)
	assert_eq(s.combat.hull(a).weapon, (s.mode as UpgradeLadder).rung_weapon(a), "weapon back after the shot")
	s.queue_free()

# ---------------------------------------------------------------- Tick Tock (M6-S4)

func test_tick_tock_bot_match() -> void:
	var s := await _bot_match("tick_tock", 150.0)
	_assert_valid_winner(s, "Tick Tock")
	var lost := 0
	for id: int in s.mode.lives:
		lost += 3 - int(s.mode.lives[id])
	assert_gt(float(lost), 0.0, "the charge blew up karts")
	var points := 0
	for id: int in s.mode.scores:
		points += int(s.mode.scores[id])
	assert_gt(float(points), 0.0, "passing the charge on scores when it blows")
	s.queue_free()

func test_tick_tock_always_has_a_charge() -> void:
	var s := CombatHarness.session(self, {"mode": "tick_tock"})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	CombatHarness.kart(s, Vector3(-10, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(int(s.mode.def.tick_restart_delay * 60.0) + 5)
	var holder := s.combat.tick_holder
	assert_true(holder != -1, "a charge lands on someone")
	var fuse := int(CombatSystem.weapon_def(&"tick_charge").duration * 60.0)
	await physics_frames(fuse + 5)
	assert_eq(int(s.mode.lives[holder]), 2, "the holder lost a life when it blew")
	await physics_frames(int(s.mode.def.tick_restart_delay * 60.0) + 10)
	assert_true(s.combat.tick_holder != -1, "a new charge appears")
	assert_true(a >= 0)
	s.queue_free()

func test_lobby_offers_stretch_modes() -> void:
	var lobby_text := FileAccess.get_file_as_string("res://src/ui/lobby.gd")
	for id in ["bolt_rush", "last_engine", "upgrade_ladder", "tick_tock"]:
		assert_true(MatchSession.MODE_DEFS.has(id) and MatchSession.MODE_SCRIPTS.has(id), id + " registered")
		assert_true(lobby_text.contains("\"%s\"" % id), id + " in the lobby list")
