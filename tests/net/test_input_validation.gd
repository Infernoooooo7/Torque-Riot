extends TestCase
## M2-05: host clamps InputFrames and ignores frames claiming another peer's kart or old seqs.

var session: MatchSession

func before_each() -> void:
	session = MatchSession.new()
	add_child(session)
	session.owners = {0: 5, 1: 6}

func _raw(seq: int, throttle: float, steer: float) -> Array:
	var f := InputFrame.make(throttle, steer, true)
	f.seq = seq
	return f.to_array()

func test_accepts_own_kart_and_clamps() -> void:
	assert_true(session.host_receive_input(5, 0, _raw(1, 9.0, -4.0)))
	var f := session.host_input_for(0)
	assert_eq(f.throttle, 1.0)
	assert_eq(f.steer, -1.0)
	assert_true(f.drift)

func test_rejects_other_peers_kart() -> void:
	assert_false(session.host_receive_input(5, 1, _raw(1, 1.0, 0.0)))
	assert_true(session.host_input_for(1) == null)

func test_rejects_unknown_kart() -> void:
	assert_false(session.host_receive_input(5, 7, _raw(1, 1.0, 0.0)))

func test_rejects_old_seq() -> void:
	assert_true(session.host_receive_input(5, 0, _raw(10, 1.0, 0.0)))
	assert_false(session.host_receive_input(5, 0, _raw(9, -1.0, 0.0)))
	assert_eq(session.host_input_for(0).throttle, 1.0)

func test_malformed_frame_is_neutral() -> void:
	assert_false(session.host_receive_input(5, 0, [1, 2, 3]), "seq 0 frame rejected")

## 0.12.1: Rematch / Next race starts a new match at once; a straggler frame from the client's old
## match (high seq) must not poison the new match's seq check and get the client dropped as silent.
func test_frames_from_another_match_are_ignored() -> void:
	session.settings = {"seed": 777}
	assert_false(session.host_receive_input(5, 0, _raw(4000, 1.0, 0.0), 123), "old match's frame ignored")
	assert_true(session.host_receive_input(5, 0, _raw(1, 0.5, 0.0), 777), "new match's first frame accepted")
	assert_eq(session.host_input_for(0).throttle, 0.5)
