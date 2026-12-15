extends TestCase
## 1.0.9 gun feel: every gun kicks the camera and buzzes the phone by its own amount (a sniper round
## hits harder than a rifle round), and the shotgun pumps / the sniper works its bolt a moment after each
## shot (heard by everyone near the car).

func _init() -> void:
	timeout_s = 300.0

func test_gun_feel_data() -> void:
	var rifle := GunLook.for_weapon(&"gun_rifle")
	var sniper := GunLook.for_weapon(&"gun_sniper")
	var shotgun := GunLook.for_weapon(&"gun_shotgun")
	assert_gt(sniper.camera_kick, rifle.camera_kick, "a sniper round kicks harder than a rifle round")
	assert_gt(shotgun.camera_kick, rifle.camera_kick)
	assert_gt(sniper.haptic_ms, rifle.haptic_ms, "and buzzes longer")
	for id in [CombatSystem.SIDEARM_ID, &"gun_pistol", &"gun_rifle", &"gun_shotgun", &"gun_sniper", &"gun_rocket"]:
		var l := GunLook.for_weapon(id)
		assert_gt(float(l.haptic_ms), 0.0, "%s buzzes" % id)
		assert_gt(l.camera_kick, 0.0, "%s kicks" % id)
		if l.sound_action != "":
			assert_true(SfxSynth.NAMES.has(l.sound_action), "%s action sound exists" % id)
	assert_eq(shotgun.sound_action, "shotgun_pump")
	assert_eq(sniper.sound_action, "bolt_cycle")

func test_my_shotgun_kicks_buzzes_and_pumps() -> void:
	var s := CombatHarness.session(self, {"mode": "race", "race_laps": 3, "sidearm": true})
	var t := s.arena as RaceTrack
	var h := t.path.heading_at(5.0)
	var me := s.host_add_kart(1, "Me", t.path.pos_at(5.0), h)
	CombatHarness.kart(s, t.path.pos_at(30.0), h, "Target")
	s.create_presentation(false)
	CombatHarness.script_local_input(s)
	var race := s.mode as RaceMode
	while not race.go or race.race_time < s.mode.def.race_weapons_after + 0.1:
		await physics_frames(1)
	CombatHarness.give(s, me, &"gun_shotgun")
	await physics_frames(2)
	var look := GunLook.for_weapon(&"gun_shotgun")
	s.juice.haptic_calls.clear()
	Audio.recent_sfx.clear()
	await CombatHarness.fire(self, s, me)
	assert_true(s.juice.haptic_calls.has(int(round(look.haptic_ms * s.juice.haptics_scale))), "buzz (%s)" % str(s.juice.haptic_calls))
	assert_gt(s.juice.kick, look.camera_kick * 0.8, "camera kick by the gun's own amount")
	assert_false(Audio.recent_sfx.has("shotgun_pump"), "the pump comes a moment after the shot")
	await get_tree().create_timer(look.action_delay + 0.2).timeout
	assert_true(Audio.recent_sfx.has("shotgun_pump"), "then the pump (%s)" % str(Audio.recent_sfx))
	s.queue_free()
