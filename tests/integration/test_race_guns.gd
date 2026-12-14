extends TestCase
## 0.12.2 (owner): race crates drop guns by rarity — common Pistol, rare Assault Rifle, epic Shotgun,
## legendary Sniper, mythic Rocket Launcher. A gun loads into the roof turret with its own ammo; when
## it runs dry the turret pistol is back. Race minimap: opponents white, you green.

const GUNS := [&"gun_pistol", &"gun_rifle", &"gun_shotgun", &"gun_sniper", &"gun_rocket"]
const ODDS := {&"gun_pistol": 0.40, &"gun_rifle": 0.27, &"gun_shotgun": 0.18, &"gun_sniper": 0.10, &"gun_rocket": 0.05}
const RARITY := {&"gun_pistol": "common", &"gun_rifle": "rare", &"gun_shotgun": "epic", &"gun_sniper": "legendary", &"gun_rocket": "mythic"}

func _init() -> void:
	timeout_s = 300.0

func _race(extra: Dictionary = {}) -> MatchSession:
	var x := {"mode": "race", "race_laps": 3, "sidearm": true}
	x.merge(extra, true)
	return CombatHarness.session(self, x)

## The start straight: target `gap` metres ahead, shooter facing it (clear of the boost pad at 60 m).
func _pair(s: MatchSession, gap: float) -> Array:
	var t := s.arena as RaceTrack
	var at := 5.0
	var pa := t.path.pos_at(at)
	var pb := t.path.pos_at(at + gap)
	var d := pb - pa
	var face := atan2(-d.x, -d.z)
	var a := CombatHarness.kart(s, pa, face, "Shooter")
	var b := CombatHarness.kart(s, pb, face, "Target")
	return [a, b]

func _go(s: MatchSession) -> void:
	var race := s.mode as RaceMode
	while not race.go or race.race_time < s.mode.def.race_weapons_after + 0.1:
		await physics_frames(1)

func test_race_crates_drop_only_guns_at_the_stated_odds() -> void:
	var s := _race()
	var pool := s.combat.enabled_weapons
	assert_eq(pool.size(), 5, "race pool: the five guns (%s)" % str(pool))
	for g: StringName in GUNS:
		assert_true(pool.has(g), str(g))
		assert_eq(CombatSystem.weapon_def(g).rarity, RARITY[g])
		assert_true(CombatSystem.weapon_def(g).gun)
	var r := RandomNumberGenerator.new()
	r.seed = 99
	var counts := {}
	var n := 20000
	for i in n:
		var w := CombatSystem.roll_weapon(r, pool)
		counts[w] = int(counts.get(w, 0)) + 1
	for g: StringName in GUNS:
		assert_near(float(counts.get(g, 0)) / n, ODDS[g], 0.015, "%s drop rate" % g)
	s.queue_free()
	var b := CombatHarness.session(self)
	for g: StringName in GUNS:
		assert_false(b.combat.enabled_weapons.has(g), "brawl crates keep their items: no %s" % g)
	b.queue_free()

func test_gun_ammo_runs_out_then_the_pistol_is_back() -> void:
	var s := _race()
	var p := _pair(s, 60.0)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_pistol")
	var h := s.combat.hull(p[0])
	assert_eq(h.gun_ammo, CombatSystem.weapon_def(&"gun_pistol").magazine, "full gun magazine")
	var fired := CombatHarness.count_events(s, "fired")
	for i in CombatSystem.weapon_def(&"gun_pistol").magazine:
		await CombatHarness.fire(self, s, p[0])
		await physics_frames(int(CombatSystem.weapon_def(&"gun_pistol").duration * 60.0) + 1)
	var gun_shots := fired.filter(func(a: Array) -> bool: return a[1] == &"gun_pistol").size()
	assert_eq(gun_shots, CombatSystem.weapon_def(&"gun_pistol").magazine, "every round fired as the gun")
	assert_eq(h.weapon, &"", "empty gun dropped")
	await CombatHarness.fire(self, s, p[0])
	await physics_frames(2)
	assert_eq(fired[-1][1], CombatSystem.SIDEARM_ID, "the turret pistol is back")
	s.queue_free()

