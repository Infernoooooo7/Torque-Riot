extends TestCase
## 2.2: RIOT's karts slide on a wet yard: the nose turns first and the weight follows.

func _slide(wet: float, drift: bool) -> float:
	var w := RedlineCourse.world(self)
	RedlineCourse.flat(w, 800.0)
	var k := (load("res://src/kart/kart.tscn") as PackedScene).instantiate() as Kart
	k.position = Vector3(0, 0.6, 0)
	w.add_child(k)
	await physics_frames(20)
	k.wet = wet
	k.set_input(InputFrame.make(1.0))
	await physics_frames(150)
	k.set_input(InputFrame.make(1.0, 1.0, drift))
	var sum := 0.0
	for i in 70:
		await physics_frames(1)
		var v := k.get_velocity()
		v.y = 0.0
		sum += absf(rad_to_deg(k.forward_dir().signed_angle_to(v, Vector3.UP)))
	w.queue_free()
	return sum / 70.0

func test_wet_ground_slides_more() -> void:
	for drift: bool in [false, true]:
		var dry := await _slide(0.0, drift)
		var wet := await _slide(1.0, drift)
		print("  %s: mean slide dry %.1f, wet %.1f deg" % ["drift" if drift else "turn", dry, wet])
		assert_gt(wet, dry * 1.25, "slides more in the wet")
		assert_lt(wet, 65.0, "still a car, not a puck")
