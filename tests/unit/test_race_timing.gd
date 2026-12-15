extends TestCase
## 1.0.14: race intervals and the live best-lap delta. RaceTiming records when each car passes timing
## points along the circuit, on every screen (host and LAN clients), from what that screen shows.

const L := 500.0  ## circuit length used here
const DT := 0.1

## Drive cars at constant speeds: speeds[id] m/s from start[id] m, for `seconds`.
func _drive(rt: RaceTiming, start: Dictionary, speeds: Dictionary, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		rt.clock += DT
		t += DT
		for id: int in speeds:
			start[id] = float(start[id]) + float(speeds[id]) * DT
			rt.observe(id, fposmod(float(start[id]), L), L)

func test_gap_between_two_cars_at_the_same_speed() -> void:
	var rt := RaceTiming.new()
	var pos := {0: 30.0, 1: 15.0}  # car 1 is 15 m behind at 10 m/s: 1.5 s
	for id: int in pos:
		rt.observe(id, pos[id], L)
	_drive(rt, pos, {0: 10.0, 1: 10.0}, 8.0)
	assert_near(rt.gap(1, 0), 1.5, 0.15, "car 1 is 1.5 s behind")
	assert_near(rt.gap(0, 1), -1.5, 0.15, "car 0 is 1.5 s ahead")

func test_gap_follows_a_car_closing_in_and_across_the_line() -> void:
	var rt := RaceTiming.new()
	var pos := {0: 480.0, 1: 450.0}
	for id: int in pos:
		rt.observe(id, pos[id], L)
	_drive(rt, pos, {0: 10.0, 1: 12.0}, 10.0)  # both cross the line; car 1 gains 0.2 s every second
	var g := rt.gap(1, 0)
	assert_gt(g, 0.0, "still behind")
	assert_lt(g, 2.6, "closing in (%.2f s, from 3 s)" % g)

func test_a_car_put_back_behind_retimes_from_where_it_is() -> void:
	var rt := RaceTiming.new()
	var pos := {0: 100.0, 1: 90.0}
	for id: int in pos:
		rt.observe(id, pos[id], L)
	_drive(rt, pos, {0: 10.0, 1: 10.0}, 5.0)
	pos[0] = float(pos[0]) - 60.0  # car 0 smashed and respawned 60 m back
	rt.observe(0, pos[0], L)
	_drive(rt, pos, {0: 10.0, 1: 10.0}, 7.0)
	assert_gt(rt.gap(0, 1), 3.0, "car 0 now trails car 1 by ~5 s (%.2f)" % rt.gap(0, 1))

func test_lap_splits_and_delta_to_the_best_lap() -> void:
	var rt := RaceTiming.new()
	var pos := {0: 470.0}  # on the grid, behind the line
	rt.observe(0, pos[0], L)
	_drive(rt, pos, {0: 10.0}, 10.0)  # over the line, 70 m into the lap
	var splits: PackedFloat32Array = rt.splits[0]
	assert_eq(splits.size(), 8, "a split every %d m (0..70 m)" % int(RaceTiming.STEP))
	assert_near(splits[7], 7.0, 0.15, "70 m in at 10 m/s")
	var best := PackedFloat32Array()
	for i in 50:
		best.append(i * RaceTiming.STEP / 12.5)  # a best lap at 12.5 m/s
	assert_near(rt.lap_delta(0, best), 7.0 - 70.0 / 12.5, 0.15, "slower than the best so far")
	assert_true(is_nan(rt.lap_delta(0, PackedFloat32Array())), "no best lap yet: no delta")

func test_tower_shows_you_and_the_cars_around_you() -> void:
	var names := {}
	var order: Array = []
	for i in 6:
		order.append(i)
		names[i] = "Car%d" % i
	var gaps := {0: -9.0, 3: -0.8, 5: 1.2}
	var lines := RacePanel.tower(order, names, 4, gaps)
	assert_eq(lines.size(), 4, "leader, ahead, you, behind")
	assert_eq(lines[0], "1. Car0  -9.0")
	assert_eq(lines[1], "4. Car3  -0.8")
	assert_eq(lines[2], "5. Car4")
	assert_eq(lines[3], "6. Car5  +1.2")
	var top := RacePanel.tower(order, names, 1, {0: -0.5, 2: 0.7})
	assert_eq(top, PackedStringArray(["1. Car0  -0.5", "2. Car1", "3. Car2  +0.7", "4. Car3"]), "top four when you're in it")