func test_assault_rifle_is_full_auto() -> void:
	var s := _race()
	var p := _pair(s, 60.0)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_rifle")
	var fired := CombatHarness.count_events(s, "fired")
	await CombatHarness.frames(self, s, p[0], InputFrame.make(0.0, 0.0, false, true), 60)
	var def := CombatSystem.weapon_def(&"gun_rifle")
	assert_gt(fired.size(), int(0.8 / def.duration), "held Fire keeps shooting (%d in 1 s)" % fired.size())
	s.queue_free()

func test_sniper_takes_a_whole_plate_at_long_range() -> void:
	var s := _race()
	var p := _pair(s, 45.0)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_sniper")
	var before := s.combat.hull(p[1]).plates
	await CombatHarness.fire(self, s, p[0])
	await physics_frames(3)
	assert_eq(s.combat.hull(p[1]).plates, before - 1, "one sniper round = one plate at 45 m")
	s.queue_free()

func test_shotgun_shreds_up_close_but_not_far() -> void:
	var s := _race()
	var p := _pair(s, 6.0)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_shotgun")
	var before := s.combat.hull(p[1]).plates
	await CombatHarness.fire(self, s, p[0])
	await physics_frames(3)
	assert_lt(s.combat.hull(p[1]).plates, before, "a shell at 6 m takes a plate")
	s.queue_free()
	var s2 := _race()
	var q := _pair(s2, 40.0)
	await _go(s2)
	CombatHarness.give(s2, q[0], &"gun_shotgun")
	await CombatHarness.fire(self, s2, q[0])
	await physics_frames(3)
	assert_eq(s2.combat.hull(q[1]).plates, s2.combat.hull(q[1]).max_plates, "out of range at 40 m")
	s2.queue_free()

func test_rocket_launcher_fires_rockets() -> void:
	var s := _race()
	var p := _pair(s, 30.0)
	await _go(s)
	CombatHarness.give(s, p[0], &"gun_rocket")
	var rockets := CombatHarness.count_events(s, "proj_add")
	await CombatHarness.fire(self, s, p[0])
	await physics_frames(60)
	assert_eq(rockets.size(), 1, "a rocket")
	assert_eq(s.combat.hull(p[0]).gun_ammo, CombatSystem.weapon_def(&"gun_rocket").magazine - 1)
	assert_lt(s.combat.hull(p[1]).plates, s.combat.hull(p[1]).max_plates, "and it hit")
	s.queue_free()

func test_race_minimap_shows_me_green_and_rivals_white() -> void:
	var s := _race()
	var t := s.arena as RaceTrack
	s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.kart(s, t.get_spawn_points()[1], t.spawn_heading(1), "Rival")
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	await physics_frames(3)
	var mm := hud.minimap
	assert_eq(mm.kart_color(s.local_kart_id), Minimap.RACE_ME, "me: green")
	for id: int in s.karts:
		if id != s.local_kart_id:
			assert_eq(mm.kart_color(id), Minimap.RACE_RIVAL, "rivals: white")
	assert_ne(Minimap.RACE_CRATE, Minimap.RACE_ME, "crates don't look like me")
	s.queue_free()

func test_hud_names_the_gun_its_rarity_and_ammo() -> void:
	var s := _race()
	var t := s.arena as RaceTrack
	var me := s.host_add_kart(1, "Me", t.get_spawn_points()[0], t.spawn_heading(0))
	CombatHarness.script_local_input(s)
	var hud := s.create_presentation(false)
	await physics_frames(2)
	CombatHarness.give(s, me, &"gun_shotgun")
	await physics_frames(2)
	assert_true(hud.popup.text.contains("EPIC SHOTGUN"), "pickup callout: " + hud.popup.text)
	assert_true(hud._weapon.text.contains("Shotgun") and hud._weapon.text.contains("EPIC"), hud._weapon.text)
	assert_eq(hud.ammo_label.text, "%d" % CombatSystem.weapon_def(&"gun_shotgun").magazine, "gun ammo shown")
	assert_eq(hud.popup.get_theme_color("font_color"), CombatSystem.RARITY_COLORS["epic"], "rarity colour")
	s.queue_free()
