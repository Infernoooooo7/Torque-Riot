class_name RedlineHudLayout
## Where REDLINE's HUD pieces go, worked out from the safe area and the thumb buttons (Rect2s in screen
## units). Left-handed players get the mirror image. Pure, so tests can check that nothing overlaps.

const EDGE := 22.0
const GAP := 14.0
const PLACE := Vector2(250, 118)
const LAP := Vector2(250, 34)
const MAP := 172.0
const CLOCK := Vector2(330, 96)
const GAPS := Vector2(270, 74)
const PAUSE := Vector2(68, 58)
const SPEED := Vector2(270, 170)
const BAR_H := 18.0
const CALLOUTS := Vector2(640, 150)
const NOTICE := Vector2(900, 66)
const FEED := Vector2(560, 34)

static func compute(safe: Rect2, touch: Dictionary, left_handed: bool) -> Dictionary:
	var hits: Array[Rect2] = []
	for b: String in RedlineTouch.NAMES:
		if touch.has(b):
			var r: Rect2 = touch[b]
			hits.append(TouchControls.mirror_rect(r, safe) if left_handed else r)
	var o := safe.position
	var e := safe.end
	var cx := safe.get_center().x
	var out := {}
	out["place"] = Rect2(o + Vector2(EDGE, 6), PLACE)
	out["lap"] = Rect2(o + Vector2(EDGE, 6 + PLACE.y), LAP)
	out["map"] = Rect2(o + Vector2(EDGE, 6 + PLACE.y + LAP.y + GAP), Vector2(MAP, MAP))
	out["clock"] = Rect2(Vector2(cx - CLOCK.x * 0.5, o.y + 10), CLOCK)
	out["pause"] = Rect2(Vector2(e.x - EDGE - PAUSE.x, o.y + 14), PAUSE)
	out["gaps"] = Rect2(Vector2(e.x - EDGE - PAUSE.x - GAP - GAPS.x, o.y + 10), GAPS)
	# Speed: the corner without buttons; with them, on top of DRIFT and beside BRAKE.
	var speed := Rect2(e - Vector2(EDGE, EDGE) - SPEED, SPEED)
	if touch.has("drift"):
		var drift := hits[RedlineTouch.NAMES.find("drift")]
		var brake := hits[RedlineTouch.NAMES.find("brake")] if touch.has("brake") else drift
		speed.position = Vector2(brake.position.x - GAP - SPEED.x, drift.position.y - GAP - SPEED.y)
	for _pass in hits.size():
		for r in hits:  # moved buttons: step left of whatever is in the way
			if r.intersects(speed):
				speed.position.x = r.position.x - GAP - SPEED.x
	speed.position = speed.position.clamp(o + Vector2(EDGE, 0), e - SPEED)
	out["speed"] = speed
	out["callouts"] = Rect2(Vector2(cx - CALLOUTS.x * 0.5, o.y + safe.size.y * 0.17), CALLOUTS)
	out["notice"] = Rect2(Vector2(cx - NOTICE.x * 0.5, o.y + safe.size.y * 0.16), NOTICE)  # the road stays clear
	out["warn"] = Rect2(Vector2(cx - NOTICE.x * 0.5, o.y + safe.size.y * 0.34), NOTICE)
	out["feed"] = Rect2(Vector2(cx - FEED.x * 0.5, e.y - FEED.y - 8), FEED)
	if left_handed:
		for key: String in out:
			out[key] = TouchControls.mirror_rect(out[key], safe)
	return out
