extends TestCase
## M4-11: lobby rules sync to clients (LAN latejoin scenario covers sync over the network) and
## change match behaviour: weapons, shifts, lives, Glass Hull, time/score limits, bots.

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func after_each() -> void:
	Net.leave("")
	Net.settings = {"mode": "scrap_brawl", "bots": 0, "bot_takeover": false}

func test_host_lobby_controls_write_settings() -> void:
	assert_eq(Net.host(47832), OK)
	var lobby: Control = load("res://src/ui/lobby.tscn").instantiate()
	add_child(lobby)
	await get_tree().process_frame
	for n in ["Mode", "TimeLimit", "ScoreLimit", "Lives", "Bots", "GlassHull", "Weapon_tick_charge", "Shift_blackout", "Start"]:
		assert_true(lobby.find_child(n, true, false) != null, n + " control")
	(lobby.find_child("Lives", true, false) as SpinBox).value = 3
	(lobby.find_child("GlassHull", true, false) as CheckButton).button_pressed = true
	(lobby.find_child("Weapon_tick_charge", true, false) as CheckButton).button_pressed = false
	(lobby.find_child("Mode", true, false) as OptionButton).item_selected.emit(2)
	assert_eq(int(Net.settings["lives"]), 3)
	assert_true(bool(Net.settings["glass_hull"]))
	assert_false((Net.settings["weapons"] as Array).has("tick_charge"))
	assert_eq(Net.settings["mode"], "beacon_hold")
	lobby.queue_free()

func test_weapon_toggles_limit_crate_rolls() -> void:
	var s := CombatHarness.session(self, {"weapons": ["slick_can", "tar_lobber"]})
	var seen := {}
	for i in 200:
		seen[CombatSystem.roll_weapon(s.combat.rng, s.combat.enabled_weapons)] = true
	assert_eq(seen.keys().size(), 2)
	assert_true(seen.has(&"slick_can") and seen.has(&"tar_lobber"))

func test_lives_eliminate_and_last_standing_wins() -> void:
	var s := CombatHarness.session(self, {"lives": 1, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	await physics_frames(10)
	var ends := CombatHarness.count_events(s, "round_end")
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(40)
	assert_eq(ends.size(), 1, "last kart standing ends the round early")
	assert_eq(s.mode.winner_id(), a)

func test_lives_no_respawn_when_out() -> void:
	var s := CombatHarness.session(self, {"lives": 1, "glass_hull": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	var b := CombatHarness.kart(s, Vector3(-8, 0, LANE_Z), FACE_WEST, "B")
	CombatHarness.kart(s, Vector3(-20, 0, LANE_Z - 8), FACE_WEST, "C")
	await physics_frames(10)
	CombatHarness.give(s, a, &"flare_rocket")
	await CombatHarness.fire(self, s, a)
	await physics_frames(int(3.5 * 60))
	assert_true(s.combat.hull(b).eliminated, "out of lives: eliminated")
	assert_true(s.karts[b].disabled, "spectating, not respawned")
	assert_false(s.mode.over, "two karts left: round continues")

func test_bot_count_setting() -> void:
	var s := CombatHarness.session(self, {"bots": 3})
	assert_eq(s.karts.size(), 3)
