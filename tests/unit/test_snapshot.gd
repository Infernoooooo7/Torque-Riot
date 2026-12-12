extends TestCase
## M2-06: snapshot encode/decode; stale snapshots ignored.

func _snap(tick: int) -> Snapshot:
	var s := Snapshot.new()
	s.tick = tick
	var k := Snapshot.KartState.new()
	k.id = 3
	k.position = Vector3(1.5, 0.25, -7.0)
	k.rotation = Quaternion(Vector3.UP, 0.7)
	k.velocity = Vector3(4, 0, -2)
	k.flags = Snapshot.F_DRIFTING | Snapshot.F_GROUNDED | (2 << Snapshot.F_DRIFT_TIER_SHIFT)
	k.plates = 1
	k.last_input_seq = 1234
	s.karts.append(k)
	return s

func test_round_trip() -> void:
	var d := Snapshot.decode(_snap(77).encode())
	assert_true(d != null)
	assert_eq(d.tick, 77)
	assert_eq(d.karts.size(), 1)
	var k := d.karts[0]
	assert_eq(k.id, 3)
	assert_true(k.position.is_equal_approx(Vector3(1.5, 0.25, -7.0)))
	assert_true(k.rotation.is_equal_approx(Quaternion(Vector3.UP, 0.7)))
	assert_eq(k.flags, Snapshot.F_DRIFTING | Snapshot.F_GROUNDED | (2 << Snapshot.F_DRIFT_TIER_SHIFT))
	assert_eq(k.plates, 1)
	assert_eq(k.last_input_seq, 1234)

func test_malformed_rejected() -> void:
	var data := _snap(1).encode()
	assert_true(Snapshot.decode(data.slice(0, data.size() - 1)) == null)
	assert_true(Snapshot.decode(PackedByteArray([1, 2])) == null)

func test_stale_snapshot_dropped() -> void:
	var rx := SnapshotReceiver.new()
	assert_true(rx.accept(_snap(10)))
	assert_false(rx.accept(_snap(10)), "same tick")
	assert_false(rx.accept(_snap(9)), "older tick")
	assert_true(rx.accept(_snap(12)))
	assert_eq(rx.last_tick, 12)
