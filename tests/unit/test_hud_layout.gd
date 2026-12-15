extends TestCase
## 1.0.5: the HUD's text never sits under a touch button, on any phone shape. The touch controls are
## sized in dp from the screen's DPI, so on a real phone FIRE is a quarter of the screen high; the HUD
## used fixed offsets that assumed small buttons (the BACK button covered the standings, the weapon hint
## ran under DRIFT, and the left-handed mirror put BACK on top of the timer).

const BUTTONS := ["fire", "drift", "rear", "look_back"]

## [name, viewport (canvas units), DPI in viewport units, touch scale, left-handed]
func _cases() -> Array:
	return [
		["20:9 phone 6.7in", Vector2(1440, 648), 240.0, 1.0, false],
		["20:9 phone left-handed", Vector2(1440, 648), 240.0, 1.0, true],
		["small 5.8in phone", Vector2(1404, 648), 264.0, 1.0, false],
		["small phone, UI scale 1.3", Vector2(1080, 498), 203.0, 1.0, false],
		["small phone, big buttons", Vector2(1404, 648), 264.0, 1.4, false],
		["4:3 tablet", Vector2(1152, 864), 148.0, 1.0, false],
		["4:3 tablet left-handed", Vector2(1152, 864), 148.0, 1.0, true],
		["16:9 desktop, no touch", Vector2(1152, 648), 96.0, 1.0, false],
	]

func test_hud_text_avoids_every_touch_button() -> void:
	for c: Array in _cases():
		var vp: Vector2 = c[1]
		var safe := Rect2(Vector2.ZERO, vp)
		var touch := {} if str(c[0]).contains("no touch") else \
			TouchControls.compute_layout(vp, safe, float(c[2]), float(c[3]), {"left_handed": c[4]})
		var lay := Hud.text_layout(safe, touch)
		for block in ["left", "scores", "weapon", "caption"]:
			var r: Rect2 = lay[block]
			assert_true(safe.encloses(r), "%s: %s inside the screen (%s)" % [c[0], block, r])
			for b: String in BUTTONS:
				if touch.has(b):
					assert_false(r.intersects(touch[b] as Rect2), "%s: %s clear of %s (%s vs %s)" % [c[0], block, b, r, touch[b]])
		assert_gt((lay["weapon"] as Rect2).size.x, 300.0, "%s: room for the weapon hint" % c[0])
		assert_false((lay["scores"] as Rect2).intersects(lay["left"] as Rect2), "%s: standings clear of the left column" % c[0])
		var feed: Rect2 = lay["feed"]
		assert_false(feed.intersects(lay["scores"] as Rect2), "%s: kill feed clear of the standings" % c[0])
		assert_false(feed.intersects(lay["left"] as Rect2), "%s: kill feed clear of the left column" % c[0])
