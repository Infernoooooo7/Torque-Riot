extends TestCase
## Owner's report, 2.0.2: "left and right feel very heavy and doesn't turn at all". LEFT and RIGHT are all or
## nothing, so what a thumb feels is how soon the car follows and how far it comes round.

const AT := 0.25  ## s after the thumb goes down
const TICK := 1.0 / 60.0

var world: Node3D

func _init() -> void:
	timeout_s = 100.0

## A car on a wide flat road, steered by pressing the real arrow on the real touch layer.
## Returns [turning at 0.25 s as a share of the most, most deg/s, degrees the car's path has turned in 1 s,
## turning left 0.25 s after letting go as a share].
func _press(id: String, kmh: float, arrow: String) -> Array:
	var car := RedlineCourse.car(world, id, Vector3.ZERO)
	await physics_frames(10)
	RedlineCourse.rolling(car, kmh / 3.6)
	var t := RedlineTouch.new()
	t.size = Vector2(1426, 648)
	add_child(t)
	t.racing = true
	await get_tree().process_frame
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = (t.rects[arrow] as Rect2).get_center()
	e.pressed = true
	assert_true(t.handle_event(e), "the arrow takes the thumb")
	var rate: Array[float] = []
	var turned := 0.0
	for i in 60:
		var f := InputFrame.new()
		t.merge_into(f)
		await RedlineCourse.drive(self, car, f, 1)
		rate.append(-rad_to_deg(car.yaw_rate) * (1.0 if arrow == "right" else -1.0))
		var v := car.get_velocity()
		turned = rad_to_deg(atan2(v.x, -v.z)) * (1.0 if arrow == "right" else -1.0)
	e = e.duplicate()
	e.pressed = false
	t.handle_event(e)
	for i in roundi(AT / TICK):
		var f := InputFrame.new()
		t.merge_into(f)
		await RedlineCourse.drive(self, car, f, 1)
	var most: float = rate.max()
	var out := [rate[roundi(AT / TICK) - 1] / most, most, turned, absf(rad_to_deg(car.yaw_rate)) / most]
	car.queue_free()
	t.queue_free()
	await physics_frames(2)
	return out

func before_each() -> void:
	world = RedlineCourse.world(self)
	RedlineCourse.flat(world, 6000.0)

func test_the_car_answers_a_thumb_at_once() -> void:
	for id: String in ["brisk_rs", "falcata_v10", "tyrfing_vmax"]:
		for kmh: float in [100.0, 180.0, 260.0]:
			var r := await _press(id, kmh, "left" if kmh == 180.0 else "right")
			print("  %-12s %3.0f km/h: %3.0f%% of its turning after 0.25 s, %.0f deg/s, path turned %.0f deg in 1 s, %2.0f%% left 0.25 s after letting go"
				% [id, kmh, r[0] * 100.0, r[1], r[2], r[3] * 100.0])
			assert_gt(r[0], 0.9, "%s at %.0f km/h turns nearly fully a quarter second after the press" % [id, kmh])
			assert_gt(r[2], 16.0, "%s at %.0f km/h: a second on the arrow brings the car round" % [id, kmh])
			assert_lt(r[3], 0.05, "%s at %.0f km/h runs straight again when the thumb lifts" % [id, kmh])

## The whole thing: laps driven by LEFT and RIGHT with a person's reaction time.
func test_a_thumb_gets_round_the_circuits() -> void:
	for track: String in ["neon_bay", "costa_alta", "glacier_pass", "red_mesa", "sakura_heights", "crown_city"]:
		var p := RedlineThumbPlayer.race(self, track, "falcata_v10", true, 1)
		while not p.finished() and p.mode.race_time < 200.0:
			await get_tree().physics_frame
		print("  %s: lap %.1f s, %.1f s on walls, %d hits" % [track, p.mean_lap(), p.total(p.scrape), int(p.total(p.wall_hits))])
		assert_true(p.finished(), "%s finished" % track)
		assert_lt(p.total(p.scrape), 2.5, "%s: off the walls" % track)
		p.queue_free()
		await get_tree().physics_frame
