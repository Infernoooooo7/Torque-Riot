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
		l.queue_free()
		await physics_frames(3)
