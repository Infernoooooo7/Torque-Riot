extends TestCase
## Realism stage 4 (0.14.3): the roof turret carries the gun the car actually holds (photo-scanned CC0
## pistol and rifle, built shotgun and launcher), with that gun's recoil (kick + muzzle climb that
## recovers), muzzle flash and light, a tracer that travels at the round's speed with the impact landing
## on arrival, impacts in the map's own ground colour, and layered sound (shot body + echo tail).

const GUNS := [CombatSystem.SIDEARM_ID, &"gun_pistol", &"gun_rifle", &"gun_shotgun", &"gun_sniper", &"gun_rocket"]
const MAX_GUN_TRIS := 5000

func _init() -> void:
	timeout_s = 300.0

func _race() -> MatchSession:
	return CombatHarness.session(self, {"mode": "race", "race_laps": 3, "sidearm": true})

func _pair(s: MatchSession, gap: float) -> Array:
	var t := s.arena as RaceTrack
	var pa := t.path.pos_at(5.0)
	var pb := t.path.pos_at(5.0 + gap)
	var d := pb - pa
	var face := atan2(-d.x, -d.z)
	return [CombatHarness.kart(s, pa, face, "Shooter"), CombatHarness.kart(s, pb, face, "Target")]

func _go(s: MatchSession) -> void:
	var race := s.mode as RaceMode
	while not race.go or race.race_time < s.mode.def.race_weapons_after + 0.1:
		await physics_frames(1)

func test_every_gun_has_a_look_and_a_phone_sized_model() -> void:
	for id: StringName in GUNS:
		var look := GunLook.for_weapon(id)
		assert_true(look != null and look.id == id, "%s has its own look" % id)
		if look.model != "":
			var m: Mesh = load(look.model)
			var tris := 0
			for s in m.get_surface_count():
				tris += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			assert_lt(tris, MAX_GUN_TRIS, "%s model within budget (%d)" % [id, tris])
		for clip in [look.sound_body, look.sound_tail]:
			assert_true(SfxSynth.NAMES.has(clip), "%s sound %s exists" % [id, clip])
	assert_true(GunLook.for_weapon(CombatSystem.SIDEARM_ID).model.contains("service_pistol"), "turret pistol is the scan")
	assert_true(GunLook.for_weapon(&"gun_rifle").model.contains("rifle"), "rifle is the scan")
	assert_eq(GunLook.for_weapon(&"mortar_pod").id, CombatSystem.SIDEARM_ID, "non-gun items keep the turret pistol")

func test_turret_shows_the_held_gun() -> void:
	var s := _race()
	var p := _pair(s, 40.0)
	s.create_presentation(false)
	await _go(s)
	var turret := (s.karts[p[0]] as Kart).visual.turret
	assert_eq(turret.gun_id, CombatSystem.SIDEARM_ID, "starts with the turret pistol")
	var pistol_reach := turret.to_local(turret.muzzle_position()).length()
	CombatHarness.give(s, p[0], &"gun_sniper")
	await physics_frames(2)
	assert_eq(turret.gun_id, &"gun_sniper", "the picked-up gun is mounted")
	assert_gt(turret.to_local(turret.muzzle_position()).length(), pistol_reach + 0.1, "longer gun, muzzle further out")
	var def := CombatSystem.weapon_def(&"gun_sniper")
	for i in def.magazine:
		await CombatHarness.fire(self, s, p[0])
		await physics_frames(int(def.duration * 60.0) + 1)
	assert_eq(turret.gun_id, CombatSystem.SIDEARM_ID, "sniper magazine spent: the turret pistol is back")
	s.queue_free()

func test_tracer_travels_and_the_impact_lands_on_arrival() -> void:
	var s := _race()
	var p := _pair(s, 30.0)
	s.create_presentation(false)
	await _go(s)
	var shots := CombatHarness.count_events(s, "shot")
	var before := s.juice.rounds_landed
	await CombatHarness.fire(self, s, p[0])
	assert_gt(shots.size(), 0, "a round was fired")
	var tracer := s.find_child("Tracer", true, false) as Node3D
	assert_true(tracer != null, "tracer in flight")
	var from: Vector3 = shots[0][1]
	var to: Vector3 = shots[0][2]
	assert_lt(tracer.global_position.distance_to(from), tracer.global_position.distance_to(to), "still near the muzzle")
	assert_eq(s.juice.rounds_landed, before, "nothing lands before the round arrives")
	await physics_frames(20)
	assert_gt(s.juice.rounds_landed, before, "lands once it arrives")
	s.queue_free()

func test_recoil_climbs_under_sustained_fire_and_recovers() -> void:
	var s := _race()
	var p := _pair(s, 60.0)
	s.create_presentation(false)
	await _go(s)
	var turret := (s.karts[p[0]] as Kart).visual.turret
	CombatHarness.give(s, p[0], &"gun_rifle")
	await CombatHarness.frames(self, s, p[0], InputFrame.make(0.0, 0.0, false, true), 30)
	assert_gt(turret.climb, 0.03, "full auto walks the muzzle up (%.3f rad)" % turret.climb)
	await CombatHarness.frames(self, s, p[0], InputFrame.new(), 90)
	assert_lt(turret.climb, 0.005, "settles back")
	s.queue_free()

func test_layered_shot_sound_and_map_coloured_impacts() -> void:
	var s := _race()
	var p := _pair(s, 30.0)
	s.create_presentation(false)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_rifle")
	await physics_frames(1)
	Audio.recent_sfx.clear()
	await CombatHarness.fire(self, s, p[0])
	var look := GunLook.for_weapon(&"gun_rifle")
	assert_true(Audio.recent_sfx.has(look.sound_body), "shot body (%s)" % str(Audio.recent_sfx))
	assert_true(Audio.recent_sfx.has(look.sound_tail), "echo tail (%s)" % str(Audio.recent_sfx))
	var theme := (s.arena as GreyboxArena).theme
	assert_eq(s.juice.impact_dust_color(), Color(theme.kick_color, 1.0) if theme.kick_up != "" else Juice.CONCRETE_DUST,
		"wall impacts throw up this map's ground")
	s.queue_free()
	var desert: MapTheme = load("res://data/maps/desert.tres")
	var winter: MapTheme = load("res://data/maps/winter.tres")
	assert_ne(desert.kick_color, winter.kick_color, "sand and snow differ")
