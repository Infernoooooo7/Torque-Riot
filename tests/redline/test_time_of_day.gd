extends TestCase
## 2.9: every REDLINE circuit by day, at sunset and at night. Only the look changes: the road, the cars
## and the rivals are the same at every hour.

const LOOK := {"car": "", "paint": 0}
const NIGHT_LAMPS := 0.12  ## mean lamp light on the open road, at least

func after_each() -> void:
	GreyboxArena.force_dressing = false
	Redline.pending = {}

func _circuits() -> Array[RedlineTrackDef]:
	return Redline.tracks().filter(func(d: RedlineTrackDef) -> bool: return not d.points3.is_empty())

func _own(id: String) -> RedlineWorldLook:
	return load("res://data/redline/worlds/%s.tres" % id) as RedlineWorldLook

func test_own_time_changes_nothing() -> void:
	for d in _circuits():
		var look := _own(d.environment)
		assert_true(RedlineTime.apply(look, "own") == look, "%s as it always was" % d.id)
		assert_true(RedlineTime.apply(look, "nonsense") == look, "%s: an unknown time is its own" % d.id)

func test_each_time_on_each_circuit() -> void:
	for d in _circuits():
		var own := _own(d.environment)
		var was_night := own.night
		var energy := own.sun_energy
		var day := RedlineTime.apply(own, "day")
		var dusk := RedlineTime.apply(own, "sunset")
		var night := RedlineTime.apply(own, "night")
		assert_true(night.night and not day.night and not dusk.night, "%s: dark only at night" % d.id)
		assert_lt(night.sun_energy, dusk.sun_energy, "%s: the moon is no sun" % d.id)
		assert_gt(dusk.sun_rotation_deg.x, day.sun_rotation_deg.x, "%s: the evening sun stands lower" % d.id)
		assert_eq(own.night, was_night, "%s: the circuit's own look is left alone" % d.id)
		assert_eq(own.sun_energy, energy)
		for l: RedlineWorldLook in [day, dusk, night]:
			assert_eq(l.id, own.id)
			assert_eq(l.wet_weather, own.wet_weather, "%s: snow and sand stay what they are" % d.id)
			assert_eq(l.road_snow, own.road_snow)

func test_the_setting_reaches_the_circuit() -> void:
	for time: String in ["night", "day"]:
		var t := Redline.make_arena({"mode": Redline.MODE, "track": "crown_city", RedlineTime.KEY: time}) as RedlineTrack
		add_child(t)
		assert_eq(t.theme.night, time == "night", time)
		t.queue_free()
		await get_tree().process_frame

func test_the_road_is_the_same_at_every_hour() -> void:
	var lines: Array = []
	for time: String in ["own", "night"]:
		var t := Redline.make_arena({"mode": Redline.MODE, "track": "glacier_pass", RedlineTime.KEY: time}) as RedlineTrack
		add_child(t)
		lines.append([t.path.length, t.wall_line(40), t.get_spawn_points()[0], t.racing_line()[25]])
		t.queue_free()
		await get_tree().process_frame
	assert_eq(lines[0], lines[1])

func test_lamps_light_every_circuit_at_night() -> void:
	GreyboxArena.force_dressing = true
	for d in _circuits():
		var t := Redline.make_arena({"mode": Redline.MODE, "track": str(d.id), RedlineTime.KEY: "night"}) as RedlineTrack
		add_child(t)
		var sum := 0.0
		var n := 0
		for i in range(0, t.path.count(), 5):
			if not t.covered_at(i):
				sum += t.light_at(t.path.positions[i], i).get_luminance()
				n += 1
		assert_gt(sum / n, NIGHT_LAMPS, "%s: lamp light on the road" % d.id)
		t.queue_free()
		await get_tree().process_frame

func test_free_ride_builds_the_next_world_at_the_same_hour() -> void:
	RedlineWorldAhead.build("red_mesa", "night")
	var t := Redline.make_arena({"mode": Redline.MODE, "track": "red_mesa", RedlineTime.KEY: "night"}) as RedlineTrack
	assert_true(t.theme.night, "taken as built")
	t.free()
	RedlineWorldAhead.build("red_mesa", "night")
	t = Redline.make_arena({"mode": Redline.MODE, "track": "red_mesa"}) as RedlineTrack
	add_child(t)
	assert_true(not t.theme.night, "built for another hour: not used")
	t.queue_free()

func test_again_keeps_the_hour_and_the_traffic() -> void:
	var look := RedlineProfile.player_look()
	var race := RedlineCareer.quick_race("neon_bay", 2, 3, "normal", "clear", look, 5, "busy", "sunset")
	assert_eq(race[RedlineTime.KEY], "sunset")
	var again := RedlineRaceFlow.again(race)
	assert_eq(again[RedlineTime.KEY], "sunset")
	assert_eq(again[RedlineCivilians.KEY], "busy")
	var game := RedlineArcade.race(RedlineArcade.all()[1].id, "neon_bay", 2, "normal", "clear", look, 5, "night")
	assert_eq(RedlineRaceFlow.again(game)[RedlineTime.KEY], "night")

func test_career_events_name_real_times() -> void:
	var odd := 0
	for e: RedlineEvent in (load("res://data/redline/events.tres") as Resource).get("events"):
		assert_true(RedlineTime.ids().has(e.time), e.id)
		odd += int(e.time != "own")
	assert_gt(odd, 3, "some of the career is raced at another hour")
