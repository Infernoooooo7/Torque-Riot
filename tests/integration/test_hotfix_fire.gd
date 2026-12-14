extends TestCase
## Hotfix after the owner's 0.8.1 phone play test: "no auto mode guns", "firing is unstable, it
## doesn't fire sometimes", "items from crates aren't usable and have no effect".

const LANE_Z := 34.0
const FACE_WEST := PI * 0.5

func _fired_log(s: MatchSession, id: int) -> Array:
	var log: Array = []
	s.event_applied.connect(func(k: String, ev: Array) -> void:
		if k == "fired" and int(ev[0]) == id: log.append(StringName(ev[1])))
	return log

## Holding Fire keeps the Scrap Pistol shooting at its own cadence (full auto).
func test_holding_fire_is_full_auto() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(3)
	var log := _fired_log(s, a)
	var hold := InputFrame.new()
	hold.fire = true
	await CombatHarness.frames(self, s, a, hold, 60)  # 1 s held; 0.3 s between rounds
	var cadence_ticks := int(round(CombatSystem.SIDEARM_DEF.duration * 60.0))
	assert_gt(float(log.size()), 2.5, "held Fire keeps shooting (%d shots in 1 s)" % log.size())
	assert_lt(float(log.size()), 60.0 / cadence_ticks + 1.5, "but no faster than the weapon's cadence")
	s.queue_free()

## A press during the cooldown is not thrown away: it fires as soon as the pistol is ready.
func test_press_during_cooldown_is_buffered() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(3)
	var log := _fired_log(s, a)
	var cadence_ticks := int(round(CombatSystem.SIDEARM_DEF.duration * 60.0))
	await CombatHarness.fire(self, s, a)  # 2 ticks (press + release)
	await CombatHarness.fire(self, s, a)  # pressed again inside the cooldown, then released
	assert_eq(log.size(), 1, "not yet: still cooling down")
	await physics_frames(cadence_ticks + 2)
	assert_eq(log.size(), 2, "the early press fired once the pistol was ready")
	s.queue_free()

## A tap shorter than one input sample (press + release between two physics ticks) still fires.
func test_quick_touch_tap_is_not_lost() -> void:
	var tc := TouchControls.new()
	add_child(tc)
	await get_tree().process_frame
	var r: Rect2 = tc.rects["fire"]
	var down := InputEventScreenTouch.new()
	down.index = 3
	down.position = r.get_center()
	down.pressed = true
	tc.handle_event(down)
	var up := down.duplicate() as InputEventScreenTouch
	up.pressed = false
	tc.handle_event(up)
	var f := InputFrame.new()
	tc.merge_into(f)
	assert_true(f.fire, "the tap reaches the next input frame")
	var g := InputFrame.new()
	tc.merge_into(g)
	assert_false(g.fire, "once only")
	tc.queue_free()

## Every crate item, used from the touch Fire button, fires and tells the player what it did.
func test_every_crate_item_fires_from_touch_with_a_callout() -> void:
	for w: StringName in CombatSystem.WEAPON_DEFS.keys():
		var s := CombatHarness.session(self, {"sidearm": true})
		var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
		CombatHarness.kart(s, Vector3(-5, 0, LANE_Z), FACE_WEST, "Target")
		var hud := s.create_presentation(true)
		await physics_frames(3)
		var log := _fired_log(s, me)
		CombatHarness.give(s, me, w)
		await physics_frames(2)
		var r: Rect2 = hud.touch.rects["fire"]
		var t := InputEventScreenTouch.new()
		t.index = 1
		t.position = r.get_center()
		t.pressed = true
		hud.touch.handle_event(t)
		await physics_frames(3)
		t = t.duplicate() as InputEventScreenTouch
		t.pressed = false
		hud.touch.handle_event(t)
		await physics_frames(1)
		assert_true(log.has(w), "%s fired from the touch button (%s)" % [w, str(log)])
		var def := CombatSystem.weapon_def(w)
		assert_false(def.use_callout.is_empty(), "%s has a use callout" % w)
		assert_true(hud.popup.visible and hud.popup.text == def.use_callout, "%s: popup '%s'" % [w, hud.popup.text])
		s.queue_free()
		await get_tree().process_frame

