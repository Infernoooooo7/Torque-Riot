extends TestCase
## 0.10.2 (owner): each player's name floats above their car in matches (synced over LAN: names come
## from the replicated spawn data). Your own car shows no tag.

func test_every_other_car_wears_its_name() -> void:
	var s := CombatHarness.session(self)
	var me := s.host_add_kart(1, "Pavan", Vector3(10, 0, 34), PI * 0.5)
	var b := CombatHarness.kart(s, Vector3(0, 0, 34), PI * 0.5, "Rival")
	s.create_presentation(false)
	await physics_frames(2)
	await get_tree().process_frame
	var tag := s.karts[b].find_child("NameTag", true, false) as Label3D
	assert_true(tag != null and tag.visible, "rival has a floating name tag")
	assert_eq(tag.text, "Rival", "showing their name")
	assert_gt(tag.global_position.y, s.karts[b].get_kart_position().y + 1.5, "above the car")
	assert_eq(tag.billboard, BaseMaterial3D.BILLBOARD_ENABLED, "always faces the camera")
	var mine := s.karts[me].find_child("NameTag", true, false) as Label3D
	assert_true(mine == null or not mine.visible, "no tag over my own car")
	s.queue_free()

func test_tag_hides_while_wrecked() -> void:
	var s := CombatHarness.session(self)
	s.host_add_kart(1, "Me", Vector3(10, 0, 34), PI * 0.5)
	var b := CombatHarness.kart(s, Vector3(0, 0, 34), PI * 0.5, "Rival")
	s.create_presentation(false)
	await physics_frames(2)
	s.combat.smash(b, -1)
	await get_tree().process_frame
	await get_tree().process_frame  # process_frame resumes before nodes' _process: give Juice one update
	var tag := s.karts[b].find_child("NameTag", true, false) as Label3D
	assert_false(tag.visible, "no tag over a wreck")
	s.queue_free()
