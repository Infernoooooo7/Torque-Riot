extends TestCase
## 1.0.18: brake lights glow when a car brakes, and the exhaust spits flame when an engine pops on a
## lift-off. Flames, boost and exhaust smoke come out of each car's own exhaust tips.

func _init() -> void:
	timeout_s = 200.0

func test_every_car_has_its_exhaust_tips() -> void:
	var cars := Prefs.GARAGE.CARS
	assert_eq(cars.exhausts.size(), cars.count(), "one entry per car")
	for i in cars.count():
		var tip: Vector3 = cars.exhausts[i]
		assert_gt(tip.z, 0.9, "%s: at the back" % cars.ids[i])
		assert_true(tip.y > 0.1 and tip.y < 1.0, "%s: at bumper height (%.2f)" % [cars.ids[i], tip.y])

func test_brake_lights_glow_while_braking() -> void:
	var s := CombatHarness.session(self)
	var id := CombatHarness.kart(s, Vector3(0, 0.5, 0), 0.0, "Car")
	var kart := s.karts[id] as Kart
	assert_false(kart.visual.braking, "off at rest")
	await CombatHarness.frames(self, s, id, InputFrame.make(1.0), 60)
	assert_false(kart.visual.braking, "off under power")
	await CombatHarness.frames(self, s, id, InputFrame.make(-1.0), 10)
	assert_true(kart.visual.braking, "on while braking")
	assert_true(kart.visual.taillight_materials().has(KartVisual.brake_material()), "the lamps glow brighter")
	await CombatHarness.frames(self, s, id, InputFrame.make(0.0), 20)
	assert_false(kart.visual.braking, "off again when you let go")
	assert_false(kart.visual.taillight_materials().has(KartVisual.brake_material()))
	s.queue_free()

func test_engine_pops_light_the_exhaust() -> void:
	MatchSession.force_audio = true
	var s := CombatHarness.session(self)
	var id := s.host_add_kart(1, "Me", Vector3(0, 0.5, 0), 0.0)
	CombatHarness.script_local_input(s)
	var kart := s.karts[id] as Kart
	var engine := kart.visual.find_child("Engine", true, false) as EngineSound
	engine.set_voice(load("res://data/engines/v8_crossplane.tres"))  # the crackliest
	engine.seed_rng(3)
	await CombatHarness.frames(self, s, id, InputFrame.make(1.0), 150)
	await CombatHarness.frames(self, s, id, InputFrame.make(0.0), 60)
	assert_gt(float(engine.pops), 0.0, "the engine popped")
	assert_eq(kart.visual.backfires, engine.pops, "a flame for every pop")
	MatchSession.force_audio = false
	s.queue_free()

func test_boost_and_smoke_come_out_of_the_tips() -> void:
	GreyboxArena.force_dressing = true
	var s := CombatHarness.session(self)
	var id := CombatHarness.kart(s, Vector3(0, 0.5, 0), 0.0, "Car")
	var v := (s.karts[id] as Kart).visual
	for car in Prefs.GARAGE.CARS.count():
		v.apply_look({"car": car}, 0)
		var tip: Vector3 = Prefs.GARAGE.CARS.exhausts[car]
		var smoke := v.exhaust_smoke()
		assert_true(smoke != null, "car %d smokes" % car)
		assert_lt(smoke.position.distance_to(tip), 0.05, "car %d: smoke at the tip" % car)
	s.queue_free()
	GreyboxArena.force_dressing = false