## Bulwark Plate shows a shield around the car while it lasts (it had no visual at all).
func test_shield_is_visible() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	s.create_presentation(true)
	CombatHarness.script_local_input(s)
	await physics_frames(3)
	CombatHarness.give(s, me, &"bulwark_plate")
	await CombatHarness.fire(self, s, me)
	await get_tree().process_frame
	var bubble := s.karts[me].find_child("ShieldBubble", true, false) as Node3D
	assert_true(bubble != null and bubble.is_visible_in_tree(), "shield bubble on the car")
	s.combat.hull(me).shield_left = 0.0
	await get_tree().process_frame
	assert_false(bubble.is_visible_in_tree(), "gone when the shield ends")
	s.queue_free()

# ---------------------------------------------------------------- review fixes (0.9.1)

## Using a crate item with an ordinary press (a few ticks long) must not also fire the pistol next tick.
func test_crate_use_does_not_also_fire_the_pistol() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var a := CombatHarness.kart(s, Vector3(10, 0, LANE_Z), FACE_WEST, "A")
	await physics_frames(3)
	var log := _fired_log(s, a)
	CombatHarness.give(s, a, &"bulwark_plate")
	await physics_frames(1)
	var hold := InputFrame.new()
	hold.fire = true
	await CombatHarness.frames(self, s, a, hold, 7)  # a client press is >= 7 ticks (fire latch)
	await CombatHarness.frames(self, s, a, InputFrame.new(), 2)
	assert_eq(log, [&"bulwark_plate"], "one press, one use (%s)" % str(log))
	s.queue_free()

## Clients repeat a Fire press so a lost packet can't eat it, but only up to the latch length in total:
## a long hold ends when released (no extra full-auto shot), a quick tap still lasts the latch window.
func test_client_fire_latch_tops_up_short_presses_only() -> void:
	var s := MatchSession.new()
	add_child(s)
	var sent: Array = []
	var presses := [true, false, false, false, false, false, false, false]  # 1-tick tap
	for p: bool in presses:
		var f := InputFrame.new()
		f.fire = p
		sent.append(s.apply_fire_latch(f).fire)
	assert_eq(sent.count(true), NetConstants.FIRE_LATCH_TICKS, "a tap is held for the latch window: %s" % str(sent))
	sent.clear()
	for i in 20:
		var f := InputFrame.new()
		f.fire = i < 13  # 13-tick hold, then release
		sent.append(s.apply_fire_latch(f).fire)
	assert_eq(sent.count(true), 13, "a long hold is not stretched: %s" % str(sent))
	s.queue_free()

## Adaptive resolution never lifts the scale above one the player chose in Settings.
func test_adaptive_scale_respects_a_lower_chosen_scale() -> void:
	var budget := 1000.0 / 120.0
	assert_near(GraphicsSettings.next_render_scale(0.5, budget * 0.2, budget, 0.75, 0.5), 0.5, 0.0001, "chosen 0.5 stays")
	assert_near(GraphicsSettings.next_render_scale(0.5, budget * 2.0, budget, 0.75, 0.5), 0.5, 0.0001, "never raised to the floor")

## Hotfix 0.11.5 (phone play test: "there's no auto gun"): holding the touch Fire button keeps the
## turret firing, through the real touch → LocalInput → host path.
func test_holding_touch_fire_is_full_auto() -> void:
	var s := CombatHarness.session(self, {"sidearm": true})
	var me := s.host_add_kart(1, "Me", Vector3(10, 0, LANE_Z), FACE_WEST)
	var hud := s.create_presentation(true)
	await physics_frames(3)
	var log := _fired_log(s, me)
	var t := InputEventScreenTouch.new()
	t.index = 2
	t.position = (hud.touch.rects["fire"] as Rect2).get_center()
	t.pressed = true
	hud.touch.handle_event(t)
	await physics_frames(70)  # held for over a second
	t = t.duplicate() as InputEventScreenTouch
	t.pressed = false
	hud.touch.handle_event(t)
	assert_gt(float(log.size()), 2.5, "holding Fire keeps the turret shooting (%d rounds)" % log.size())
	s.queue_free()
