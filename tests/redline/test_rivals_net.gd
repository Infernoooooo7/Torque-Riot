extends TestCase
## REDLINE-LAN, the client's picture (RedlineNetView): our own car answers at once, other cars are where
## the host has them at that same moment, nothing jumps. Host and client in one process with a delayed,
## uneven, lossy link; two real processes are checked by scripts/run_lan_test.sh --scenario redline.

const FAST := {"car": "nocturne_x", "levels": {"engine": 5, "tyres": 5, "nitro": 5}}

func _init() -> void:
	timeout_s = 90.0

func _link(delay: float, jitter: float, loss: float) -> RedlineLink:
	var l := RedlineLink.new()
	l.delay = delay
	l.jitter = jitter
	l.loss = loss
	add_child(l)
	l.start({"bots": 3, "redline_field": [FAST, {"car": "falcata_v10"}, {"car": "solenne_w16"}]}, FAST)
	# The player drives like a rival would, looking at their own screen only.
	var brain := RedlineDriver.new(l.client.arena.get_waypoints())
	brain.setup_race(l.client, l.client.local_kart_id, 11)
	brain.apply_difficulty(BotDifficulty.get_def("normal"))
	l.driver = func(tick: int) -> InputFrame: return brain.think(l.client.karts[l.client.local_kart_id], tick)
	return l

func _race(l: RedlineLink, seconds: float) -> void:
	while not (l.client.mode as RaceMode).go:
		await physics_frames(1)
	await physics_frames(int(seconds * 60.0))

func test_the_picture_at_speed() -> void:
	for c: Array in [[1.0, 0.0, 0.0], [3.0, 1.5, 0.02], [5.0, 3.0, 0.05]]:
		var l := _link(c[0], c[1], c[2])
		await _race(l, 25.0)
		var r := l.measure(l.shows.size() - 60 * 20)
		print("  link %.0f ms each way +%.0f, %.0f%% lost: others off %.2f m worst %.2f mean, shake %.3f; own car off %.2f (side %.2f, mean %.2f), shake %.3f, set back %d times, lead %.1f ticks" % [
			c[0] * 16.7, c[1] * 16.7, c[2] * 100.0, r["other"], r["other_mean"], r["shake"], r["own"], r["own_side"], r["own_side_mean"], r["own_shake"],
			l.client.net_view.snaps, l.client.net_view.shown - l.client.net_view.newest])
		assert_lt(r["other_mean"], 0.35, "other cars are drawn where the host has them at that moment (m)")
		assert_lt(r["own_side"], 1.5, "our own car runs the host's line (m, worst)")
		assert_lt(r["own_side_mean"], 0.15)
		assert_lt(r["shake"], 0.45, "nothing jumps (m between two frames, worst)")
		assert_lt(r["own_shake"], 0.6)
		assert_eq(l.client.net_view.snaps, 0, "never thrown back to the host's place")
		_same_race(l)
		l.queue_free()
		await physics_frames(3)

func _same_race(l: RedlineLink) -> void:
	for id: int in l.host.karts:
		var h := l.host.karts[id] as RedlineCar
		var c := l.client.karts[id] as RedlineCar
		assert_eq(c.car_look, h.car_look, "the same car, paint and upgrades")
		assert_near(c.nitro, h.nitro, 0.12, "the same tank")

func test_the_stick_answers_at_once() -> void:
	var l := _link(4.0, 0.0, 0.0)
	await _race(l, 6.0)
	var me := l.client.karts[l.client.local_kart_id] as RedlineCar
	var there := l.host.karts[l.client.local_kart_id] as RedlineCar
	l.driver = func(_t: int) -> InputFrame: return InputFrame.make(1.0)
	await physics_frames(40)
	l.driver = func(_t: int) -> InputFrame: return InputFrame.make(1.0, 1.0)
	var here_after := -1
	var there_after := -1
	for i in 40:
		await physics_frames(1)
		if here_after < 0 and me.yaw_rate < -0.05:
			here_after = i
		if there_after < 0 and there.yaw_rate < -0.05:
			there_after = i
	print("  link 67 ms each way: the car on this phone turns after %d ticks, the host's after %d" % [here_after, there_after])
	assert_lt(here_after, 4.0)
	assert_gt(there_after, here_after + 2.0, "without waiting for the host")
	l.queue_free()

func test_set_back_and_finished_cars_stay_in_step() -> void:
	var l := _link(3.0, 1.0, 0.0)
	await _race(l, 5.0)
	var id := l.client.local_kart_id
	(l.host.mode as RedlineMode).host_reset(id, RedlineMode.ASKED)
	await physics_frames(60)
	var here := l.client.karts[id] as RedlineCar
	var there := l.host.karts[id] as RedlineCar
	assert_true(here.predicted)
	assert_true(here.ghost, "a ghost here too")
	assert_lt(here.get_kart_position().distance_to(there.get_kart_position()), 12.0, "at the same place, a few ticks ahead")
	assert_gt(here.get_speed(), 20.0)
	l.host.emit_event("race_finish", [id, 1, 30.0])  # home: the host's autopilot takes the wheel
	await physics_frames(60)
	assert_false(here.predicted, "now it is shown like any other car")
	var r := l.measure(l.shows.size() - 30)
	assert_lt(r["own"], 1.0, "without losing it")
	l.queue_free()
